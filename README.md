# YS Trim Tools for REAPER

Premiere / Audition-style edit tools for REAPER, from Yeaton Studios. Made for podcast editing, where every cut is a short crossfade.

- **Select / Ripple / Roll / Trim** toolbar buttons. The lit one decides what dragging a clip edge or crossfade does.
- **Trim** does everything by modifier key:
  - a plain drag ripples **all tracks**;
  - **Cmd** rolls the cut;
  - **Option** gives your normal drag;
  - **Shift** plus any of them works on **this track** only.
- **Ripple trim to the edit cursor** actions, made for keys like Q and W.
- **Select** puts your own mouse settings back exactly as they were.

Tested on REAPER 7.82 on macOS. Windows and Linux are untested.

## Install

1. If you don't have it yet, install [ReaPack](https://reapack.com) and restart REAPER.
2. In REAPER, choose **Extensions › ReaPack › Import repositories…**, paste this URL, and click OK:

   ```text
   https://raw.githubusercontent.com/joelyeaton/reaper-trim-tools-reapack/main/index.xml
   ```

3. Open **Extensions › ReaPack › Browse packages**.
   - Right-click › Install on **YS Trim Tools**.
   - Do the same for **SWS/S&M extension** and **js_ReaScriptAPI** (both in ReaTeam Extensions), unless you already have them.
   - Click Apply, then restart REAPER.

ReaPack adds the actions to the Action List and the toolbar icons to REAPER's icon folder, and keeps them up to date.

### Add the toolbar buttons

1. Right-click a toolbar and choose **Customize toolbar…**
2. Click **Add…**, type `YS Tool`, select **Select**, **Ripple**, **Roll** and **Trim**, and click **Select/close**.
3. For each button, click **Icon…** and pick its icon:
   - `ys_tool_select`
   - `ys_tool_ripple`
   - `ys_tool_roll`
   - `ys_tool_trim`
4. Click **OK**.

The lit tool's icon turns teal. Click **Select** to go back to REAPER's normal mouse behaviour.

### Keys (optional)

In **Actions › Show action list**, give a key to any of these. Q and W work well.
- **YS Ripple - Trim start to cursor (all tracks)**
- **YS Ripple - Trim end to cursor (all tracks)**

If no selected track has a clip under the edit cursor and the trim would cut more than 10 s from a clip on another track (a music bed, say), it asks first.

There's also an icon, `ys_insert_silence`, for *SWS/S&M: Insert silence (seconds)*.

## The tools

| Tool | Drag a clip edge | Shift+drag a clip edge | Drag a crossfade |
|---|---|---|---|
| **Select** | your own setting | your own setting | your own setting |
| **Ripple** | ripple **all tracks** | ripple **this track** | a fade line ripples its nearest edge |
| **Roll** | roll the cut, **all tracks** | roll the cut, **this track** | a fade line rolls its nearest edge |
| **Trim** | ripple all tracks · **Cmd**: roll · **Option**: your normal drag | ripple or roll on **this track** | same keys as on edges |

- **Ripple** closes up or opens out everything after the edit. Crossfades and one-sided fades on other tracks move with it, and so does track automation. Rippling all tracks also moves markers and regions.
- **Roll** moves a cut without changing the overall length. The outgoing clip's end and the incoming clip's start move together, and the crossfade keeps its length. It works on crossfaded and butt-joined cuts, and is the same roll as Cmd+drag in Trim.
- **Trim settings** (the *YS Tool - Trim settings* action) changes what plain, Cmd, Option and Control do in Trim: `ripple`, `roll`, `select` or `own`.
- **Option+drag** in Ripple, Roll or Trim does your normal drag. Let go of Option and you're back in the tool.
- With snap on, Ripple, Roll and Trim drags snap to the grid.
- Each edit is one undo step.
- The first time you switch on a tool, you're asked whether to switch it back on when REAPER starts. Yes adds a short block to `Scripts/__startup.lua`. Change it later in *YS Tool - Trim settings*.

## Troubleshooting

- **Edge drags do nothing after a restart.** You answered No to switching the tool back on at startup. Click **Ripple** or **Trim** again, or **Select** to go back to normal. To change the answer, run *YS Tool - Trim settings*.
- **The ripple shortcut does nothing.** REAPER only runs shortcuts when its main window has keyboard focus. Click an empty spot in the arrange view and try again.
- **Trim says it needs js_ReaScriptAPI or SWS.** Install it from ReaPack (see Install, step 3) and restart REAPER. Without them, Ripple falls back to REAPER's own ripple edge drag, which doesn't work inside crossfades.
- **Select came back on with an error message.** The drag script hit an error, so your own mouse settings were put back. Click Ripple or Trim to try again, and please report the details from the ReaScript console.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
