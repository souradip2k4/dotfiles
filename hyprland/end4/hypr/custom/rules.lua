-- Disable blur for every window
hl.window_rule({match = {class = ".*" }, no_blur = false })
 
-- Disable blur for xwayland context menus
hl.window_rule({match = {class = "^()$", title = "^()$" },                   no_blur = true })

-- Apps that should always open floating. Find a window's class with: hyprctl clients | grep class
-- hl.window_rule({ match = { class = "^(org.gnome.Nautilus)$" }, float = true, center = true, size = { "(monitor_w*0.6)", "(monitor_h*0.65)" } })
-- hl.window_rule({ match = { class = "^(org.gnome.Papers)$" },   float = true, center = true })
