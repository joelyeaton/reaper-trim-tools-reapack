-- @description YS Ripple: trim clip start to edit cursor (ripple all tracks)
-- @about
--   Premiere-style ripple trim for crossfaded or butt-joined cuts.
--   Works on the clip under the edit cursor on each selected track (or the
--   track under the mouse when no track is selected).
--   Like the single-track version, and clips on other tracks that start at
--   or after the cut move too, so the tracks stay in sync.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local R = dofile(dir .. "/ys_ripple_core.lua")
R.trim_to_cursor("head", true)
