-- @description YS Ripple: trim clip start to edit cursor (ripple this track)
-- @about
--   Premiere-style ripple trim for crossfaded or butt-joined cuts.
--   Works on the clip under the edit cursor on each selected track (or the
--   track under the mouse when no track is selected).
--   Removes the clip's audio from its start up to the cursor and pulls the
--   rest of the track left by the same amount.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local R = dofile(dir .. "/ys_ripple_core.lua")
R.trim_to_cursor("head", false)
