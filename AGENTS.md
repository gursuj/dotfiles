# Agent notes for this repo

This is a chezmoi source repo — see `README.md` for the workflow (edit-source-first,
`chezmoi apply`, never hand-edit rendered `.tmpl` targets).

Before making changes here, also read `learnings.md` — a dated log of resolved issues,
corrections, and decisions (nvim/yazi/fd cross-platform paths, herdr config resolution,
plugin-manager patterns, what's deliberately not tracked and why). It exists so past
mistakes aren't repeated and past reasoning isn't silently overwritten.

Note: this file, `CLAUDE.md`, `learnings.md`, `TODO.md`, and `README.md` all live at the
repo root with no `dot_` prefix — chezmoi's naming convention would otherwise try to
`apply` them straight into `$HOME` (e.g. `~/AGENTS.md`). They're repo-only docs, not
dotfiles to deploy, so all five are listed in `.chezmoiignore`. Add any future root-level
doc file there too, or it'll get applied somewhere it shouldn't.

## Git

Commit directly to `main` in this repo, no feature branches. Still commit or push only when asked.

## Omarchy-owned hypr entry point (`dot_config/hypr/hyprland.lua`)

Tracked in full. It is Omarchy's shipped template
(`/usr/share/omarchy/config/hypr/hyprland.lua`, rewritten by pacman on every Omarchy
update) plus two personal lines: `omarchy_default_gestures = false` and
`require("hypr.monitor-workspaces-patch")`. Omarchy never rewrites the live
`~/.config/hypr/hyprland.lua` itself, but its migrations
(`/usr/share/omarchy/migrations/`) patch it in place. So it drifts from both sides.

When the user asks about upstream Hyprland changes, after an Omarchy update, or before
any `chezmoi apply` that touches this file:

1. Upstream template vs tracked copy: `diff /usr/share/omarchy/config/hypr/hyprland.lua dot_config/hypr/hyprland.lua`.
   Expected: only the two personal lines (plus a dropped commented gestures example).
   Anything else is an upstream change. Summarise it for the user and merge it by hand.
2. Live vs tracked (catches migrations): `chezmoi diff -- ~/.config/hypr/hyprland.lua`.
   If the live file is the newer one, `chezmoi add ~/.config/hypr/hyprland.lua`.
3. Never `chezmoi apply` this file before steps 1 and 2: it would revert a migration's edit.
4. Recent upstream user-side changes: `ls -t /usr/share/omarchy/migrations | head`.
5. Check the Nautilus dependency: `SUPER+E` and `SUPER+ALT+SHIFT+F` in `bindings.lua` exec
   `nautilus` directly, but Omarchy's migration `1794330979` replaced Nautilus with its own
   Files app. If `which nautilus` fails after an update, those two binds are dead; reinstall
   `nautilus` or switch them to `{ omarchy = "files" }` (ask the user first).

## New instructions: where they go

The real `~/.claude/CLAUDE.md` is deliberately not tracked (see `README.md`). It carries
work-sensitive content, so it stays local to one machine. When asked to add an instruction,
route it by who could read it:

- Safe to publish (no client names, internal paths, credentials or work process detail) and
  useful on other machines: its own file at `dot_claude/<topic>-preferences.md` in this repo
  (lands in `~/.claude/`), plus a one-line pointer from `CLAUDE.md`, like the WordPress,
  ClickUp and writing preferences. Add a row to `README.md`.
- WPC-specific, client-related or otherwise sensitive: keep it in the untracked `CLAUDE.md`.
- Unsure which: ask before writing.

## New or changed skills: always track here

Any personal skill (one not installed from a plugin) must live in `dot_agents/skills/<name>/`
in this repo, never only in `~/.claude/skills/`. Steps:

1. Put the real files in `dot_agents/skills/<name>/`, then `chezmoi apply` to land them in
   `~/.agents/skills/<name>/`.
2. Claude Code: `~/.claude/skills/<name>` must be a link to that folder. On Windows make a
   junction from PowerShell (`New-Item -ItemType Junction`). Git Bash `ln -s` silently makes a
   copy there. On Linux the `run_onchange_after_40-skill-symlinks` script does it.
3. opencode: no link needed, it reads `~/.agents/skills/` itself.
4. Repo is public: no client names, tokens or internal URLs in a tracked skill. Anything
   WPC-internal does NOT go here. Keep it in `D:/wpc-os/_my-work/skills/<name>/` (private repo)
   and junction both `~/.claude/skills/<name>` and `~/.agents/skills/<name>` to it by hand.
5. Add a line under "Agent skills tracked" in `README.md`.
