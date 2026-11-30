-- @description YS Ripple: drag monitor (started by the Ripple and Trim tools)
-- @about
--   Runs in the background while the Ripple or Trim tool is active and does
--   the ripple (or, in Trim, the roll) while you drag a clip edge, including
--   edges inside crossfades. Needs js_ReaScriptAPI. You don't run this
--   yourself: the Ripple and Trim buttons start it, Select / Roll stop it.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local R = dofile(dir .. "/ys_ripple_core.lua")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
local SECTION = core.SECTION
if reaper.set_action_options then reaper.set_action_options(1 | 2) end
if not R.js_available() then return end
-- Trim tool: the key held at mouse-down picks the edit (Trim settings).
local function trim_choose(state)
  local mods = state & (4 | 16 | 32)
  for _, k in ipairs(core.TRIM_KEYS) do
    if k.js == mods then
      local a = core.trim_map()[k.key]
      if a == "ripple" or a == "roll" then return a, (state & 8) == 0 end
      return nil
    end
  end
  return nil
end
local mode
R.monitor(function()
  reaper.SetExtState(SECTION, "monitor_beat", tostring(reaper.time_precise()), false)
  mode = reaper.GetExtState(SECTION, "mode")
  return mode == "Ripple" or mode == "Trim"
end, function(state)
  if mode == "Trim" then return trim_choose(state) end
  return R.ripple_tool_choose(state)
end)
