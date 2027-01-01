---
id: editor
title: "The Editor: cutting the film with an agent"
summary: Connect Claude to the Editor, bring in the project's pictures, takes and sound, have the agent cut, title, grade and mix them, and export a movie.
order: 70
---

# The Editor: cutting the film with an agent

The Editor turns the project's material (shot previews, storyboard pictures, generated shot videos, takes shot on set, voiced dialogue, music) into a cut you can watch and export as a movie file. It is operated by an AI agent: you say what you want in plain English, Claude makes the edit with tools, and you watch the timeline and the picture change as it works. Use it once the shots have pictures and the lines have takes, to make an animatic, a rough cut or a finished piece.

## At a glance

| What you can do | Who does it | Section |
|---|---|---|
| Understand what you do and what the agent does | You | [Who does what: you and the agent](#who-does-what-you-and-the-agent) |
| Turn storyboard pictures, shot lengths and dialogue takes into a movie | Agent | [Build an animatic from the storyboard](#build-an-animatic-from-the-storyboard) |
| Open the Editor | You | [Open the Editor](#open-the-editor) |
| Link the Editor to Claude Code on this Mac | You | [Connect to Claude](#connect-to-claude) |
| Drive the Editor from Terminal or another agent | You, once | [Use your own agent](#use-your-own-agent) |
| Pause, stop or reset the agent | You | [Pause or stop the agent](#pause-or-stop-the-agent) |
| Say what the edit is for | You | [Write the Brief](#write-the-brief) |
| Ask for an edit and follow each step | You | [Ask Claude for an edit](#ask-claude-for-an-edit) |
| Play, step and scrub; read the timeline | You | [Watch the edit](#watch-the-edit) |
| Take back a change | You or agent | [Undo and redo](#undo-and-redo) |
| Bring in the project's media and outside files | You or agent | [Bring in sources](#bring-in-sources) |
| See every tool, effect and transition | You | [Browse the tools](#browse-the-tools) |
| Add looks, presets and shader effects | You | [Install an effect pack](#install-an-effect-pack) |
| Set frame size, frame rate and tracks | Agent | [Set up the timeline](#set-up-the-timeline) |
| Lay pictures, video and sound on the timeline | Agent | [Put material on the timeline](#put-material-on-the-timeline) |
| Cut, delete, move, trim, slip, slide | Agent | [Cut, move and trim clips](#cut-move-and-trim-clips) |
| Slow down, speed up, ramp, reverse, hold | Agent | [Change speed, reverse and hold](#change-speed-reverse-and-hold) |
| Resize, reposition, crop, animate a move | Agent | [Frame and animate a clip](#frame-and-animate-a-clip) |
| Picture-in-picture, split screen, blends | Agent | [Layer pictures](#layer-pictures) |
| Blur, stylize, key, mask | Agent | [Add effects](#add-effects) |
| Correct and match colour, use a LUT | Agent | [Grade the colour](#grade-the-colour) |
| Dissolves, dips, wipes, pushes, crossfades | Agent | [Add transitions](#add-transitions) |
| Title cards, lower thirds, captions, credits | Agent | [Add titles](#add-titles) |
| Volume, pan, fades, music under dialogue | Agent | [Mix the sound of the edit](#mix-the-sound-of-the-edit) |
| Steady a shaky shot | Agent | [Steady a shaky shot](#steady-a-shaky-shot) |
| Work and export in HDR | Agent | [Work in HDR](#work-in-hdr) |
| Mark a moment on the timeline | Agent | [Add markers](#add-markers) |
| Look at frames, find gaps, measure loudness | Agent | [Check the edit](#check-the-edit) |
| Make the movie file | Agent | [Export the movie](#export-the-movie) |
| Know what is kept, and where | You | [What the Editor saves](#what-the-editor-saves) |

## Who does what: you and the agent

The Editor has no editing controls for the hand. There is no button, menu, drag or keyboard shortcut that adds a clip, moves it, trims it, cuts it, adds a track, a title, an effect, a transition or a marker, changes the frame size, or exports a movie. Every one of those is a tool, and a tool is called by an agent.

The agent is normally **Claude**, run by Claude Code on this Mac and started for you by the Editor (see [Connect to Claude](#connect-to-claude)). It can also be a Claude Code session you run yourself in Terminal, or any other agent that holds the Editor's private token (see [Use your own agent](#use-your-own-agent)).

| You do this by hand | Only a tool does this |
|---|---|
| Play, pause, step one frame, scrub the timeline | Put a clip, a title, a colour or an adjustment layer on the timeline |
| **Undo** and **Redo** | Cut, delete, move, duplicate, trim, slip, slide |
| Write the **Brief** | Add, rename, lock, mute or remove a track |
| Type a request to Claude, and stop it | Speed, reverse, framing, camera moves, keyframes |
| **Refresh from project**, **Import…**, browse and preview sources | Effects, colour, transitions, titles, markers |
| Install or remove an effect pack | Volume, pan, fades, ducking |
| **Pause agent control**, **New conversation** | Frame size, frame rate, HDR, the edit's name |
| | Export the movie |

Two more things to know before you start:

- **There is no automatic animatic.** No button and no single tool lays every shot's picture on the timeline for the shot's length with its dialogue takes. An agent builds it step by step; the recipe is in the next section. The **Playback** screen does play the shots in story order with their voiced lines, with nothing to set up, but it makes no timeline and no movie file.
- **There is one edit per project**, with one timeline. Playback and the Editor do not share anything: a cut made here is seen only in the Editor's **Live** tab or as an exported file.

> **For agents:** every edit in this chapter is an MCP tool on the server named `directorschair` (145 tools: 76 for the edit, 47 `sound_*` tools for the project's sound, covered in `06-sound.md`, 6 `stage_*` tools for its 3D models, covered in `14-stage.md`, 11 `project_*` tools that read and change the project itself and make its reference pictures and shot pictures, 2 `assistant_*` tools that list and run the in-app Assistant's tools, and 3 `manual_*` tools that read this manual). In Claude Code the tools appear as `mcp__directorschair__<name>`. Start with `editing_guide` (the working method, read once), `timeline_get_state` (ids and times) and `sources_list` (material); `project_overview` returns the project's scenes with their ids. Calls run at once: there is no approval step and no plan check. The in-app Assistant has none of these tools; it cannot edit the timeline or export. Full parameters are in `11-agents-and-mcp.md`.

## Build an animatic from the storyboard

An animatic is the storyboard cut to time: each shot's picture held for the shot's length, with the voiced dialogue under it. The Editor does not assemble one by itself. You ask, and the agent does the steps below.

**Where:** **Editor › Live**, in the box **Tell Claude what to edit…**.

**Before you ask:**

- The shots have shot previews or storyboard pictures (`05-shots-and-storyboard.md`) and the lines you want heard have takes (`06-sound.md`).
- Claude is connected ([Connect to Claude](#connect-to-claude)).
- Decide where the shot lengths come from. The Editor's sources do not carry them: a picture source carries its scene and shot number, and a voice source carries its scene, its character and its words, and nothing more. The agent reads the rest from the project itself: when each line and each shot of a scene plays and for how long, each shot's planned duration, and which lines a shot is linked to. Either ask for the project's own timing or, to use other lengths, give them in your request or in the **Brief** ("Scene 1: shot 1 four seconds, shot 2 six seconds…").

A request that works: "Build an animatic of scene 1. Use each shot's preview picture in shot order. Hold each one for as long as the shot lasts in the project's timing. Lay the voiced lines under their shots, put the film's title on black for three seconds at the start, check it, and export an MP4."

**What the agent does** (the worked recipe):

1. **Scan the sources.** `sources_rescan` reads the open project again, so pictures and takes made since the last scan are there.
2. **List the pictures and the takes.** `sources_list` with `role: "still"` and `search: "preview"` (or `"storyboard"`) returns sources named "Sc 3 Sh 2 preview" with `sceneNumber` and `shot` in their context; order them by those, not by list position. `sources_list` with `role: "voice"` returns one source per voiced line, named "CHARACTER: first words", with the take's real length in seconds. Its `text` is the first 160 characters of the line, so match a long line on that beginning or on the file path, not on the whole line. `sound_lines_list` gives the lines in story order with each line's id and `take` path; `source_get` gives a source's `path`, so the two can be matched.
3. **Work out each hold.** Use the lengths the person gave. Without them, read the project's timing: `project_timing` with `scene` returns every line and every free-standing action and narration of the scene with its id, `start` and `seconds`, and every shot with its number (`shot`), `start`, `seconds`, its planned length (`plannedSeconds`) and whether it is `linked`. Times are in seconds from the start of the scene. Hold each picture for its shot's `seconds`. `project_list` with `kind: "shot"` and `scene` returns each shot's `shot_id`, `duration`, `linked_dialogue_ids` and `linked_action_ids` (an empty field is left out), which say which lines are spoken over which shot. A shot that `project_timing` gives less than 0.05 seconds is never shown in Playback: leave it out, or give it a fixed length. A still with no `duration` is held for 4 seconds.
4. **Set the frame** only if it should differ from 1920×1080 at 24 fps: `timeline_set_settings`.
5. **Leave room for an opening title**, if one is wanted: `clip_add_solid` with `color: "#000000"`, `at: 0`, `duration: 3` and the first video track's `trackId`.
6. **Lay the shot pictures on one track.** One `timeline_apply_edits` call holding one `clip_insert` per shot, in shot order: `sourceId`, `mode: "append"`, the same `trackId`, and `duration` in seconds. Each picture lands after the one before it. The result gives every new clip's id, `start` and `end`. To keep the project's timing exactly, where linked shots can overlap or leave a gap, use `mode: "overwrite"` with `at` = the time the scene begins on the Editor's timeline plus the shot's `start`.
7. **Lay the dialogue takes.** A second `timeline_apply_edits` with one `clip_insert` per voiced line: `mode: "overwrite"`, `at` = the time the scene begins on the Editor's timeline plus the line's `start` from `project_timing` (with lengths the person gave: the start of its shot's clip, plus any offset inside the shot), and an audio `trackId`. Do not use `append` for sound: it puts the take after the last clip on the audio track, not under its picture. Two takes on one track must not overlap, because `overwrite` replaces what is already in that stretch; put overlapping lines on a second audio track (`track_add`).
8. **Add music**, if wanted: `track_add` (`kind: "audio"`), `clip_insert` the music source on that track with `mode: "overwrite"`, `at: 0`, then `audio_duck` (`musicTrackId`, `voiceTrackId`) and `audio_fade`. The soundtrack tracks of the Sound section are sources with role "music". The files of the scenes' sound notes (ambience, effects, music cues) are not sources: `sound_notes_list` gives each note's `file`, `level`, `loop` and fades, and `source_import` with the file's full path and `copy: false` adds it. Lay a looping note again and again until its scene ends (`sourceOut` trims the last one), and set its level with `audio_set_gain`. A music cue is listed both by `sound_notes_list` (kind "music") and by `sound_music_list` (`cues`): lay it once.
9. **Add titles.** `clip_add_title` with `text`, `at` and `duration`. With no `trackId` it goes on a video track above the pictures; a new track is made if needed.
10. **Check.** `timeline_check` (gaps in picture, missing files, clips only a few frames long), `render_contact_sheet` across the whole timeline to see that the right picture is in the right place, and `audio_measure_loudness`.
11. **Export.** `export_movie` with `preset: "h264"` writes an MP4 into the project's `exports` folder and returns its path.

**What it saves:** the timeline in the project folder after every step, and the movie file in the project's `exports` folder.

**Cost and plan:** nothing in this recipe uses a DirectorsChair AI service or needs a paid DirectorsChair plan. Claude's work is charged to your own Claude Code sign-in.

> **For agents:** no tool builds an animatic in one call. Follow the eleven steps above. Shot durations and the link between a line and a shot are not in `sources_list`, `source_get` or any `sound_*` tool; read them from the project. `project_list` (MCP) with `kind: "shot"` and `scene` returns each shot's `shot_id`, `duration`, `linked_dialogue_ids` and `linked_action_ids`; `project_timing` (MCP) with `scene` returns when each line and each shot plays and for how long. Both only read and spend nothing. They are tools of this server, so the Claude that the Editor starts has them too, although it cannot read files. The keys are described in `12-project-file.md`.

## Open the Editor

The Editor is one screen with three tabs: **Live** (the picture, the timeline and the conversation with Claude), **Sources** (everything the edit can use) and **Tools** (every tool Claude can use).

**Where:** the toolbar button with the scissors icon, tooltip **Editor**. Also **Go to Editor** in the command palette.

1. Save the project first. An unsaved project shows **Save the project first** and "The Editor keeps its timeline inside the project folder."
2. Click **Editor**. The tab you used last is shown.
3. If the edit has no sources yet, the project's media is read into **Sources** by itself. Once it has some, the project is read again only when you ask (see [Bring in sources](#bring-in-sources)).

The right end of the tab bar shows the edit's name and its length. The **Sources** tab shows how many sources there are.

**What it saves:** opening the Editor saves nothing. A new project starts with an empty edit named after the project, with one video track, V1, and one audio track, A1.

**Cost and plan:** the Editor is in every plan, including Free.

> **For agents:** the Editor's tools work whichever screen the person is looking at, as long as a saved project is open. The in-app Assistant's `navigate` tool can show the Editor (`view: "editor"`), and that is all it can do here; an outside agent runs it with `assistant_run` (MCP).

## Connect to Claude

The Editor is driven by Claude Code, Anthropic's Claude app for the command line, running on this Mac under your own Claude sign-in. DirectorsChair starts it for you and hands it the Editor's tools. It never sees your Claude password or key.

**Where:** **Settings › Connect to Claude**. The same page opens from the **Connect to Claude** button on the **Live** tab (shown while Claude is not ready) and from **Connect to Claude…** in the Live tab's **…** menu.

1. Read the status card at the top. It shows one of four states:

   | Status | What to do |
   |---|---|
   | **Looking for Claude Code…** | Wait. |
   | **Claude Code is not installed on this Mac** | Run the two commands shown, each with a **Copy** button: `curl -fsSL https://claude.ai/install.sh \| bash` to install, then `claude auth login` to sign in. Both are typed in Terminal. |
   | **Claude Code <version> is installed but not signed in** | Run `claude auth login` in Terminal. |
   | **Connected** | Nothing. The card says which sign-in is in use and, when known, until what date it is good. |

2. Click **Check again** after installing or signing in.
3. If Claude Code is installed somewhere unusual, type its path in the field under **Claude Code on this Mac**, then **Check again**. Normally the field stays empty and the path that was found is shown under it.
4. Leave **Allow Claude to edit the timeline** on. It is on by default.
5. Go back to **Editor › Live** and type a request. Claude Code starts when you send the first one.

What the Claude started by the Editor can and cannot do:

- It has the tools of the Editor's server and nothing else: the editing tools, the `sound_*` tools, the `project_*` tools that read and change the project, and the `manual_*` tools. It cannot run shell commands, write or edit files, or use the web, and anything it tries outside the Editor appears in the feed as "Claude tried to use <tool> outside the Editor and was not allowed."
- It uses whichever model your Claude Code uses by default. The Editor does not choose one.
- Its conversation is remembered for the project and picked up the next time. If it cannot be reopened, the feed says "The earlier conversation could not be reopened, so this is a new one."

**What it saves:** the custom path and the **Allow Claude to edit the timeline** switch, for this Mac. The id of the conversation, in the project folder.

**Cost and plan:** needs no paid DirectorsChair plan. Claude's work is paid for by your own Claude Code sign-in (a Claude subscription, or whatever method Claude Code is set up with). DirectorsChair does not supply, meter or bill it; the feed shows what Claude Code reports for each turn, as "about $… of usage".

> **For agents:** no tool installs Claude Code, signs in or changes these settings; a person must do it. If the person's instruction gets the reply "Claude is not connected on this Mac yet. Open Connect to Claude to set it up.", this section is the fix.

## Use your own agent

Instead of typing in the Live tab, you can drive the Editor from a Claude Code session you run yourself in Terminal, or from any agent that speaks MCP. Edits made that way show in the **Live** tab as they happen, with the agent's name beside each step.

**Where:** **Settings › Connect to Claude › Let agents control the Editor › Use your own Claude Code session**.

1. Open a saved project. The Editor's server runs whenever a saved project is open and **Allow Claude to edit the timeline** is on; the Editor does not have to be on screen.
2. In Settings, click **Copy** beside the command. The command is shown with the token hidden; **Copy** copies the real one.
3. Paste it into Terminal and run it once:

   ```
   claude mcp add --transport http directorschair http://127.0.0.1:47823/mcp --header "Authorization: Bearer <token>"
   ```

4. Start Claude Code in Terminal and ask for an edit.

| Fact | Value |
|---|---|
| Address | `http://127.0.0.1:<port>/mcp`, on this Mac only. Settings shows it as "Listening at …" once a project is open. |
| Port | 47823. If that is taken, the next free one up to 47832. |
| Token | 64 characters, made once and kept for this Mac, the same for every project and every launch. Sent as `Authorization: Bearer <token>`. |
| Without the token | The request is refused. A web page cannot reach the server either. |
| Check that it is up | `GET http://127.0.0.1:<port>/health` answers without a token. |
| For another MCP client | `{"mcpServers": {"directorschair": {"type": "http", "url": "http://127.0.0.1:47823/mcp", "headers": {"Authorization": "Bearer <token>"}}}}` |

A Terminal session is not limited the way the Editor's own Claude is: it can read files in the project folder and use its other tools, with whatever permissions you give it.

**Cost and plan:** as for [Connect to Claude](#connect-to-claude).

> **For agents:** connect to the address above with the bearer token. The transport is JSON-RPC over HTTP POST with plain JSON answers. `tools/list` returns all 145 tools; ten are marked to load at once (`timeline_get_state`, `sources_list`, `timeline_apply_edits`, `clip_insert`, `render_frame`, `render_contact_sheet`, `timeline_check`, `undo`, `editing_guide`, `tools_list`) and the rest are found by tool search. The server does not start until a saved project is open, and no tool creates or opens a project; `project_save` saves the open one. Details are in `11-agents-and-mcp.md`.

## Pause or stop the agent

Four controls, from the lightest to the heaviest.

| To do this | Use | Effect |
|---|---|---|
| Stop the turn in progress | The stop button beside the request box, tooltip **Stop Claude** | Claude stops; the feed says "Stopped at your request." The conversation is kept. Edits already made stay; take them back with **Undo**. |
| Refuse every tool call for now | **Live › … › Pause agent control** | An orange **Paused** chip shows. Every agent, yours in Terminal included, is told "Agent control of the Editor is paused by the user. Ask them to resume it in the Editor's Live tab." Untick it to resume. |
| Forget the conversation | **Live › … › New conversation** | Claude Code is stopped and the feed is cleared. The timeline is untouched. |
| Switch agents off | **Settings › Connect to Claude › Allow Claude to edit the timeline**, off | No server is started for projects opened from then on. See [Known limits](#known-limits) for what happens to the project that is already open. |

> **For agents:** a refusal that begins "Agent control of the Editor is paused by the user" is not an error to retry. Stop and ask the person to resume in the Live tab.

## Write the Brief

The Brief is a short note on what this edit is for. Claude reads it before anything else.

**Where:** **Editor › Live ›** **What Claude is working from** **› Brief**. The field's hint reads "What is this edit for? Claude reads this first."

1. Type what the edit is for, who it is for and how long it should be: "A 60-second teaser for investors. Moody, slow, ends on the lighthouse."
2. Press Return. The Brief is also saved when you send a request.

Under the Brief, **Material** counts the sources by kind ("12 stills", "8 voice"), and **Looked at or used** lists the last ten sources Claude touched; click one to show it in **Sources**. The line beneath gives the number of tools, the edit's revision number and the agents that have called the Editor since the project was opened.

**What it saves:** the Brief, with the edit. Saving it is a step you can undo.

> **For agents:** `timeline_set_settings` (MCP) with `brief` writes it; `timeline_get_state` returns it. It changes the edit and spends nothing.

## Ask Claude for an edit

**Where:** **Editor › Live**, the box **Tell Claude what to edit…** at the bottom right.

1. Type what you want in plain English. With an empty feed, four starter requests are offered; clicking one fills the box and sends nothing:
   - "Assemble a rough cut of the first scene from the best takes."
   - "Add the music and duck it under the dialogue."
   - "Tighten the pacing: nothing longer than four seconds unless it earns it."
   - "Give it a warm grade, a title at the start and a fade out at the end."
2. Press Return, or click the send button (**Send (⌘↩)**).
3. Watch the feed. It shows, in order: your request; what Claude writes as it writes it; each tool it calls, with a green tick or a red stop sign, the tool's name and the result in a sentence; any picture Claude rendered to look at its own work; and, when the turn ends, a line such as "Done · 14 steps · 52 s · about $0.31 of usage".
4. Click the small arrow on a tool row to see exactly what was sent.
5. Ask for the next thing, or for a change. Claude keeps the conversation.

While Claude works, the picture carries a **Claude is editing** badge and the clips a change touched are outlined on the timeline for about a second and a half.

The header shows a dot and a line of status: "Looking for Claude Code on this Mac…", "Claude Code is not installed", "Claude Code is not signed in", "Working…", or "Claude Code <version> · <model>".

Requests that get good results name the scene, the source material ("the circled takes", "the shot previews"), the length, and the finish (title, music, grade, export format). Claude cannot hear: it measures loudness instead of listening, so say what you hear when the mix is wrong.

**What it saves:** the edits Claude makes. The feed itself is not saved: it holds the last 600 rows and is empty again after you close the project.

**Cost and plan:** as for [Connect to Claude](#connect-to-claude).

> **For agents:** no tool types into this box; an outside agent calls the editing tools directly. Tell the person plainly what you did, what you checked, and what you could not verify.

## Watch the edit

**Where:** **Editor › Live**. The picture is top left with the transport bar under it; the timeline is below.

| Control | What it does |
|---|---|
| **Back one frame**, **Forward one frame** | Step the playhead by one frame. |
| **Play** / **Pause** | Play from the playhead. The space bar does the same. |
| Timecode | The playhead's position and, after "/", the edit's length, as hours:minutes:seconds:frames. |
| Orange warning | The first problem with the edit, for example a missing file. Hover to read them all. |
| "1920×1080 · 24 fps" | The edit's frame size and frame rate. Read-only here. |
| **Undo**, **Redo** | See [Undo and redo](#undo-and-redo). |
| Click or drag on the timeline | Move the playhead there. This also pauses. It is the timeline's only gesture. |

Reading the timeline:

| You see | It means |
|---|---|
| Rows, top to bottom | Video tracks from the highest to the lowest, then audio tracks. A higher video track covers the ones below. |
| Blue clip | Video. |
| Teal clip | A still picture. |
| Purple clip | A title. |
| Grey clip | A plain colour. |
| Yellow clip | An adjustment layer. |
| Green clip | Anything on an audio track. |
| Sparkle on a clip | It has effects. |
| Diamond on a clip | Something on it is animated. |
| "0.5×" on a clip | Its speed is not normal. |
| Thin white band at the bottom of a row | A transition. Hover for its kind and length. |
| Orange bookmark | A marker. Hover for its name and note. |
| Lock, crossed speaker, dimmed row | The track is locked, muted, or switched off. |
| Red line | The playhead. |

Hover over a clip to read its name, length, id, source, effects and what is animated.

With nothing on the timeline the picture area reads "The timeline is empty" and "Tell Claude what to make, or add clips from Sources." Only the first half of that is possible: see [Known limits](#known-limits).

> **For agents:** `playhead_set` (MCP) with `time`, and `play: true` to start playing, moves the person's playhead to show them a moment. It does not change the edit.

## Undo and redo

Every change to the timeline is one step, whoever made it. A group of edits the agent applied together is also one step.

**Where:** **Editor › Live**, the two arrow buttons at the right of the transport bar. Their tooltips name the step that will be undone or redone, or read "Nothing to undo" and "Nothing to redo". There is no ⌘Z in the Editor; use the buttons.

1. Click **Undo** to take back the last change, Claude's or your own.
2. Click **Redo** to put it back.

**What it saves:** the timeline after the undo. The history is not saved: it holds 200 steps and is empty again after you close the project or quit.

> **For agents:** `undo` and `redo` (MCP, no parameters) do the same; `history` lists recent changes with who made each. Put related edits in one `timeline_apply_edits` call (`edits`: a list of `{"tool": …, "args": {…}}`, plus a `label`): all of them succeed or none is kept, and one undo reverses the lot. Only timeline edits can go in a batch; rendering, importing, generating, stabilising, exporting and the `sound_*`, `project_*` and `manual_*` tools are called on their own. `undo` and `redo` act on the timeline only: a change made to the project with a `project_*` or `sound_*` tool is not taken back by them. Ids made by an earlier edit in a batch are known only when the call returns.

## Bring in sources

A source is anything the edit can use: a video, a still picture, a sound, or a scene of the script as text. Sources come from the project or from files you import. A source is not on the timeline until the agent puts it there.

**Where:** **Editor › Sources**.

To read the project's media:

1. Click **Refresh from project** (or **Use the project's media** when the tab is empty). Do this after you make new pictures, takes or music elsewhere in the app: new media does not appear in Sources by itself.

To import outside files:

1. Click **Import…** (or **Import files…** when the tab is empty) and choose one or more video, sound or picture files. Or drag files onto the tab.
2. Files from outside the project folder are copied into it, so the project stays complete when moved.

What a refresh brings in:

| From the project | Listed under | Named |
|---|---|---|
| Takes shot on set | Footage | "Sc 3 Sh 2 Take 1", with take number, rating, notes and camera clip name |
| Generated shot videos | Generated shots | "Sc 3 Sh 2 generated" |
| Shot previews | Stills | "Sc 3 Sh 2 preview" |
| Shot storyboard pictures | Stills | "Sc 3 Sh 2 storyboard" |
| Shot video keyframes | Stills | "Sc 3 Sh 2 keyframe <label>" |
| Scene overview and scene storyboard pictures | Stills | "Scene 3 overview", "Scene 3 storyboard" |
| Location pictures | Stills | "Scene 3 location", or the location's name |
| Character and prop pictures | Reference | The character's or prop's name |
| The take in use for each voiced line | Voice | "CHARACTER: first words of the line", with the first 160 characters of the line as text |
| Music tracks | Music | The track's name |
| The script | Script | One text source per scene, "Scene 3: name": description, dialogue, action and narration in order |

Imported files are listed as Footage, Stills or Sound by their type. Recognised types: video (mov, mp4, m4v, avi, mxf, mkv, webm), sound (wav, aif, aiff, mp3, m4a, aac, flac, caf, ogg), picture (png, jpg, jpeg, heic, tif, tiff, gif, webp, bmp).

To find and inspect a source:

| Control | What it does |
|---|---|
| Left rail: **Everything**, **BY KIND**, **IN THE EDIT** (**Used**, **Not used yet**, **Imported**, **Missing files**) | Narrows the list. |
| **Search names, scenes, characters, words** | Finds sources by name, story context or the words of a line. |
| **By scene** / **By kind** / **No groups** | Groups the cards. |
| Click a card | Shows it on the right: a player, the picture or a waveform with **Play**; **STORY** (sequence, scene, location, shot, shot type, description, characters, take, rating, camera clip, notes); **FILE** (length, picture size, sound, file size, where it is, **Show in Finder**, id); the words of a line; and **IN THE EDIT**, the tracks and times where it is used, or "Not used yet." |

A card shows "in edit" when the timeline uses the source, a warning triangle when its file is missing, and chips for take number, rating, character, shot type and picture size.

**What it saves:** the list of sources, with the edit. Imported files are copied into the project folder under `assets/editor/imports/`.

> **For agents:** `sources_rescan` (MCP) reads the project again; existing sources keep their ids. `source_import` (MCP) adds a file by absolute `path`, with optional `role` (`footage`, `generated`, `still`, `music`, `sfx`, `voice`, `reference`) and `name`. `sources_list` filters by `kind`, `role` and `search` and returns 60 at a time (up to 300; use `offset`); `source_get` returns one in full; `source_view` returns a frame, a sheet of frames, a sound's levels or a text. `picture_generate` (MCP) makes a new still from a `prompt`, with optional `references` (source ids of pictures), `aspect` and `service` (`default`, `comfyui`, `device`, `online`), saves it in the project and adds it as a source; it is a loose picture in the edit's sources, not attached to any shot. It spends about $0.04 a picture with an online service (the app's figure on 2026-12-27) and nothing with ComfyUI or the picture model on this Mac. No tool removes a source.

## Browse the tools

The **Tools** tab is a catalogue for reading. Nothing in it applies a tool.

**Where:** **Editor › Tools**.

1. Choose **Built-in**, **Downloadable** or **Third-party** at the top; each shows its count.
2. Pick a category on the left (Cut, Trim, Assemble, Time, Framing, Camera moves, Keyframes, Compositing, Effects, Colour, Blur, Stylize, Keying, Transitions, Titles, Sound, Project sound, Timeline, Inspect, Look, Sources, Deliver, Session, Project, Manual), or type in **Search tools and attributes**.
3. Click a card. The panel on the right shows what the tool does, **HOW CLAUDE CALLS IT**, and every attribute with its type, range and default. An eye icon marks a tool that reads only and changes nothing.

Use it to learn what to ask for and what words to use: if you want "the lens fringing a bit stronger", the card tells you the effect exists and what its strength is called.

> **For agents:** `tools_list` (MCP, read-only) returns the effect, transition and preset types with parameters, ranges and defaults, installed packs included; filter with `kind` (`effect`, `transition`, `preset`) or `category`.

## Install an effect pack

A pack adds looks, presets, effects or transitions. Each item becomes something Claude can use straight away.

**Where:** **Editor › Tools › Downloadable** or **Third-party**.

1. For a first look, click **Add Starter Looks** (under **Downloadable**: three colour looks, Teal and Orange, Bleach Bypass and Warm Film, and two presets, Cinema Finish and Dream) or **Add Starter Shaders** (under **Third-party**: one effect, Scan Lines, and one transition, Blocks).
2. To install your own, click **Install a pack…** and choose a folder whose name ends in `.dcplugin`.
3. **Open packs folder** shows where packs live. **How to make a pack** shows the format. **Remove** beside a pack takes it out.

The two kinds differ in what they contain. A **Downloadable** pack is data only: colour look-up tables (`.cube` files) and presets made of built-in effects. A **Third-party** pack contains shaders, small programs that compute a pixel's colour on the graphics card; the app compiles and checks each one when it is installed. A pack that cannot be used is refused, and the reason is shown in orange.

**What it saves:** the pack, in the app's own folder on this Mac. Packs belong to the Mac, not to the project.

> **For agents:** no tool installs or removes a pack; a person must do it in the app. Once installed, a pack's items appear in `tools_list` and are applied with `effect_add` (looks, presets, effects) or `transition_add`.

## Set up the timeline

The timeline has a frame size, a frame rate, a background colour and tracks. Video tracks stack: a higher one covers the ones below. Audio tracks are mixed together. Clips on one track never overlap; an edit that would make them overlap is refused and nothing changes.

**Where:** tools only. The frame size and rate are shown, read-only, under the picture.

| Setting | Starts as | Can be |
|---|---|---|
| Frame size | 1920×1080 | Any even width and height from 64 pixels up. Changing it keeps every clip's framing. |
| Frame rate | 24 fps | A whole number of frames a second (24, 25, 30, 50, 60…), or 23.976, 29.97 or 59.94. Any other decimal is rounded to a whole number. Changing the rate moves every clip onto the new frame grid. |
| Background | Black (`#000000`) | Any colour; it shows where no clip covers the frame. |
| Dynamic range | SDR | See [Work in HDR](#work-in-hdr). |
| Tracks | V1 and A1 | Any number. At least one video and one audio track must remain. |
| Name | The project's name | Any text. It is used in the exported file's name. |

A track can be renamed, switched off, locked (it then refuses edits and does not move when other tracks ripple), muted, soloed, and given a volume from −96 to 24 dB.

How tools measure things, for anyone reading the feed: times are in seconds and snap to the frame grid; positions and sizes are fractions of the frame, with 0, 0 at the centre and a scale of 1 meaning "fitted"; colours are written as `#RRGGBB`.

**What it saves:** the settings and tracks, with the edit.

> **For agents:** `timeline_set_settings` (MCP) takes `width`, `height`, `fps`, `backgroundColor`, `dynamicRange`, `name`, `brief`. `track_add` takes `kind` (`video` or `audio`), `name`, `index`; `track_update` takes `trackId` and any of `name`, `enabled`, `locked`, `muted`, `solo`, `gainDb`; `track_remove` removes a track and every clip on it (a locked track cannot be removed). All change the edit; none spends.

## Put material on the timeline

A clip is a stretch of a source placed on a track. There are four kinds: **media** (video, a still picture or a sound), **title** (text), **solid** (a plain colour, such as a black slug) and **adjustment** (an invisible layer whose effects apply to everything beneath it).

**Where:** tools only. Ask Claude: "Put the circled take of shot 2 after the title."

Three ways to place a clip:

| Mode | What happens |
|---|---|
| `append` (the default) | The clip goes after the last clip on its track. |
| `overwrite` | The clip goes at the time given and replaces whatever is in that stretch of the track. |
| `insert` | The clip goes at the time given and everything later moves down the timeline, on every unlocked track, so picture and sound stay in step. |

What else to expect:

- A still picture is held for 4 seconds unless a length is given.
- A video with sound gets a second clip for its sound on an audio track, linked to the picture so the two move, trim and cut together.
- A script source becomes a title clip carrying the scene's text.
- A source whose file is missing is refused.
- A title, a solid or an adjustment layer placed without naming a track goes on the lowest video track that is clear above the picture; a new track is made if none is.

**What it saves:** the clips, with the edit.

> **For agents:** `clip_insert` (MCP) takes `sourceId`, `mode`, `at` (needed for `overwrite` and `insert`), `sourceIn`, `sourceOut` or `duration`, `trackId`, `audioTrackId`, `withAudio`, `name`; it returns the clip id, track id, `start`, `end` and the spare footage left on each side. `clip_add_solid` (`color`, `at`, `duration`, default 2 seconds) and `clip_add_adjustment` (`at`, `duration`) add the other kinds; `clip_add_title` is under [Add titles](#add-titles). To line a sound up with a picture use `overwrite` with `at`, never `append`.

## Cut, move and trim clips

**Where:** tools only. Ask in editing terms; Claude knows them.

| You ask for | What happens | Tool |
|---|---|---|
| A cut (the blade) | A clip, or every clip under a time, is split in two. Linked sound is cut with its picture. | `clip_split` |
| Delete and leave a gap (lift) | The clips go; nothing else moves. | `clip_delete` |
| Delete and close the gap (extract) | Later clips move earlier. | `clip_delete` with `ripple: true` |
| Remove a stretch of time | Everything between two times goes, on all unlocked tracks or the ones named, and the gap closes. | `range_delete` |
| Move a clip | To another time or another track of the same kind. Linked clips move with it. | `clip_move` |
| Copy a clip | With its effects and animation. The copy is not linked to anything. | `clip_duplicate` |
| Tie picture to sound, or free them | Linked clips move, trim and cut together. | `clip_link` |
| Trim an end | The start or end moves, into free space or leaving a gap. | `clip_trim` |
| Ripple trim | The end moves and later clips follow, so the edit gets shorter or longer. | `clip_trim` with `mode: "ripple"` |
| Roll a cut | The cut moves; the neighbour gives or takes the frames; the total length stays. | `clip_trim` with `mode: "roll"` |
| Slip | The clip stays put and shows an earlier or later part of its source. | `clip_slip` |
| Slide | The clip moves between its neighbours, which lengthen and shorten. | `clip_slide` |

Things that shape the result:

- A trim stops at the end of the source and at the neighbouring clip. The result says how far the edge really moved.
- The shortest clip is one frame.
- A J-cut or L-cut (sound leading or trailing its picture) is made by unlinking the sound, or by trimming the audio clip a few frames past the picture cut.
- A transition is removed by itself when its clips are deleted or stop touching.
- Nothing snaps to other clips, markers or the playhead; times snap only to frames.

> **For agents:** all twelve are MCP tools that change the edit and spend nothing. Key parameters: `clip_split` (`at`, optional `clipId` or `trackId`); `clip_delete` (`clipIds`, `ripple` default false, `keepLinked`); `range_delete` (`from`, `to`, `ripple` default true, `trackIds`); `clip_move` (`clipId`, `to`, `trackId`, `overwrite`); `clip_trim` (`clipId`, `edge`: `start` or `end`, `delta` or `to`, `mode`: `normal`, `ripple`, `roll`); `clip_slip` and `clip_slide` (`clipId`, `delta`). A ripple that cannot close a gap on some track names that track in `notRippled`.

## Change speed, reverse and hold

**Where:** tools only.

| You ask for | What happens | Tool |
|---|---|---|
| Slow or fast motion | The clip plays at a constant rate from 0.05× to 20×. Its length changes, and later clips follow unless told not to. Linked sound changes with it. | `clip_set_speed` |
| A speed ramp | The rate changes inside the clip: into slow motion, or up through a move. The clip keeps its place and length; how much of the source it plays changes. | `clip_speed_ramp` |
| Reverse | Picture and linked sound play backwards. The first look after reversing takes a moment while a reversed copy is made. | `clip_reverse` |
| A longer or shorter hold | Sets how long a still, a title, a colour or an adjustment layer lasts. | `clip_freeze_frame` |

> **For agents:** `clip_set_speed` (`clipId`, `speed`, `ripple` default true); `clip_speed_ramp` (`clipId`, `points`: two or more `{time, speed, interpolation}`, time in seconds from the clip's start; an empty list removes the ramp); `clip_reverse` (`clipId`, `reversed`, omit to switch); `clip_freeze_frame` (`clipId`, `duration`, `ripple` default true). Despite its name, `clip_freeze_frame` refuses running footage: it only sets the length of clips that have no running time.

## Frame and animate a clip

Framing is where a clip sits in the frame and how big it is. Any number that describes a clip can also change over time; ready-made camera moves write that animation for you.

**Where:** tools only.

| You ask for | Tool |
|---|---|
| Bigger, smaller, or stretched on one axis | `transform_resize` |
| Moved left, right, up or down | `transform_position` |
| Rotated about a point | `transform_rotate` |
| Edges cropped | `transform_crop` |
| Mirrored | `transform_flip` |
| A picture of another shape fitted with bars, filling the frame, stretched, or at its own pixel size | `transform_fit` (`fit`, `fill`, `stretch`, `none`) |
| Framing put back as it was | `transform_reset` |
| A zoom in or out, toward a chosen point | `motion_zoom` |
| A sideways move | `motion_pan` |
| An up-or-down move | `motion_tilt` |
| A roll | `motion_rotate` |
| The slow push across a still (Ken Burns) | `motion_ken_burns` |
| A handheld wobble | `motion_shake` |
| One value at one moment, for any property | `keyframe_set`, `keyframe_remove` |

A move can run over the whole clip or between two times inside it, and can start and stop gently (`easeInOut`, the default) or run evenly (`linear`). For a pan, tilt or shake, the clip should first be made a little larger than the frame so its edges stay out of sight.

> **For agents:** these are MCP tools that change the edit and spend nothing; each takes `clipId`. Properties that `keyframe_set` can animate: `transform.x`, `transform.y`, `transform.scale`, `transform.scaleX`, `transform.scaleY`, `transform.rotation`, `transform.anchorX`, `transform.anchorY`, `transform.cropLeft`, `transform.cropTop`, `transform.cropRight`, `transform.cropBottom`, `opacity`, `gainDb`, `pan`, `title.fontSize`, `title.tracking`, and `effect.<effectId>.<param>`. Interpolations: `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`. A motion tool replaces the keyframes already on the properties it animates. Keyframe times are seconds from the clip's start.

## Layer pictures

**Where:** tools only.

| You ask for | What happens | Tool |
|---|---|---|
| A clip made see-through, or mixed in a special way | Opacity from 0 to 1, and one of 17 blend modes. | `clip_update` |
| Picture-in-picture | A clip shrinks into a corner, or the centre, over whatever is on the tracks beneath. | `comp_picture_in_picture` |
| Split screen | Two to four clips that overlap in time, on different video tracks, are arranged side by side, stacked or in a grid. | `comp_split_screen` |
| One look over many clips | An adjustment layer: its effects apply to everything beneath it for its length, and its opacity mixes the treated picture with the untreated one. | `clip_add_adjustment`, then `effect_add` on it |

> **For agents:** `clip_update` (`clipId`, and any of `name`, `enabled`, `opacity`, `blendMode`, `color` for a solid, `label`, `notes`, `properties`). Blend modes: `normal`, `multiply`, `screen`, `overlay`, `softLight`, `hardLight`, `darken`, `lighten`, `colorDodge`, `colorBurn`, `difference`, `exclusion`, `add`, `hue`, `saturation`, `color`, `luminosity`. `comp_picture_in_picture` (`clipId`, `corner`, `size`, `margin`); `comp_split_screen` (`clipIds`, `layout`: `sideBySide`, `stacked`, `grid`, `gap`). Split screen replaces each clip's whole framing.

## Add effects

An effect changes how a clip's picture looks. A clip can carry several; they apply in order. All effects are for the picture and all run on this Mac.

**Where:** tools only. The built-in effects are listed, with every attribute, in **Editor › Tools › Built-in** under Colour, Blur, Stylize and Keying.

| Type | Name in the app | What it does | What can be set |
|---|---|---|---|
| `color.grade` | Primary grade | Exposure, contrast, saturation, white balance, highlights and shadows in one effect | `exposure`, `contrast`, `saturation`, `brightness`, `temperature`, `tint`, `highlights`, `shadows`, `vibrance`, `gamma`, `hue` |
| `color.cdl` | ASC CDL | The standard grade exchange: slope, offset and power for each of red, green and blue, then saturation | `slopeR/G/B`, `offsetR/G/B`, `powerR/G/B`, `saturation` |
| `color.liftGammaGain` | Lift, gamma, gain | Colour wheels: lift moves the shadows, gamma the midtones, gain the highlights | `liftR/G/B`, `gammaR/G/B`, `gainR/G/B` |
| `color.curves` | Tone curve | Reshapes brightness with five points from black to white | `p0` to `p4` |
| `color.lut` | LUT | Applies a `.cube` look-up table: a film look or a camera conversion | `lut` (required), `intensity` |
| `color.blackAndWhite` | Black and white | Removes colour, optionally toned (sepia) | `amount`, `tint` |
| `color.invert` | Invert | Turns the picture into its negative | Nothing |
| `color.tint` | Colour wash | Pushes the whole picture toward one colour | `color`, `amount` |
| `color.duotone` | Duotone | Maps shadows to one colour and highlights to another | `shadowColor`, `highlightColor` |
| `color.posterize` | Posterize | Reduces the picture to a few flat tones | `levels` |
| `blur.gaussian` | Blur | Softens the picture | `radius` |
| `blur.motion` | Motion blur | Streaks the picture along a direction | `radius`, `angle` |
| `blur.zoom` | Zoom blur | Streaks the picture outward from a point | `amount`, `centerX`, `centerY` |
| `blur.sharpen` | Sharpen | Crisps the detail | `amount`, `radius` |
| `blur.noiseReduction` | Reduce noise | Smooths grain and sensor noise while keeping edges | `amount`, `sharpness` |
| `stylize.vignette` | Vignette | Darkens the corners | `intensity`, `radius` |
| `stylize.grain` | Film grain | Adds moving grain | `amount`, `size` |
| `stylize.glow` | Glow | Blooms the bright areas | `intensity`, `radius` |
| `stylize.letterbox` | Letterbox | Adds cinema bars for a wider shape, such as 2.39 | `aspect`, `color` |
| `stylize.pixellate` | Pixellate | Turns the picture into blocks, to hide a face or a number plate | `size` |
| `stylize.chromaticAberration` | Lens fringing | Splits the colours toward the edges like an old lens | `amount` |
| `stylize.dropShadow` | Drop shadow | Casts a soft shadow behind a clip that does not fill the frame | `opacity`, `radius`, `offsetX`, `offsetY` |
| `stylize.roundedCorners` | Rounded corners | Rounds a clip's corners, for picture-in-picture panels | `radius` |
| `key.chroma` | Chroma key | Makes a colour transparent: green or blue screen | `color`, `tolerance`, `softness`, `spill` |
| `key.luma` | Luma key | Makes dark or bright areas transparent | `threshold`, `softness`, `invert` |
| `mask.shape` | Shape mask | Shows the clip only inside an oval or a rectangle | `shape`, `x`, `y`, `width`, `height`, `feather`, `invert` |

Installed packs add more types (see [Install an effect pack](#install-an-effect-pack)).

> **For agents:** `effect_add` (MCP) takes `clipId`, `type` (a type from the table or from `tools_list`), `params` (anything omitted takes its default) and `index` (place in the stack; last by default), and returns the effect's id. `effect_update` (`clipId`, `effectId`, `params`, `enabled`, `index`), `effect_remove` (`clipId`, `effectId`; omit it to remove all) and `effects_copy` (`fromClipId`, `toClipIds`, `replace`, `includeTransform`) manage the stack. Effect values are checked against their ranges, and a value outside is refused with the range. Ranges and defaults come from `tools_list`. Any numeric effect value can be animated as `effect.<effectId>.<param>`.

## Grade the colour

**Where:** tools only. Ask in a colourist's words: "warmer", "open the shadows", "match shot 3 to shot 2", "a teal and orange look over the whole scene".

| You ask for | How it is done |
|---|---|
| A correction on one clip | A primary grade: exposure in stops, contrast, saturation, brightness, temperature, tint, highlights, shadows, vibrance, gamma, hue. |
| The same grade on other clips | The effects of one clip are copied onto the others. |
| A look over a scene or the whole film | An adjustment layer above the clips, carrying the effects. It can be dialled back in one place. |
| A film look or a camera conversion | A `.cube` LUT file, named by its path: absolute, or relative to the project folder. A `.cube` file placed in the packs folder can be named by its file name alone. A look from an installed pack is its own effect, not a LUT you name. |

There are no scopes and no colour picker. Claude judges a grade by rendering a frame and looking at it, and you judge it in the picture.

> **For agents:** `color_grade` (MCP) takes `clipId` and any of the eleven `color.grade` values; it creates the clip's primary grade at the front of the stack or updates the one already there, and leaves omitted values alone. Use `effects_copy` to match shots, `clip_add_adjustment` plus `effect_add` for a look across clips, and `effect_add` with `type: "color.lut"` for a LUT. Only 3D `.cube` tables are read. Check each change with `render_frame`.

## Add transitions

A transition is what happens across a cut, or a fade at a clip's start or end.

**Where:** tools only. The kinds are listed in **Editor › Tools › Built-in › Transitions**.

| Type | Name in the app | What it does | What can be set |
|---|---|---|---|
| `dissolve` | Cross dissolve | One shot melts into the next | Nothing |
| `dipToBlack` | Dip to black | Fades out to black, then in | Nothing |
| `dipToWhite` | Dip to white | Fades out to white, then in | Nothing |
| `dipToColor` | Dip to colour | Fades through a colour of your choice | `color` |
| `wipeLeft` | Wipe left | The new shot wipes in from the right edge toward the left | `softness` |
| `wipeRight` | Wipe right | The new shot wipes in from the left edge toward the right | `softness` |
| `wipeUp` | Wipe up | The new shot wipes in from the bottom | `softness` |
| `wipeDown` | Wipe down | The new shot wipes in from the top | `softness` |
| `pushLeft` | Push left | The new shot pushes the old one off to the left | Nothing |
| `pushRight` | Push right | The new shot pushes the old one off to the right | Nothing |
| `pushUp` | Push up | The new shot pushes the old one off the top | Nothing |
| `pushDown` | Push down | The new shot pushes the old one off the bottom | Nothing |
| `slideLeft` | Slide in | The new shot slides over the old one from the right | Nothing |
| `zoom` | Zoom through | Punches into the old shot and out of the new one | Nothing |
| `blur` | Blur through | Blurs the old shot away and the new one in | Nothing |
| `iris` | Iris | The new shot opens from a circle in the middle | `softness` |
| `flash` | Flash | A quick burst of white across the cut | Nothing |
| `crossfade` | Audio crossfade | One sound fades out as the next fades in. For audio tracks only | Nothing |

How transitions behave:

- A transition is half a second long unless a length is given, and is centred on the cut.
- Between two clips that touch, both need spare footage beyond the cut: unused source after the outgoing clip's end and before the incoming clip's start. If there is less than asked, the transition is shortened and the result says so. If there is none, it is refused; trim the clips back first, or cut hard.
- At an edge with no neighbour, the clip fades in from nothing or out to nothing.
- On an audio track every transition is a crossfade. A picture transition does not fade the sound under it: the audio cut needs its own crossfade.

> **For agents:** `transition_add` (MCP) takes `clipId`, `edge` (`start` or `end`, default `end`), `type` (default `dissolve`), `duration` (default 0.5 seconds; at least two frames) and `params`. `transition_update` (`transitionId`, `type`, `duration`, `params`) and `transition_remove` (`transitionId`) change and remove one. All change the edit; none spends. Leave 0.25 to 0.5 seconds spare on both sides when placing clips you intend to dissolve.

## Add titles

Text on screen: a title card, a lower third, a caption, a credit.

**Where:** tools only. Ask: "Add the film's title in capitals for three seconds at the start, white, centred."

| What can be set | Starts as |
|---|---|
| The words (several lines allowed) | Nothing; they must be given |
| Position of the text block | Centre of the frame. A lower third sits at about 0.38 of the frame below centre. |
| Size, as a fraction of the frame height | 0.08 |
| Font | Helvetica Neue, bold. Any font installed on this Mac can be named. |
| Colour | White |
| Alignment | Centred |
| Letter spacing, line spacing, widest line before wrapping | 0, 1.1, 0.84 of the frame width |
| Capitals | Off |
| Outline colour and width | Black, no outline |
| Shadow strength | 0.6 |
| Box behind the text, and its padding | None |
| When it starts and how long it shows | 4 seconds |

A title goes on a video track above the picture, so it shows over whatever is beneath it. For a card on black, put it where no picture is, or over a black solid. Keep titles inside the central 90% of the frame and hold them long enough to read twice.

> **For agents:** `clip_add_title` (MCP) takes `text` (required; `\n` for a new line), `x`, `y`, `fontSize`, `fontName`, `bold`, `italic`, `color`, `alignment`, `tracking`, `lineSpacing`, `maxWidth`, `uppercase`, `strokeColor`, `strokeWidth`, `shadowOpacity`, `backgroundColor`, `backgroundPadding`, `at`, `duration`, `trackId`. Always give `at`: without it and without `trackId` the title is placed at 0, not at the playhead. `title_update` (`clipId` plus any of the style values) changes one. `title.fontSize` and `title.tracking` can be animated. Check every title with `render_frame`.

## Mix the sound of the edit

This is the mix of the cut: how loud each clip is, where it sits between the speakers, and how sounds begin and end. Making the sounds themselves (voicing lines, directing a take, trimming a sound file, adding music to the project) is the Sound section's work: see `06-sound.md`.

**Where:** tools only.

| You ask for | What happens | Tool |
|---|---|---|
| A clip louder, quieter or silent | Volume in decibels, from −96 (silent) to 24; 0 leaves it as it is. | `audio_set_gain` |
| A whole track louder, quieter, muted or soloed | The same, for every clip on the track. | `track_update` |
| A sound placed left or right | From −1 (left) to 1 (right). A sound can also travel over time. | `audio_pan` |
| A fade in or out | At the clip's start and end, in seconds. | `audio_fade` |
| Music lowered under the dialogue | The music track dips wherever clips on the voice track play, by 12 dB unless told otherwise, with smooth ramps down and back up. | `audio_duck` |
| A soft join between two sounds | A crossfade on the audio cut. | `transition_add` |
| The loudness measured | Integrated loudness in LUFS, the peak level, how far the mix is from −14 LUFS (web) and −23 LUFS (broadcast), and whether it clips. | `audio_measure_loudness` |

> **For agents:** `audio_set_gain` (`clipId`, `gainDb`, `muted`); `audio_pan` (`clipId`, `pan`; to move a sound over time, keyframe `pan`); `audio_fade` (`clipId`, `fadeIn`, `fadeOut`); `audio_duck` (`musicTrackId`, `voiceTrackId`, `amountDb` default −12, `attack` default 0.3 seconds, `release` default 0.6 seconds). Ducking writes ordinary `gainDb` keyframes on the music clips and replaces any that were there. `audio_measure_loudness` reads only. You cannot hear the mix: say so, and report what you measured. The `sound_*` tools change the project, not the edit; a new take or music track reaches the edit after `sources_rescan`.

## Steady a shaky shot

Stabilising measures how the camera moved, removes the shake and keeps the intended move. The picture is zoomed in a little to hide the moving edges.

**Where:** tools only. Ask: "Steady shot 4; keep the pan."

| Setting | Starts as | Meaning |
|---|---|---|
| Strength | 1 | 0 leaves the shot untouched, 1 steadies it fully. |
| Smoothing | 1 second | How long a stretch of movement is averaged. 1 keeps pans and removes shake; 3 or more gives a near-locked shot, with more of the edges cropped. |
| Zoom | Automatic | The zoom that hides the edges. Automatic zoom stops at 1.35. |

It works on video clips whose file is on this Mac, and takes a few seconds for every ten seconds of footage.

**What it saves:** the measured camera path, as a file in the project folder, and the settings on the clip.

**Cost and plan:** none. The measuring is done on this Mac.

> **For agents:** `clip_stabilize` (MCP; `clipId`, `strength`, `smoothing`, `zoom`) measures and applies; it reads the file, so it cannot go in a `timeline_apply_edits` batch. `clip_stabilize_adjust` (`clipId`, `strength`, `smoothing`, `zoom`, `remove`) tunes or removes it. Look at the result and the crop with `render_contact_sheet`.

## Work in HDR

An edit is in standard dynamic range (Rec. 709) unless it is switched to HDR. An HDR edit is worked and exported in Rec. 2020, 10-bit, as HLG or PQ.

**Where:** tools only. Ask: "Make this an HLG edit."

Frames Claude renders to check its work are shown in standard range, whatever the edit is.

> **For agents:** `timeline_set_settings` (MCP) with `dynamicRange`: `sdr`, `hlg` or `pq`. Export HDR with the `hevc` preset (see [Export the movie](#export-the-movie)).

## Add markers

A marker is a named point on the timeline: a beat, a note, a place to come back to. It shows as an orange bookmark; hover to read its name and note.

**Where:** tools only.

> **For agents:** `marker_add` (MCP; `time`, `name`, optional `note` and `color`) and `marker_remove` (`markerId`). No tool moves or renames a marker: remove it and add it again.

## Check the edit

Claude can look at the finished picture and test the edit for the faults an editor would catch on a watch-through. Ask for it ("check the whole cut before you say it is done"), and read what it reports in the feed. Pictures Claude looked at appear in the feed.

**Where:** tools only; the results show in **Editor › Live**.

| The check | What it reports | Tool |
|---|---|---|
| Look at one moment | The finished picture at a time, as it will export. | `render_frame` |
| Look at a stretch | Up to 24 moments on one labelled sheet. | `render_contact_sheet` |
| Look at a source before using it | A frame, a sheet of frames, a sound's levels, or a scene's text. | `source_view` |
| Quality check | An empty timeline; gaps where no picture shows; missing files; clips shorter than 6 frames; clips raised more than 6 dB; linked sound out of step with its picture; transitions with too little spare footage; and how long the shots run (count, average, median, shortest, longest). | `timeline_check` |
| Loudness | See [Mix the sound of the edit](#mix-the-sound-of-the-edit). | `audio_measure_loudness` |
| Read the timeline | Settings, tracks, clips with ids and times, transitions, markers. | `timeline_get_state`, `clip_get` |

**What it saves:** nothing. Rendered frames go to the agent and the feed only; they are not kept as files.

> **For agents:** all of these are read-only MCP tools. `render_frame` (`time`, `width` default 960) and `render_contact_sheet` (`times`, or `from`, `to`, `count` default 8, `columns`) need at least one clip on the timeline. `timeline_check` takes `flashFrames` (default 6). Before saying an edit is done: run `timeline_check` and `audio_measure_loudness`, fix what they report, and render a contact sheet of the whole piece. Do not describe a result you have not looked at.

## Export the movie

Export renders the whole timeline to one file. There is no Export button: ask Claude, for example "Export an MP4".

**Where:** tools only. The feed shows "Exported to" and the file's path when it is done.

| Preset | File | For |
|---|---|---|
| `h264` (the default) | H.264 in an MP4 | Web and sharing |
| `hevc` | HEVC in an MP4 | Smaller files; HDR |
| `prores422` | Apple ProRes 422 in a MOV | Finishing |
| `prores4444` | Apple ProRes 4444 in a MOV | Finishing with transparency |
| `audio` | M4A | The sound alone |

1. Ask for the format. If you say nothing about where, the file goes in the project's `exports` folder, named with the edit's name and the date and time.
2. Wait. A long export shows no progress; the step stays open in the feed until the file is written.
3. Read the result: the path, the length, the size in megabytes, and any warnings such as a missing file.

The frame size and frame rate are the timeline's. The whole timeline is always exported. A file already at the chosen path is replaced. An empty timeline is refused.

**What it saves:** the movie file. With the default place, inside the project folder under `exports/`.

**Cost and plan:** none. The encoding is done by this Mac.

> **For agents:** `export_movie` (MCP) takes `preset` (default `h264`) and `path` (default: the project's `exports` folder; `~` is expanded). It returns `path`, `preset`, `seconds`, `megabytes` and `warnings`. It writes a file, spends nothing, cannot be cancelled once called, and cannot go in a `timeline_apply_edits` batch. This is the only movie export an agent can make from the project. No MCP tool exports a script, a storyboard, a schedule or a budget; the only other files a tool writes out are the sound lists of `sound_report` (`06-sound.md`).

## What the Editor saves

| What | Where | Kept when you close the project? |
|---|---|---|
| The edit: settings, sources, tracks, clips, effects, transitions, markers, the Brief | One file in the project folder, `editor/edit.json`, written after every change | Yes |
| The id of the conversation with Claude | `editor/claude-session.json` in the project folder | Yes, until **New conversation** |
| Camera paths measured by stabilising | `editor/analysis/` in the project folder | Yes |
| Files you imported | `assets/editor/imports/` in the project folder | Yes |
| Pictures the agent generated | `assets/editor/generated/` in the project folder | Yes |
| Exported movies | `exports/` in the project folder, unless another place was asked for | Yes |
| Undo history (200 steps) | Memory only | No |
| The feed (600 rows) | Memory only | No |
| Effect packs, the token, the Connect to Claude settings | This Mac, outside the project | Yes, for every project |

The Editor reads the project's media and keeps its own files beside it. Editing the timeline never changes a shot, a scene or the script. The reverse is also true: nothing else in the app shows the Editor's cut. The agent's `project_*` and `sound_*` tools are a separate matter: they change the project itself, not the edit.

The layout of the project folder and the edit file is described in `12-project-file.md`.

## Known limits

**What the screen promises and does not do**

- The empty picture area says "Tell Claude what to make, or add clips from Sources." There is no way to add a clip from **Sources** by hand. Clicking a source card only selects it.
- There is no Export button, no export progress and no way to cancel an export. The export step stays open in the feed until it is done.
- **Downloadable** packs are not downloaded from anywhere. The name describes the kind of pack; you install one from a folder on this Mac.
- Settings says of **Allow Claude to edit the timeline**: "Turn it off and no agent can change an edit." For the project that is open at that moment, the Editor goes on accepting tool calls. Use **Pause agent control** to stop agents at once. After changing the switch either way, close and reopen the project for it to take full effect.
- The **Black and white** effect is described in the Tools tab as giving "control over how bright each colour becomes". It has an amount and a tint only.
- Marker colours can be chosen by the agent, but every marker is drawn orange.
- A clip's label and notes are stored and shown nowhere on the timeline.
- Mute and solo on a video track do nothing to the picture. To hide a video track it must be switched off (`track_update` with `enabled: false`).

**What is missing**

- No automatic animatic; see [Build an animatic from the storyboard](#build-an-animatic-from-the-storyboard).
- A shot's planned duration and the lines linked to a shot do not reach the Editor's sources. The agent reads them from the project instead, with `project_list` (`kind: "shot"`, `scene`) and `project_timing` (`scene`); see [Build an animatic from the storyboard](#build-an-animatic-from-the-storyboard).
- Only the take in use for each line becomes a source. A line's other kept takes do not.
- Sound attached to sound notes (ambience, effects) and Storyteller narration are not read from the project. To use such a file, import it.
- New pictures, takes and music do not appear in Sources until **Refresh from project** or `sources_rescan`.
- A source cannot be removed, and cannot be renamed in the Sources tab.
- One edit per project. There are no extra sequences, no nested or compound clips, and no grouping other than linking picture to sound.
- No freeze frame of moving footage. No tool holds a video frame or saves one as a still.
- No sound effects in the mix: no equaliser, compressor or noise removal. All effects are for the picture.
- No scopes (waveform, vectorscope) and no colour picker.
- No lower-resolution preview. The picture always plays at the timeline's full size.
- No ⌘Z. Undo and Redo are buttons.
- No markers can be moved or renamed; no export of a part of the timeline; no export queue.
- No transcription. The only words attached to a sound are the scripted line of a voiced take.

**What is not saved**

- Undo history and the feed are lost when the project closes or the app quits. The timeline itself is saved after every change.
- If the edit file cannot be read when the project opens, the Editor starts an empty edit without a warning, and the next change writes it over the unreadable file. Keep a copy of `editor/edit.json` before editing it by hand.
- Effect packs are kept on the Mac, not in the project. On a Mac without the pack, clips that use its looks or effects play without them, with no warning.
- A LUT named by an effect and not found is skipped without a warning.
- Whether the Editor's files travel with cloud sync is not confirmed.

**What behaves unexpectedly**

- `append` puts a sound after the last clip on its audio track, not under any picture.
- A title or a solid with no start time and no track named is placed at the very start of the timeline.
- A cut through a speed-ramped clip leaves two constant-speed halves; the ramp is lost.
- A picture transition does not fade the sound beneath it.
- Split screen and the ready-made camera moves replace framing and animation already on the clip. Ducking replaces volume animation already on the music.
- A decimal frame rate other than 23.976, 29.97 or 59.94 (and their doubles, 47.952 and 119.88) is rounded to a whole number: 12.5 becomes 13.
- Ranges shown in the Tools tab are enforced for effects, transitions and the primary grade. For most other tools (framing, camera moves, titles, fades) a value outside the shown range is accepted as given.
- Changing a transition afterwards (`transition_update`) is not checked the way adding one is.
- If port 47823 is taken when the project opens, the Editor listens on another port (up to 47832), and a Terminal registration made for 47823 no longer reaches it. Settings shows the address in use.
- In an HDR edit, ordinary pictures, titles and colours are meant to sit at HDR reference white; no lift is applied to them. Exporting an HDR edit with `h264` is described as giving a standard-range version; that, and the bit depth of ProRes HDR exports, are not confirmed.
- How the pitch of sped-up sound behaves is not confirmed.
- Calls from an outside agent run at once, including `picture_generate`, `project_reference_pictures`, `project_shot_pictures`, `assistant_run` and the `sound_*` tools that spend. There is no approval step and no plan check over MCP. The `project_*` tools change the open project at once in the same way, on any plan; you can take such a change back with **Edit › Undo Agent Change** in the app, and no tool does.

## See also

- `01-getting-started.md`: saving a project, which the Editor needs before it opens.
- `03-timing.md`: Playback, the automatic play-through of shots and voiced lines, and how shot and line lengths are decided.
- `05-shots-and-storyboard.md`: shot previews, storyboard pictures, generated shot videos and takes, which become the Editor's sources.
- `06-sound.md`: voicing lines, takes, music and sound notes, and the `sound_*` tools.
- `09-ai-services.md`: the picture services `picture_generate` can use, and what runs on this Mac.
- `10-assistant.md`: the in-app Assistant, which cannot edit the timeline.
- `11-agents-and-mcp.md`: every tool with all its parameters, and how the server behaves.
- `12-project-file.md`: the project folder, the edit file, and the keys the `project_*` tools read and write.
- `13-making-a-film.md`: where the Editor fits in making a film from start to finish.
