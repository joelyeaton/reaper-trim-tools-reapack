-- @description YS Tool - Trim settings
-- @about Choose what each modifier does with the Trim tool: ripple, roll, select (your normal Select drag) or own (your own mouse-modifier setting for that key). Shift with ripple or roll always limits the edit to one track. Also: whether the lit tool switches back on when REAPER starts.
local dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]")
local core = dofile(dir .. "/ys_trim_tools_core.lua")
local map = core.trim_map()
local caps, vals = {}, {}
for _, k in ipairs(core.TRIM_KEYS) do
  caps[#caps + 1] = k.label
  vals[#vals + 1] = map[k.key]
end
-- Last field: the startup hook (see core.add_startup_hook).
caps[#caps + 1] = "Tool back on at startup"
vals[#vals + 1] = core.startup_choice() == "yes" and "yes" or "no"
local title = "YS Trim tool: ripple, roll, select or own"
while true do
  local ok, csv = reaper.GetUserInputs(title, #caps, table.concat(caps, ",") .. ",extrawidth=80",
                                       table.concat(vals, ","))
  if not ok then break end
  local got, bad, startup = {}, {}, nil
  local i = 0
  for v in (csv .. ","):gmatch("([^,]*),") do
    i = i + 1
    v = v:lower():gsub("^%s+", ""):gsub("%s+$", "")
    vals[i] = v
    local k = core.TRIM_KEYS[i]
    if k then
      if core.TRIM_ACTIONS[v] then got[k.key] = v else bad[#bad + 1] = k.label .. ': "' .. v .. '"' end
    elseif i == #core.TRIM_KEYS + 1 then
      if v == "yes" or v == "no" then startup = v else bad[#bad + 1] = caps[i] .. ': "' .. v .. '" (yes or no)' end
    end
  end
  if #bad == 0 then
    core.set_trim_map(got)
    if startup ~= core.startup_choice() then
      core.set_startup_choice(startup == "yes")
    end
    if core.current_mode() == "Trim" then core.activate("Trim") end
    break
  end
  reaper.ShowMessageBox("Use ripple, roll, select or own.\n\n" .. table.concat(bad, "\n"), "YS Trim tool", 0)
end
reaper.defer(function() end)
