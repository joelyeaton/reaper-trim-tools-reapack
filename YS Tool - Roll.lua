-- @description YS Tool - Roll
-- @about Roll tool: drag a cut (either clip edge or a fade line) to move both sides of it; the crossfade keeps its length. Plain drag rolls all tracks, Shift+drag this track: the same roll as Cmd+drag in Trim. Needs js_ReaScriptAPI and SWS; without them it uses REAPER's own dual trim and Move crossfade.
-- Part of YS Trim Tools (Select / Ripple / Roll / Trim). Put them on a toolbar;
-- the active tool's button lights up.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
core.run("Roll")
