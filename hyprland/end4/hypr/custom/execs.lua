
-- Increase font size of apps using xwayland
hl.on("hyprland.start", function ()
    hl.exec_cmd("xrdb -merge ~/.Xresources")
end)