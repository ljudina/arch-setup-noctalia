-- Hyprland 0.55+ native Lua configuration.
-- API reference: https://wiki.hypr.land/Configuring/Start/

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1 })
hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60", position = "0x0", scale = 1 })

-- Resolves the installed Thorium build and forces the Wayland backend.
local browser = "~/.config/hypr/scripts/browser.sh"
local terminal = "footclient"
local file_manager = "nautilus"
-- Noctalia v5 is driven over IPC with "noctalia msg <command>".
local noctalia = "noctalia msg "
local menu = noctalia .. "panel-toggle launcher"
local powermenu = noctalia .. "panel-toggle session"
local bar_toggle = noctalia .. "bar-toggle"
local lockscreen = "sh -c 'busctl --user call org.keepassxc.KeePassXC.MainWindow /keepassxc org.keepassxc.KeePassXC.MainWindow lockAllDatabases; noctalia msg session lock'"
local password_manager = 'SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket" keepassxc'
-- Outlook PWA via its Chrome desktop entry; on a machine without it the
-- script installs and launches a Gmail PWA desktop entry instead.
local mail = "~/.config/hypr/scripts/mail.sh"
-- Mattermost from the upstream tarball in ~/src/mattermost-desktop/client;
-- the script falls back to a packaged mattermost-desktop if one is on PATH.
local chat = "~/.config/hypr/scripts/chat.sh"

-- Chromium-based apps probe org.freedesktop.Notifications once at startup and
-- fall back to their own toast windows for the whole session if the daemon is
-- not registered yet, so wait for Noctalia's daemon before launching them.
local function wait_notifyd(cmd)
    return "bash -c 'for i in $(seq 1 50); do busctl --user status org.freedesktop.Notifications >/dev/null 2>&1 && break; sleep 0.2; done; exec " .. cmd .. "'"
end

-- Under uwsm (CachyOS "Hyprland (UWSM)" session) Hyprland runs as a systemd
-- user unit: graphical-session.target is bound by uwsm and the session must
-- be stopped through it. INVOCATION_ID is only set for systemd-spawned units.
local under_uwsm = os.getenv("INVOCATION_ID") ~= nil

hl.on("hyprland.start", function()
    hl.exec_cmd("~/.config/hypr/scripts/autostart.sh")
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    if not under_uwsm then
        hl.exec_cmd("systemctl --user start hyprland-session.target")
    end
    hl.exec_cmd("noctalia")
    hl.exec_cmd(wait_notifyd(browser), { workspace = "1 silent" })
    hl.exec_cmd(wait_notifyd(mail), { workspace = "3 silent" })
    hl.exec_cmd(wait_notifyd(chat), { workspace = "4 silent" })
    hl.exec_cmd("~/.config/hypr/scripts/monitor-watcher.sh")
    hl.exec_cmd("~/.config/hypr/scripts/lid-monitor.sh")
end)

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
-- LibreOffice opens the NVIDIA dGPU for OpenCL and holds it for as long as
-- it runs, which keeps the dGPU powered on battery (see powerfix/dgpu-battery.sh).
hl.env("SAL_DISABLE_OPENCL", "1")
-- Chromium-style wrappers (Thorium) only read ~/.config/<app>/<app>-flags.conf
-- when XDG_CONFIG_HOME is set, so pin it to its default.
hl.env("XDG_CONFIG_HOME", os.getenv("HOME") .. "/.config")

hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 5,
        border_size = 2,
        col = {
            active_border = {
                colors = { "rgba(33ccffee)", "rgba(00ff99ee)" },
                angle = 45,
            },
            inactive_border = "rgba(595959aa)",
        },
        resize_on_border = false,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 0,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = {
            enabled = true,
            range = 4,
            render_power = 3,
            color = "rgba(1a1a1aee)",
        },
        blur = {
            enabled = true,
            size = 3,
            passes = 1,
            vibrancy = 0.1696,
        },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    master = { new_status = "master" },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        focus_on_activate = true,
        -- If the lock client (noctalia) dies while the session is locked,
        -- Hyprland keeps the session locked and shows a red screen. Without
        -- this a new lock client is denied and only a reboot gets you out.
        -- With it, SUPER+L (a locked bind below) re-locks via the restarted
        -- noctalia and brings back the password prompt.
        allow_session_lock_restore = true,
    },
    group = {
        groupbar = {
            enabled = true,
            render_titles = true,
            font_size = 13,
            height = 22,
            indicator_height = 3,
            col = {
                active = "rgba(00ff00ff)",
                inactive = "rgba(7aa2f7ff)",
            },
            text_color = "rgba(ffffffff)",
            gradients = false,
            stacked = false,
            keep_upper_gap = false,
        },
    },
    input = {
        kb_layout = "us,rs,rs",
        kb_variant = ",latin,",
        kb_model = "",
        kb_options = "grp:win_space_toggle",
        kb_rules = "",
        numlock_by_default = true,
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = { natural_scroll = false },
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.1, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })

hl.device({ name = "epic-mouse-v1", sensitivity = -0.5 })

local main_mod = "SUPER"
local function bind(keys, dispatcher, options)
    return hl.bind(main_mod .. " + " .. keys, dispatcher, options)
end

bind("RETURN", hl.dsp.exec_cmd(terminal))
bind("SHIFT + Q", hl.dsp.window.close())
bind("SHIFT + M", under_uwsm and hl.dsp.exec_cmd("uwsm stop") or hl.dsp.exit())
bind("E", hl.dsp.exec_cmd(file_manager))
bind("V", function()
    local win = hl.get_active_window()
    local was_floating = win and win.floating
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    if win and not was_floating then
        local mon = hl.get_active_monitor()
        if mon then
            -- resize takes logical pixels only, no percent strings
            hl.dispatch(hl.dsp.window.resize({
                x = math.floor(mon.width / mon.scale / 2),
                y = math.floor(mon.height / mon.scale / 2),
            }))
            hl.dispatch(hl.dsp.window.center())
        end
    end
end)
bind("D", hl.dsp.exec_cmd(menu))
bind("escape", hl.dsp.exec_cmd(powermenu))
-- locked = true: still works on the red "lock app crashed" screen so the
-- restarted noctalia can take the lock back (misc.allow_session_lock_restore).
bind("L", hl.dsp.exec_cmd(lockscreen), { locked = true })
bind("K", hl.dsp.exec_cmd(password_manager))
bind("P", hl.dsp.window.pseudo())
bind("J", hl.dsp.layout("togglesplit"))
bind("G", hl.dsp.group.toggle())
bind("H", hl.dsp.exec_cmd(bar_toggle))
bind("Tab", hl.dsp.group.next())
bind("R", hl.dsp.window.swap({ next = true }))
bind("F", hl.dsp.exec_cmd(file_manager))
bind("B", hl.dsp.exec_cmd(browser))
bind("T", hl.dsp.exec_cmd(file_manager .. " trash:///"))
bind("SHIFT + T", hl.dsp.exec_cmd([[bash -c 'trash-empty && notify-send "Trash" "Trash emptied"']]))
bind("SHIFT + P", hl.dsp.exec_cmd([[hyprshot -m region -o "$HOME/Pictures/Screenshots"]]))
bind("SHIFT + L", hl.dsp.exec_cmd("hyprpicker -a"))

bind("SHIFT + V", hl.dsp.exec_cmd(noctalia .. "panel-toggle clipboard"))
bind("N", hl.dsp.exec_cmd(noctalia .. "panel-toggle control-center notifications"))
bind("comma", hl.dsp.exec_cmd(noctalia .. "settings-toggle"))
-- Noctalia window switcher; "hold" closes the overlay when the modifier is released.
hl.bind("ALT + Tab", hl.dsp.exec_cmd(noctalia .. "window-switcher hold"))

bind("left", hl.dsp.focus({ direction = "left" }))
bind("right", hl.dsp.focus({ direction = "right" }))
bind("up", hl.dsp.focus({ direction = "up" }))
bind("down", hl.dsp.focus({ direction = "down" }))

for workspace = 1, 10 do
    local key = workspace % 10
    bind(tostring(key), hl.dsp.focus({ workspace = workspace }))
    bind("SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }))
end

bind("S", hl.dsp.workspace.toggle_special("magic"))
bind("SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))
bind("mouse_down", hl.dsp.focus({ workspace = "e+1" }))
bind("mouse_up", hl.dsp.focus({ workspace = "e-1" }))
bind("page_down", hl.dsp.focus({ workspace = "e+1" }))
bind("page_up", hl.dsp.focus({ workspace = "e-1" }))

hl.bind("ALT + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    hl.bind("right", hl.dsp.window.resize({ x = 10, y = 0, relative = true }), { repeating = true })
    hl.bind("left", hl.dsp.window.resize({ x = -10, y = 0, relative = true }), { repeating = true })
    hl.bind("up", hl.dsp.window.resize({ x = 0, y = -10, relative = true }), { repeating = true })
    hl.bind("down", hl.dsp.window.resize({ x = 0, y = 10, relative = true }), { repeating = true })
    hl.bind("escape", hl.dsp.submap("reset"))
end)

bind("mouse:272", hl.dsp.window.drag(), { mouse = true })
bind("mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(noctalia .. "volume-up 5"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(noctalia .. "volume-down 5"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(noctalia .. "volume-mute"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd(noctalia .. "mic-mute"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(noctalia .. "brightness-up 5"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(noctalia .. "brightness-down 5"), { locked = true, repeating = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
hl.bind("switch:Lid Switch", hl.dsp.exec_cmd("~/.config/hypr/scripts/lid-monitor.sh"), { locked = true })

hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

hl.window_rule({
    name = "float-dialog-apps",
    match = { class = "^(org\\.gnome\\.Calculator|org\\.keepassxc\\.KeePassXC)$" },
    float = true,
})

hl.window_rule({
    name = "foot-startup-workspace",
    match = { class = "^(foot-startup)$" },
    workspace = "2 silent",
})

-- Chromium hands --app launches off to an existing browser process, so the
-- exec workspace rule can miss; pin the mail windows by class instead. Covers
-- both the Outlook PWA and the Gmail fallback started by scripts/mail.sh.
hl.window_rule({
    name = "outlook-pwa-workspace",
    match = { class = "^(chrome-faolnafnngnfdaknnbpnkhgohbobgegn-Default)$" },
    workspace = "3 silent",
})

hl.window_rule({
    name = "gmail-app-workspace",
    match = { class = "^(thorium-mail\\.google\\.com__-Default)$" },
    workspace = "3 silent",
})

-- Noctalia settings window (the only regular toplevel the shell opens).
hl.window_rule({
    name = "noctalia-settings-float",
    match = { class = "^(dev\\.noctalia\\.Noctalia)$" },
    float = true,
    size = { 1080, 920 },
})

for _, namespace in ipairs({ "hyprpicker", "selection" }) do
    hl.layer_rule({
        name = "no-animation-" .. namespace,
        match = { namespace = namespace },
        no_anim = true,
    })
end

-- Noctalia v5 layer surfaces animate themselves, so Hyprland's layer
-- animations are disabled for them to avoid double animation.
hl.layer_rule({
    name = "noctalia",
    match = { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$" },
    no_anim = true,
    ignore_alpha = 0.5,
    blur = true,
    blur_popups = true,
})

-- Optional: Noctalia's Hyprland theme template (Settings -> Templates) writes
-- ~/.config/hypr/noctalia.lua. Load it only when it exists.
local has_theme, noctalia_theme = pcall(require, "noctalia")
if has_theme then
    noctalia_theme.apply_theme()
end
