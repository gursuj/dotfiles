# Automation / routine preferences

Applies to scheduled or recurring AI sessions: Paseo schedules, Claude Desktop routines,
Claude cloud scheduled tasks and similar.

- Prefix the title with `automation:` (e.g. `automation: Monthly SSD + battery health`).
  This covers the schedule/routine name and the session title of each run.
- Check whether the run's session title is taken from the schedule name. Paseo does not:
  it generates the workspace title from the prompt. So the automation's prompt must start
  with a step such as:
  "First, rename this Paseo workspace to `automation: <name>` with the
  `rename_workspace` tool (omit workspaceId)."
