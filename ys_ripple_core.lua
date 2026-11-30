-- YS (Yeaton Studios) Trim Tools: scripted ripple and roll edits.
--
-- Why this exists: in Audition-style edits every cut is a short crossfade
-- (the clips overlap by ~0.1 s). REAPER's own "Move edge, ripple" cannot
-- work there:
--   * the outgoing clip's end is covered by the incoming clip, so the mouse
--     grabs the incoming clip's fade line (or body) instead of that edge;
--   * dragging the incoming clip's start trims its head but never moves the
--     clips after it.
-- So the ripple is done here:
--   * keyboard trims (Premiere's "ripple trim previous/next edit to
--     playhead"), which need nothing extra;
--   * a drag monitor that runs while the Ripple tool is active and does the
--     ripple live while the mouse button is held (needs js_ReaScriptAPI for
--     JS_Mouse_GetState).
--
-- Ripple rules (both paths):
--   tail of clip X by d:  X gets d longer; every later clip on the track
--                         (position after X's start) moves by +d.
--   head of clip X by d:  X loses d from its start (take offsets +d, length
--                         -d, position unchanged); every later clip on the
--                         track moves by -d.
--   "all tracks":         clips on other tracks that start at/after the edit
--                         point also move (REAPER's "ripple all" semantics);
--                         for a tail edit, so do clips starting inside X's
--                         fade-out (a crossfade across tracks).
-- The Trim tool also rolls cuts with the same drag script (see Roll below).
-- Fade lengths are kept (only shortened if the clip gets shorter than them).
-- A trim never runs past the start or end of the source audio.

local R = {}

local MIN_LEN = 0.01   -- shortest a clip may become (seconds)
local EPS = 1e-7

-- Snapshot -------------------------------------------------------------------

local function snap_item(it)
  local s = {
    item = it,
    pos  = reaper.GetMediaItemInfo_Value(it, "D_POSITION"),
    len  = reaper.GetMediaItemInfo_Value(it, "D_LENGTH"),
    fin  = reaper.GetMediaItemInfo_Value(it, "D_FADEINLEN"),
    fout = reaper.GetMediaItemInfo_Value(it, "D_FADEOUTLEN"),
    locked = (math.floor(reaper.GetMediaItemInfo_Value(it, "C_LOCK")) & 1) == 1,
    takes = {},
  }
  for i = 0, reaper.CountTakes(it) - 1 do
    local tk = reaper.GetTake(it, i)
    if tk then
      local t = {
        take = tk,
        offs = reaper.GetMediaItemTakeInfo_Value(tk, "D_STARTOFFS"),
        rate = reaper.GetMediaItemTakeInfo_Value(tk, "D_PLAYRATE"),
      }
      if not reaper.TakeIsMIDI(tk) then
        local src = reaper.GetMediaItemTake_Source(tk)
        local srclen, isqn = reaper.GetMediaSourceLength(src)
        if srclen and srclen > 0 and not isqn then t.srclen = srclen end
      end
      s.takes[#s.takes + 1] = t
    end
  end
  s.active = reaper.GetActiveTake(it)
  return s
end

-- Items of a track in item order (later index = drawn on top).
function R.track_items(track)
  local list = {}
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    list[#list + 1] = snap_item(reaper.GetTrackMediaItem(track, i))
  end
  return list
end

-- Build an edit: which clip, which side, and who follows it.
-- side = "tail" or "head".
function R.make_edit(track, target_item, side, all_tracks)
  local items = R.track_items(track)
  local target
  for _, s in ipairs(items) do if s.item == target_item then target = s end end
  if not target then return nil end
  local edit = { side = side, target = target, followers = {}, track = track, all = all_tracks }
  edit.point = (side == "tail") and (target.pos + target.len) or target.pos
  for _, s in ipairs(items) do
    if s.item ~= target_item and s.pos > target.pos + EPS then
      edit.followers[#edit.followers + 1] = s
    end
  end
  if all_tracks then
    -- Other tracks: clips that start at or after the cut move. For a clip
    -- end, so does a clip that starts inside this clip's fade-out: that's
    -- the other speaker coming in under a crossfade across tracks, and it
    -- has to stay with the cut.
    local from = edit.point
    if side == "tail" then from = from - math.max(target.fout, 0) end
    for t = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, t)
      if tr ~= track then
        for i = 0, reaper.CountTrackMediaItems(tr) - 1 do
          local it = reaper.GetTrackMediaItem(tr, i)
          if reaper.GetMediaItemInfo_Value(it, "D_POSITION") >= from - EPS then
            edit.followers[#edit.followers + 1] = snap_item(it)
          end
        end
      end
    end
  end
  edit.locked = target.locked
  for _, f in ipairs(edit.followers) do if f.locked then edit.locked = true end end
  -- Limits for d.
  local t = target
  if side == "tail" then
    edit.dmin = MIN_LEN - t.len                       -- shortest
    edit.dmax = math.huge                             -- longest: source end
    for _, tk in ipairs(t.takes) do
      if tk.take == t.active and tk.srclen and tk.rate > 0 then
        edit.dmax = math.min(edit.dmax, (tk.srclen - tk.offs) / tk.rate - t.len)
      end
    end
    edit.dmax = math.max(edit.dmax, 0)
  else
    edit.dmax = t.len - MIN_LEN                       -- trim head (positive d)
    edit.dmin = -math.huge                            -- extend head: source start
    for _, tk in ipairs(t.takes) do
      if tk.take == t.active and tk.rate > 0 then
        edit.dmin = math.max(edit.dmin, -tk.offs / tk.rate)
      end
    end
    edit.dmin = math.min(edit.dmin, 0)
  end
  return edit
end

local function set_fades(s, newlen)
  local fin, fout = s.fin, s.fout
  if fin + fout > newlen then
    fout = math.min(fout, newlen)
    fin = math.min(fin, newlen - fout)
  end
  reaper.SetMediaItemInfo_Value(s.item, "D_FADEINLEN", fin)
  reaper.SetMediaItemInfo_Value(s.item, "D_FADEOUTLEN", fout)
end

function R.clamp(edit, d)
  if d < edit.dmin then d = edit.dmin end
  if d > edit.dmax then d = edit.dmax end
  return d
end

-- Put everything back to the snapshot, then apply d (clamped).
function R.apply(edit, d)
  if edit.kind == "roll" then return R.apply_roll(edit, d) end
  d = R.clamp(edit, d)
  local t = edit.target
  if edit.side == "tail" then
    reaper.SetMediaItemInfo_Value(t.item, "D_LENGTH", t.len + d)
    set_fades(t, t.len + d)
    for _, f in ipairs(edit.followers) do
      reaper.SetMediaItemInfo_Value(f.item, "D_POSITION", f.pos + d)
    end
  else
    reaper.SetMediaItemInfo_Value(t.item, "D_LENGTH", t.len - d)
    for _, tk in ipairs(t.takes) do
      reaper.SetMediaItemTakeInfo_Value(tk.take, "D_STARTOFFS", tk.offs + d * tk.rate)
    end
    set_fades(t, t.len - d)
    for _, f in ipairs(edit.followers) do
      reaper.SetMediaItemInfo_Value(f.item, "D_POSITION", f.pos - d)
    end
  end
  return d
end

function R.restore(edit) R.apply(edit, 0) end

-- Automation and markers ---------------------------------------------------------
-- A ripple takes time out of the timeline after the edit point (or adds
-- some), so automation and markers there move with the clips. This runs once
-- the edit is final (mouse up, or a Q/W trim), not on every drag frame.
--   tail by d: the cut is at the clip's end E. d < 0 takes out [E+d, E);
--              everything from E on moves by d.
--   head by d: the clip keeps its position and loses d of its start. d > 0
--              takes out [start, start+d); everything after moves by -d.
-- Envelope points in the stretch taken out are deleted, as in REAPER's own
-- ripple; markers there move to where it starts. The edit's track's
-- envelopes move; with all tracks, every track's (master too, not the tempo
-- map) and the project's markers and regions. Automation items move when
-- they start at or after the cut.
local function cut_span(edit, d)
  local t = edit.target
  if edit.side == "tail" then
    local e = t.pos + t.len
    return math.min(e + d, e), e, d
  end
  return t.pos, t.pos + math.max(d, 0), -d
end

local function shift_envelope(env, a, b, s)
  local _, name = reaper.GetEnvelopeName(env)
  if name == "Tempo map" then return end
  local changed = false
  for i = reaper.CountEnvelopePointsEx(env, -1) - 1, 0, -1 do
    local _, t, v, shape, tension, sel = reaper.GetEnvelopePointEx(env, -1, i)
    if t >= b - EPS then
      reaper.SetEnvelopePointEx(env, -1, i, t + s, v, shape, tension, sel, true)
      changed = true
    elseif t >= a - EPS and b > a + EPS then
      reaper.DeleteEnvelopePointEx(env, -1, i)
      changed = true
    end
  end
  if changed then reaper.Envelope_SortPointsEx(env, -1) end
  for i = 0, reaper.CountAutomationItems(env) - 1 do
    local p = reaper.GetSetAutomationItemInfo(env, i, "D_POSITION", 0, false)
    if p >= b - EPS then reaper.GetSetAutomationItemInfo(env, i, "D_POSITION", p + s, true) end
  end
end

local function shift_track_envelopes(track, a, b, s)
  for i = 0, reaper.CountTrackEnvelopes(track) - 1 do
    shift_envelope(reaper.GetTrackEnvelope(track, i), a, b, s)
  end
end

local function shift_markers(a, b, s)
  local list, i = {}, 0
  while true do
    local n, isrgn, pos, rend, name, idx, color = reaper.EnumProjectMarkers3(0, i)
    if n == 0 then break end
    list[#list + 1] = { isrgn = isrgn, pos = pos, rend = rend, name = name, idx = idx, color = color }
    i = i + 1
  end
  local function moved(t)
    if t >= b - EPS then return t + s end
    if t > a then return a end
    return t
  end
  for _, m in ipairs(list) do
    local p, e = moved(m.pos), m.isrgn and moved(m.rend) or m.rend
    if p ~= m.pos or e ~= m.rend then
      reaper.SetProjectMarker4(0, m.idx, m.isrgn, p, e, m.name, m.color, 0)
    end
  end
end

-- Moves automation (and, for all tracks, markers) for a ripple by d.
function R.apply_timeline(edit, d)
  if edit.kind == "roll" or math.abs(d) <= EPS then return end
  local a, b, s = cut_span(edit, d)
  if edit.all then
    shift_track_envelopes(reaper.GetMasterTrack(0), a, b, s)
    for i = 0, reaper.CountTracks(0) - 1 do shift_track_envelopes(reaper.GetTrack(0, i), a, b, s) end
    shift_markers(a, b, s)
  elseif edit.track then
    shift_track_envelopes(edit.track, a, b, s)
  end
end

-- Roll ---------------------------------------------------------------------------
-- A roll moves a cut without moving anything else: clip ends in the cut get
-- d longer, clip starts in the cut move by d together with their audio
-- (take offsets +d) and get d shorter. Crossfades keep their length.
--
-- The cut is the grabbed edge plus, on the same track, the clip on the other
-- side of it: the crossfade partner or the butt-joined neighbour. Its zone
-- covers both clips' fades at the cut (for a crossfade, the overlap). With
-- all_tracks, every clip edge on the other tracks inside that zone rolls too:
-- cuts made on all tracks at once, and a speaker fading out on one track
-- while the next fades in on another.

local function tail_limits(s)
  local lo, hi = MIN_LEN - s.len, math.huge
  for _, tk in ipairs(s.takes) do
    if tk.take == s.active and tk.srclen and tk.rate > 0 then
      hi = math.min(hi, (tk.srclen - tk.offs) / tk.rate - s.len)
    end
  end
  return math.min(lo, 0), math.max(hi, 0)
end

local function head_limits(s)
  local lo, hi = -math.huge, s.len - MIN_LEN
  for _, tk in ipairs(s.takes) do
    if tk.take == s.active and tk.rate > 0 then lo = math.max(lo, -tk.offs / tk.rate) end
  end
  return math.min(lo, 0), math.max(hi, 0)
end

function R.make_roll(track, hit, all_tracks)
  local items = R.track_items(track)
  local picked
  for _, s in ipairs(items) do if s.item == hit.item then picked = s end end
  if not picked then return nil end
  local A, B   -- outgoing clip (its end rolls), incoming clip (its start rolls)
  if hit.side == "tail" then
    A = picked
    local e = A.pos + A.len
    for _, s in ipairs(items) do
      if s ~= A and s.pos > A.pos + EPS and s.pos >= e - A.fout - EPS and s.pos <= e + EPS then
        if not B or s.pos > B.pos then B = s end
      end
    end
  else
    B = picked
    for _, s in ipairs(items) do
      local e = s.pos + s.len
      if s ~= B and s.pos < B.pos - EPS and e >= B.pos - EPS and e <= B.pos + B.fin + EPS then
        if not A or e < A.pos + A.len then A = s end
      end
    end
  end
  local lo, hi = math.huge, -math.huge
  if A then local e = A.pos + A.len lo = math.min(lo, e - A.fout) hi = math.max(hi, e) end
  if B then lo = math.min(lo, B.pos) hi = math.max(hi, B.pos + B.fin) end
  local edit = { kind = "roll", tails = {}, heads = {}, dmin = -math.huge, dmax = math.huge,
                 point = hit.at, zone = { lo, hi } }
  local function add(list, s, limits)
    list[#list + 1] = s
    if s.locked then edit.locked = true end
    local a, b = limits(s)
    edit.dmin = math.max(edit.dmin, a)
    edit.dmax = math.min(edit.dmax, b)
  end
  if A then add(edit.tails, A, tail_limits) end
  if B then add(edit.heads, B, head_limits) end
  if all_tracks then
    for t = 0, reaper.CountTracks(0) - 1 do
      local tr = reaper.GetTrack(0, t)
      if tr ~= track then
        for _, s in ipairs(R.track_items(tr)) do
          local e = s.pos + s.len
          if e >= lo - EPS and e <= hi + EPS then add(edit.tails, s, tail_limits) end
          if s.pos >= lo - EPS and s.pos <= hi + EPS then add(edit.heads, s, head_limits) end
        end
      end
    end
  end
  return edit
end

function R.apply_roll(edit, d)
  d = R.clamp(edit, d)
  -- A clip whose start and end both roll (a very short clip inside the
  -- zone) just moves.
  local moved = {}
  for _, s in ipairs(edit.heads) do moved[s.item] = true end
  for _, s in ipairs(edit.tails) do
    if not moved[s.item] then
      reaper.SetMediaItemInfo_Value(s.item, "D_LENGTH", s.len + d)
      set_fades(s, s.len + d)
    end
  end
  local tailed = {}
  for _, s in ipairs(edit.tails) do tailed[s.item] = true end
  for _, s in ipairs(edit.heads) do
    reaper.SetMediaItemInfo_Value(s.item, "D_POSITION", s.pos + d)
    if not tailed[s.item] then
      reaper.SetMediaItemInfo_Value(s.item, "D_LENGTH", s.len - d)
      for _, tk in ipairs(s.takes) do
        reaper.SetMediaItemTakeInfo_Value(tk.take, "D_STARTOFFS", tk.offs + d * tk.rate)
      end
      set_fades(s, s.len - d)
    end
  end
  return d
end

-- Keyboard trims ---------------------------------------------------------------

-- Clip on `track` that contains time `t`. In a crossfade both clips contain
-- t: for a head trim take the later-starting one, for a tail trim the
-- earlier-ending one.
local function clip_at(track, t, side)
  local best
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    local it = reaper.GetTrackMediaItem(track, i)
    local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
    local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
    if p < t - EPS and e > t + EPS then
      if not best then best = { it, p, e }
      elseif side == "head" and p > best[2] then best = { it, p, e }
      elseif side == "tail" and e < best[3] then best = { it, p, e } end
    end
  end
  return best and best[1]
end

local function target_tracks()
  local list = {}
  for i = 0, reaper.CountSelectedTracks(0) - 1 do list[#list + 1] = reaper.GetSelectedTrack(0, i) end
  if #list == 0 then
    local x, y = reaper.GetMousePosition()
    local tr = reaper.GetTrackFromPoint(x, y)
    if tr then list[1] = tr end
  end
  return list
end

-- side "head": trim from the clip's start up to the edit cursor.
-- side "tail": trim from the edit cursor to the clip's end.
local function note(text)
  -- Last result, for troubleshooting (not saved between sessions).
  reaper.SetExtState("YS_TrimTools", "last_trim", os.date("%H:%M:%S") .. " " .. text, false)
end

-- For the all-tracks trims no track has to be selected: use the selected
-- track (or the one under the mouse) if it has a clip under the edit cursor,
-- otherwise the clip under the cursor on any track whose edge is nearest the
-- cursor (latest start for a head trim, earliest end for a tail trim).
local function any_track_clip(t, side)
  local best_tr, best_it, best_d
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    local it = clip_at(tr, t, side)
    if it then
      local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
      local d = (side == "head") and (t - p) or (p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH") - t)
      if not best_d or d < best_d - EPS then best_tr, best_it, best_d = tr, it, d end
    end
  end
  return best_tr, best_it
end

-- The all-tracks fallback can land on a long clip that happens to span the
-- edit cursor, such as a music bed in a gap between speakers. A trim of more
-- than FAR_TRIM_S there is asked about first.
R.FAR_TRIM_S = 10
function R.ask(text) return reaper.ShowMessageBox(text, "YS Ripple trim", 4) == 6 end

function R.confirm_far_trim(track, item, cur, side)
  local p = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local e = p + reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local amount = (side == "head") and (cur - p) or (e - cur)
  if amount <= R.FAR_TRIM_S then return true end
  local _, tname = reaper.GetTrackName(track)
  local take = reaper.GetActiveTake(item)
  local iname = take and reaper.GetTakeName(take) or ""
  return R.ask(string.format(
    "No selected track (or track under the mouse) has a clip under the edit cursor.\n\n" ..
    "The nearest clip is %s on track \"%s\". This would cut %.1f s from its %s and ripple " ..
    "everything after it.\n\nGo ahead?",
    iname ~= "" and ('"' .. iname .. '"') or "a clip", tname, amount, side == "head" and "start" or "end"))
end

function R.trim_to_cursor(side, all_tracks)
  local cur = reaper.GetCursorPosition()
  local tracks = target_tracks()
  note(string.format("%s all=%s cursor=%.3f tracks=%d", side, tostring(all_tracks), cur, #tracks))
  -- (track, clip) pairs to trim.
  local picks = {}
  if all_tracks then
    for _, tr in ipairs(tracks) do
      local it = clip_at(tr, cur, side)
      if it then picks[1] = { tr, it } break end
    end
    if #picks == 0 then
      local tr, it = any_track_clip(cur, side)
      if tr and not R.confirm_far_trim(tr, it, cur, side) then
        note(string.format("%s cursor=%.3f: long trim on another track not confirmed", side, cur))
        return
      end
      if tr then picks[1] = { tr, it } end
    end
  else
    if #tracks == 0 then
      reaper.ShowMessageBox("Select a track (or hover over one) with a clip under the edit cursor.", "YS Ripple trim", 0)
      return
    end
    for _, tr in ipairs(tracks) do
      local it = clip_at(tr, cur, side)
      if it then picks[#picks + 1] = { tr, it } end
    end
  end
  local edits = {}
  for _, pk in ipairs(picks) do
    local edit = R.make_edit(pk[1], pk[2], side, all_tracks)
    if edit then
      if edit.locked then
        reaper.ShowMessageBox("A locked clip would have to move; nothing was changed.", "YS Ripple trim", 0)
        return
      end
      edits[#edits + 1] = edit
    end
  end
  if #edits == 0 then
    note(string.format("%s cursor=%.3f: no clip under the edit cursor", side, cur))
    reaper.ShowMessageBox(all_tracks and "No clip under the edit cursor." or
      "No clip under the edit cursor on the selected tracks.", "YS Ripple trim", 0)
    return
  end
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for _, edit in ipairs(edits) do
    local t = edit.target
    local d = (side == "head") and (cur - t.pos) or (cur - (t.pos + t.len))
    R.apply_timeline(edit, R.apply(edit, d))
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock(side == "head" and "Ripple trim start to cursor" or "Ripple trim end to cursor", -1)
  note(string.format("%s cursor=%.3f: trimmed %d clip(s)", side, cur, #edits))
end

-- Drag monitor (needs js_ReaScriptAPI) ------------------------------------------

function R.js_available()
  return reaper.JS_Mouse_GetState ~= nil and reaper.JS_Window_FromPoint ~= nil
end

local function arrange_hwnd()
  return reaper.JS_Window_FindChildByID(reaper.GetMainHwnd(), 1000)
end

local function snap_enabled() return reaper.GetToggleCommandState(1157) == 1 end

-- REAPER's own mouse cursors tell us what it considers under the mouse
-- (IDs read with JS_Mouse_GetCursor / JS_Mouse_LoadCursor in REAPER 7.82):
--   417 = item start edge (trim left)    418 = item end edge (trim right)
--   184, 105 = fade lines / fade area
-- The clip body shows the normal arrow, so a click in the body never
-- ripples. Inside a crossfade REAPER shows 418 just left of the outgoing
-- clip's end (which the incoming clip covers) and fade cursors around it.
-- At a butt cut (clips touching, no overlap) REAPER shows 418 left of the
-- cut and 450 on and right of it; 450 takes the nearest edge, so a drag
-- right on the cut grabs the incoming clip's start.
R.CURSOR_SIDE = { [417] = "head", [418] = "tail", [450] = "any", [184] = "any", [105] = "any" }
R.EDGE_TOL_PX = 12     -- how far (pt) from the edge REAPER's edge zone reaches

-- Nearest clip edge on `track` to time t, within tol, on the given side
-- ("head", "tail" or "any").
function R.pick_edge(track, t, tol, side)
  local best, bestd
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    local it = reaper.GetTrackMediaItem(track, i)
    local p = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
    local e = p + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
    for _, c in ipairs({ { "head", p }, { "tail", e } }) do
      if side == "any" or side == c[1] then
        local dist = math.abs(t - c[2])
        -- ties (butt cuts): later items win, like REAPER's drawing order
        if dist <= tol and (not bestd or dist <= bestd) then
          best, bestd = { item = it, side = c[1], at = c[2] }, dist
        end
      end
    end
  end
  return best
end

local function mouse_time()
  local t = reaper.BR_PositionAtMouseCursor and reaper.BR_PositionAtMouseCursor(false) or -1
  if t < 0 then return nil end
  return t
end

-- Runs while keep_running() is true. Each mouse-down on an item edge in the
-- arrange view starts a ripple that follows the mouse until release; the
-- release makes one undo point.
-- choose(state) gets the JS_Mouse_GetState flags at mouse-down (8 Shift,
-- 4 Cmd, 16 Option, 32 Control) and returns "ripple" or "roll" plus whether
-- the edit covers all tracks, or nil to leave the drag to REAPER.
-- on_error(message) is called if the monitor fails; it has stopped by then
-- and any drag in progress is put back.
function R.ripple_tool_choose(state)
  if (state & (4 | 16 | 32)) ~= 0 then return nil end
  return "ripple", (state & 8) == 0
end

-- Roll tool: plain drag rolls the cut on all tracks, Shift+drag on this
-- track; Cmd, Option and Control drags are left to REAPER.
function R.roll_tool_choose(state)
  if (state & (4 | 16 | 32)) ~= 0 then return nil end
  return "roll", (state & 8) == 0
end

function R.monitor(keep_running, choose, on_error)
  choose = choose or R.ripple_tool_choose
  local arrange = arrange_hwnd()
  local was_down = false
  local drag
  local cursor_side = {}
  for id, side in pairs(R.CURSOR_SIDE) do
    local h = reaper.JS_Mouse_LoadCursor(id)
    if h then cursor_side[tostring(h)] = side end
  end
  local hover_side  -- side for the cursor shown just before the button went down
  local tip         -- a tooltip is showing (cleared on mouse-up)

  local pending_undo, pending_frames
  local function flush_undo()
    if pending_undo then
      -- All of the project's state (-1): a ripple also moves automation and markers.
      reaper.Undo_OnStateChangeEx(pending_undo, -1, -1)
      pending_undo = nil
    end
  end

  local function finish(commit)
    if not drag then return end
    if commit and math.abs(drag.d) > EPS then
      if drag.kind ~= "roll" then
        reaper.PreventUIRefresh(1)
        R.apply_timeline(drag.edit, drag.d)
        reaper.PreventUIRefresh(-1)
        reaper.UpdateArrange()
      end
      -- REAPER adds its own point (item selection) as the button comes up;
      -- name ours a few frames later so it is the one at the top of the
      -- undo history.
      pending_undo = (drag.kind == "roll" and "Roll edit" or "Ripple trim") ..
                     (drag.all and " (all tracks)" or "")
      pending_frames = 3
    else
      R.restore(drag.edit)
      reaper.UpdateArrange()
    end
    drag = nil
  end

  local function start(kind, all)
    flush_undo()
    if not hover_side then return end
    local x, y = reaper.GetMousePosition()
    if reaper.JS_Window_FromPoint(x, y) ~= arrange then return end
    local track, info = reaper.GetTrackFromPoint(x, y)
    if not track or info ~= 0 then return end
    local t = mouse_time()
    if not t then return end
    local hit = R.pick_edge(track, t, R.EDGE_TOL_PX / reaper.GetHZoomLevel(), hover_side)
    if not hit then return end
    local edit
    if kind == "roll" then edit = R.make_roll(track, hit, all)
    else edit = R.make_edit(track, hit.item, hit.side, all) end
    if not edit then return end
    if edit.locked then
      reaper.TrackCtl_SetToolTip("A locked clip would have to move: nothing was changed", x + 14, y + 14, true)
      tip = true
      return
    end
    drag = { edit = edit, kind = kind, grab = hit.at, down_t = t, down_x = x, all = all, d = 0, live = false }
  end

  local function update()
    local x = reaper.GetMousePosition()
    -- A click is not a trim: wait until the mouse has really moved.
    if not drag.live then
      if math.abs(x - drag.down_x) < 3 then return end
      drag.live = true
    end
    local t = mouse_time()
    if not t then return end
    -- The edge follows the mouse from where it was grabbed.
    local edge = drag.grab + (t - drag.down_t)
    if snap_enabled() then edge = reaper.SnapToGrid(0, edge) end
    local d = edge - drag.grab
    drag.d = R.apply(drag.edit, d)
    reaper.UpdateArrange()
  end

  -- One frame. Returns false when the monitor should stop.
  local function step()
    if not keep_running() then finish(true) flush_undo() return false end
    if pending_undo then
      pending_frames = pending_frames - 1
      if pending_frames <= 0 then flush_undo() end
    end
    -- JS_Mouse_GetState flags on macOS: 1 left button, 4 Cmd, 8 Shift,
    -- 16 Option, 32 Control.
    local state = reaper.JS_Mouse_GetState(1 | 4 | 8 | 16 | 32)
    local down = (state & 1) == 1
    if not down then
      hover_side = cursor_side[tostring(reaper.JS_Mouse_GetCursor())]
      if tip then reaper.TrackCtl_SetToolTip("", 0, 0, true) tip = nil end
    end
    -- choose() decides per modifier: ripple, roll, or leave the drag to
    -- REAPER's own mouse modifiers.
    if down and not was_down then
      local kind, all = choose(state)
      if kind then start(kind, all) else flush_undo() end
    end
    if drag then
      if down then update() else finish(true) end
    end
    was_down = down
    return true
  end

  local stopped = false
  local function loop()
    local ok, more = xpcall(step, debug.traceback)
    if ok then
      if more then reaper.defer(loop) else stopped = true end
      return
    end
    stopped = true
    if drag then pcall(R.restore, drag.edit) drag = nil reaper.UpdateArrange() end
    if on_error then on_error(more) else error(more) end
  end

  reaper.atexit(function()
    if stopped then return end
    pcall(finish, true)
    pcall(flush_undo)
  end)
  loop()
end

return R
