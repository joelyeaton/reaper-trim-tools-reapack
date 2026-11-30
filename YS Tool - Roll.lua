-- @description YS Tool - Roll
-- @about Roll tool: plain drag on a cut moves both sides of it. Butt-joined cuts roll through REAPER's dual trim; crossfades roll by dragging a fade line (Move crossfade) or the fade intersection (Move both fades).
-- Part of YS Trim Tools (Select / Ripple / Roll / Trim). Put them on a toolbar;
-- the active tool's button lights up.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
core.run("Roll")
