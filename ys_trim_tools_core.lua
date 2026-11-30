-- YS (Yeaton Studios) Trim Tools: shared code for the Select / Ripple / Roll / Trim tool buttons.
-- Not an action itself; the three "YS Tool - *.lua" scripts load it.
--
-- Each tool changes what a plain left-drag does in a few mouse-modifier
-- contexts. Before the first tool is switched on, the user's own assignments
-- for exactly those slots are saved (persisted ExtState) and Select puts them
-- back: explicit entries are re-set to the saved value, slots that were on
-- REAPER's default are reset to default ("-1"), so reaper-mouse.ini ends up
-- as it was.
--
-- Behaviour names below were looked up through the API in REAPER 7.82
-- (SetMouseModifier by name, then GetMouseModifier readback):
--   MM_CTX_ITEMEDGE  "Move edge ignoring selection/grouping"  = 5 m
--   MM_CTX_ITEMEDGE  "Move edge, ripple this track"           = 27 m
--   MM_CTX_ITEMEDGE  "Move edge, ripple all"                  = 35 m
--   MM_CTX_ITEMFADE  "Move crossfade"                         = 21 m
--   MM_CTX_CROSSFADE "Move both fades"                        = 14 m
-- ("Move crossfade" is a Media item fade behaviour; the fade intersection
-- context offers "Move both fades" instead.)
--
-- Ripple: with js_ReaScriptAPI, REAPER's edge/fade drags are set to "No
-- action" and the background script "YS Ripple - drag monitor" does the
-- ripple (ys_ripple_core.lua), which also works on crossfaded cuts.
-- Without js, REAPER's own "Move edge, ripple all / ripple this track".
--
-- Roll on butt-joined cuts uses REAPER's own "dual trim": an edge shared by
-- two adjacent items trims both items at once. Preferences > Editing
-- behavior > "Allow dual trim ... only if both items are selected" is bit 32
-- of the "relativeedges" config variable. Roll clears that bit so a plain
-- drag on any cut rolls it; Select / Ripple / Trim put the user's value back.
--
-- Trim: one tool, the edit picked by modifier (TRIM_KEYS / Trim settings).
-- Keys set to ripple or roll get "No action" in REAPER and the drag monitor
-- does the edit (roll is scripted too, so no dual-trim change); "select"
-- gets the user's plain drag; "own" keeps the user's setting.

local M = {}

M.SECTION = "YS_TrimTools"
M.TOOLS = { "Select", "Ripple", "Roll", "Trim" }
M.DUALTRIM_ONLY_IF_SELECTED = 32

-- Slots (context, modifier flag) the tools may change. macOS flags:
-- 0 = none, 1 = Shift, 2 = Cmd, 4 = Opt, 8 = Ctrl (added together).
-- Contexts: Media item edge, Media item fade/autocrossfade, Media item fade
-- intersection. Modifiers: plain, Cmd, Option, Control, each also +Shift.
M.CONTEXTS = { "MM_CTX_ITEMEDGE", "MM_CTX_ITEMFADE", "MM_CTX_CROSSFADE" }
M.SLOTS = {}
for _, mod in ipairs({ 0, 1, 2, 3, 4, 5, 8, 9 }) do
  for _, ctx in ipairs(M.CONTEXTS) do M.SLOTS[#M.SLOTS + 1] = { ctx = ctx, mod = mod } end
end
M.OPTION = 4

-- Trim tool: what each modifier does on a clip edge / fade drag. Shift with
-- ripple or roll limits the edit to the track under the mouse.
--   ripple  ripple (all tracks)      roll    roll the cut (all tracks)
--   select  Select's plain drag      own     your own setting for that key
M.TRIM_KEYS = {
  { key = "plain", mod = 0, js = 0,  label = "Plain drag" },
  { key = "cmd",   mod = 2, js = 4,  label = "Cmd+drag" },
  { key = "opt",   mod = 4, js = 16, label = "Option+drag" },
  { key = "ctrl",  mod = 8, js = 32, label = "Control+drag" },
}
M.TRIM_DEFAULT = { plain = "ripple", cmd = "roll", opt = "select", ctrl = "own" }
M.TRIM_ACTIONS = { ripple = true, roll = true, select = true, own = true }

-- "No action" reads back as "0".
local NO_ACTION = { name = "No action", id = "0" }

-- What each tool sets. Slots a tool does not list keep the user's own value.
M.MODES = {
  Ripple = {
    assign = {
      -- Plain drag ripples all tracks (keeps the tracks in sync);
      -- Shift+drag ripples only this track.
      ["MM_CTX_ITEMEDGE:0"] = { name = "Move edge, ripple all",        id = "35 m" },
      ["MM_CTX_ITEMEDGE:1"] = { name = "Move edge, ripple this track", id = "27 m" },
    },
    dual_trim_always = false,
    -- With js_ReaScriptAPI installed the drag monitor script does the
    -- ripple itself (it also works on crossfaded cuts, which REAPER's own
    -- ripple can't), so REAPER's edge and fade drags are switched off to
    -- keep them out of its way.
    assign_js = {
      ["MM_CTX_ITEMEDGE:0"]  = NO_ACTION,
      ["MM_CTX_ITEMEDGE:1"]  = NO_ACTION,
      ["MM_CTX_ITEMFADE:0"]  = NO_ACTION,
      ["MM_CTX_ITEMFADE:1"]  = NO_ACTION,
      ["MM_CTX_CROSSFADE:0"] = NO_ACTION,
      ["MM_CTX_CROSSFADE:1"] = NO_ACTION,
    },
    monitor = true,
    option_select = true,
  },
  Roll = {
    -- Without js_ReaScriptAPI and SWS: REAPER's own drags (dual trim on
    -- butt-joined cuts, Move crossfade on a fade line).
    assign = {
      ["MM_CTX_ITEMEDGE:0"]  = { name = "Move edge ignoring selection/grouping", id = "5 m" },
      ["MM_CTX_ITEMFADE:0"]  = { name = "Move crossfade",  id = "21 m" },
      ["MM_CTX_CROSSFADE:0"] = { name = "Move both fades", id = "14 m" },
    },
    dual_trim_always = true,
    -- With them: the drag script rolls, the same roll as Trim's Cmd+drag
    -- (plain drag all tracks, Shift+drag this track), on crossfaded and
    -- butt-joined cuts alike, and REAPER's own drags are switched off.
    assign_js = {
      ["MM_CTX_ITEMEDGE:0"]  = NO_ACTION,
      ["MM_CTX_ITEMEDGE:1"]  = NO_ACTION,
      ["MM_CTX_ITEMFADE:0"]  = NO_ACTION,
      ["MM_CTX_ITEMFADE:1"]  = NO_ACTION,
      ["MM_CTX_CROSSFADE:0"] = NO_ACTION,
      ["MM_CTX_CROSSFADE:1"] = NO_ACTION,
    },
    monitor = true,
    option_select = true,
  },
  -- Edits per modifier (TRIM_KEYS); assignments built by trim_assign().
  Trim = { trim = true, monitor = true },
}
-- option_select: while the tool is lit, Option+drag on a clip edge, fade or
-- fade intersection does what a plain drag does in Select (the user's own
-- saved plain-drag setting), so Select is one key away without switching.

local function key(slot) return slot.ctx .. ":" .. slot.mod end

local function get_ext(k)
  local v = reaper.GetExtState(M.SECTION, k)
  if v == "" then return nil end
  return v
end
local function set_ext(k, v) reaper.SetExtState(M.SECTION, k, v, true) end

-- These tools used to be called "BTP Trim Tools" (ExtState section
-- BTP_TrimTools). Carry the saved originals and the mode over once, then
-- clear the old section; a drag monitor still running from the old scripts
-- sees its mode disappear and stops.
M.OLD_SECTION = "BTP_TrimTools"
local function migrate_old_section()
  local old = M.OLD_SECTION
  if not reaper.HasExtState(old, "mode") and not reaper.HasExtState(old, "has_orig") then return end
  local keys = { "mode", "has_orig", "orig relativeedges" }
  for _, slot in ipairs(M.SLOTS) do keys[#keys + 1] = "orig " .. slot.ctx .. ":" .. slot.mod end
  if not reaper.HasExtState(M.SECTION, "has_orig") and not reaper.HasExtState(M.SECTION, "mode") then
    for _, k in ipairs(keys) do
      local v = reaper.GetExtState(old, k)
      if v ~= "" then set_ext(k, v) end
    end
  end
  for _, k in ipairs(keys) do reaper.DeleteExtState(old, k, true) end
  for _, k in ipairs({ "cmd Select", "cmd Ripple", "cmd Roll", "cmd Ripple monitor" }) do
    reaper.DeleteExtState(old, k, true)
  end
end
migrate_old_section()

-- Which mm_N keys are written in reaper-mouse.ini (explicit, non-default).
local function explicit_slots()
  local found = {}
  local f = io.open(reaper.GetResourcePath() .. "/reaper-mouse.ini", "r")
  if not f then return found end
  local section
  for line in f:lines() do
    local s = line:match("^%[(.-)%]%s*$")
    if s then
      section = s
    elseif section then
      local n = line:match("^mm_(%d+)=")
      if n then found[section .. ":" .. tonumber(n)] = true end
    end
  end
  f:close()
  return found
end

-- relativeedges: read natively, write through SWS.
local function get_relativeedges()
  if reaper.SNM_GetIntConfigVar then
    return reaper.SNM_GetIntConfigVar("relativeedges", -1)
  end
  local s = reaper.get_config_var_string and select(2, reaper.get_config_var_string("relativeedges"))
  return tonumber(s or "") or -1
end
local function set_relativeedges(v)
  if not reaper.SNM_SetIntConfigVar then return false end
  return reaper.SNM_SetIntConfigVar("relativeedges", v)
end

function M.current_mode()
  return get_ext("mode") or "Select"
end

-- Saves one slot as E|value (explicit: Select sets it back) or D|value (on
-- REAPER's default: Select resets it). reaper-mouse.ini can lag behind a
-- change made in this session, so REAPER is asked too: the slot is reset to
-- its default for a moment, and if that reads differently the slot is
-- explicit. Either way it is set straight back.
local function save_slot(slot, explicit)
  local k = key(slot)
  local val = reaper.GetMouseModifier(slot.ctx, slot.mod)
  reaper.SetMouseModifier(slot.ctx, slot.mod, "-1")
  local is_explicit = explicit[k] or reaper.GetMouseModifier(slot.ctx, slot.mod) ~= val
  if is_explicit then reaper.SetMouseModifier(slot.ctx, slot.mod, val) end
  set_ext("orig " .. k, (is_explicit and "E|" or "D|") .. val)
end

-- Save the user's assignments for every slot, plus relativeedges.
function M.snapshot()
  local explicit = explicit_slots()
  for _, slot in ipairs(M.SLOTS) do save_slot(slot, explicit) end
  set_ext("orig relativeedges", tostring(get_relativeedges()))
  set_ext("has_orig", "1")
end

-- Slots added in a later version have no saved original yet. While a tool
-- is active they still hold the user's own value (no older version touched
-- them), so save them before they are changed. (A slot on REAPER's default
-- that follows another slot, like Control+drag, reads the tool's value
-- here; clicking Select and the tool again saves it properly.)
local function save_missing()
  local explicit
  for _, slot in ipairs(M.SLOTS) do
    if not get_ext("orig " .. key(slot)) then
      explicit = explicit or explicit_slots()
      save_slot(slot, explicit)
    end
  end
end

local function saved(slot)
  local v = get_ext("orig " .. key(slot))
  if not v then return nil end
  local kind, val = v:match("^([ED])|(.*)$")
  return kind, val
end

-- Puts one slot back. Returns ok, same: ok is false only if an explicit
-- setting didn't stick; same says whether it now reads as it did in Select.
-- A slot on REAPER's default can read differently while another slot is
-- changed (Control+drag's default follows the plain drag), so for those
-- only the reset itself counts.
local function restore_slot(slot)
  local kind, val = saved(slot)
  if not kind then return true, true end
  if kind == "E" then
    reaper.SetMouseModifier(slot.ctx, slot.mod, val)
  else
    reaper.SetMouseModifier(slot.ctx, slot.mod, "-1")
  end
  local same = reaper.GetMouseModifier(slot.ctx, slot.mod) == val
  return kind == "D" or same, same
end

local function restore_relativeedges()
  local v = tonumber(get_ext("orig relativeedges") or "")
  if v and v >= 0 and get_relativeedges() ~= v then set_relativeedges(v) end
end

-- Set one slot by behaviour name; fall back to the verified ID if the name
-- is not recognised (for example under a language pack). Returns ok.
local function assign_slot(slot, want)
  reaper.SetMouseModifier(slot.ctx, slot.mod, want.name)
  if reaper.GetMouseModifier(slot.ctx, slot.mod) == want.id then return true end
  reaper.SetMouseModifier(slot.ctx, slot.mod, want.id)
  return reaper.GetMouseModifier(slot.ctx, slot.mod) == want.id
end

function M.trim_map()
  local map = {}
  for _, k in ipairs(M.TRIM_KEYS) do
    local v = get_ext("trim " .. k.key)
    map[k.key] = (v and M.TRIM_ACTIONS[v]) and v or M.TRIM_DEFAULT[k.key]
  end
  return map
end

function M.set_trim_map(map)
  for _, k in ipairs(M.TRIM_KEYS) do set_ext("trim " .. k.key, map[k.key]) end
end

-- Mouse modifiers for the Trim tool: the drag script does ripple and roll,
-- so REAPER's own drag is switched off for those keys (with and without
-- Shift); "select" gets the user's own plain-drag setting; "own" is left.
local function trim_assign()
  local map, assign = M.trim_map(), {}
  for _, k in ipairs(M.TRIM_KEYS) do
    local a = map[k.key]
    for _, ctx in ipairs(M.CONTEXTS) do
      for _, mod in ipairs({ k.mod, k.mod + 1 }) do
        if a == "ripple" or a == "roll" then
          assign[ctx .. ":" .. mod] = NO_ACTION
        elseif a == "select" then
          local _, val = saved({ ctx = ctx, mod = 0 })
          if val then assign[ctx .. ":" .. mod] = { name = val, id = val } end
        end
      end
    end
  end
  return assign
end

-- Command IDs of the tool scripts (for the radio-style toggles).
local function script_dir()
  local src = debug.getinfo(1, "S").source:sub(2)
  return src:match("^(.*)[/\\]") or "."
end

function M.command_id(tool, file)
  local named = get_ext("cmd " .. tool)
  if named then
    local id = reaper.NamedCommandLookup("_" .. named)
    if id and id ~= 0 then return id end
  end
  -- Not known yet: registering an already-registered script returns its ID.
  local path = script_dir() .. "/" .. (file or ("YS Tool - " .. tool .. ".lua"))
  local f = io.open(path, "r")
  if not f then return 0 end
  f:close()
  local id = reaper.AddRemoveReaScript(true, 0, path, true)
  if id and id ~= 0 then
    local rn = reaper.ReverseNamedCommandLookup(id)
    if rn then set_ext("cmd " .. tool, rn) end
    return id
  end
  return 0
end

function M.remember_self(tool)
  local _, _, section, cmd = reaper.get_action_context()
  if section == 0 and cmd and cmd > 0 then
    local rn = reaper.ReverseNamedCommandLookup(cmd)
    if rn then set_ext("cmd " .. tool, rn) end
  end
end

function M.update_toggles(active)
  for _, tool in ipairs(M.TOOLS) do
    local id = M.command_id(tool)
    if id ~= 0 then
      reaper.SetToggleCommandState(0, id, tool == active and 1 or 0)
      reaper.RefreshToolbar2(0, id)
    end
  end
end

M.MONITOR = "Ripple monitor"
M.MONITOR_FILE = "YS Ripple - drag monitor.lua"

function M.js_available()
  return reaper.JS_Mouse_GetState ~= nil and reaper.JS_Window_FromPoint ~= nil
end

-- The drag script also needs SWS (the time under the mouse, BR_PositionAtMouseCursor).
function M.sws_available()
  return reaper.BR_PositionAtMouseCursor ~= nil and reaper.SNM_SetIntConfigVar ~= nil
end

-- The drag script runs only with both extensions.
function M.monitor_available() return M.js_available() and M.sws_available() end

local function missing_extensions()
  local miss = {}
  if not M.js_available() then miss[#miss + 1] = "js_ReaScriptAPI" end
  if not M.sws_available() then miss[#miss + 1] = "SWS" end
  return table.concat(miss, " and ")
end

-- Startup hook ---------------------------------------------------------------
-- REAPER doesn't remember a lit script button, and the drag script isn't
-- running after a restart, while the edge drags are still set to "No action".
-- So, with the user's OK, Scripts/__startup.lua gets a short block that
-- switches the saved tool back on when REAPER starts (restore_mode). The
-- block names this folder; if the scripts are removed it does nothing.
M.HOOK_BEGIN = "-- >>> YS Trim Tools: switch the lit edit tool back on after a restart"
M.HOOK_END = "-- <<< YS Trim Tools"

local function startup_file() return reaper.GetResourcePath() .. "/Scripts/__startup.lua" end
local function read_file(p)
  local f = io.open(p, "rb")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end
local function write_file(p, s)
  local f = io.open(p, "wb")
  if not f then return false end
  f:write(s)
  f:close()
  return true
end

function M.hook_text()
  local core = script_dir() .. "/ys_trim_tools_core.lua"
  return M.HOOK_BEGIN .. "\n" ..
    ("do local f = %q if reaper.file_exists(f) then reaper.defer(function() dofile(f).restore_mode(true) end) end end\n")
      :format(core) ..
    M.HOOK_END
end

-- Start and end of our block in s, if it is there.
local function find_hook(s)
  local b = s:find(M.HOOK_BEGIN, 1, true)
  if not b then return nil end
  local _, e = s:find(M.HOOK_END, b, true)
  if not e then return nil end
  if s:sub(e + 1, e + 1) == "\n" then e = e + 1 end
  return b, e
end

function M.has_startup_hook()
  local s = read_file(startup_file()) or ""
  local b, e = find_hook(s)
  return b ~= nil and s:sub(b, e):find(M.hook_text(), 1, true) ~= nil
end

-- Adds the block, or updates it if it points somewhere else. Returns ok.
function M.add_startup_hook()
  local p = startup_file()
  local s = read_file(p) or ""
  local want = M.hook_text() .. "\n"
  local b, e = find_hook(s)
  if b then
    if s:sub(b, e) == want then return true end
    s = s:sub(1, b - 1) .. want .. s:sub(e + 1)
  else
    if s ~= "" and s:sub(-1) ~= "\n" then s = s .. "\n" end
    if s ~= "" then s = s .. "\n" end
    s = s .. want
  end
  return write_file(p, s)
end

-- Takes the block out again. Returns ok.
function M.remove_startup_hook()
  local p = startup_file()
  local s = read_file(p)
  if not s then return true end
  local b, e = find_hook(s)
  if not b then return true end
  local before = s:sub(1, b - 1):gsub("\n\n$", "\n")
  return write_file(p, before .. s:sub(e + 1))
end

-- "yes", "no", or nil (not asked yet).
function M.startup_choice() return get_ext("startup hook") end

function M.set_startup_choice(yes)
  set_ext("startup hook", yes and "yes" or "no")
  local ok
  if yes then ok = M.add_startup_hook() else ok = M.remove_startup_hook() end
  if not ok then
    reaper.ShowMessageBox("Couldn't change " .. startup_file() .. ".", "YS Trim Tools", 0)
  end
  return ok
end

-- Asked once, the first time a tool other than Select is switched on.
local function offer_startup_hook()
  local choice = M.startup_choice()
  if choice == "no" then return end
  if choice == "yes" then
    if not M.has_startup_hook() then M.add_startup_hook() end
    return
  end
  local r = reaper.ShowMessageBox(
    "Switch the lit tool back on automatically when REAPER starts?\n\n" ..
    "Without this, after a restart the clip edges do nothing until you click the tool again.\n\n" ..
    "Yes adds three lines to Scripts/__startup.lua. You can change this later in " ..
    "\"YS Tool - Trim settings\".", "YS Trim Tools", 4)
  M.set_startup_choice(r == 6)
end

-- (Re)start the drag monitor. It calls set_action_options(1|2), so a copy
-- that is still running is ended and replaced instead of REAPER asking.
-- It stops by itself once the mode is Select.
local function start_monitor()
  local id = M.command_id(M.MONITOR, M.MONITOR_FILE)
  if id == 0 then return false end
  reaper.Main_OnCommand(id, 0)
  return true
end

local function message(text)
  reaper.ShowMessageBox(text, "YS Trim Tools", 0)
end

-- Switch to a tool. Returns true on success. quiet: don't ask about the
-- startup hook (used at startup).
function M.activate(tool, quiet)
  local mode = M.current_mode()

  if tool == "Select" then
    local ok = true
    if get_ext("has_orig") then
      for _, slot in ipairs(M.SLOTS) do
        if not restore_slot(slot) then ok = false end
      end
      restore_relativeedges()
    end
    set_ext("mode", "Select")
    M.update_toggles("Select")
    if not ok then
      message("Select could not put back every original mouse modifier.\n" ..
              "Check Preferences > Mouse modifiers.")
    end
    return ok
  end

  local spec = M.MODES[tool]
  if not spec then return false end
  if spec.trim and not M.monitor_available() then
    message("The Trim tool needs the " .. missing_extensions() .. " extension (Extensions > ReaPack > " ..
            "Browse packages), then a restart of REAPER.")
    return false
  end

  -- Save the user's setup only when coming from Select, so switching
  -- Ripple <-> Roll never overwrites the saved originals.
  if mode == "Select" or not get_ext("has_orig") then M.snapshot() else save_missing() end
  local assign = spec.assign
  -- Without js_ReaScriptAPI and SWS, Ripple uses REAPER's own ripple drags.
  local use_monitor = spec.monitor and M.monitor_available()
  if use_monitor and spec.assign_js then assign = spec.assign_js end
  if spec.trim then assign = trim_assign() end

  local dual_trim = spec.dual_trim_always and not use_monitor
  if dual_trim and not reaper.SNM_SetIntConfigVar then
    message("The Roll tool needs the SWS extension to change the dual-trim preference.")
    return false
  end

  local ok = true
  for _, slot in ipairs(M.SLOTS) do
    local want = assign[key(slot)]
    if not want and spec.option_select and slot.mod == M.OPTION then
      local _, val = saved({ ctx = slot.ctx, mod = 0 })
      if val then want = { name = val, id = val } end
    end
    if want then
      if not assign_slot(slot, want) then ok = false end
    else
      -- Not used by this tool: keep what it does in Select. Some slots left
      -- on REAPER's default follow another one (Control+drag follows the
      -- plain drag), so pin them to their Select value when that changed.
      local _, same = restore_slot(slot)
      if not same then
        local _, val = saved(slot)
        if val then assign_slot(slot, { name = val, id = val }) end
      end
    end
  end

  if dual_trim then
    local orig = tonumber(get_ext("orig relativeedges") or "") or get_relativeedges()
    set_relativeedges(orig & ~M.DUALTRIM_ONLY_IF_SELECTED)
  else
    restore_relativeedges()
  end

  if not ok then
    -- Leave nothing half-switched.
    for _, slot in ipairs(M.SLOTS) do restore_slot(slot) end
    restore_relativeedges()
    set_ext("mode", "Select")
    M.update_toggles("Select")
    message("Could not set the " .. tool .. " mouse modifiers; your original settings were put back.")
    return false
  end

  set_ext("mode", tool)
  M.update_toggles(tool)
  if use_monitor and not start_monitor() then
    message("Couldn't start the Ripple drag monitor (" .. M.MONITOR_FILE .. ").\n" ..
            "Run the installer again, then click Ripple.")
  end
  if not quiet then offer_startup_hook() end
  return true
end

-- Switch the saved tool on again: at startup (the hook in __startup.lua) and
-- after an install or update (register script), when the mouse modifiers
-- still say what the tool set but its button isn't lit and the drag script
-- isn't running. If it can't, go back to Select so no edge is left dead.
function M.restore_mode(quiet)
  local mode = M.current_mode()
  if mode ~= "Select" and M.MODES[mode] then
    if not M.activate(mode, quiet) then M.activate("Select") end
  else
    M.update_toggles("Select")
  end
end

-- Entry point used by each tool script.
-- The empty defer stops REAPER adding a "ReaScript: Run" undo point (nothing
-- in the project changes). set_action_options(1|2) makes a quick second
-- click end that pending defer and run again, instead of REAPER asking
-- "terminate or launch a new instance?".
function M.run(tool)
  if reaper.set_action_options then reaper.set_action_options(1 | 2) end
  M.remember_self(tool)
  M.activate(tool)
  reaper.defer(function() end)
end

return M
