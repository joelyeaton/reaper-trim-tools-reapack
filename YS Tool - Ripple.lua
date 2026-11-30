-- @description YS Tool - Ripple
-- @about Ripple tool: plain drag on a clip edge ripples all tracks, Shift+drag only that track. With js_ReaScriptAPI the drag is done by "YS Ripple - drag monitor" and works inside crossfades; without it REAPER's own Move edge, ripple all / ripple this track is used.
-- Part of YS Trim Tools (Select / Ripple / Roll / Trim). Put them on a toolbar;
-- the active tool's button lights up.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
core.run("Ripple")
