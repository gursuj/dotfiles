---
name: feedbucket-triage
description: |
  Triage Feedbucket client-feedback comments on a live/staging site: extract every comment via its Shadow DOM (not an iframe), and pin down which page element each one refers to with a durable reference (CSS selector + computed position), not just the comment's screenshot pin. Also flags which comments are out of our control (third-party embeds) and, if asked, whether they are already fixed on the live site. Use whenever a user asks to review, triage, action, or reply to Feedbucket comments/feedback, or mentions the Feedbucket widget. Also use when picking a "22pt"/"this font"/"this image" style comment back up after other code changes may have shifted the layout since the comment was filed.
---

## Why this skill exists

Feedbucket comments decay. A comment says "this copy should run about 2/3 of the way across" and points at a screenshot with a pin — but the pin is a pixel coordinate from whenever the comment was filed. By the time you fix it, other changes may have shifted the layout, so the pin no longer lands on the right element. Re-deriving "what does this comment mean" from scratch every session wastes time and risks misattributing a fix (see Gotchas).

The fix: capture a durable reference (CSS selector, not just a pixel) for every comment **on first triage pass**, before any fix changes the layout. Store it alongside the comment text so a later session — or a different agent — doesn't have to re-guess.

## Step 0: get a browser you can script

You need a tab with the Feedbucket widget loaded and a way to run JS in it.

- **Paseo embedded browser:** tools are `mcp__paseo__browser_*` (`list_tabs`, `evaluate`, `resize`, `screenshot`, `new_tab`). They are deferred and only appear after the Paseo browser-automation setting is on **and the session is restarted**. Enabling it mid-session does nothing. Load them with ToolSearch (`select:mcp__paseo__browser_list_tabs,mcp__paseo__browser_evaluate,...`), then `browser_list_tabs` to get the `browserId`.
- **No browser tool?** Give the user the extraction script (below) to run in the tab's devtools console and paste back.
- Don't open the page yourself if the user said they will. Wait for them.

**Resize to the filed device first.** The expanded thread says Desktop / Mobile / Tablet. Resize the tab to match (e.g. 1440×900 for Desktop) *before* reading pins or rects. Feedbucket re-positions pins for the **current** viewport, not the one the comment was filed at, so a narrow tab gives wrong pins and wrong layout.

## Reading Feedbucket itself

Feedbucket renders as `<feedbucket-app>`, a Shadow DOM web component — not an iframe. Standard DOM queries (`document.querySelector`) stop at the shadow boundary; you have to walk into it explicitly.

```js
const sr = document.querySelector('feedbucket-app').shadowRoot;
```

It hydrates late. If `shadowRoot` is null or finds 0 cards, wait a second or two and retry before concluding anything.

The panel has a **"This page"** list (comments for the current URL) and site-wide counters such as "Open 40" / "Resolved 99+". Scope extraction to the cards under "This page", and note which tab (Open / Resolved) is active.

Comment cards live at `.fw-px-4.fw-py-3` inside the shadow root. A collapsed card shows only author + snippet + reply count. **The full thread — URL, device, replies — only renders in the DOM after that card is clicked/expanded.** This is a lazy DOM render, not a lazy network fetch (confirmed: no new request fires on expand) — so don't wait on a network call, just click, wait ~500ms, then read.

```js
// run in the page (browser_evaluate or devtools console)
async () => {
  const sr = document.querySelector('feedbucket-app').shadowRoot;
  const cards = [...sr.querySelectorAll('.fw-px-4.fw-py-3')];
  const out = [];
  for (let i = 0; i < cards.length; i++) {
    cards[i].click();
    await new Promise((r) => setTimeout(r, 600));
    const card = [...sr.querySelectorAll('.fw-px-4.fw-py-3')][i] || cards[i]; // re-query, DOM may re-render
    const thread = card.parentElement;
    out.push({
      i,
      text: thread.innerText, // author, text, age, device, URL, replies (card.innerText alone misses replies)
      attachments: [...thread.querySelectorAll('a')].map((a) => a.href).filter((h) => /feedbucket\.app\/attachments/.test(h)),
      issueLink: [...thread.querySelectorAll('a')].map((a) => a.href).find((h) => /feedbucketIssue=/.test(h)),
      screenshot: thread.querySelector('img')?.src,
    });
  }
  // pins, in the same order as the cards, in page coordinates at the CURRENT viewport
  const pins = [...sr.querySelectorAll('div.fw-inline-block.fw-absolute')].map((p) => [parseFloat(p.style.left), parseFloat(p.style.top)]);
  return { viewport: [innerWidth, innerHeight], out, pins };
}
```

Bulk extraction is dramatically faster than clicking through each card by hand — do this first, then triage the extracted list.

## Capturing a durable reference, per comment

For each actionable comment, before any fix, record:

1. **Comment text, author, URL, device/viewport it was filed on** (from the expanded thread). Note whether a reply is from the client or from the dev/owner: a client suggestion is not a resolution.
2. **The `?feedbucketIssue=<id>` deep link.** It is a stable per-comment ID that survives layout changes. Use it as the comment's key.
3. **A CSS selector for the referenced element** — not just "the pin's x/y". Pick the most specific stable selector you can justify (class on the element itself, or its nearest ancestor with a block/component class). Record the selector *and* the one-line reasoning for why that element matches the comment text.
4. **The element's live computed position at triage time**: `getBoundingClientRect()` (x, y + scrollY, width, height) *and* the viewport size it was measured at. A bare x/y without the viewport is useless later — the same element sits at a different pixel position at every width.
5. **A short visual anchor**: 1-2 nearby landmarks that survive layout shifts better than raw coordinates — e.g. "second card in the Communities slider", "subtitle directly under the h2 reading 'What our residents say'", "third column, blue background section". Text content and relative position (nth-of-type, preceding-heading) outlast pixel coordinates when CSS changes.
6. **Attachments** (files the commenter attached) and the screenshot URL, if any. Attachments are strong evidence of intent (see Gotcha). Download and look at them.
7. **Owner**: who can actually change it (see "Who owns the fix").

Capture this as structured data (e.g. one row per comment: `id | author | text | url | viewport | selector | rect@viewport | visual_anchor | attachments | owner | reasoning`), not prose — a later session needs to parse it, not re-read a narrative.

## Who owns the fix

Walk up from the target element. If it sits inside a third-party embed (an `<iframe>` such as a HubSpot/Typeform/Calendly form, a map, a chat widget), the field labels, field set and inner styling are controlled in that vendor's dashboard, not in our code. Mark those **client-owned / out of our control** and exclude them from the fix list. Say so in the reply to the client.

Some comments are **split**: e.g. the embed's *width* is our container CSS, but the field styling inside the iframe is the vendor's. Record both halves separately.

If the user tells you up front that some feedback is out of our control (e.g. "form changes are made by the client in their CRM"), tag those and move on.

## Optional: compare against the live site

Only relevant when the Feedbucket URL is a **staging/dev** site (any host that is not the production domain). Do **not** do this unprompted. After the triage table, **ask the user** whether they want to check production, e.g. "Want me to compare against the live site to see if any of these are already fixed there?" Wait for a yes.

If yes:

1. Map the staging URL to the production equivalent (same path, production host). If the mapping isn't obvious, ask.
2. Open it in a **new tab** (don't navigate the staging tab away), resize to the same viewport as the triage pass.
3. For each comment, run the same selector/measurement check against production and record: **already fixed / same as staging (not fixed) / can't tell**. Compare the specific thing the comment asked for (card count, field set, computed width, scrollbar style, image filename), not a general look.
4. Also note differences between staging and live that no comment mentions (changed copy, different field set). Report them separately; don't treat them as comments.
5. Shared third-party embeds (same form ID on staging and live) mean one vendor-side fix covers both. Say so.

Skip this step when the Feedbucket URL is already the production site.

## When you revisit a comment later (layout may have shifted)

Don't assume the recorded selector/position still matches reality — other work may have changed the page since triage. Re-verify:

1. Re-fetch the element by the recorded **selector** first (most durable). If it still exists and still matches the comment's visual anchor (the landmark text/position from step 5), you're done.
2. If the selector no longer exists or no longer matches the anchor: fall back to the **comment's own wording** — what does the text actually describe? — plus the **visual anchor**, and search the current live page for the closest match. Confirm against the attached screenshot's general area, not its exact pin pixel.
3. If still ambiguous, say so to the user rather than guessing. A wrong fix on the wrong element is worse than asking.

## Gotcha: a pin can mislead, even on first triage

A comment's pin can land in ambiguous whitespace or on the wrong neighbour. Examples encountered in the wild:

- A "22pt" font-size comment's pin sat near a card grid, which looked like it meant that grid's card text — but the user corrected it: the comment meant a subtitle in a completely different section.
- An "update image to the attached file" comment had its pin on the first card of a list, but the attachment was a photo of the *last* card's location. The attachment, not the pin, identified the target.

**Rule: never rely on the pin pixel alone.** Cross-reference it against:
- the comment's literal wording (what does it actually say is wrong?)
- attachments (what is the commenter showing us?)
- nearby visible text in the screenshot (what heading/copy is near the pin?)
- the live page's actual content at that point

If the pin and the wording point to different things, trust the wording/attachment and ask before fixing.

**Feedbucket's own screenshots are weak evidence.** They are re-rendered from the DOM and often come out **unstyled**, and iframes are blank ("Feedbucket do not support iframes for screenshots"). Use them for rough location only. They can't confirm anything inside an embed.

## Practical notes

- Cap evaluate output. Pages with a Google Map or similar can return tens of thousands of characters (hundreds of tile `<img>`s). Exclude `.gm-style` and slice results. If a tool saves a huge result to a file, the JSON may be **double-encoded**: use `jq '.result.resultJson | fromjson | fromjson'`.
- Slider / carousel libraries clone slides. Count real slides (`.slick-slide:not(.slick-cloned)` or equivalent), not every matching node.
- Overlay scrollbars (macOS) auto-hide. "Make the scrollbar visible" comments usually mean an `overflow:auto` container with `scrollbar-width: thin`. Check `overflow`, `scrollbar-width`, `scrollHeight` vs `clientHeight`.
- Writing the triage record somewhere durable (client notes, ticket) is up to the user's own rules. Ask where it should go if their setup restricts which folders you may edit.

## Scope filters worth asking about up front

Before bulk-triaging, confirm with the user (these recur):
- Should comments on different URLs/pages be treated as one page or separate (e.g. a `?query_param=` variant of the same route)?
- Should comments that already have a reply from the dev/owner be treated as resolved and skipped? (A reply from the client is not a resolution.)
- Any URL prefixes that are explicitly out of scope "for now"?
- Is any of the feedback known to be out of our control (third-party embeds the client edits themselves)?

Getting these wrong means re-doing the whole extraction pass.
