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
