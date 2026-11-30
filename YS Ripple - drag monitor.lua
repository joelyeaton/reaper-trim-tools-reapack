-- @description YS Ripple: drag monitor (started by the Ripple and Trim tools)
-- @about
--   Runs in the background while the Ripple, Roll or Trim tool is active and
--   does the ripple or roll while you drag a clip edge, including edges inside
--   crossfades. Needs js_ReaScriptAPI and SWS. You don't run this yourself:
--   the Ripple, Roll and Trim buttons start it, Select stops it.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local R = dofile(dir .. "/ys_ripple_core.lua")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
local SECTION = core.SECTION
if not core.monitor_available() then return end
-- 1|2: a new start replaces a copy that is still running. 4: the action
-- reads as "on" while this runs (8 sets it off again when it stops).
if reaper.set_action_options then
  reaper.set_action_options(1 | 2 | 4)
  reaper.atexit(function() reaper.set_action_options(8) end)
end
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
  mode = reaper.GetExtState(SECTION, "mode")
  return mode == "Ripple" or mode == "Trim" or mode == "Roll"
end, function(state)
  if mode == "Trim" then return trim_choose(state) end
  if mode == "Roll" then return R.roll_tool_choose(state) end
  return R.ripple_tool_choose(state)
end, function(err)
  -- The edge drags are set to "No action" for this script: without it they
  -- would do nothing, so go back to Select.
  core.activate("Select")
  reaper.ShowConsoleMsg("YS Trim Tools drag script error:\n" .. tostring(err) .. "\n")
  reaper.ShowMessageBox("The YS Trim Tools drag script stopped with an error, so Select is back on " ..
    "(your own mouse settings).\n\nThe details are in the ReaScript console. Click Ripple or Trim to try again.",
    "YS Trim Tools", 0)
end)
