-- Change the default Omarchy look'n'feel.

-- t14: no gaps, 1px borders; everything else stays Omarchy's (blur, rounding,
-- border colours). Ported from the IdeaPad, which ran gaps 0 / border 1; colours
-- and blur are deliberately left to Omarchy so theme updates keep working.
hl.config({
  general = {
    gaps_in = 0,
    gaps_out = 0,
    border_size = 1,
  },
  -- Pressing the bind for the workspace you are already on jumps to the last
  -- focused one. This is Hyprland's own option (it is what the IdeaPad config
  -- used); the digit binds themselves stay Omarchy's o.workspaces.focus().
  -- Replacing the binds with a Lua callback that read hl.get_active_workspace()
  -- and hl.get_last_workspace() left SUPER+1..0 doing nothing at all, so the
  -- native option is used instead -- see learnings.md.
  binds = {
    workspace_back_and_forth = true,
    -- The IdeaPad could fullscreen a pinned window (the PiP case); Omarchy
    -- ships this off, so `f` in a pinned mpv did nothing.
    allow_pin_fullscreen = true,
  },
  -- Hyprland's own middle-click paste (default true) synthesises a paste into
  -- the *focused* window, so middle-clicking a terminal on a special/scratchpad
  -- workspace pasted into whatever window sat behind it. Off => the click
  -- reaches the client and Ghostty's own middle-click-action decides.
  -- (Keep every `binds` option in the one table above: a second `binds = {}`
  -- key in this same table literal silently replaces the first, which is how
  -- workspace_back_and_forth went missing.)
  misc = {
    middle_click_paste = false,
    -- Window swallowing, as on the IdeaPad: opening a terminal from a GUI app
    -- hides the GUI app, and closing the terminal brings it back. Omarchy ships
    -- this off, which left bindings.lua's "Toggle window swallow" a dead key.
    enable_swallow = true,
    swallow_regex = "^(com\\.mitchellh\\.ghostty)$",
    swallow_exception_regex = "^(dev\\.zed\\.Zed)$",
  },
})

-- Screenshots: omarchy-capture-screenshot (omasnap) saves into this dir.
-- Replaces the IdeaPad's HYPRSHOT_DIR. /var/tmp, not /tmp: it survives reboots and
-- systemd-tmpfiles only prunes it after 30 days. omasnap mkpath's the dir, so a
-- pruned (empty, old) dir is recreated on the next shot.
hl.env("OMARCHY_SCREENSHOT_DIR", "/var/tmp/screenshots")

-- Opt another application in to Omarchy's standard transparency.
-- Find its class with: hyprctl clients
-- o.transparent_window("my-app")
-- o.transparent_window("my-app", "0.9 0.85") -- Custom active/inactive opacity.

-- https://wiki.hypr.land/Configuring/Basics/Variables/#general
-- hl.config({
--   general = {
--     -- No gaps between windows or borders.
--     gaps_in = 0,
--     gaps_out = 0,
--     border_size = 0,
--
--     -- Change to niri-like side-scrolling layout.
--     layout = "scrolling",
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#decoration
-- hl.config({
--   decoration = {
--     -- Use round window corners.
--     rounding = 8,
--
--     -- Dim unfocused windows (0.0 = no dim, 1.0 = fully dimmed).
--     dim_inactive = true,
--     dim_strength = 0.15,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#animations
-- hl.config({
--   animations = {
--     -- Disable all animations.
--     enabled = false,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#layout
-- hl.config({
--   layout = {
--     -- Avoid overly wide single-window layouts on wide screens.
--     single_window_aspect_ratio = { 1, 1 },
--   },
-- })

-- https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
-- hl.config({
--   scrolling = {
--     -- See only one column per screen instead of two.
--     column_width = 0.97,
--   },
-- })

----------------------------------------------------------------
-- window rules
----------------------------------------------------------------
-- Omarchy's package pickers (pacman/omarchy repos and the AUR one) open in a
-- floating terminal. Park them on the scratchpad, and *show* the scratchpad
-- while they are up: they are interactive fzf TUIs, so a window parked silently
-- reads as "the menu item did nothing".
--
-- The menu runs these two without the presentation wrapper
-- (`xdg-terminal-exec --app-id=org.omarchy.terminal omarchy-pkg-install`, no
-- --title), so the window maps with the terminal's own title -- "Ghostty"
-- here -- and only later renames itself to the command it runs. Matching the
-- command name, or the wrapper's "Omarchy" title, never fires.
--
-- Everything else with this class comes from
-- omarchy-launch-floating-terminal-with-presentation, which always sets
-- --title=Omarchy (plugin install, omarchy-install-*, ...). Those are the
-- flows the user just triggered from the menu, so they must keep landing on
-- the focused workspace: the title matcher is a *negative* one for that
-- reason. It is also terminal-agnostic, unlike listing "Ghostty".
--
-- Float, centre and size are deliberately not repeated here: Omarchy's own
-- apps/system.lua tags org.omarchy.terminal as a floating-window (875x600,
-- centred), and a size in this rule would be ignored anyway -- the packaged
-- tag rule wins.
--
-- No `silent`: the picker is an interactive fzf TUI, so the scratchpad is
-- opened and focused on the same monitor when it maps -- otherwise the window
-- lands hidden and looks like nothing happened. SUPER+S still closes it.
o.window({
  class = "^(org\\.omarchy\\.terminal)$",
  title = "negative:^(Omarchy)$",
}, {
  workspace = "special:scratchpad",
})

-- Coming back out. Showing the scratchpad means it is on screen while the picker
-- runs, and Hyprland only closes a scratchpad by itself when it is empty -- this
-- desk keeps a terminal parked there. So when the last picker on the scratchpad
-- closes and the scratchpad is what the user is looking at, close it again:
-- `toggle_special` returns to the workspace that was active underneath, and
-- whatever is parked stays parked (SUPER+S brings it back).
--
-- Guards: only windows parked on the scratchpad by the rule above qualify (the
-- wrapper's install flows share the class and must not trigger this), and only
-- when no other picker is still open there.
hl.on("window.close", function(window)
  if not window or window.class ~= "org.omarchy.terminal" then return end
  if not (window.workspace and window.workspace.name == "special:scratchpad") then return end
  local closed = tostring(window.address)

  -- a picker that closes right after another one opens would otherwise steal
  -- the view from the picker still on screen, so decide one loop later
  hl.timer(function()
    for _, other in ipairs(hl.get_workspace_windows("special:scratchpad") or {}) do
      if other.class == "org.omarchy.terminal" and tostring(other.address) ~= closed then
        return
      end
    end

    local focused = hl.get_active_window()
    if focused and focused.workspace and focused.workspace.name == "special:scratchpad" then
      hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad"))
    end
  end, { type = "oneshot", timeout = 60 })
end)

-- The scratchpad itself, as the IdeaPad had it: a window landing there floats at
-- 80% of its monitor and is centred, and opening an empty scratchpad spawns a
-- terminal in it.
--
-- A window *rule* cannot do this: Hyprland matches rules on the workspace, but
-- neither `workspace = "special:scratchpad"` nor the `name:` selector matched a
-- special workspace here (a probe rule setting `pin` never applied). So the
-- arrangement runs on the window event, the same way Omarchy's own
-- workspace-modes.lua does it — float, resize, centre.
local function arrange_on_scratchpad(window)
  if not (window and window.workspace and window.workspace.name == "special:scratchpad") then
    return
  end
  -- A window that already floats (the package pickers) keeps its own geometry.
  if window.floating then return end

  local monitor = window.monitor
  if not (monitor and monitor.width and monitor.scale and monitor.scale > 0) then return end

  local reserved = monitor.reserved or {}
  local width = monitor.width / monitor.scale - (reserved.left or 0) - (reserved.right or 0)
  local height = monitor.height / monitor.scale - (reserved.top or 0) - (reserved.bottom or 0)

  hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  hl.dispatch(hl.dsp.window.resize({
    x = math.floor(width * 0.8),
    y = math.floor(height * 0.8),
    relative = false,
    window = window,
  }))
  hl.dispatch(hl.dsp.window.center({ window = window }))
end

hl.on("window.open", arrange_on_scratchpad)

-- Bitwarden extension popout (opened from the extension's pop-out button or a
-- browser shortcut, so the launcher script never sees it). Firefox sets the title
-- after map, so a static windowrule cannot match: float from the title event.
-- Match the extension page's own title, not any "Bitwarden" tab (the web vault in
-- a normal window must stay tiled). `bitwarden_seen` makes it once per window, so
-- a manual re-tile survives later title changes; cleared on close.
local bitwarden_seen = {}
hl.on("window.title", function(window)
  if not (window and window.class == "firefox") then return end
  if not (window.title or ""):match("^Extension: %(Bitwarden Password Manager%)") then return end
  local id = tostring(window.address)
  if bitwarden_seen[id] then return end
  bitwarden_seen[id] = true

  local monitor = window.monitor
  if not (monitor and monitor.width and monitor.scale and monitor.scale > 0) then return end
  local reserved = monitor.reserved or {}
  local width = monitor.width / monitor.scale - (reserved.left or 0) - (reserved.right or 0)
  local height = monitor.height / monitor.scale - (reserved.top or 0) - (reserved.bottom or 0)

  hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  hl.dispatch(hl.dsp.window.resize({
    x = math.floor(width * 0.8),
    y = math.floor(height * 0.8),
    relative = false,
    window = window,
  }))
  hl.dispatch(hl.dsp.window.center({ window = window }))
end)

hl.on("window.close", function(window)
  if window then bitwarden_seen[tostring(window.address)] = nil end
end)

-- Same arrangement when a window is *moved* there (SUPER+SHIFT+S). The window
-- object still reports its old workspace at event time, so decide one loop
-- later, as pop.lua does for its centre.
hl.on("window.move_to_workspace", function(window, workspace)
  if not (workspace and workspace.name == "special:scratchpad") then return end
  hl.timer(function() arrange_on_scratchpad(window) end, { type = "oneshot", timeout = 1 })
end)

-- Seeding follows the pattern Omarchy itself uses for its console
-- (default/hypr/qconsole.lua): an event, then an exec pinned to the workspace.
-- `on_created_empty` on the workspace rule is still in the stub, but Omarchy
-- runs misc.initial_workspace_tracking = 0, which is exactly what keeps a plain
-- spawn from being tagged to the workspace it was meant for.
hl.on("workspace.created", function(workspace)
  if workspace and workspace.name == "special:scratchpad" and workspace.is_empty then
    hl.exec_cmd("xdg-terminal-exec", { workspace = "special:scratchpad" })
  end
end)

-- Picture-in-Picture: Omarchy tags Firefox's PiP window with `pip` and parks it
-- top-right at 600x338 (default/hypr/apps/pip.lua). The IdeaPad had it in the
-- bottom-right corner, a quarter smaller, so the geometry is re-done on the
-- window event rather than by rule: a rule's `move` is evaluated against the
-- window's size *before* the rule's own `size` applies, which left the window
-- at x = monitor_w - 800 - 40 instead of tucked into the corner.
local PIP_SIZE = { 450, 253 } -- Omarchy's 600x338, cut by a quarter
local PIP_MARGIN = 0 -- flush with the monitor corner

local function arrange_pip(window)
  if not (window and window.monitor) then return end

  local title = window.title or ""
  local class = window.class or ""
  -- ff2mpv is a video sent to mpv with --wayland-app-id=ff2mpv, so it has to
  -- match on class: its title is whatever the video is called.
  if not (title:match("Picture.?in.?[Pp]icture") or class == "ff2mpv") then return end

  local monitor = window.monitor
  if not (monitor.width and monitor.scale and monitor.scale > 0) then return end

  -- Full monitor, not the bar-reserved area: "bottom-right" means the real
  -- corner, over the bars (the old reserved-area maths left it ~26px short).
  local width = monitor.width / monitor.scale
  local height = monitor.height / monitor.scale
  -- The BenQ keeps a reserved strip at the bottom (monitors.lua), so windows
  -- stop short of the screen edge. Follow that crop there; other monitors,
  -- including other HDMI ones, keep the real corner.
  if (monitor.description or "") == "BNQ BenQ GW2270 3BG00085019" then
    height = height - ((monitor.reserved or {}).bottom or 0)
  end
  -- move{relative=false} takes layout coordinates, not monitor-relative ones, so
  -- the monitor's own origin has to be added: without it a PiP on a monitor not
  -- at 0,0 (HDMI sits above the panel at y = -864) landed on the wrong screen.
  local origin_x = monitor.x or 0
  local origin_y = monitor.y or 0

  hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  hl.dispatch(hl.dsp.window.resize({
    x = PIP_SIZE[1], y = PIP_SIZE[2], relative = false, window = window,
  }))
  hl.dispatch(hl.dsp.window.move({
    x = math.floor(origin_x + width - PIP_SIZE[1] - PIP_MARGIN),
    y = math.floor(origin_y + height - PIP_SIZE[2] - PIP_MARGIN),
    relative = false,
    window = window,
  }))

  -- The no_initial_focus rule below does not stop Firefox's PiP from grabbing
  -- focus here, so hand it straight back to whatever had it before. Only when
  -- the PiP really is the active window, so focus is never bounced needlessly.
  -- Checked a beat later: Hyprland hands focus over after the open event, so an
  -- immediate check would still see the old window.
  hl.timer(function()
    local active = hl.get_active_window()
    if active and tostring(active.address) == tostring(window.address) then
      hl.dispatch(hl.dsp.focus({ last = true }))
    end
  end, { type = "oneshot", timeout = 50 })
end

hl.on("window.open", arrange_pip)

-- Unplugging a monitor moves its windows to another one at their old offsets, so
-- a PiP in the old monitor's corner ends up far outside the new one. Re-tuck
-- every PiP once Omarchy's own reconcile (1s after removal) has settled.
hl.on("monitor.removed", function()
  hl.timer(function()
    for _, window in ipairs(hl.get_windows()) do
      arrange_pip(window)
    end
  end, { type = "oneshot", timeout = 1500 })
end)

-- Never take keyboard focus when a PiP window opens (keep typing where you were).
-- Matched on title like Omarchy's own tag rule; ff2mpv by class.
o.window({ title = "(Picture.?in.?[Pp]icture)" }, { no_initial_focus = true })
o.window({ class = "^(ff2mpv)$" }, { no_initial_focus = true })

-- ff2mpv is not one of Omarchy's tagged PiP windows, so it still needs the
-- float/pin/aspect part of the rule (geometry comes from arrange_pip above).
o.window({ class = "^(ff2mpv)$" }, {
  float             = true,
  pin               = true,
  size              = PIP_SIZE,
  keep_aspect_ratio = true,
  border_size       = 0,
})

-- sane-break: float its dialog-style windows (Meeting Mode, Focus Mode,
-- Postpone, settings), all titled "<Name> — Sane Break" with an em-dash. The
-- break reminder ("Break reminder - Sane Break", ASCII hyphen) and the
-- full-screen break windows don't match, so they stay as they are. A static
-- windowrule never floated these (and the title event fires before map, when
-- float is a no-op), so float from the open event.
hl.on("window.open", function(window)
  if not (window and window.class == "sane-break") then return end
  if not (window.title or ""):match(" — Sane Break$") then return end
  hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  hl.dispatch(hl.dsp.window.center({ window = window }))
end)

-- qBittorrent: float its dialogs (Add torrent, whose title is the torrent's
-- name, plus Options etc.) but not the main window. Same class and no other
-- property tells them apart, so go by title: the main window always has
-- "qBittorrent" in it ("qBittorrent v5.3.1", or "[D: .., U: ..] qBittorrent ..."
-- with speeds in the title). Float from the open event, as for sane-break.
hl.on("window.open", function(window)
  if not (window and window.class == "org.qbittorrent.qBittorrent") then return end
  local title = window.title or ""
  if title == "" or title:find("qBittorrent", 1, true) then return end
  hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  hl.dispatch(hl.dsp.window.center({ window = window }))
end)
