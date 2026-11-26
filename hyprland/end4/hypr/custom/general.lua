hl.monitor({
    output = "",
    scale = 1.25
})

-- Force Chrome to be 90% transparent so Hyprland can apply the blur background
hl.window_rule({
    match = { class = "^(google-chrome|org.kde.dolphin)$" }, 
    opacity = "0.9 override 1 override" 
})



-- Force kitty terminal to be transparent even when running editors or dashboards

-- hl.window_rule({
--     match = { class = "^(kitty)$" }, 
--     opacity = "0.85 override 0.85 override" 
-- })

-- Maximized-stack behaviour (see custom/keybinds.lua):
-- when a window is maximized/fullscreen and you focus another tiled window,
-- the newly focused one takes over the maximized state (others stay behind).
hl.config({
   misc = { on_focus_under_fullscreen = 1 },          -- 1 = take_over (end4 default 2 = exit_fullscreen)
   binds = { movefocus_cycles_fullscreen = true },    -- SUPER+arrows cycle windows while maximized
})
