---
name: ssh-prompt-trace
description: "Find out what triggered an unexpected SSH key / gpg-agent / pinentry passphrase prompt on Windows. Use when the user says a passphrase prompt just appeared, 'what triggered the ssh prompt', 'who is asking for my key', or complains of repeated gpg/pinentry popups. Read-only: takes a snapshot of git/ssh/pinentry processes and matches them against known launchers."
---

# ssh-prompt-trace

A passphrase popup comes from `pinentry-w32.exe`, started by `gpg-agent.exe`. pinentry never says who asked. But the process that asked is still alive and blocked while the popup is open, so a snapshot taken **while the prompt is on screen** names it.

## When to run

Run it right away when the user reports a prompt. The blocked `ssh.exe` / `git.exe` die once the passphrase is entered or the popup is dismissed, so do not wait. Never close, answer or kill anything. Read only.

## Step 1: snapshot

Run `snapshot.ps1` from this folder (PowerShell 7):

```powershell
pwsh -NoProfile -File "$HOME/.agents/skills/ssh-prompt-trace/snapshot.ps1"
```

It prints every live `git`, `ssh`, `ssh-add`, `gpg`, `pinentry` process with start time, command line and parent chain (up to 4 levels). Parents often exited already, so an empty parent chain is normal for orphans.

## Step 2: match the signature

| Signature in the command line | Launcher |
|---|---|
| `-c core.quotepath=false -c core.fsmonitor=false -c safe.bareRepository=explicit fetch origin --prune`, parent chain contains `Paseo.exe` | Paseo daemon, background fetch every ~180s per repo |
| Same flags, parent chain empty | Almost certainly Paseo too (orphaned after its own timeout). Say it is likely, not proven |
| `git ... fetch`/`pull`/`push` with a parent of `claude.exe`, `node.exe` (Claude Code) or `pwsh.exe` | A session or script the user (or an agent) ran |
| `ssh.exe ... git-upload-pack '<repo>'` | Fetch/clone/pull of that repo. The repo name in the args says which one |
| `ssh.exe ... git-receive-pack` | A push |
| `ssh-add` | Someone ran it on purpose |
| Parent chain contains `Code.exe` / an IDE | The IDE's git auto-fetch |
| Nothing found, only `pinentry-w32` | Prompt is for gpg signing/decrypt, not ssh. Check `gpg-connect-agent` / commit signing |

Several `git` + `ssh` pairs with start times in the same second = one burst. Bursts at regular gaps = a polling timer.

## Step 3: report

One block, no padding:
- launcher (confirmed / likely) and the evidence (parent chain or flags)
- repos hit (from `git-upload-pack '...'`)
- how many blocked processes are stacked up
- burst times, if more than one burst is visible

Do not kill processes or edit config unless the user asks.

## If the snapshot is empty or the parent is unknown

The prompt may already be gone. Options, cheapest first:
1. Ask the user to leave the next prompt open and run the snapshot again.
2. Temporary watcher: poll `Win32_Process` for new `git.exe` every ~150ms and record the parent chain on the first hit. Needs a background run, so offer it, do not start it unasked.
3. Durable: Sysmon event ID 1 (process create) logs parent image and command line. Needs an install and admin.
4. Timestamps only: set `verbose` and `log-file <path>` in `gpg-agent.conf`, then match log times to the popup time.

## Known cause on this machine

Paseo (Electron app, daemon `node-entrypoint-runner.js`) runs `git fetch origin --prune` for every open workspace repo every 180s. There is no setting to turn it off (upstream discussion getpaseo/paseo#2671). Related bugs: #5645 (timed-out fetch leaves `git`/`ssh` orphans), #2648 (prompts when the key is not available to the app).

Ways to stop the prompts without a Paseo setting:
- Close the workspaces for those repos in Paseo. Fetch timers stop when the last workspace on a repo closes (per #8871; not tested here).
- Keep the key cached in ssh-agent / gpg-agent for a sensible time. A long cache (8h) trades security for fewer prompts, so prefer a shorter one plus closing idle workspaces.
