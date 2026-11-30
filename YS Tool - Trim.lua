-- @description YS Tool - Trim
-- @about Trim tool: one tool for every edge edit, chosen by modifier. By default a plain drag on a clip edge ripples all tracks, Cmd+drag rolls the cut, Option+drag does your normal Select drag; Shift with ripple or roll limits it to the track under the mouse. Change the keys with "YS Tool - Trim settings". Needs js_ReaScriptAPI and SWS.
-- Part of YS Trim Tools (Select / Ripple / Roll / Trim). The active tool's
-- toolbar button lights up.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
core.run("Trim")
