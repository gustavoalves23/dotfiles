-- Hyprland configuration (NVIDIA/Wayland defaults + dotfiles & Aerospace-style binds)
-- Reference: https://wiki.hypr.land/configuring/

-- Load i3-style tiling plugin (hy3)
hl.plugin.load("/usr/lib/libhy3.so")
local hy3 = hl.plugin.hy3

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "DP-2",
    mode     = "3840x2160@240.02",
    position = "0x0",
    scale    = 1.5,
    vrr      = 2,
})

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})


---------------------
---- MY PROGRAMS ----
---------------------

local terminal = "kitty"
local menu     = "tofi-drun --drun-launch=true"
local runMenu  = [[sh -c 'cmd=$(tofi-run) && [ -n "$cmd" ] && exec sh -c "$cmd"']]


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- NVIDIA + Wayland defaults
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("NVD_BACKEND", "direct")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("GBM_BACKEND", "nvidia-drm")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Toolkit Wayland backends & dark mode
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "gtk3")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")

-- XDG session identity
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Cursor size
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")


-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("quickshell")
end)


-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
    general = {
        gaps_in           = 5,
        gaps_out          = { top = 10, right = 10, bottom = 10, left = 10 },
        border_size       = 1,
        resize_on_border  = true,
        no_focus_fallback = true,
        allow_tearing     = false,
        layout            = "hy3",

        col = {
            active_border   = "rgba(a1a1aa88)",
            inactive_border = "rgba(27272acc)",
        },
    },

    decoration = {
        rounding         = 6,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 12,
            render_power = 3,
            color        = 0x55000000,
        },

        blur = {
            enabled = true,
            size    = 8,
            passes  = 2,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        force_split    = 2,
        preserve_split = true,
    },

    plugin = {
        hy3 = {
            tabs = {
                height       = 18,
                padding      = 6,
                radius       = 6,
                border_width = 1,
                text_font    = "JetBrains Mono",
                text_height  = 8,
                colors = {
                    active          = "rgba(222226dd)",
                    active_border   = "rgba(ffc799cc)",
                    active_text     = "rgba(e4e4e7ff)",
                    focused         = "rgba(18181bcc)",
                    focused_border  = "rgba(52525bcc)",
                    focused_text    = "rgba(a1a1aaff)",
                    inactive        = "rgba(161618bb)",
                    inactive_border = "rgba(27272acc)",
                    inactive_text   = "rgba(71717aff)",
                    urgent          = "rgba(2d1618dd)",
                    urgent_border   = "rgba(f87171ee)",
                    urgent_text     = "rgba(f87171ff)",
                },
            },
            autotile = {
                enable         = true,
                trigger_width  = 800,
                trigger_height = 500,
            },
        },
    },

    binds = {
        movefocus_cycles_groupfirst = true,
    },

    xwayland = {
        force_zero_scaling = true,
    },

    misc = {
        force_default_wallpaper  = 0,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        background_color         = 0x101010,
        mouse_move_enables_dpms  = true,
        key_press_enables_dpms   = true,
        focus_on_activate        = true,
        vrr                      = 2,
    },

    cursor = {
        persistent_warps = true,
    },

    ecosystem = {
        no_update_news = true,
    },

    layers = {
        allow_new_top_layers_over_existing_fullscreen = true,
    },

    input = {
        kb_layout    = "us",
        kb_variant   = "intl",
        kb_model     = "",
        -- CapsLock acts as SUPER (mod key), matching macOS Aerospace workflow
        kb_options   = "caps:super",
        kb_rules     = "",
        follow_mouse  = 1,
        accel_profile = "flat",
        sensitivity   = 0,
        repeat_delay  = 250,
        repeat_rate   = 50,
    },
})

-- Animations (from dotfiles/hypr)
hl.curve("myBezier", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })

hl.animation({ leaf = "fade",        enabled = true, speed = 7,  bezier = "default" })
hl.animation({ leaf = "border",      enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8,  bezier = "default" })
hl.animation({ leaf = "windows",     enabled = true, speed = 7,  bezier = "myBezier" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 7,  bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 6,  bezier = "default" })


---------------------
---- KEYBINDINGS ----
---------------------

-- Both CapsLock (via caps:super) and Super trigger mainMod
local mainMod = "SUPER"

-- Terminal, launcher, window actions
hl.bind(mainMod .. " + Return",        hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + D",             hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + SHIFT + D",     hl.dsp.exec_cmd(runMenu))
hl.bind(mainMod .. " + SHIFT + Q",     hl.dsp.window.close())
hl.bind(mainMod .. " + F",             hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + Space",         hy3.change_group("toggletab"))
hl.bind(mainMod .. " + E",             hy3.change_group("opposite"))
hl.bind(mainMod .. " + SHIFT + C",     hl.dsp.reload_config())
hl.bind(mainMod .. " + M",             hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))

-- Focus (vim keys via hy3)
hl.bind(mainMod .. " + H", hy3.move_focus("l"))
hl.bind(mainMod .. " + J", hy3.move_focus("d"))
hl.bind(mainMod .. " + K", hy3.move_focus("u"))
hl.bind(mainMod .. " + L", hy3.move_focus("r"))

-- Move window (vim keys via hy3)
hl.bind(mainMod .. " + SHIFT + H", hy3.move_window("l"))
hl.bind(mainMod .. " + SHIFT + J", hy3.move_window("d"))
hl.bind(mainMod .. " + SHIFT + K", hy3.move_window("u"))
hl.bind(mainMod .. " + SHIFT + L", hy3.move_window("r"))

-- Quick resize with arrow keys
hl.bind(mainMod .. " + right", hl.dsp.window.resize({ x = 80,  y = 0 }),   { repeating = true })
hl.bind(mainMod .. " + left",  hl.dsp.window.resize({ x = -80, y = 0 }),   { repeating = true })
hl.bind(mainMod .. " + up",    hl.dsp.window.resize({ x = 0,   y = -80 }), { repeating = true })
hl.bind(mainMod .. " + down",  hl.dsp.window.resize({ x = 0,   y = 80 }),  { repeating = true })

-- Resize submap (Aerospace / dotfiles style: Mod+R -> h/j/k/l, Esc/Enter/Mod+R to exit)
hl.bind(mainMod .. " + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    hl.bind("H", hl.dsp.window.resize({ x = -80, y = 0 }),   { repeating = true })
    hl.bind("L", hl.dsp.window.resize({ x = 80,  y = 0 }),   { repeating = true })
    hl.bind("K", hl.dsp.window.resize({ x = 0,   y = -80 }), { repeating = true })
    hl.bind("J", hl.dsp.window.resize({ x = 0,   y = 80 }),  { repeating = true })
    hl.bind("Escape",           hl.dsp.submap("reset"))
    hl.bind("Return",           hl.dsp.submap("reset"))
    hl.bind(mainMod .. " + R",  hl.dsp.submap("reset"))
end)

-- Workspaces 1-10 (move silently, matching dotfiles & Aerospace)
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i, silent = true }))
end

-- Scratchpad (special workspace)
hl.bind(mainMod .. " + Delete",         hl.dsp.workspace.toggle_special())
hl.bind(mainMod .. " + SHIFT + Delete", hl.dsp.window.move({ workspace = "special" }))

-- Scroll through workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with Mod + LMB/RMB
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- PipeWire volume keys
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true })


----------------------
---- WINDOW RULES ----
----------------------

hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move  = "20 monitor_h-120",
    float = true,
})
