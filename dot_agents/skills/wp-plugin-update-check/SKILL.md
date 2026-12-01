---
name: wp-plugin-update-check
description: |
  Decide whether it's safe to update WordPress plugins from their current version to latest, before actually running the update. Use whenever someone asks "is it safe to update [plugin]", "should I update these plugins", "check for plugin update issues", "any breaking changes in [plugin] latest version", "plugin update safety check", or pastes/describes a list of outdated plugins from a site (or multiple sites) wanting to know what's safe to push. Checks vulnerability feeds, changelogs across every intervening version (not just the target), community reports of regressions (support forums, GitHub, Reddit), and site-specific compatibility risk. Outputs a severity-tiered recommendation (update now / this week / test on staging first / hold), not just a yes/no. Also flags plugins that could be removed (unused, redundant, unmaintained, insecure, useless) with a way to verify the removal is safe, flags active plugins that are unlicensed, disconnected or need re-authentication, and vets every code snippet on the site on every run (obfuscated or malicious code). Does not perform the update or removal itself — research and judgment only.
---

## Goal

Given one or more outdated WordPress plugins, decide what's actually safe to update and how urgently — without blindly trusting "latest is always best" or over-cautiously freezing everything.

Output a per-plugin, severity-tiered recommendation with reasoning, not a flat yes/no. Also flag plugins that shouldn't be on the site at all (Step 7), because every plugin removed is one less thing to update, patch and break.

---

## Step 0: Get the plugin list

Ask the user which situation applies, since it changes how they pull the list:

**Single site** — have them open the site's wp-admin **Plugins** page and use the `wp-plugin-update-extractor.user.js` Tampermonkey script (Tampermonkey installs it directly from `~/.local/share/chezmoi/userscripts/wp-plugin-update-extractor.user.js` — that's the chezmoi repo itself, tracked there for version history, never deployed elsewhere by `chezmoi apply`). It adds two Tampermonkey menu commands:

- **📋 Copy plugin list (JSON)** — copies the extracted list straight to clipboard
- **💾 Export plugin list (JSON file)** — downloads it as `[sitename]-plugin-updates-[date].json`

It extracts **every installed plugin**, not just the ones flagged for update — reading each plugin row's own `.plugin-version-author-uri` element rather than only rows with an update notice. This matters for Step 1 below. They hand you back JSON shaped like:

```json
[{ "name": "...", "slug": "aryo-activity-log", "active": true, "current": "6.8.7", "updateAvailable": true, "new": "6.8.8" },
 { "name": "...", "slug": "...", "active": false, "current": "6.3.1", "updateAvailable": false, "new": null }]
```

When reading it in, treat `current` as `currentVersion` and `new` as `latestVersion` for the rest of this skill — same data, different key names. `updateAvailable: false` means WordPress itself isn't flagging an update for that plugin (not that none exists — see Step 1). If they paste a downloaded file's contents instead of clipboard text, that's the same format, just read it directly.

`slug` is the plugin's actual wp.org/vendor slug, read straight from the row's `data-slug` attribute — use it (not the display name) for every lookup in this skill. Display names are unreliable for matching against wp.org/vendor/CVE data (e.g. "Activity Log" as shown in wp-admin is really `aryo-activity-log`, not the differently-named plugin the display name suggests) — a slug mismatch is exactly how a plugin gets misidentified and researched against the wrong changelog/CVE history.

`active` is read straight from the row's own active/inactive class — always check it before assigning urgency. An inactive plugin isn't running, so a CVE on its current version isn't a live attack surface on this site right now; don't tier it as "update now" on vuln grounds alone (see Step 6). On network/plugins.php specifically, `active` means *network-activated*, not "active on every subsite" — a plugin can show inactive there while still being active on individual subsites, so say so rather than assuming inactive-everywhere.

If Tampermonkey or the script isn't set up on their machine, fall back to this console snippet pasted into the wp-admin Plugins page's browser console (note: this fallback only captures plugins that already have an update flagged, so it can't feed Step 1's cross-check):

```js
[...document.querySelectorAll('tr[data-plugin]')].map(row => {
  const name = row.querySelector('.plugin-title strong')?.textContent.trim();
  const versionText = row.querySelector('.plugin-version-author-uri')?.textContent || '';
  const currentVersion = versionText.match(/Version ([\d.]+)/)?.[1];
  const updateNotice = row.querySelector('.update-message');
  const latestVersion = updateNotice?.textContent.match(/version ([\d.]+)/i)?.[1];
  return { name, currentVersion, latestVersion: latestVersion || currentVersion };
});
```

Have them copy the resulting output (via the userscript's copy button, `copy(...)` wrapped around the console expression, or right-click → Copy object) and paste it back.

**Multiple sites via ManageWP** — the same `wp-plugin-update-extractor.user.js` script also works on ManageWP itself (as of v3.0), so there's no need for the console snippet per site. It works on two ManageWP pages per site:

- The site's **Dashboard** tab (e.g. `https://orion.managewp.com/dashboard/site/9887429/dashboard`) — reads whatever ManageWP is already showing as due for an update.
- The site's **Plugins > Manage** tab (e.g. `https://orion.managewp.com/dashboard/site/22046915/component/plugins/manage`) — the script clicks the "Updates" sub-tab itself before extracting, so the user doesn't need to click it manually.

Either page, same two menu commands as wp-admin (copy to clipboard / export as file). If they're on some other ManageWP page, the script alerts them with both example URLs above rather than silently doing nothing.

Note: this ManageWP extraction only captures plugins ManageWP is already flagging with an update — same limitation as the wp-admin fallback console snippet, so it can't feed Step 1's unreported-update cross-check on its own. Also note `active` comes through as `true`/`false` from the Dashboard tab (parsed off a tooltip) but as `null` from the Plugins > Manage tab, since that page's markup doesn't expose activation state — don't treat a `null` there as "inactive."

If they want a per-site breakdown outside ManageWP (e.g. a site not yet added to it), fall back to the single-site userscript or console snippet for that one. Note: ManageWP, like WordPress core's own update check, can also be behind — Step 1's cross-check still applies.

Either way, end this step with a list of `{ plugin name, current version, latest version, update flagged by WP? }` per site.

---

## Step 1: Cross-check for unreported updates

WordPress's own update check (and ManageWP's) can be wrong — stale transients, a premium/self-hosted plugin that doesn't hook into the wp.org update API, or a vendor who released a fix out of band. Don't just trust `updateAvailable` from Step 0.

**On a large plugin list, do this in two passes to avoid burning research budget on plugins that are almost certainly fine:**

**Pass A — full research, no need to ask first.** Every plugin where `updateAvailable: true`. These already have a known update to investigate, so run the full Step 1 check plus Steps 2–5 against them straight away.

**Pass B — lightweight check first, deep-dive only on request.** Every plugin where `updateAvailable: false`. For these, do a *cheap* version-only lookup — no vuln scan, no changelog read, no regression search, just: "what does wp.org (or the vendor page) say the actual latest release is, right now, using `slug`?"

- `https://api.wordpress.org/plugins/info/1.2/?action=plugin_information&request[slug]=[slug]` for wp.org-hosted plugins
- the vendor's own changelog/pricing/download page for premium/self-hosted plugins

If that lightweight check turns up a newer version than the site's `current` (an unreported update), flag it and promote that plugin into full Steps 2–5 research, same as Pass A.

If the lightweight check confirms the plugin is genuinely current, stop there for that plugin — **don't** run the full vuln/changelog/regression research on it. Once all lightweight checks are done, tell the user how many `updateAvailable: false` plugins came back genuinely current vs. flagged as unreported, and ask whether they want full Steps 2–5 research run on the "genuinely current" ones anyway (there's still a small chance of an unpatched 0-day even on the latest version) or whether the lightweight version check is enough for those. Don't run the deeper research on them without asking — that's the expensive step this two-pass split exists to gate.

Don't silently skip the lightweight check itself for plugins that look current — the whole point is catching the ones a lazy trust-the-dashboard pass would miss. It's only the *expensive* follow-up research that's gated behind asking.

---

## Step 2: Vulnerability check (this and the unreported-update check above take priority — they can override everything else)

For every plugin where the *current* (not target) version has a known vulnerability, that forces an update regardless of what Steps 2–4 find. Check at least two of:

- WPScan vulnerability database
- Wordfence vulnerability feed
- Patchstack database

Note severity (critical/high/medium/low) and whether it's confirmed exploited in the wild — that distinction drives the urgency tier in Step 5.

---

## Step 3: Changelog diff across every intervening version

Don't just read the target version's changelog — read every version between current and target. A breaking change three versions back still hits the site the moment it jumps straight to latest.

Look for, per version:
- "Requires PHP X+" bumps
- Removed features, removed hooks/filters, renamed functions
- Database schema changes / migrations
- Major version jumps (often signal breaking changes even without explicit notes)
- Behaviour changes: new defaults, stricter validation or sanitising of input, changed output markup, changed hook signatures. These can break a working site. A plain bug fix can't: a "Fixed: ..." line removes a bug, so it is not a risk (see Step 5).
- Version coupling: lines like "compatibility with the new X request signatures" mean sibling plugins or add-ons from the same vendor have to be updated together. Updating one of them alone is a real break risk.

Source: the plugin's own changelog tab on wordpress.org (`https://wordpress.org/plugins/[slug]/#developers`), or the plugin's changelog.txt/readme.txt if self-hosted or premium.

---

## Step 4: Real-world regression reports

Changelogs under-report breakage — plenty of regressions never make it into official notes. Search, scoped to roughly the last 60 days relative to the target version's release:

- WordPress.org support forum for the plugin (`https://wordpress.org/support/plugin/[slug]/`)
- GitHub issues, if the plugin is open source and has a public repo
- Reddit (r/Wordpress, r/ProWordPress) — search `"[plugin name]" [version] reddit broke` or `"[plugin name]" update issue reddit` — people often post about a bad update here before it's reflected anywhere official

Collect anything describing: white screen / fatal error after update, conflicts with specific page builders or caching plugins, data loss, or a since-yanked release. Step 5 then decides which of it applies to this site.

---

## Step 5: Site usage filter (client context first, then code)

Steps 3–4 produce a pile of changelog lines and regression reports. Most won't touch this site. Only report what is *likely to break here*. Decide that by checking what the site actually uses, in this order. Do not ask the user what's installed if the answer is in the client context or code.

**5a. Client context first** (if a WPC OS client folder is linked, e.g. via `CLAUDE.local.md` or the project CLAUDE.md):
- `code/tech-stack.md` (plugins and purpose, integrations, PHP/WP versions, caching config)
- `code/critical-paths.md` (what must never break, past incidents)
- `code/features.md`, `code/lessons.md`, `snapshot.md` (what was built, gotchas, what the client does not want)

Pull out: which plugin features are in use, which are deliberately off (e.g. a cache plugin's Delay JS), the PHP version, and which plugins feed a critical path.

**5b. Then code**, to confirm or fill gaps. For each plugin with a pending update, and each changelog item or regression report that looks relevant, search the theme, custom plugins and mu-plugins for:
- the plugin's functions, classes, hooks, filters, shortcodes, blocks, REST routes, options and constants
- the specific feature the changelog line is about (e.g. a "Fix: X field type" line only matters if that field type is used)
- if WP-CLI/DB access is available, settings that gate the feature (e.g. an option that is off means the bug can't trigger)
- page-builder content (widgets, blocks, shortcodes inside pages) lives in the database, not the code, so a code search misses it. Check usage from the content instead, in this order of effort: the builder's own usage report, a search plugin run over the builder's content meta key (for Elementor, `_elementor_data`), or a count per widget type. Count published content only: exclude revisions and drafts. Never assume the table prefix is `wp_`: write `{prefix}` and say so. For Elementor on MySQL 8, this lists each widget type and how many published posts use it (on MariaDB, run one `LIKE '%"widgetType":"name"%'` query per widget you care about):

```sql
SELECT jt.w AS widget, COUNT(DISTINCT p.ID) AS posts
FROM {prefix}posts p
JOIN {prefix}postmeta m ON m.post_id = p.ID AND m.meta_key = '_elementor_data'
JOIN JSON_TABLE(JSON_EXTRACT(m.meta_value, '$**.widgetType'), '$[*]' COLUMNS (w VARCHAR(100) PATH '$')) jt
WHERE p.post_status = 'publish' AND p.post_type <> 'revision'
GROUP BY jt.w ORDER BY posts DESC;
```

When many pages use the same widgets, group them by distinct setup (the combination of widgets) and name one page per group to check, not every page.

**Local, staging and live can differ.** A local checkout (or a staging copy) may be well behind live in plugin versions, content, settings, and even which plugins are installed. So never use the local install as the source of truth for what is on live: not its plugin list, its versions, its DB settings or its content. The user's pasted plugin list (live or network admin) decides what is installed and which versions. Code in the repo only shows how the theme and custom plugins *call* a plugin; it can't prove the plugin's current live version or settings. If a code check depends on local plugin files (e.g. diffing the installed version's API against the target), say so, and treat the result as "code-level only, live version unverified".

Treat a finding as **in scope** only if the site uses the feature, hook or setting it touches, or the plugin's change hits a critical path, the PHP/WP version in use, or another active plugin on the stack (page builder, cache, SEO, consent). Otherwise it is **out of scope**.

**The whole trigger has to be met here, not just the plugin being installed.** For each risk, check every condition it needs: the feature is used, the setting that switches it on is on, the PHP/WP version, the other plugin or cache layer it clashes with, the user role, the shape of the data. If any one condition is missing, drop the item. Examples: a bug that only appears when a plugin's markdown or AI feature is switched on is out of scope while that feature is off. A widget-specific change is out of scope when no published page uses that widget. A conflict with a cache plugin is out of scope when the site runs a different one.

**Bug fixes are not risks.** A changelog line that fixes a bug in the newer version doesn't make the update more likely to break anything. Don't list it, and don't tell the user to test that the fix works. The one exception is a fix the user is updating for: that is their own goal and they will check it. If a fix is for a prominent problem this stack could plausibly have hit, and the user would know, ask once whether they ever saw it (put it in the same batched question as the usage question below, one short line per issue). Add a check to the report only if they say yes.

If neither context nor code can confirm usage, never assume used and never assume unused. For any plugin that is **active** on the site but whose usage can't be confirmed from client context or code, **ask the user** before finalising the report. Batch every such plugin into one question, each with the specific feature in doubt (e.g. "Is Broadcast used to push content between subsites? Nothing in the code or context mentions it."). Skip this for inactive plugins and for plugins where context or code already answers it. If the user can't answer, mark that plugin "usage unconfirmed" in the output rather than guessing.

**Don't over-filter security:** a CVE stays in the report either way (it can be exploited without the site "using" the feature), but note whether the vulnerable feature or setting is actually used here, since that drives urgency.

---

## Step 6: Output — severity-tiered recommendation

**Only list things likely to break on this site.** Per plugin, show:
- the tier,
- each in-scope risk (Step 5) with the evidence: which file/setting/feature uses it, or which critical path it hits,
- CVEs, with whether the vulnerable feature is used here.

Do not list out-of-scope changelog items, new features nobody uses, bug fixes in the newer version, bugs whose full trigger isn't met here, or regression reports for stacks the site doesn't run. Each risk you do list is one line: the trigger, where it applies on this site (page, template, setting), and what to check. Collapse them into one line per plugin at most: "No site-specific break risk found (checked: tech-stack.md, code for X)". Plugins with nothing in scope get a single line, not a section. If a plugin adds a new default behaviour that fires on its own (e.g. emails, tracking, an exposed API endpoint), that counts as in scope even though the site never used it before.

Keep the Step 1 summary (how many plugins were genuinely current) to one line.

For each plugin, give one of:

- **Update now** — active exploit or critical CVE on the current version, **and the plugin is active** (or network-active/active-on-a-subsite)
- **Update this week** — patched vulnerability exists, not yet seen exploited, or a high-severity issue with no urgency signal
- **Update, but test on staging first** — an in-scope break risk from Step 5: a behaviour change or regression whose full trigger is met on this site (not just any changelog item)
- **Hold** — known regression in the target version with no fix yet, or the update requires a PHP/WP core bump the site can't currently support

If a plugin is **inactive**, downgrade whatever tier the vulnerability alone would suggest — a CVE on dormant code isn't an active risk. Say so plainly (e.g. "Critical CVE on current version, but plugin is inactive — no live exposure; update before reactivating, not urgent otherwise") rather than flagging it at the same severity as an active plugin with the same CVE. Breaking-change/regression findings (Steps 3–4) still apply as normal if the plugin ever gets reactivated or updated, though — inactive only changes urgency, not the underlying research.

If Step 1 caught an unreported update, say so plainly in that plugin's entry (e.g. "WordPress shows this as up to date, but vendor has actually shipped 3.94 — flagged separately") so the recommendation isn't mistaken for a dashboard-reported one.

If the user only wants the bare minimum (security-only) update pass, filter the output to plugins in the "update now" / "update this week" tiers and explicitly list which plugins were left out and why (e.g. "no known vulnerability, feature update only") — never silently drop plugins from the list without saying so.

After the update tiers, add a **Removal candidates** section per Step 7, an **Unlicensed or disconnected plugins** section per Step 8, and a **Code snippet findings** section per Step 9. Keep them separate so they aren't mistaken for update recommendations. Step 9 is not optional: report it even when it finds nothing ("N snippets read, nothing suspicious").

After delivering the recommendation, ask whether they also want a **post-update QA checklist** — a per-plugin list of specific pages/actions to click through after pushing each update (e.g. "submit a test form entry", "load an Elementor page", "check the consent banner still appears"), scoped to whichever plugins they're actually planning to update. Build it only from the in-scope risks above, plus two or three basic checks (the home page loads, login works, caches cleared). One page per distinct setup, not every page, and no "check the fix works" items unless the user asked for that fix. Don't produce this unasked — it's a distinct, sometimes lengthy deliverable, not an automatic part of the severity-tiered output.

---

## Step 7: Removal candidates

Run this over the **whole** plugin list from Step 0, not just the ones with updates. It is a separate section in the output, after the update tiers. Reuse the data you already pulled in Step 1 (`last_updated`, `tested`, `requires_php`, `active`, status). No extra research calls unless a candidate needs one.

**Never say "delete X" on its own.** A removal is only safe if the function it provided is still covered, or was never needed. For every candidate, give: why it's a candidate, what covers its job (if anything), how to verify the cover is real, what could break, and what it leaves behind.

**Candidate types:**

- **Useless or default:** Hello Dolly, empty demo plugins, plugins that do nothing on this site.
- **Inactive:** not running, so it only adds attack surface and update noise. Check first that no active plugin or theme depends on it, and that it holds no data worth exporting (e.g. form entries, logs, settings) before it goes.
- **Redundant (active):** another active plugin, the theme, the host, the CDN or the cache layer already does the same job. Examples, not exhaustive:
  - login limiting (Limit Login Attempts) while Wordfence is active
  - two plugins both injecting the same tracking tag (GA plugin + Site Kit + a header/footer plugin)
  - two form-entry savers, two SEO plugins, two cache or image-optimisation layers
  - a header/footer script plugin when a custom code plugin or the theme already does it
  - a duplicate-post plugin when the editor or another plugin already offers it
- **One-off tools left installed:** search-replace, importers, migration or debug plugins that were only needed once. Keep them off the site until needed.
- **Unmaintained:** not updated in about 2 years, not tested with the last 2 or 3 WP major versions, closed or removed from wp.org, or vendor gone. Judge by the Step 1 API fields and the support forum, not gut feel.
- **Insecure or sketchy:** known unpatched CVE with no fix, pirated or "nulled" premium plugin, unknown author, plugin that phones home or loads remote code unexpectedly.

**Verify before advising removal (the important part):**

1. Name the replacement: which plugin, setting, or layer takes over.
2. Say where to check that it is switched on and configured, not just installed. Example: for Limit Login Attempts, check Wordfence > Login Security and Firewall > Brute Force Protection are enabled, with lockout thresholds at least as strict. Note any feature the leaving plugin has that the replacement lacks (e.g. a different 2FA method, a lockout log the team relies on).
3. For duplicate output, confirm from the page source or tag debugger that only one copy fires after removal.
4. Check what it leaves behind: options and tables (does it clean up on uninstall?), scheduled events, shortcodes or blocks in published content that would render as raw text, redirects or rules stored in the plugin.
5. Do the removal on staging first, with the same smoke test as an update.

**Tier each candidate:**

- **Remove:** useless or inactive, no dependency, no data worth keeping.
- **Remove after verifying:** active but redundant. State the exact check from step 2 above and what it must show.
- **Consolidate:** several plugins doing one job. Say which one to keep and why.
- **Keep, but flag:** unmaintained or sketchy with no replacement. Say what the replacement options are (point to the wp-plugin-search skill) and what the risk is until then.

**Data-holding plugins: never advise deletion, hand to a dev.** Some plugins hold business data that outlives their active use, even when inactive or apparently abandoned: WooCommerce and its extensions (old orders, customers, subscriptions, tax and invoice records), form and entry plugins (Gravity Forms, Form Vibes, FormsDB), membership, LMS, booking, CRM, email-list, and SEO or redirect plugins (stored redirects, meta). For these, the most you may say is "candidate, **dev to verify**". List what the dev must check before any removal: where the data lives (custom tables, post types, options), whether it is needed for records, legal, accounting or SEO, whether it has been exported and the export tested, and that a full backup exists. Deactivating is not the same as deleting. Deleting a plugin can trigger its uninstall routine and wipe the data, so flag that too. If the data question is unanswered, tier it **Keep, but flag** and say what is unknown.

**Don't over-prune.** Never suggest removing backup, security, SMTP, or management-worker plugins (e.g. ManageWP Worker) unless you have confirmed what replaces them and the user's setup. Don't call a plugin redundant because of its name or category alone: check what it is actually configured to do. If you can't tell whether an active plugin is used, add it to the Step 5 batched question instead of guessing.

**Interaction with updates:** if a removal candidate also has a CVE or pending update and is active, it still gets its update tier until it is actually removed. Say "update now, then plan removal" rather than skipping the update. If it is inactive and being removed, say "don't update, remove".

## Step 8: Active plugins that are unlicensed, disconnected or need re-authentication

An active plugin that is not authenticated often does nothing, or silently stops updating. Flag these on every run, separate from update tiers. Examples: a premium plugin with no valid licence (no updates, no support), Site Kit asking to re-authenticate Google, HubSpot or CookieYes not connected to their account, an image optimiser or SMTP plugin with no API key, a security plugin with the licence expired.

What each state means for the update decision:
- **No valid licence on a premium plugin:** the update may fail or be unavailable, and the plugin may be running an old, unpatched version. Say so, and say who owns the licence.
- **Disconnected or re-auth needed:** the update may not fix it, and the feature it provides is probably not working now (e.g. Site Kit reports and dashboards, form or chat sync). Say what stops working. Also ask whether the plugin is still needed at all (feeds Step 7).

How to detect it. Be honest about what is visible from where:
- **In wp-admin (reliable):** admin notices at the top of the Plugins page and the plugin's own screen, the licence or connection tab, and the Plugins list row text (e.g. "register your licence to receive updates"). If you have wp-admin in a browser, open the Plugins page and each premium or account-linked plugin's settings read-only and note the status. If not, ask the user to check these plugins and list the ones to look at.
- **From outside wp-admin (partial, indirect only):** expected front-end output that is missing (no GA tag when Site Kit is active), a plugin not offering an update that wp.org or the vendor says exists, plugin assets missing from the page. These suggest a problem but can't confirm it. Don't state "not authenticated" from outside evidence alone: say "looks disconnected, confirm in wp-admin".
- The Step 0 userscript captures the update row, so licence notices in that row may be missing from its output. Don't treat a clean list as proof every plugin is licensed.

## Step 9: Code snippet vetting (every run, not gated)

Run this on every skill run, whatever the update list says. A malicious or obfuscated snippet has been found on a client site before, and snippet plugins sit outside the normal update and vulnerability feeds, so they are easy to miss.

**Find every place code can be stored:** Simple Custom CSS and JS, Insert Headers and Footers (and similar header/footer plugins), WPCode, Code Snippets (these run PHP: highest risk), Elementor Pro Custom Code, the theme's custom code or JS options, Customizer additional CSS, tag manager injectors. Check the Plugins list for any of these, not just ones the user names. Note that must-use plugins, theme files and PHP files in uploads can't be seen from wp-admin: ask a dev or host to check them, or say they weren't checked.

**Read the code, don't just count snippets.** If you have wp-admin in a browser, read each snippet's editor content read-only (never save, update or delete). If not, ask the user to export or paste them. Some plugins have no export, so reading the editor is the only way. Save a copy under the user's `_my-work/` as a baseline for the next run.

**Flag as suspicious (ask a dev to review, don't delete on your own):**
- obfuscation: `base64` / `atob`, `eval`, `Function(...)`, `String.fromCharCode`, long hex or unicode escapes, packed or minified blobs with no readable source
- remote scripts loaded from domains you can't tie to a known service, URL shorteners, raw IPs
- hidden iframes, `document.write` of external scripts, redirects based on referrer, user agent or logged-in state
- code that targets search engine bots, mobile visitors only, or logged-out visitors only (typical of malvertising and SEO spam)
- on PHP snippet plugins: `wp_insert_user`, role changes, `file_put_contents`, `wp_remote_get` followed by execute, creating options or cron jobs that run remote code
- a snippet you can't explain, an unexpected author, or a creation or modified date that doesn't fit the site's history
- tracking pixels or tags that don't match what the client says they use

**Also flag, as housekeeping (not security):** broken syntax, duplicate tracking tags, snippets targeting plugins or forms that no longer exist, draft or inactive leftovers.

Compare to the last baseline if one exists: new or changed snippets since last run are the first thing to check.

## Notes on scope

- This skill decides *what's safe to update and what could be removed*, not how to deploy either. For pushing the update itself, use WP-CLI (`wp-wpcli-and-ops` skill) for a single site, or ManageWP's bulk update for many.
- No persistent cache of plugin safety verdicts across sessions — this data goes stale within days of a new release, and a shared "looks safe" verdict reused across client sites is exactly how one bad call propagates. If checking many sites that share plugins in a single run, it's fine to reuse a lookup already done earlier in that same session — just don't carry it into a future session.
