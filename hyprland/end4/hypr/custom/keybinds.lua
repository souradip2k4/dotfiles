hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

if is_file_exists(HOME .. "/.config/hypr/custom/variables.lua") then
    require("custom.variables")
end

local qsIpcCall = "qs -c $qsConfig ipc call"
local qsIsAlive = qsIpcCall .. " TEST_ALIVE"


--##! Window management (custom)

--# 1. Floating
-- Toggle float/tile. When it becomes floating, give it a sane size and center it
-- (otherwise it keeps its odd tiled size). Replaces the default plain toggle.
hl.unbind("SUPER + ALT + Space")
hl.bind("SUPER + ALT + Space", function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    local w = hl.get_active_window()
    local m = hl.get_active_monitor()
    if w and w.floating and m then
        hl.dispatch(hl.dsp.window.resize({
            x = math.floor(m.width / m.scale * 0.6),
            y = math.floor(m.height / m.scale * 0.65),
        }))
        hl.dispatch(hl.dsp.window.center())
    end
end, { description = "Window: Float (sized & centered) / Tile" })
-- Launch a terminal directly as a floating window
hl.bind("SUPER + SHIFT + Return", hl.dsp.exec_cmd(terminal, {
    float = true, center = true, size = { "(monitor_w*0.6)", "(monitor_h*0.65)" },
}), { description = "App: Floating terminal" })
-- Cycle focus between floating windows / bring them to front
hl.bind("SUPER + ALT + Tab", hl.dsp.window.cycle_next({ floating = true }),
    { description = "Window: Cycle floating windows" })

--# 2. Monocle-style "maximized stack"
-- SUPER+D maximizes (existing bind). With the options in custom/general.lua,
-- focusing another tiled window makes IT the maximized one, so these cycle
-- through the workspace's windows one at a time, each maximized.
hl.bind("ALT + Tab", hl.dsp.window.cycle_next({ tiled = true }),
    { description = "Window: Cycle next (keeps maximized)" })
hl.bind("ALT + SHIFT + Tab", hl.dsp.window.cycle_next({ tiled = true, next = false }),
    { description = "Window: Cycle previous (keeps maximized)" })

--# 3. Keyboard resize (tiled or floating), hold to repeat
local resizeStep = 40
hl.bind("SUPER + ALT + Right", hl.dsp.window.resize({ x = resizeStep, y = 0, relative = true }),
    { repeating = true, description = "Window: Grow width" })
hl.bind("SUPER + ALT + Left", hl.dsp.window.resize({ x = -resizeStep, y = 0, relative = true }),
    { repeating = true, description = "Window: Shrink width" })
hl.bind("SUPER + ALT + Down", hl.dsp.window.resize({ x = 0, y = resizeStep, relative = true }),
    { repeating = true, description = "Window: Grow height" })
hl.bind("SUPER + ALT + Up", hl.dsp.window.resize({ x = 0, y = -resizeStep, relative = true }),
    { repeating = true, description = "Window: Shrink height" })

-- Resize mode: SUPER+R, then arrows or h/j/k/l (hold to repeat), Escape/Return to exit
hl.bind("SUPER + R", hl.dsp.submap("resize"), { description = "Window: Resize mode" })
hl.define_submap("resize", function()
    local dirs = {
        { { "Right", "L" }, resizeStep, 0 },
        { { "Left", "H" }, -resizeStep, 0 },
        { { "Down", "J" }, 0, resizeStep },
        { { "Up", "K" }, 0, -resizeStep },
    }
    for _, d in ipairs(dirs) do
        for _, key in ipairs(d[1]) do
            hl.bind(key, hl.dsp.window.resize({ x = d[2], y = d[3], relative = true }), { repeating = true })
        end
    end
    hl.bind("Escape", hl.dsp.submap("reset"))
    hl.bind("Return", hl.dsp.submap("reset"))
end)
