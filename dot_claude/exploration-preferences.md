# Exploration folders (Linux only)

Applies on Linux only. Not deployed to Windows yet (see `.chezmoiignore`).

- Scratch work, spikes, throwaway repos, "try X out": create the folder with `try`. Never `mkdir` elsewhere.
- Root: `~/src/tries`. Names: `YYYY-MM-DD-name` (lowercase, kebab-case).
- Create one: `try exec --path ~/src/tries new <name>`, then `cd` to the path it prints.
  - `try` is a shell function. Non-interactive shells may not have it, so call `try exec` directly.
  - It prints a shell script (a `cd`), not a bare path. Read the path from it.
  - If the TUI opens or it fails, fall back to `mkdir -p ~/src/tries/$(date +%F)-<name>`. Same convention.
- Inside an existing repo, use `try . <name>` (dated detached worktree).
- Clone to explore: `try clone <url> [name]`.
- Never create exploration folders in `~`, `/tmp`, or inside the current project.
- Real client or project work does not go here.
