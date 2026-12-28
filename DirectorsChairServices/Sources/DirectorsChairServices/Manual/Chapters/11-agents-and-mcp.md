---
id: agents
title: "Agents: driving DirectorsChair over MCP"
summary: Connect an outside AI agent to the app's MCP server, learn its rules, and find the exact tool for each job or learn that none exists.
order: 110
---

# Agents: driving DirectorsChair over MCP

DirectorsChair has a Model Context Protocol (MCP) server built in. While a saved project is open, an AI agent on the same Mac can connect to it and work on the **project itself** (its script, shots, characters, locations, props, vision board and production plan), on the project's **sound** (voices, dialogue takes, music, sound notes) and on the project's **edit** (the Editor's timeline). This chapter is the first thing an outside agent should read: it says how to connect, what the rules are, what can and cannot be done today, and gives every tool with its parameters.

If you are an agent, read "Ground rules for agents" and the two tables "What you can do today" and "What you cannot do today" before you call anything that changes the project. Over MCP you read this manual with `manual_index`, `manual_read` and `manual_search`; this chapter's id is `agents`. An outside agent can write everything a project holds as data, with `project_put`. It cannot have the app generate the picture of a character, a location, a costume, a prop or a shot, cannot make video, and cannot create or open a project. Those jobs belong to a person or to the in-app Assistant.

## At a glance

| You want to | Section |
|---|---|
| Know what an outside agent is, and how it differs from the chat inside the app | Outside agents and the in-app Assistant |
| Connect Claude Code in Terminal, or another MCP client | Connect as a person |
| Know what to call first as an agent | Connect as an agent |
| Know how calls, results and refusals look | How calls behave |
| Know what takes effect at once, what costs money and what can be undone | Ground rules for agents |
| See which jobs have a tool | What you can do today |
| See which jobs have no tool | What you cannot do today |
| Find which section describes a tool | Tool reference |
| Look up a tool's parameters | The "Tools: …" section that the tool reference names |
| Follow a worked example | Recipes |

## Outside agents and the in-app Assistant

An **outside agent** is any program that speaks MCP and connects to the app's server: the Claude Code that the app starts for you from **Editor › Live**, a Claude Code session you run in Terminal, or another MCP client that can send the token. The **in-app Assistant** is the chat panel inside the app. They are two separate things with two separate sets of tools. No tool is in both sets.

| | Outside agent (this chapter) | In-app Assistant (`10-assistant.md`) |
|---|---|---|
| What it is | An MCP client on this Mac | The chat panel inside the app |
| Tools | The 118 MCP tools in this chapter | Its own Assistant tools |
| What it can change | Everything the project holds as data (script, shots, characters, locations, props, costumes, vision cards, production items), the project's sound, the edit and its sources, and the app-wide choice of dialogue voice service | Story, script, characters, shots, schedule, plan, budget, people, equipment, pictures, voices, video |
| What it can generate | Dialogue voices, and loose pictures in the edit's sources | Character, location, scene and vision-board pictures, voices, video |
| Approval before a change | None. A call takes effect at once | Every change and every spend is shown on a card and applied only when the person agrees |
| Plan check | None | The tools offered depend on the account's plan |
| Undo | `undo` and `redo` for the edit; `sound_file_restore` for an edited sound file. No tool undoes a change to the project | The person can undo the last applied card |
| Who pays for the agent's own thinking | The person's own Claude (or other) account | The app's online allowance |

A Claude Code session that the app starts from **Editor › Live** is allowed to use only this server's tools: writing files, running commands and using the web are switched off for it. A Claude Code session that the person starts in Terminal has whatever tools that session has, in addition to these.

## Connect as a person

You register the app's server once with your own agent. After that the agent can reach the app whenever a saved project is open.

**Where:** the app's **Settings** window, section **Connect to Claude**. You can also get there from **Editor › Live**: open the menu in the **Claude** header and choose **Connect to Claude…**.

1. Open a project that has been saved. The server runs only while a saved project is open. With an unsaved project the Editor shows **Save the project first**.
2. Open **Settings › Connect to Claude**. For Claude Code, the card at the top should read **Connected**. If it reads **Claude Code is not installed on this Mac** or **… is installed but not signed in**, follow the steps on the card and press **Check again**.
3. Under **Let agents control the Editor**, leave **Allow Claude to edit the timeline** on. It is on by default.
4. Under **Use your own Claude Code session**, press **Copy**. The command on screen shows dots in place of the token; **Copy** puts the complete command, with the real token, on the clipboard.
5. Paste it into Terminal and run it once. It has this shape:

   ```
   claude mcp add --transport http directorschair http://127.0.0.1:47823/mcp --header "Authorization: Bearer <token>"
   ```

6. Check the line under the command. It reads **Listening at http://127.0.0.1:47823/mcp** while a project is open, and **The address is confirmed when a project is open.** otherwise.

For an MCP client other than Claude Code, give it the same address and header. The usual configuration is:

```json
{"mcpServers": {"directorschair": {"type": "http", "url": "http://127.0.0.1:47823/mcp",
  "headers": {"Authorization": "Bearer <token>"}}}}
```

| Fact | Value |
|---|---|
| Server name | `directorschair`. In Claude Code the tools appear as `mcp__directorschair__<tool name>` |
| Address | `http://127.0.0.1:<port>/mcp`. The server listens on this Mac only |
| Port | 47823 |
| If the port is busy | The app tries the next nine ports, 47824 to 47832, and uses the first free one. A registration made for 47823 then no longer reaches the app: read the port under **Listening at** and register again with it (in Claude Code, `claude mcp remove directorschair` first). If all ten ports are busy the server does not start |
| Token | 64 hexadecimal characters, made once, the same for every project and every launch |
| Where the token lives | The file `~/Library/Application Support/DirectorsChair/Editor/mcp-token`, readable only by your macOS user |
| How the token is sent | The HTTP header `Authorization: Bearer <token>` on every request to `/mcp`. Anything else is answered 401 |
| Health check | `GET http://127.0.0.1:<port>/health` answers `{"ok": true, "server": "directorschair"}` and needs no token |
| Web pages | A request that carries a web `Origin` other than `http://127.0.0.1` or `http://localhost` is answered 403 |
| Switch | **Settings › Connect to Claude › Allow Claude to edit the timeline** |
| Pause | **Editor › Live**, menu in the **Claude** header, **Pause agent control**. While it is on, every tool call is refused |

Treat the token like a password. Do not paste it into a chat, a document or a bug report, and do not ask an agent to print it. If it has been exposed, quit the app, delete the token file and open the project again: a new token is made, and you run the **Copy** command again.

**What it saves:** nothing in the project. The token is kept in the file above; the switch is an app-wide setting on this Mac.

**Cost and plan:** connecting is free and has no plan check. The agent's own usage is charged to your Claude (or other) account, not by DirectorsChair. Tools that use the app's online AI services spend from your plan's allowance: see "Ground rules for agents".

> **For agents:** no tool connects, registers or reads the token; a person must do it in the app. Never print, log or repeat the token or the contents of the token file.

## Connect as an agent

The server exists only while the app is running, a saved project is open and **Allow Claude to edit the timeline** is on. It serves one project at a time: the one that is open. When the person opens another project the server restarts for that project, and every id you hold (clips, tracks, sources, lines, notes) is stale.

If the connection fails:

| What you see | What it means | What to do |
|---|---|---|
| Nothing answers at the address | The app is not running, no saved project is open, the switch is off, or the port moved | Ask the person to open a saved project and to read the address under **Settings › Connect to Claude › Listening at** |
| 401 | The token is missing or wrong | Ask the person to run the **Copy** command again. Do not ask them to tell you the token |
| Every tool call answers "Agent control of the Editor is paused by the user. Ask them to resume it in the Editor's Live tab." | The person paused you | Stop and ask |
| A project or sound tool answers "no project is open in the app" | The project was closed | Ask the person to open it |

Your first calls, in this order:

1. `manual_index`, then `manual_read` for the chapter on the part of the app you are about to work in. This chapter's id is `agents`. It is long, so read it a section at a time: `manual_read` with `{"chapter": "agents#ground-rules-for-agents"}`, and so on.
2. `project_overview`: the project's name and settings, the film's length, every sequence and scene in story order with its id and its counts of lines, actions and shots, and the names and ids of the characters, locations, props and costumes. This is "what is this project".
3. `project_check`: what is missing or would spoil pictures, sound or timing, each finding with where it is and how to fix it. Read it before you plan any work.

Then, for the part you are about to work in:

- **The project's content:** `project_list` for every item of one kind, `project_get` for one item in full, `project_timing` for how long everything lasts. The keys are those of the project file: read the section you need of `12-project-file.md` (`manual_read` with `{"chapter": "project-file#shots-and-takes"}`, and so on) before you write with `project_put`.
- **Sound:** `sound_overview`, and before any voicing `sound_voice_engine`, to see whether dialogue is voiced online (paid) or on this Mac (free).
- **The edit:** `timeline_get_state` (the edit's settings, tracks, clips, markers and its revision number), then `sources_list` (the material the edit can use). If `total` is 0, or the project has changed since the list was made, call `sources_rescan` first. Sources are read from the project only when the person first opens the Editor, when they press **Refresh from project** in **Editor › Sources**, and when you call `sources_rescan`. Call `editing_guide` once before a substantial edit, and `tools_list` when you need the effect and transition types.

To read the script as data, call `project_list` with `kind: "dialogue"`, `"action"` or `"narration"` and a `scene`, or `project_get` with `kind: "scene"` and `full: true`. To read it as one text per scene, call `sources_list` with `role: "script"` and then `source_get`.

## How calls behave

| Topic | Behaviour |
|---|---|
| Transport | JSON-RPC 2.0 over HTTP `POST` to `/mcp`. Answers are plain JSON; there is no session and no event stream. A JSON array of requests is answered as an array |
| Protocol versions | 2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05. An unknown version is answered with the newest |
| Methods | `initialize`, `ping`, `tools/list`, `tools/call`. `resources/list` and `prompts/list` answer with empty lists: the manual is reached through tools, not as resources. Anything else is "Method not found" |
| Instructions | `initialize` returns a short text in three parts: the project tools (`project_overview` first; `project_list`, `project_get`, `project_put`, `project_check`, `project_timing`, `project_save`; changes take effect at once, so ask before deleting or replacing the person's work), the manual (`manual_index`, `manual_read`, `manual_search`: read the chapter for a part of the app before you work in it), and a working method for the Editor. `editing_guide` returns the same text with the craft guide added |
| Tool list | `tools/list` returns all 118 tools with a JSON Schema each. 30 are marked read-only. Ten are marked to be loaded up front by Claude Code: `timeline_get_state`, `sources_list`, `timeline_apply_edits`, `clip_insert`, `render_frame`, `render_contact_sheet`, `timeline_check`, `undo`, `editing_guide`, `tools_list`. Claude Code finds the others, the nine `project_*` tools among them, by search |
| A result | One text block holding the result as JSON. Tools that look at something add one JPEG image |
| A refusal | One text block holding a sentence that says what to change, with `isError: true`. A refused call changes nothing |
| Units | All times are seconds. Timeline times snap to frames. Positions and sizes are fractions of the frame: x 0, y 0 is the centre and scale 1 is fitted. Colours are hex strings such as `#FFAA00` |
| Ids | Clips, tracks, markers, transitions, effects, sources, music tracks and every item of the project (sequences, scenes, lines, actions, shots, characters, locations and the rest) have ids. Read them from the tools; do not guess them. Scenes, characters and music tracks can also be named by name. The project tools accept an item's name in place of its id when exactly one item of that kind has the name, and a shot's number in place of its id |
| Who did it | Every call is shown to the person in **Editor › Live** with its arguments, result, time and picture. A client whose name contains "claude" is shown as "claude" |
| Parameter names | A parameter name the tool does not know is ignored without a message. Spell names exactly as in the reference |
| Ranges | Values inside an effect's `params` (`effect_add`, `effect_update`), inside the `params` of `transition_add`, and the values of `color_grade` are checked strictly: a value out of range, a wrong type or an unknown name is refused. For other parameters the listed range is what the tool publishes, and the app does not always enforce it: some tools refuse, some pull the value into range, some store it as given. Stay inside the listed ranges |
| Stale reads | Any timeline tool called on its own also accepts two arguments that are not in its published schema: `expectedRevision` (integer; the call is refused if the edit's revision is no longer this number) and `requestId` (string; a repeat of a call with the same value returns the first answer and does not apply the edit twice) |

## Ground rules for agents

1. **Every call takes effect at once.** There is no approval card, no confirmation and no plan check on this server. That holds for the project tools too: `project_put`, `project_move` and `project_delete` change the open project the moment they are called, on any plan, including production items that the app's own **Production** section locks below the Creator plan. The person's only controls are the switch in Settings and **Pause agent control**. You are the approval step: say what you are about to do before you do it.
2. **Ask before you spend.** Four tools can spend money through the app's online AI services. Ask the person before calling one of them in a way that spends, and tell them the estimate. The project tools spend nothing.
3. **Ask before you overwrite or delete.** Ask before you delete anything from the project (`project_delete`), replace words, descriptions or lists the person wrote (`project_put` on an item that exists), re-make takes that exist (`regenerate`), replace directions (`replace`), write over a file (`export_movie` or `sound_report` to a path that exists), remove a track, or change an app-wide setting. Read an item with `project_get` before you change or delete it, so that you can put it back.
4. **Look before you report.** Render a frame or a contact sheet after a visual change, and measure the sound. You cannot hear: say so. After a change to the project, run `project_check`, and `project_timing` when lengths matter.
5. **Write names exactly.** The project links its parts by name: a line's `character`, a shot's `characters`, a scene's `location` and `props` must be spelled as the character, location or prop is named. `project_put` does not check names and does not follow a rename; `project_check` reports the names that match nothing.

### Tools that spend money

Prices are the app's own estimates, read from the app on 2026-12-27. The server's accounting is the real one, and a quota that is used up makes the call fail.

| Tool | Spends when | Estimate | How to see the cost first | How to make it free |
|---|---|---|---|---|
| `sound_lines_voice` | Dialogue is voiced by an online service (`google` or `elevenlabs`) | About $0.30 per 1,000 characters of dialogue | `sound_voice_engine` says whether dialogue is voiced on this Mac. `sound_lines_list` with `show: "unvoiced"` gives the lines; add up their characters. `sound_line_voice_plan` says for one line which service and model will speak it and whether that is free. The result of the call reports `estimatedCost` afterwards | Voice on this Mac: see the recipe "Voice a scene on this Mac and check it" |
| `sound_lines_voice` with `direct` left at `true` | Any of the lines has no direction | One online text request per scene, also when dialogue is voiced on this Mac | `sound_lines_list` with `show: "undirected"` | Pass `direct: false`, or write the directions yourself with `sound_line_direct` |
| `sound_line_perform` | Dialogue is voiced by an online service | `count` voice calls for the line (1 to 5, default 3), each about $0.30 per 1,000 characters | As for `sound_lines_voice` | Voice on this Mac, or lower `count` |
| `sound_lines_direct` | Always. Directions are never written by the text model on this Mac, whatever is chosen in Settings | One online text request per scene. The app estimates text at $0.30 per million tokens in and $2.50 per million tokens out | Count the scenes involved. With no `scene` and no `lines` it covers the whole project | Write directions yourself with `sound_line_direct`, which is free |
| `picture_generate` | The picture is made by an online image service | About $0.04 a picture | No tool reads which image service is chosen in Settings, so `service: "default"` may or may not spend. The result reports the `service` and `model` used, afterwards | Pass `service: "device"` or `service: "comfyui"`. Both need that engine to be set up on this Mac |

Nothing else on this server spends money: the nine `project_*` tools and the three `manual_*` tools are free. `sound_voice_model_download` costs disk space (about 3.1 to 3.6 GB a model) and minutes of time. Rendering, stabilising and exporting cost computer time only.

### What can and cannot be undone

| Change | Can it be undone? |
|---|---|
| Any change to the timeline | Yes, with `undo` and `redo`. One tool call, or one `timeline_apply_edits` batch, is one step. The app keeps 200 steps in memory; they are lost when the project closes or the app quits |
| The edit's source list (`source_import`, `sources_rescan`, `picture_generate`) | No. The source list is not part of undo. The files stay in the project folder |
| An edited sound file (`sound_file_edit`) | Yes, with `sound_file_restore`, which puts back the first version. This works for WAV files. For a sound that is not a WAV file, the edit is written to a new WAV file beside it and `sound_file_restore` has no earlier version to put back |
| A change to the project (`project_put`, `project_move`) | Not by a tool. The change is recorded as one step of the app's own undo, so the person can undo it in the app with ⌘Z, unless the **Script** section was on screen when you made it: changes made then are not recorded. You can also put an item back yourself with `project_put`, if you read it with `project_get` before you changed it |
| A deleted item (`project_delete`) | Not by a tool. The person can undo it in the app, on the same condition. To put it back yourself you need the whole item as `project_get` returned it before the delete (with `full: true` for a scene or a sequence), sent again with `project_put`. Files on disk are not removed by the delete |
| A change to the project's sound (`sound_voice_set`, `sound_voices_cast`, `sound_line_direct`, `sound_lines_direct`, `sound_take_use`, `sound_line_clear_take`, the music and sound-note tools) | Not by an agent: no tool undoes it. The change goes through the app's own undo, so the person can undo it in the app, on the same condition |
| A take re-made with `sound_lines_voice` and `regenerate: true` | No. The new sound is written over the line's file |
| Answers from `sound_line_perform` that were not chosen | No. They are deleted when you choose one with `sound_take_use`, and when you call `sound_line_perform` again for the same line |
| A file written over by `export_movie` or `sound_report` | No |
| A removed voice model (`sound_voice_model_remove`) | It can be downloaded again |
| Money spent | No |

### What the tools save, and where

| Tools | What changes | Saved how |
|---|---|---|
| Timeline tools | The edit: the file `editor/edit.json` in the project folder | Saved after every change. The edit is not part of the project file |
| `project_put`, `project_move`, `project_delete` | The open project itself | The project is marked as having unsaved changes. The app's autosave then writes the project file about half a second later, when the project folder can be written. `project_save` writes it at once |
| `sound_*` tools that change something | The open project itself | As for the project tools: autosave about half a second later, or `project_save` at once |
| `sound_voice_engine_set`, `sound_voice_model_download`, `sound_voice_model_remove` | App-wide settings and files on this Mac, for every project | At once |
| `source_import`, `picture_generate`, `sound_music_add`, a sound note's `file`, voicing | Files copied or written into the project folder | At once |
| `export_movie`, `sound_report` | A file in the project's `exports` folder, or at the `path` you give | At once |

Files the tools write inside the project folder:

| Folder or file | What goes there |
|---|---|
| `editor/edit.json` | The edit |
| `assets/editor/imports/` | Files brought in with `source_import` |
| `assets/editor/generated/` | Pictures made with `picture_generate` |
| `assets/audio/dialogues/` | Voice takes, one per line, and the kept takes of each line |
| `assets/audio/soundtracks/` | Music brought in with `sound_music_add` |
| `assets/audio/sound/` | Sound files attached to sound notes |
| `exports/` | Movies from `export_movie` and lists from `sound_report` |

## What you can do today

"Tool" means an MCP tool on this server. Full parameters are in the tool reference. The project tools write the project's data with the keys of the project file (`12-project-file.md`); the kinds they accept are listed in "Tools: the project".

| Job | What an outside agent can do | Tools |
|---|---|---|
| Project | Read the whole project at a glance; find what is missing; see how long everything lasts; save | `project_overview`, `project_check`, `project_timing`, `project_save` |
| Project | Set the project's own fields: title, genre, type, director, description, logline, tagline, status, picture size, reading speed, default look | `project_put` with `kind: "project"` (`name`, `genre`, `project_type`, `director`, `description`, `overview_logline`, `overview_tagline`, `status`, `preview_resolution`, `reading_speed_wpm`, `default_film_style`) |
| Writing | Create, rename, reorder and delete sequences and scenes; move a scene to another sequence; set a scene's description, location, time of day, weather, notes and status | `project_put` (`kind: "sequence"`, `"scene"`), `project_move`, `project_delete` |
| Writing | Write, change, reorder and delete dialogue, actions, narration and scene notes; move one to another scene; attach an action to a line | `project_put` (`kind: "dialogue"`, `"action"`, `"narration"`, `"scene_note"`), `project_move`, `project_delete` |
| Writing | Read the script as data: every line, action and narration with its id and order | `project_list`, `project_get` |
| Writing | Read each scene's script as one text: description, dialogue, action and narration, in order | `sources_rescan`, then `sources_list` with `role: "script"`, then `source_get` |
| Writing | Write or clear a line's **emotion** (the direction the voice follows) | `sound_line_direct`, `sound_lines_direct`; or `project_put` with the line's `delivery` |
| Characters | Create, change and delete characters: every field, including appearance, image style, biography, traits and relationships | `project_put` (`kind: "character"`), `project_delete` |
| Characters | List characters with voice and line count; set a character's gender, age in years, voice and how the voice sounds | `sound_voices_list`, `sound_voice_set`, `sound_voices_cast` |
| Locations and props | Create, change and delete locations, with their named angles, and props; place a prop in a scene | `project_put` (`kind: "location"` with `angles`; `kind: "prop"`; a scene's `props`), `project_delete` |
| Costumes | Write a character's wardrobe and say who wears what in each scene | `project_put` on the character (`costumes`) and on the scene (`costume_assignments`) |
| Shots | Create, change, reorder, move and delete shots: description, cast, shot type, camera angle, movement, lens, aperture, duration, notes, continuity shots, location angle | `project_put` (`kind: "shot"`), `project_move`, `project_delete` |
| Shots | Link a shot to the lines and actions it covers | `project_put` on the shot (`linked_dialogue_ids`, `linked_action_ids`, `linked_narration_ids`) |
| Shots | Read shots as data: fields, cast, links, planned length, picture path | `project_list` with `kind: "shot"`, `project_get` |
| Shots | Read what each shot already has as media: its **shot preview** and storyboard picture, its generated video and the takes filmed | `sources_rescan`, `sources_list`, `source_get`, `source_view` |
| Timing | Set or clear a hand-set length on a line, an action or a narration; set a shot's planned length; set the reading speed | `project_put` (`manual_duration`, where `null` clears it; a shot's `duration`; the project's `reading_speed_wpm`) |
| Timing | Read the film's length, each scene's length, and when each line, action and shot plays | `project_timing` |
| Pictures | See the project's pictures: scene, location, shot, character and prop pictures | `sources_rescan`, `sources_list`, `source_view` |
| Pictures | Make a new still picture, with project pictures as references. It is saved as a loose file in the edit's sources, attached to nothing | `picture_generate` |
| Pictures | Bring a picture file on this Mac into the edit's sources | `source_import` |
| Pictures | Point a shot, a character, a location or a prop at a picture file that is already inside the project folder, such as one made with `picture_generate` | `project_put` (a shot's `preview_image`, a character's `base_image`, a location's `primary_image`, a prop's `thumbnail`) |
| Vision board | Create, change and delete cards and the cords between them | `project_put` (`kind: "vision_card"`, `"vision_connector"`), `project_delete` |
| Looks | Create and change the project's own looks, and choose the look of the project, a scene or a shot | `project_put` (`kind: "film_style"`; `default_film_style`; `style_override`) |
| Sound | See what is voiced, directed and missing | `sound_overview`, `sound_lines_list` |
| Sound | Cast voices; choose the voice service; download or remove a voice model for this Mac | `sound_voices_cast`, `sound_voice_set`, `sound_voice_engine`, `sound_voice_engine_set`, `sound_voice_model_download`, `sound_voice_model_remove` |
| Sound | Voice dialogue, check how a line will be voiced, perform a line or a phrase again, choose a **take** | `sound_lines_voice`, `sound_line_voice_plan`, `sound_line_perform`, `sound_takes_list`, `sound_take_use`, `sound_line_clear_take`, `sound_line_words` |
| Sound | Add, change and remove music tracks (from files on this Mac) | `sound_music_list`, `sound_music_add`, `sound_music_update`, `sound_music_remove` |
| Sound | Write sound notes into scenes and attach sound files | `sound_notes_list`, `sound_note_add`, `sound_note_update`, `sound_note_remove` |
| Sound | Measure, edit and restore a sound file | `sound_file_info`, `sound_file_edit`, `sound_file_restore` |
| Editing | Build and change the timeline: tracks, clips, titles, trims, speed, framing, moves, keyframes, effects, grades, transitions, sound levels | The timeline tools; batch them with `timeline_apply_edits` |
| Editing | Look at the result and check it | `render_frame`, `render_contact_sheet`, `timeline_check`, `audio_measure_loudness`, `playhead_set` |
| Production | Read and write schedule items, plan tasks, cast and crew members, teams, equipment and its allocations, and the lighting and effects library lists. No plan is checked | `project_list`, `project_get`, `project_put`, `project_delete` (`kind: "schedule_item"`, `"gantt_task"`, `"cast_member"`, `"crew_member"`, `"team"`, `"equipment"`, `"equipment_allocation"`, `"lighting"`, `"effect"`) |
| Production | Read and write the budget, its lines, expenses and purchase orders | `project_get` and `project_put` with `kind: "project"` (`project_budget`) |
| Manual | Read this user manual: list the chapters, read a chapter or a section, search | `manual_index`, `manual_read`, `manual_search` |
| Export | Export the edit as a movie or a sound file | `export_movie` |
| Export | Write the sound team's lists as CSV files: dialogue, voices, music, sound | `sound_report` |

## What you cannot do today

Each row was checked against the full tool list. "Assistant" names the in-app Assistant's tool where it has one: an outside agent cannot call it, but the person can ask the Assistant in the app.

| Job | What an outside agent cannot do | Tool on this server | Who can do it |
|---|---|---|---|
| Project | Create, open, close or sync a project; take or restore a snapshot | No tool exists. The server runs only while a saved project is open | A person, in the app |
| Writing | Import a screenplay | No tool exists | A person; Assistant `import_screenplay` |
| Writing | Lock scene numbers or start a revision round | No tool exists | A person, in the app |
| Characters | Detect characters from the script, analyse traits, or read a character from a photo | No tool exists. Write the fields yourself with `project_put` | A person; the Assistant for traits and biography |
| Pictures | Have the app generate a character, costume, location, location-angle, prop, scene, shot, poster or vision-board picture | No tool exists. `picture_generate` makes a loose picture from a prompt you write and the references you list. `project_put` can then store its path on a shot, a character, a location or a prop, and the app shows the picture there (read from the code, not tested). That is not the app's own generation: the words are not built from the item's fields, the references are not chosen by the app's rules, the picture is not made at the project's picture size, and the file is not put in the item's folder, so a shot's version history, a location's variations, a character's angles and costume pictures cannot be made this way | A person; the Assistant for character, location, scene and vision-board pictures |
| Pictures | Edit a picture, sketch, or place story elements in the Studio | No tool exists | A person, in the app |
| Shots | Make a **shot preview** or a storyboard picture for a shot | No tool exists | A person, in the app |
| Shots | Generate a video for a shot | No tool exists | A person; Assistant `generate_shot_video` |
| Shots | Renumber shots 1 to N in story order and move their picture folders | No tool exists. `project_put` gives a new shot the next free number, and `project_move` renumbers nothing | A person, with **Move Up** and **Move Down** in the Outline |
| Timing | Add a Timeline flag, or a lighting, SFX or support cue | No tool exists. Flags are not in the project file, and the cue lists are not a kind | A person, for flags and for lighting and SFX cues |
| Sound | Bring a recording made outside the app into the project as a line's take | No tool copies the file. `project_put` can set a line's `audio_file_path` to a sound file that is already inside the project folder | A person, in the app |
| Sound | Compose or generate music or sound effects | No tool exists. Music and sound files must already be on this Mac | Nobody in the app |
| Sound | Choose the text or picture service, pick a model, or download the text or picture model | No tool exists. Only the dialogue voice service and voice models can be set | A person, in **Settings** |
| Editing | Keep more than one timeline in a project | No tool exists. A project has one edit | Nobody |
| Editing | Freeze a frame of running video; add an audio effect; change a marker once added; export part of the timeline | No tool exists | Nobody |
| Production | Have the app fill a schedule item from its scene, run **Sync** on the Gantt tab, or check the schedule for conflicts | No tool exists. `project_put` stores a production item exactly as you write it | A person; Assistant `get_schedule_conflicts` |
| Vision board | Create a board | No tool exists: boards are not a kind. A card goes on a board that exists, through its `board_id` | A person, in the app |
| Export | Export a script, a PDF, a shot list, a storyboard, a stripboard, a character sheet, a board or the accounts | No tool exists | A person, in the app |
| Other | Read the account's plan | No tool exists. No call on this server is checked against a plan | A person, in the app |
| Other | Navigate the app or select something for the person to see | No tool exists. `playhead_set` moves the Editor's playhead only | Assistant `navigate` |
| Other | Ask the person to approve a change or a spend inside the app | No tool exists | Ask in your own conversation |
| Other | Search the web through the server | No tool exists | Use your own tools |

An agent that needs a scene, a line, a shot, a character, a location or a prop that does not exist can create it with `project_put`. An agent that needs the app's own picture of a character, a place or a shot (made from the item's fields and reference pictures, at the project's size) must stop and ask the person to make it in the app, or through the in-app Assistant for character and location pictures, and then continue.

## Tool reference

The server has 118 tools: 61 timeline tools, 15 that need the machine (looking, rendering, importing, exporting, undo), 30 `sound_*` tools, 9 `project_*` tools and 3 `manual_*` tools. They are described in the 22 sections that follow this one, each named "Tools: …". This section says how to read an entry and where each tool is.

| Section | Address for `manual_read` | Tools |
|---|---|---|
| Tools: timeline reading and settings | `agents#tools-timeline-reading-and-settings` | `timeline_get_state`, `clip_get`, `timeline_check`, `timeline_set_settings`, `playhead_set` |
| Tools: tracks and markers | `agents#tools-tracks-and-markers` | `track_add`, `track_update`, `track_remove`, `marker_add`, `marker_remove` |
| Tools: clips | `agents#tools-clips` | `clip_insert`, `clip_add_title`, `title_update`, `clip_add_solid`, `clip_add_adjustment`, `clip_split`, `clip_delete`, `range_delete`, `clip_move`, `clip_duplicate`, `clip_link`, `clip_trim`, `clip_slip`, `clip_slide` |
| Tools: speed and time | `agents#tools-speed-and-time` | `clip_set_speed`, `clip_speed_ramp`, `clip_reverse`, `clip_freeze_frame`, `clip_stabilize`, `clip_stabilize_adjust` |
| Tools: transform and motion | `agents#tools-transform-and-motion` | `transform_resize`, `transform_position`, `transform_rotate`, `transform_crop`, `transform_flip`, `transform_fit`, `transform_reset`, `motion_zoom`, `motion_pan`, `motion_tilt`, `motion_rotate`, `motion_ken_burns`, `motion_shake` |
| Tools: keyframes | `agents#tools-keyframes` | `keyframe_set`, `keyframe_remove` |
| Tools: compositing | `agents#tools-compositing` | `clip_update`, `comp_picture_in_picture`, `comp_split_screen` |
| Tools: effects and colour | `agents#tools-effects-and-colour` | `effect_add`, `effect_update`, `effect_remove`, `effects_copy`, `color_grade` |
| Tools: transitions | `agents#tools-transitions` | `transition_add`, `transition_update`, `transition_remove` |
| Tools: audio | `agents#tools-audio` | `audio_set_gain`, `audio_pan`, `audio_fade`, `audio_duck`, `audio_measure_loudness` |
| Tools: history | `agents#tools-history` | `timeline_apply_edits`, `undo`, `redo`, `history` |
| Tools: rendering and export | `agents#tools-rendering-and-export` | `render_frame`, `render_contact_sheet`, `export_movie` |
| Tools: sources and pictures | `agents#tools-sources-and-pictures` | `sources_list`, `source_get`, `source_view`, `source_import`, `sources_rescan`, `picture_generate` |
| Tools: the project | `agents#tools-the-project` | `project_overview`, `project_list`, `project_get`, `project_put`, `project_move`, `project_delete`, `project_check`, `project_timing`, `project_save` |
| Tools: sound overview and lines | `agents#tools-sound-overview-and-lines` | `sound_overview`, `sound_lines_list`, `sound_line_direct`, `sound_lines_direct`, `sound_lines_voice`, `sound_line_voice_plan` |
| Tools: voices and voice engine | `agents#tools-voices-and-voice-engine` | `sound_voices_list`, `sound_voice_set`, `sound_voices_cast`, `sound_voice_engine`, `sound_voice_engine_set`, `sound_voice_model_download`, `sound_voice_model_remove` |
| Tools: takes and performing | `agents#tools-takes-and-performing` | `sound_takes_list`, `sound_line_perform`, `sound_take_use`, `sound_line_clear_take`, `sound_line_words` |
| Tools: music | `agents#tools-music` | `sound_music_list`, `sound_music_add`, `sound_music_update`, `sound_music_remove` |
| Tools: sound notes | `agents#tools-sound-notes` | `sound_notes_list`, `sound_note_add`, `sound_note_update`, `sound_note_remove` |
| Tools: sound files | `agents#tools-sound-files` | `sound_file_info`, `sound_file_edit`, `sound_file_restore` |
| Tools: reports | `agents#tools-reports` | `sound_report` |
| Tools: guides | `agents#tools-guides` | `manual_index`, `manual_read`, `manual_search`, `editing_guide`, `tools_list` |

Each entry gives the tool's name, what it does, three flags and its parameters.

| Flag | Meaning |
|---|---|
| Read-only | `yes` for the 30 tools the server marks read-only. They change nothing |
| Changes the project | `no`; `yes (the edit)`: changes the timeline, saved in `editor/edit.json`; `yes (the project)`: changes the open project's own data; `yes (files)`: writes a file without changing the edit or the project's data; `no (app-wide)`: changes a setting or files of the app on this Mac, for every project |
| Spends money | `no`, or when and how much. See "Tools that spend money" in "Ground rules for agents" |

| Type | In JSON |
|---|---|
| `string`, `number`, `integer`, `boolean` | As named |
| `seconds` | A number, in seconds |
| `colour` | A string holding a hex colour, such as `#FFAA00` |
| `choice` | A string that is one of the listed values |
| `list` | An array |
| `object` | An object |

"Required: yes" means the published schema requires the parameter. "—" means no fixed list, no range and no default. Where the app behaves differently from what the tool publishes, a note under the table says so.

Only the timeline tools can go inside `timeline_apply_edits`. Those are the tools in the ten sections from "Tools: timeline reading and settings" to "Tools: audio", plus `sources_list`, `source_get` and `tools_list`, and without `playhead_set`, `clip_stabilize` and `audio_measure_loudness`. Every other tool is called on its own.

## Tools: timeline reading and settings

### `timeline_get_state`

Reads the edit: its name, revision number, settings, length, tracks, clips with their ids and times, transitions and markers. Call it first, and again whenever you need current ids.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `detail` | choice | no | `summary`, `full`; default `summary` | `summary` gives one line per clip; `full` gives every attribute of every clip |
| `from` | seconds | no | 0 or more | Only clips that end after this time |
| `to` | seconds | no | 0 or more | Only clips that start before this time |
| `trackId` | string | no | — | Only this track. Without it every track is returned |

The tool's published text for `trackId` says "Default: the first track of the right kind". That is not what this tool does: it returns all tracks.

### `clip_get`

Reads every attribute of one clip: timing, source range and the spare footage (handles) left, framing, effects with their ids and values, keyframes, sound, transitions.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |

### `timeline_check`

Checks the edit for what an editor would catch: an empty timeline, gaps in the picture, missing media, flash frames, sound clips raised by more than 6 dB, linked sound out of sync with its picture, and transitions without enough spare footage. It also returns shot-length statistics (count, average, median, shortest, longest). Run it before you say an edit is done.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `flashFrames` | integer | no | 1 to 48; default 6 | Clips shorter than this many frames are reported |

### `timeline_set_settings`

Sets the edit's frame size, frame rate, background colour, dynamic range, name or brief. Changing the size keeps every clip's framing, because framing is stored as fractions of the frame.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `width` | integer | no | 64 to 8192 pixels | Frame width |
| `height` | integer | no | 64 to 8192 pixels | Frame height |
| `fps` | number | no | 1 to 120 | Frame rate: 23.976, 24, 25, 29.97, 30, 50, 59.94 or 60 |
| `backgroundColor` | colour | no | — | Shown where no clip covers the frame |
| `dynamicRange` | choice | no | `sdr`, `hlg`, `pq` | `sdr` is Rec. 709. `hlg` or `pq` makes the edit Rec. 2020 HDR, worked and exported in 10 bits |
| `name` | string | no | — | The edit's name |
| `brief` | string | no | — | What this edit is for, in the person's words |

An odd width or height is made even. A frame rate that is not 23.976, 29.97, 47.952, 59.94 or 119.88 is rounded to a whole number. Changing the frame rate moves every clip onto the new frame grid.

### `playhead_set`

Moves the playhead in the Editor's preview so the person watching sees the moment you mean, and optionally starts playing from there.

Read-only: no · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `time` | seconds | yes | 0 or more | Timeline time |
| `play` | boolean | no | default `false` | Start playing |

## Tools: tracks and markers

### `track_add`

Adds a video or audio track. Video tracks stack: a higher track covers the ones below.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | yes | `video`, `audio` | The kind of track |
| `name` | string | no | default V2, A2 and so on | Track name |
| `index` | integer | no | 0 or more; default on top | Position among tracks of its kind; 0 is the bottom |

### `track_update`

Renames a track, enables or disables it, locks it against edits, mutes or solos it, or sets its volume.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `trackId` | string | yes | — | The track's id |
| `name` | string | no | — | New name |
| `enabled` | boolean | no | — | A disabled track does not render |
| `locked` | boolean | no | — | A locked track refuses edits and does not ripple |
| `muted` | boolean | no | — | Silence the track |
| `solo` | boolean | no | — | Hear only solo tracks |
| `gainDb` | number | no | -96 to 24 dB | Track volume. A value outside the range is pulled into it |

### `track_remove`

Removes a track and every clip on it. It is refused for a locked track and for the last track of its kind.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `trackId` | string | yes | — | The track's id |

### `marker_add`

Puts a named marker on the timeline: a beat, a note, a place to come back to.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `time` | seconds | yes | 0 or more | Where on the timeline |
| `name` | string | yes | — | Short label |
| `note` | string | no | — | Longer note |
| `color` | choice | no | `blue`, `red`, `green`, `yellow`, `purple`, `orange`; default `blue` | Marker colour |

The colour is stored, but `timeline_get_state` does not return it. No tool changes a marker: remove it and add it again.

### `marker_remove`

Removes a marker.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `markerId` | string | yes | — | The marker's id |

## Tools: clips

### `clip_insert`

Puts part of a source on the timeline. `append` places it after the last clip on the track. `overwrite` places it at a time and replaces what is there. `insert` places it at a time and pushes everything later down the timeline on all unlocked tracks. A video source with sound also gets a linked sound clip. A text source (a scene's script) becomes a title clip.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `sourceId` | string | yes | — | The source to use, from `sources_list` |
| `mode` | choice | no | `append`, `overwrite`, `insert`; default `append` | How the clip is placed |
| `at` | seconds | no | 0 or more | Timeline position. Needed for `overwrite` and `insert` |
| `sourceIn` | seconds | no | 0 or more; default 0 | Where in the source to start |
| `sourceOut` | seconds | no | 0 or more; default the source's end | Where in the source to stop |
| `duration` | seconds | no | 0 or more | Length on the timeline, in place of `sourceOut`. A still defaults to 4 seconds |
| `trackId` | string | no | default the first track of the right kind | The track for the clip |
| `audioTrackId` | string | no | — | The track for the linked sound |
| `withAudio` | boolean | no | default `true` | Also place the source's sound |
| `name` | string | no | default the source's name | Clip name |

The result gives `clipId`, `trackId`, `start`, `end`, the spare footage (`handles`), and `audioClipId` and `audioTrackId` when a sound clip was made. The tool's published text says the linked sound defaults to "the first audio track"; in fact, without `audioTrackId` it goes on an audio track that is free at that time, and a track is added when none is free.

### `clip_add_title`

Puts text on the timeline: a title card, a lower third, a caption or a credit. The position is the centre of the text block as a fraction of the frame (0, 0 is the centre; y 0.38 is a lower third).

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `text` | string | yes | — | The words. Use `\n` for a new line |
| `x` | number | no | -1 to 1 | Centre of the text block, across |
| `y` | number | no | -1 to 1 | Centre of the text block, down. 0.38 is a lower third |
| `fontSize` | number | no | 0.01 to 0.6 | Text height as a fraction of the frame height |
| `fontName` | string | no | — | Font family or PostScript name installed on this Mac |
| `bold` | boolean | no | — | Bold |
| `italic` | boolean | no | — | Italic |
| `color` | colour | no | — | Text colour |
| `alignment` | choice | no | `left`, `center`, `right` | Line alignment |
| `tracking` | number | no | -0.2 to 1 | Letter spacing, as a fraction of the font size |
| `lineSpacing` | number | no | 0.6 to 3 | Line height multiple |
| `maxWidth` | number | no | 0.1 to 1 | Widest the text may run before wrapping, as a fraction of the frame |
| `uppercase` | boolean | no | — | Set in capitals |
| `strokeColor` | colour | no | — | Outline colour |
| `strokeWidth` | number | no | 0 to 0.3 | Outline width, as a fraction of the font size |
| `shadowOpacity` | number | no | 0 to 1 | Drop shadow strength; 0 is none |
| `backgroundColor` | colour | no | — | Box behind the text. Empty is none |
| `backgroundPadding` | number | no | 0 to 0.2 | Space between the text and the edge of its box, as a fraction of the frame height |
| `at` | seconds | no | 0 or more | Timeline position |
| `duration` | seconds | no | 0.04 or more; default 4 | How long it shows |
| `trackId` | string | no | — | The video track for the title |

Without `trackId` the title starts at `at` (or at 0) on a video track that is free above the picture, and a track is added when none is free. With `trackId` and no `at`, it starts at the end of that track. The tool's published text says the default for `at` is "the playhead's track end"; the playhead is not used.

### `title_update`

Changes a title clip's words or style.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The title clip's id |
| `text` | string | no | — | The words. Use `\n` for a new line |
| `x` | number | no | -1 to 1 | Centre of the text block, across |
| `y` | number | no | -1 to 1 | Centre of the text block, down. 0.38 is a lower third |
| `fontSize` | number | no | 0.01 to 0.6 | Text height as a fraction of the frame height |
| `fontName` | string | no | — | Font family or PostScript name installed on this Mac |
| `bold` | boolean | no | — | Bold |
| `italic` | boolean | no | — | Italic |
| `color` | colour | no | — | Text colour |
| `alignment` | choice | no | `left`, `center`, `right` | Line alignment |
| `tracking` | number | no | -0.2 to 1 | Letter spacing, as a fraction of the font size |
| `lineSpacing` | number | no | 0.6 to 3 | Line height multiple |
| `maxWidth` | number | no | 0.1 to 1 | Widest the text may run before wrapping, as a fraction of the frame |
| `uppercase` | boolean | no | — | Set in capitals |
| `strokeColor` | colour | no | — | Outline colour |
| `strokeWidth` | number | no | 0 to 0.3 | Outline width, as a fraction of the font size |
| `shadowOpacity` | number | no | 0 to 1 | Drop shadow strength; 0 is none |
| `backgroundColor` | colour | no | — | Box behind the text. Empty is none |
| `backgroundPadding` | number | no | 0 to 0.2 | Space between the text and the edge of its box, as a fraction of the frame height |

### `clip_add_solid`

Puts a plain colour on the timeline: a black slug, a white flash, or a colour wash (lower its opacity or change its blend mode with `clip_update`).

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `color` | colour | no | default `#000000` | The colour |
| `at` | seconds | yes | 0 or more | Timeline position |
| `duration` | seconds | no | 0.04 or more; default 2 | Length |
| `trackId` | string | no | — | The video track. Without it, a video track that is free above the picture is used |

### `clip_add_adjustment`

Puts an adjustment layer on a video track. Effects added to it apply to everything beneath it for its length. Use it for a grade or a look across many clips.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `at` | seconds | yes | 0 or more | Timeline position |
| `duration` | seconds | yes | 0.04 or more | Length |
| `trackId` | string | no | — | The video track. Without it, a video track that is free above the picture is used |

### `clip_split`

Cuts clips in two at a time (the blade). With `clipId` it cuts that clip and its linked sound. Without it, it cuts every clip under that time on unlocked tracks. It returns the ids of both halves. The cut must fall inside a clip, not on its edge.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `at` | seconds | yes | 0 or more | Timeline time to cut at |
| `clipId` | string | no | — | Cut only this clip and what is linked to it |
| `trackId` | string | no | — | Cut only on this track |

### `clip_delete`

Removes clips. With `ripple` false it leaves a gap (a lift). With `ripple` true it closes the gap by pulling later clips earlier (an extract). Linked sound goes with its picture.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipIds` | list | yes | — | Ids of the clips to remove |
| `ripple` | boolean | no | default `false` | Close the gap |
| `keepLinked` | boolean | no | default `false` | Leave linked clips in place |

### `range_delete`

Removes everything between two times on unlocked tracks, cutting clips at the edges.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `from` | seconds | yes | 0 or more | Start of the range |
| `to` | seconds | yes | 0 or more; after `from` | End of the range |
| `ripple` | boolean | no | default `true` | Close the gap |
| `trackIds` | list | no | default all unlocked tracks | Only these tracks |

### `clip_move`

Moves a clip to another time or track. Linked clips move with it. It is refused if the clip would land on another clip, unless `overwrite` is true.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `to` | seconds | no | 0 or more | New start time |
| `trackId` | string | no | — | New track, of the same kind |
| `overwrite` | boolean | no | default `false` | Replace whatever is at the destination |

### `clip_duplicate`

Copies a clip, with its effects and keyframes, to another time or track.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `at` | seconds | no | 0 or more; default right after the original | Where the copy starts |
| `trackId` | string | no | default the same track | Track for the copy |
| `overwrite` | boolean | no | default `false` | Replace whatever is there |

### `clip_link`

Links clips so that they move and trim together (a picture and its sound), or unlinks them. Linking needs at least two clips.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipIds` | list | yes | — | Ids of the clips |
| `linked` | boolean | no | default `true` | `true` links, `false` unlinks |

### `clip_trim`

Moves a clip's start or end. `normal` leaves a gap or uses the free space. `ripple` makes later clips follow, so no gap opens. `roll` moves the cut: the neighbour gives or takes the frames, so nothing else shifts. It returns the spare footage (handles) left on each side. Give `delta` or `to`.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `edge` | choice | yes | `start`, `end` | Which end to move |
| `delta` | seconds | no | — | Move the edge by this much; negative is earlier |
| `to` | seconds | no | 0 or more | Or move the edge to this timeline time |
| `mode` | choice | no | `normal`, `ripple`, `roll`; default `normal` | How the neighbours behave |

### `clip_slip`

Changes which part of the source a clip shows, without moving or resizing it on the timeline. A positive `delta` shows later footage.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `delta` | seconds | yes | — | How far to slip the source |

### `clip_slide`

Moves a clip earlier or later between its neighbours. The neighbours lengthen and shorten to make room, so the edit's length does not change.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `delta` | seconds | yes | — | How far to slide; negative is earlier |

## Tools: speed and time

### `clip_set_speed`

Plays a clip faster or slower: 0.5 is half speed, 2 is double. The clip's length changes. Linked sound changes with it.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `speed` | number | yes | 0.05 to 20 | Playback rate |
| `ripple` | boolean | no | default `true` | Later clips follow the new length |

### `clip_speed_ramp`

Changes a clip's speed over time: a ramp into slow motion, a speed-up, a whip. The clip keeps its place and length on the timeline; how much source it plays changes. Linked sound follows.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `points` | list | yes | Two or more points, or an empty list | Each point is an object `{time, speed, interpolation}`. `time` is seconds from the clip's start. `speed` is 0.05 to 20; 1 is normal. `interpolation` is `linear`, `hold`, `easeIn`, `easeOut` or `easeInOut` (the default). An empty list removes the ramp |

### `clip_reverse`

Plays a clip backwards, picture and linked sound. The clip shows the same stretch of source, last frame first. The first render after reversing takes a moment while a reversed copy is made.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `reversed` | boolean | no | — | `true` is backwards, `false` is forwards. Leave it out to switch |

### `clip_freeze_frame`

Sets how long a still, a title, a colour or an adjustment clip lasts. Despite its name it does not freeze a frame of video: it is refused for running footage.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `duration` | seconds | yes | 0.04 or more | New length |
| `ripple` | boolean | no | default `true` | Later clips follow |

### `clip_stabilize`

Steadies a shaky video clip. It reads the clip's frames once to measure the camera's path, removes the shake, keeps the intended move, and zooms in slightly to hide the edges. It takes a few seconds for every ten seconds of footage. Look at the result with `render_contact_sheet`. It cannot go inside `timeline_apply_edits`.

Read-only: no · Changes the project: yes (the edit; it also writes a camera-path file in the project folder) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `strength` | number | no | 0 to 1; default 1 | 0 is untouched, 1 is fully steadied |
| `smoothing` | seconds | no | 0.1 to 5; default 1 | How long a stretch of movement is averaged. 1 keeps pans and removes shake; 3 or more gives a nearly locked shot |
| `zoom` | number | no | 0 to 2; default 0 | Zoom that hides the moving edges, for example 1.08. 0 is automatic |

### `clip_stabilize_adjust`

Tunes or removes the steadying that `clip_stabilize` added. More smoothing is steadier and crops more of the edges. It is refused for a clip that `clip_stabilize` has not analysed.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `strength` | number | no | 0 to 1 | 0 is untouched, 1 is fully steadied |
| `smoothing` | seconds | no | 0.1 to 5 | How long a stretch of movement is averaged |
| `zoom` | number | no | 0 to 2 | Zoom that hides the moving edges, for example 1.08. 0 is automatic |
| `remove` | boolean | no | — | Take the stabilisation off |

## Tools: transform and motion

The transform tools set a clip's framing once. The motion tools write keyframes so that the framing changes over the clip. In the motion tools, `start` and `end` are measured from the clip's start, and `end` must be after `start`.

### `transform_resize`

Scales a clip. 1 is fitted to the frame, 2 is twice as large, 0.5 is half. Give at least one of the three values.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `scale` | number | no | 0.01 to 20 | Overall size |
| `scaleX` | number | no | 0.01 to 20 | Extra horizontal stretch |
| `scaleY` | number | no | 0.01 to 20 | Extra vertical stretch |

### `transform_position`

Moves a clip in the frame. `x` and `y` are fractions of the frame from the centre: x 0.25 is a quarter-frame right, y -0.25 is a quarter-frame up. Give `x`, `y` or both.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `x` | number | no | -4 to 4 | Horizontal offset |
| `y` | number | no | -4 to 4 | Vertical offset |

### `transform_rotate`

Rotates a clip around its anchor point. Positive is clockwise.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `degrees` | number | yes | -3600 to 3600 degrees | Angle |
| `anchorX` | number | no | 0 to 1 | Anchor across the clip; 0 is the left edge, 1 the right |
| `anchorY` | number | no | 0 to 1 | Anchor down the clip; 0 is the top, 1 the bottom |

### `transform_crop`

Trims the edges of a clip's picture. Each value is the fraction of that side to remove. A crop that would remove the whole picture is refused.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `left` | number | no | 0 to 0.95 | From the left |
| `top` | number | no | 0 to 0.95 | From the top |
| `right` | number | no | 0 to 0.95 | From the right |
| `bottom` | number | no | 0 to 0.95 | From the bottom |

### `transform_flip`

Mirrors a clip left to right or top to bottom.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `horizontal` | boolean | no | — | `true` mirrors left to right; `false` puts it back |
| `vertical` | boolean | no | — | `true` mirrors top to bottom; `false` puts it back |

### `transform_fit`

Sets how a clip whose shape differs from the frame is placed.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `mode` | choice | yes | `fit`, `fill`, `stretch`, `none` | `fit`: all of it visible, with bars. `fill`: the frame covered, edges cropped. `stretch`: distorted to fit. `none`: original pixel size |

### `transform_reset`

Puts a clip back to its fitted, centred, unrotated, uncropped state and removes its framing keyframes.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |

### `motion_zoom`

Animates a zoom in or out across a clip. `focusX` and `focusY` keep one point of the picture steady, like zooming toward a face.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `from` | number | no | 0.01 to 20; published default 1 | Scale at the start |
| `to` | number | yes | 0.01 to 20 | Scale at the end |
| `focusX` | number | no | -0.5 to 0.5; default 0 | Point to zoom toward, across, as a fraction of the picture from its centre |
| `focusY` | number | no | -0.5 to 0.5; default 0 | Point to zoom toward, down |
| `start` | seconds | no | 0 or more; default the clip's start | When the move begins |
| `end` | seconds | no | 0 or more; default the clip's end | When the move ends |
| `ease` | choice | no | `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`; default `easeInOut` | How the move accelerates |

The tool publishes 1 as the default for `from`. In fact, when `from` is left out the move starts from the clip's present scale.

### `motion_pan`

Animates a sideways move across a clip. The values are horizontal offsets as fractions of the frame. Scale the clip above 1 first so that its edges stay out of frame.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `from` | number | yes | -4 to 4 | Horizontal offset at the start |
| `to` | number | yes | -4 to 4 | Horizontal offset at the end |
| `start` | seconds | no | 0 or more; default the clip's start | When the move begins |
| `end` | seconds | no | 0 or more; default the clip's end | When the move ends |
| `ease` | choice | no | `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`; default `easeInOut` | How the move accelerates |

### `motion_tilt`

Animates an up-or-down move across a clip. The values are vertical offsets as fractions of the frame; positive is down.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `from` | number | yes | -4 to 4 | Vertical offset at the start |
| `to` | number | yes | -4 to 4 | Vertical offset at the end |
| `start` | seconds | no | 0 or more; default the clip's start | When the move begins |
| `end` | seconds | no | 0 or more; default the clip's end | When the move ends |
| `ease` | choice | no | `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`; default `easeInOut` | How the move accelerates |

### `motion_rotate`

Animates a rotation (a roll) across a clip.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `from` | number | no | degrees; published default 0 | Angle at the start |
| `to` | number | yes | degrees | Angle at the end |
| `start` | seconds | no | 0 or more; default the clip's start | When the move begins |
| `end` | seconds | no | 0 or more; default the clip's end | When the move ends |
| `ease` | choice | no | `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`; default `easeInOut` | How the move accelerates |

The tool publishes 0 as the default for `from`. In fact, when `from` is left out the move starts from the clip's present angle.

### `motion_ken_burns`

Animates scale and position together from one framing to another: the documentary move across a still, or a slow push on a shot.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `fromScale` | number | no | 0.01 to 20; default 1 | Scale at the start |
| `toScale` | number | no | 0.01 to 20; default 1.2 | Scale at the end |
| `fromX` | number | no | -4 to 4; default 0 | Horizontal offset at the start |
| `fromY` | number | no | -4 to 4; default 0 | Vertical offset at the start |
| `toX` | number | no | -4 to 4; default 0 | Horizontal offset at the end |
| `toY` | number | no | -4 to 4; default 0 | Vertical offset at the end |
| `start` | seconds | no | 0 or more; default the clip's start | When the move begins |
| `end` | seconds | no | 0 or more; default the clip's end | When the move ends |
| `ease` | choice | no | `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`; default `easeInOut` | How the move accelerates |

### `motion_shake`

Adds a handheld wobble to a clip with position keyframes. Scale the clip to about 1.05 first so that its edges stay hidden.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `amount` | number | no | 0.0005 to 0.1; default 0.006 | How far it moves, as a fraction of the frame |
| `frequency` | number | no | 0.5 to 30; default 6 | Moves per second |
| `seed` | integer | no | default 1 | Change it for a different wobble |

## Tools: keyframes

### `keyframe_set`

Animates a numeric property of a clip by setting its value at a time. A keyframe already at that time is replaced.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `property` | string | yes | See the list below | Property path |
| `time` | seconds | yes | 0 or more | Time from the clip's start |
| `value` | number | yes | — | Value at that time |
| `interpolation` | choice | no | `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`; default `linear` | How the value travels to the next keyframe |
| `bezier` | list | no | Four numbers | For `bezier`: the control points `[x1, y1, x2, y2]`. Needed when `interpolation` is `bezier` |

Properties: `transform.x`, `transform.y`, `transform.scale`, `transform.scaleX`, `transform.scaleY`, `transform.rotation`, `transform.anchorX`, `transform.anchorY`, `transform.cropLeft`, `transform.cropTop`, `transform.cropRight`, `transform.cropBottom`, `opacity`, `gainDb`, `pan`, `title.fontSize`, `title.tracking`, and `effect.<effectId>.<param>` for any numeric parameter of an effect on the clip.

### `keyframe_remove`

Removes one keyframe (give its time), all keyframes of a property (give the property only), or every keyframe on the clip (give neither).

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `property` | string | no | — | Property path. Leave it out to clear every property |
| `time` | seconds | no | 0 or more | Time of the keyframe to remove. Leave it out to remove all of the property's keyframes |

## Tools: compositing

### `clip_update`

Sets a clip's basic attributes: name, enabled, opacity, blend mode, label, notes, and the colour of a solid clip. `properties` sets any numeric property by path.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `name` | string | no | — | Clip name |
| `enabled` | boolean | no | — | A disabled clip does not render |
| `opacity` | number | no | 0 to 1 | 0 is invisible, 1 is solid |
| `blendMode` | choice | no | `normal`, `multiply`, `screen`, `overlay`, `softLight`, `hardLight`, `darken`, `lighten`, `colorDodge`, `colorBurn`, `difference`, `exclusion`, `add`, `hue`, `saturation`, `color`, `luminosity` | How the clip mixes with what is beneath |
| `color` | colour | no | — | Colour of a solid clip |
| `label` | string | no | — | A colour label or tag |
| `notes` | string | no | — | Notes for people |
| `properties` | object | no | — | Numeric properties by path, for example `{"transform.scale": 1.2}`. The paths are the ones listed under `keyframe_set` |

### `comp_picture_in_picture`

Shrinks a clip into a corner of the frame, over whatever is on the tracks beneath.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `corner` | choice | no | `topLeft`, `topRight`, `bottomLeft`, `bottomRight`, `center`; default `bottomRight` | Which corner |
| `size` | number | no | 0.05 to 1; default 0.3 | Size as a fraction of the frame |
| `margin` | number | no | 0 to 0.4; default 0.04 | Gap from the frame edge, as a fraction of the frame |

### `comp_split_screen`

Arranges two to four overlapping clips, on different video tracks, side by side or in a grid.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipIds` | list | yes | Two to four ids | The clips, in reading order |
| `layout` | choice | no | `sideBySide`, `stacked`, `grid`; default `sideBySide` | Arrangement |
| `gap` | number | no | 0 to 0.1; default 0 | Gap between panels, as a fraction of the frame |

## Tools: effects and colour

### `effect_add`

Adds an effect to a clip's stack. Effects apply in order. It returns the effect's id, which `effect_update` and effect keyframes need. A type that is a preset adds each of the preset's effects.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `type` | string | yes | An effect type from `tools_list`, such as `color.grade` | Effect type id |
| `params` | object | no | — | Parameter values. Parameters left out take their defaults. Checked strictly against the type's parameters |
| `index` | integer | no | 0 or more; default last | Position in the stack; 0 is first |

### `effect_update`

Changes an effect's parameters, switches it on or off, or moves it in the stack.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `effectId` | string | yes | — | The effect's id |
| `params` | object | no | — | Parameter values to change |
| `enabled` | boolean | no | — | Switch the effect on or off |
| `index` | integer | no | 0 or more | New position in the stack |

### `effect_remove`

Removes one effect from a clip, or all of them when `effectId` is left out.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `effectId` | string | no | — | The effect's id. Leave it out to remove all |

### `effects_copy`

Copies one clip's effect stack, and optionally its framing, onto other clips. Use it to match a grade across a scene.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `fromClipId` | string | yes | — | Clip to copy from |
| `toClipIds` | list | yes | — | Clips to copy onto |
| `replace` | boolean | no | default `true` | Replace their existing effects |
| `includeTransform` | boolean | no | default `false` | Also copy framing |

### `color_grade`

Sets a clip's primary colour correction in one call. It creates or updates the clip's `color.grade` effect. Values left out stay as they are. Give at least one value.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `exposure` | number | no | -5 to 5 stops; default 0 | Brighten or darken in stops |
| `contrast` | number | no | 0 to 3; default 1 | 1 is unchanged |
| `saturation` | number | no | 0 to 3; default 1 | 1 is unchanged, 0 is black and white |
| `brightness` | number | no | -1 to 1; default 0 | Lift or lower everything |
| `temperature` | number | no | -100 to 100; default 0 | Warmer (positive) or cooler (negative) |
| `tint` | number | no | -100 to 100; default 0 | Magenta (positive) or green (negative) |
| `highlights` | number | no | -1 to 1; default 0 | Recover (negative) or lift (positive) the bright areas |
| `shadows` | number | no | -1 to 1; default 0 | Open (positive) or deepen (negative) the dark areas |
| `vibrance` | number | no | -1 to 1; default 0 | Boost muted colours without oversaturating skin |
| `gamma` | number | no | 0.1 to 4; default 1 | Midtone brightness; 1 is unchanged |
| `hue` | number | no | -180 to 180 degrees; default 0 | Rotate all colours |

### Effect types for `effect_add`

The 26 built-in types. Installed plug-ins add more: `tools_list` is the live list. Each parameter is shown as name (range; default).

| Type id | What it does | Parameters |
|---|---|---|
| `color.grade` | Primary grade | The eleven values of `color_grade` |
| `color.cdl` | ASC CDL: slope, offset and power per channel, then saturation | `slopeR`, `slopeG`, `slopeB` (0 to 4; 1). `offsetR`, `offsetG`, `offsetB` (-1 to 1; 0). `powerR`, `powerG`, `powerB` (0.1 to 4; 1). `saturation` (0 to 4; 1) |
| `color.liftGammaGain` | Colour wheels for shadows, midtones and highlights | `liftR`, `liftG`, `liftB` (-1 to 1; 0). `gammaR`, `gammaG`, `gammaB` (0.2 to 4; 1). `gainR`, `gainG`, `gainB` (0 to 4; 1) |
| `color.curves` | Tone curve through five points from black to white | `p0` (0 to 1; 0), `p1` (0 to 1; 0.25), `p2` (0 to 1; 0.5), `p3` (0 to 1; 0.75), `p4` (0 to 1; 1) |
| `color.lut` | Applies a .cube look-up table | `lut` (string, required: an installed LUT's name or a path to a .cube file). `intensity` (0 to 1; 1) |
| `color.blackAndWhite` | Removes colour | `amount` (0 to 1; 1). `tint` (colour; empty) |
| `color.invert` | Turns the picture into its negative | None |
| `color.tint` | Pushes the picture toward one colour | `color` (colour; `#FF8800`). `amount` (0 to 1; 0.3) |
| `color.duotone` | Maps shadows to one colour and highlights to another | `shadowColor` (colour; `#0B1F3A`). `highlightColor` (colour; `#FFD9A0`) |
| `color.posterize` | Reduces the picture to a few flat tones | `levels` (2 to 30; 6) |
| `blur.gaussian` | Blur | `radius` (0 to 0.3; 0.01), a fraction of the frame height |
| `blur.motion` | Motion blur along a direction | `radius` (0 to 0.3; 0.02). `angle` (-180 to 180 degrees; 0) |
| `blur.zoom` | Blur streaking outward from a point | `amount` (0 to 0.3; 0.02). `centerX`, `centerY` (-0.5 to 0.5; 0) |
| `blur.sharpen` | Sharpen | `amount` (0 to 2; 0.4). `radius` (0.0002 to 0.02; 0.002) |
| `blur.noiseReduction` | Reduces grain and noise | `amount` (0 to 0.1; 0.02). `sharpness` (0 to 2; 0.4) |
| `stylize.vignette` | Darkens the corners | `intensity` (-1 to 2; 0.6). `radius` (0 to 3; 1) |
| `stylize.grain` | Film grain | `amount` (0 to 1; 0.12). `size` (0.5 to 6; 1) |
| `stylize.glow` | Blooms the bright areas | `intensity` (0 to 2; 0.5). `radius` (0 to 0.2; 0.02) |
| `stylize.letterbox` | Cinema bars | `aspect` (0.3 to 4; 2.39). `color` (colour; `#000000`) |
| `stylize.pixellate` | Turns the picture into blocks | `size` (0.002 to 0.3; 0.03) |
| `stylize.chromaticAberration` | Lens fringing | `amount` (0 to 0.05; 0.004) |
| `stylize.dropShadow` | Shadow behind a clip that does not fill the frame | `opacity` (0 to 1; 0.5). `radius` (0 to 0.1; 0.01). `offsetX`, `offsetY` (-0.2 to 0.2; 0.005) |
| `stylize.roundedCorners` | Rounds a clip's corners | `radius` (0 to 0.5; 0.05) |
| `key.chroma` | Makes a colour transparent (green or blue screen) | `color` (colour; `#00FF00`). `tolerance` (0.01 to 0.6; 0.18). `softness` (0 to 0.4; 0.08). `spill` (0 to 1; 0.5) |
| `key.luma` | Makes dark or bright areas transparent | `threshold` (0 to 1; 0.2). `softness` (0 to 1; 0.1). `invert` (boolean; `false`) |
| `mask.shape` | Shows the clip only inside an oval or a rectangle | `shape` (`ellipse` or `rectangle`; `ellipse`). `x`, `y` (-1 to 1; 0). `width`, `height` (0.01 to 2; 0.6). `feather` (0 to 0.5; 0.05). `invert` (boolean; `false`) |

## Tools: transitions

### `transition_add`

Adds a transition at a clip's start or end. If another clip touches that edge, the transition blends the two and needs spare footage (handles) on both: unused source after the outgoing clip's out point and before the incoming clip's in point. Otherwise it fades the clip in from nothing or out to nothing. On an audio track the type is always `crossfade`, whatever you pass.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `edge` | choice | no | `start`, `end`; default `end` | Which end of the clip |
| `type` | string | no | A transition type from `tools_list`; default `dissolve` | Transition type id |
| `duration` | seconds | no | 0.04 to 10; default 0.5 | Length of the transition |
| `params` | object | no | — | The type's parameters. Checked strictly |

### `transition_update`

Changes a transition's type, length or parameters.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `transitionId` | string | yes | — | The transition's id |
| `type` | string | no | — | New type id |
| `duration` | seconds | no | 0.04 to 10 | New length |
| `params` | object | no | — | The type's parameters |

### `transition_remove`

Removes a transition, leaving a plain cut.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `transitionId` | string | yes | — | The transition's id |

### Transition types for `transition_add`

The 18 built-in types. `tools_list` with `kind: "transition"` is the live list.

| Type id | What it does | Parameters |
|---|---|---|
| `dissolve` | One shot melts into the next | None |
| `dipToBlack` | Fades out to black, then in | None |
| `dipToWhite` | Fades out to white, then in | None |
| `dipToColor` | Fades through a colour | `color` (colour; `#000000`) |
| `wipeLeft` | The new shot wipes in from the right edge toward the left | `softness` (0 to 0.5; 0.05) |
| `wipeRight` | The new shot wipes in from the left edge toward the right | `softness` (0 to 0.5; 0.05) |
| `wipeUp` | The new shot wipes in from the bottom | `softness` (0 to 0.5; 0.05) |
| `wipeDown` | The new shot wipes in from the top | `softness` (0 to 0.5; 0.05) |
| `pushLeft` | The new shot pushes the old one off to the left | None |
| `pushRight` | The new shot pushes the old one off to the right | None |
| `pushUp` | The new shot pushes the old one off the top | None |
| `pushDown` | The new shot pushes the old one off the bottom | None |
| `slideLeft` | The new shot slides over the old one from the right | None |
| `zoom` | Punches into the old shot and out of the new one | None |
| `blur` | Blurs the old shot away and the new one in | None |
| `iris` | The new shot opens from a circle in the middle | `softness` (0 to 0.5; 0.05) |
| `flash` | A quick burst of white across the cut | None |
| `crossfade` | Sound only: one sound fades out as the next fades in | None |

## Tools: audio

These tools work on sound inside the edit. The project's own sound (voices, music tracks, sound notes) has its own tools, in the sections from "Tools: sound overview and lines" on.

### `audio_set_gain`

Sets the volume of a clip in decibels. 0 is unchanged, -6 is half as loud, -96 is silent.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `gainDb` | number | yes | -96 to 24 dB | Volume |
| `muted` | boolean | no | — | Silence the clip |

### `audio_pan`

Places a clip's sound between the left and right speakers. To move a sound over time, keyframe the property `pan` with `keyframe_set`.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `pan` | number | yes | -1 to 1 | -1 is left, 0 is centre, 1 is right |

### `audio_fade`

Fades a clip's sound in at its start and out at its end. Give `fadeIn`, `fadeOut` or both.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `clipId` | string | yes | — | The clip's id |
| `fadeIn` | seconds | no | 0 to 60 | Fade-in length |
| `fadeOut` | seconds | no | 0 to 60 | Fade-out length |

### `audio_duck`

Lowers a music track wherever clips on a voice track play, with smooth ramps down and back up. It writes ordinary volume keyframes on the music clips, so the result can be read and adjusted. Volume keyframes already on those music clips are replaced. The two tracks must be different.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `musicTrackId` | string | yes | — | Track to lower |
| `voiceTrackId` | string | yes | — | Track whose clips trigger the ducking |
| `amountDb` | number | no | -60 to 0 dB; default -12 | How much to lower the music |
| `attack` | seconds | no | 0 to 5; default 0.3 | Ramp-down time before a voice clip |
| `release` | seconds | no | 0 to 10; default 0.6 | Ramp-up time after a voice clip |

### `audio_measure_loudness`

Measures the finished mix the way delivery specifications do: integrated loudness in LUFS (ITU-R BS.1770) and peak level. Web video usually targets about -14 LUFS, broadcast -23 (EBU) or -24 (ATSC); peaks should stay below -1 dBFS. The result gives `integratedLUFS`, `peakDBFS`, `seconds`, how far the mix is from -14 and from -23, and `clipping`; or `silent` when there is no sound. It cannot go inside `timeline_apply_edits`.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

## Tools: history

### `timeline_apply_edits`

Applies a list of timeline edits as one step: all succeed or none are kept, the preview updates once, and one `undo` reverses the lot. Prefer it for any change that takes more than one tool. Ids created by an earlier edit in the list are known only after the call returns, so build in stages when a later edit needs a new id. Only timeline tools can be listed: any other tool is refused with "which is not a timeline edit".

Read-only: no · Changes the project: yes (the edit) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `edits` | list | yes | At least one edit | The edits, in order. Each is an object `{"tool": name, "args": {...}}` with a timeline tool's name and its arguments |
| `label` | string | no | — | What this step does, in a few words, for the undo list and the Live tab |

### `undo`

Undoes the last change to the timeline: one tool call or one batch. It is refused when there is nothing to undo.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

No parameters.

### `redo`

Redoes the change that was last undone. It is refused when there is nothing to redo.

Read-only: no · Changes the project: yes (the edit) · Spends money: no

No parameters.

### `history`

Lists recent changes to the timeline: what was done, by whom, at which revision, with which tools.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `limit` | integer | no | 1 to 200; default 20 | How many, newest first |

## Tools: rendering and export

### `render_frame`

Renders the finished timeline picture at a time and returns it as an image, as it will export. Use it to check framing, grades, titles and transitions after you change them. It is refused for an empty timeline. The image is returned to you and shown in the Live tab; it is not saved as a file.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `time` | seconds | yes | 0 or more | Timeline time |
| `width` | integer | no | 160 to 1920 pixels; default 960 | Image width |

### `render_contact_sheet`

Renders several timeline moments into one labelled image, to review a sequence at a glance. Give explicit `times`, or a range and a `count` for evenly spaced frames. A sheet holds at most 24 frames.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `times` | list | no | At most 24 numbers | Timeline times in seconds |
| `from` | seconds | no | 0 or more; default 0 | Start of the range |
| `to` | seconds | no | 0 or more; default the end of the timeline | End of the range |
| `count` | integer | no | 1 to 24; default 8 | How many frames across the range |
| `columns` | integer | no | 1 to 8; default 4 | Frames per row |

### `export_movie`

Renders the whole timeline to a movie file, at the edit's frame size and frame rate. The result gives the path, the preset, the length in seconds, the size in megabytes and any warnings. A file already at the path is replaced. An empty timeline is refused. The call returns only when the export is finished: there is no progress report and no way to cancel it.

Read-only: no · Changes the project: yes (files) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `preset` | choice | no | `h264`, `hevc`, `prores422`, `prores4444`, `audio`; default `h264` | `h264`: MP4 for web and sharing. `hevc`: a smaller MP4. `prores422`: MOV for finishing. `prores4444`: MOV with transparency. `audio`: M4A, sound only |
| `path` | string | no | default the project's `exports` folder | Where to write it. `~` is expanded. The default name is the edit's name followed by the date and time |

## Tools: sources and pictures

A source is a piece of material the edit can use: a video, a sound, a picture or a text. Sources come from the project (`sources_rescan`), from files (`source_import`) and from `picture_generate`.

| Role | What it holds |
|---|---|
| `footage` | Takes filmed for a shot. Context: scene, shot, take, rating, notes, camera clip name |
| `generated` | A shot's generated video; pictures made with `picture_generate` |
| `still` | Scene overview and scene storyboard pictures, location pictures, each shot's **shot preview**, storyboard picture and video keyframes |
| `reference` | Character and prop pictures from Story Design |
| `voice` | The voice take in use for a dialogue line, with the line's words as its text. Context: scene, character |
| `music` | The project's music tracks |
| `sfx` | Sound effects brought in with `source_import` |
| `script` | One text per scene: its description, then dialogue, action and narration in order |

### `sources_list`

Lists the media and text the edit can use. Each source has an id for `clip_insert`. The result gives `total`, the `sources` on this page, and `nextOffset` when there are more.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | no | `video`, `audio`, `image`, `text` | Only this kind |
| `role` | string | no | `footage`, `generated`, `still`, `music`, `sfx`, `voice`, `script`, `reference` | Only this role |
| `search` | string | no | — | Words to find in the name, role, context or text. Every word must match |
| `limit` | integer | no | 1 to 300; default 60 | How many to return |
| `offset` | integer | no | 0 or more; default 0 | Skip this many |

### `source_get`

Reads one source in full: file path, length, size, frame rate, story context (scene, shot, take, rating), its whole text, and the clips that use it.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `sourceId` | string | yes | — | The source's id |

### `source_view`

Looks at source material before you use it. For a video it returns one frame at a time, or several evenly spaced frames as a contact sheet. For a picture it returns the picture. For a sound it returns the peak level in 40 equal slices from start to end. For a text it returns the text.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `sourceId` | string | yes | — | The source's id |
| `time` | seconds | no | 0 or more; default the middle | Time in a video source for a single frame |
| `count` | integer | no | 2 to 24 | In place of one frame, this many evenly spaced frames |

### `source_import`

Adds a video, sound or picture file on this Mac to the edit's sources. A file outside the project folder is copied into `assets/editor/imports/`, so the project stays complete in itself.

Read-only: no · Changes the project: yes (the edit's sources, and files) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `path` | string | yes | — | Absolute path of the file. `~` is expanded |
| `role` | choice | no | `footage`, `generated`, `still`, `music`, `sfx`, `voice`, `reference` | What it is for |
| `name` | string | no | default the file's name | A name for the source |
| `copy` | boolean | no | default `true` | Copy the file into the project |

### `sources_rescan`

Reads the open project again and adds anything new to the sources: takes, generated shots, stills, voice takes, music, the script, and the Story Design pictures of characters and props. Existing sources keep their ids. The result gives `total`, `added` and a count for each role. Call it after voicing lines or adding music, so that the new sounds can be cut in.

Read-only: no · Changes the project: yes (the edit's sources) · Spends money: no

No parameters.

### `picture_generate`

Makes a new still picture from a description, optionally with project pictures as references so that the same people, places and things appear in it. The picture is saved as a PNG in `assets/editor/generated/`, added to the sources with the role `generated`, and returned for you to look at. It is a loose picture: it is not attached to a shot, a scene, a character, a location or a prop. The result's `source` carries the file's `path`; `project_put` can store that path on an item (see "Pictures" in "What you cannot do today" for what that does and does not give you). A picture can take a minute or more. If the person has switched on the review of picture prompts in **Settings**, the call waits until they confirm in the app.

Read-only: no · Changes the project: yes (the edit's sources, and files) · Spends money: yes, about $0.04 a picture when an online service makes it; no with `comfyui` or `device`

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `prompt` | string | yes | — | What the picture shows: subject, action, place, light, framing |
| `references` | list | no | default an empty list | Source ids of pictures to use as references, most important first. Character and prop pictures have the role `reference`; place pictures and shot stills have the role `still` |
| `aspect` | choice | no | `16:9`, `9:16`, `1:1`, `4:3`, `3:4`; default `16:9` | Shape of the picture |
| `service` | choice | no | `default`, `comfyui`, `device`, `online`; default `default` | Which image service makes it. `default`: the one chosen in **Settings**. `comfyui`: the person's own ComfyUI on this Mac. `device`: the built-in picture model on this Mac. `online`: the online service chosen in Settings, or Google Imagen when a local one is chosen |
| `name` | string | no | — | A name for the new source |

The result gives the new `source`, the `service` and `model` used, the `seconds` taken, `referencesGiven` and `referencesUsed`. Services on this Mac take up to 3 or 4 references; when fewer were used than given, a `note` says so. With `device` the picture is drawn in the app's Sketch or Comic look.

## Tools: the project

The nine `project_*` tools read and change the project that is open in the app: the same data the app's own screens edit. With no project open they are refused. They work on the project as it is stored, so every field has the name it has in the project file: `12-project-file.md` lists every key, its type and its allowed values, section by section. Read the section for a kind before you write it.

How these tools behave:

- **A change takes effect at once** and shows in the app. There is no approval, and no plan is checked. The project is saved by the app's autosave about half a second later, or at once by `project_save`.
- **An item is named by its `kind` and its `id`.** In place of the id you can give the item's name when exactly one item of that kind has it. The name is the item's `name` or `title`; for a dialogue line it is the speaker, for an action its description, for a schedule item its scene's name, for a cast member the actor's name. A shot can also be named by its shot number. A scene or a sequence is named by id or by name.
- **A change is checked by the app's own reader before it is kept.** A value of the wrong type, a value the app would not keep as you gave it, or a field the app does not have, is refused, and nothing is changed.
- **Names are not checked and renames do not follow.** A line's `character` or a scene's `location` that matches nothing is accepted. Changing a character's, location's or prop's `name` rewrites nothing that points at it. Run `project_check` after you write.
- **The Editor's sources are not refreshed.** Call `sources_rescan` when the edit should see what you changed.

### Kinds

`kind` is `project`, for the project's own fields, or one of these. "Shown by `project_list`" names the fields a listing returns besides `id`, when they have a value; `project_get` returns every field.

| Kind | What it is | The list it lives in | Its id key | Shown by `project_list` |
|---|---|---|---|---|
| `sequence` | An act or sequence: a named run of scenes | `sequences`, in the project | `uuid` | `name`, `description` |
| `scene` | A scene. Its `location` must be the exact name of a location for the place's pictures to be used | `scenes`, in a sequence | `uuid` | `name`, `location`, `time_of_day`, `weather`, `production_status` |
| `dialogue` | A line of dialogue. `character` is the speaker's name as on their character; `delivery` is the line's emotion | `dialogues`, in a scene | `uuid` | `character`, `text`, `delivery`, `tags`, `chronology_number`, `audio_file_path`, `manual_duration` |
| `action` | A line of action | `actions`, in a scene | `uuid` | `description`, `characters`, `chronology_number`, `manual_duration` |
| `narration` | A narration line | `narrations`, in a scene | `uuid` | `text`, `chronology_number`, `manual_duration` |
| `scene_note` | A note in a scene. It takes no time | `scene_notes`, in a scene | `uuid` | `chronology_number` |
| `sound_note` | An ambience or effect written into a scene. The sound tools (`sound_note_add` and the others) attach files | `sound_notes`, in a scene | `uuid` | `description`, `sound_type`, `audio_file_path`, `chronology_number` |
| `shot` | A shot. `characters` is who is in it; its links (`linked_dialogue_ids`, `linked_action_ids`, `linked_narration_ids`) say when it is on screen | `shots`, in a scene | `uuid` | `shot_id`, `description`, `shot_type`, `camera_angle`, `movement`, `lens_mm`, `duration`, `characters`, `linked_dialogue_ids`, `linked_action_ids`, `preview_image` |
| `character` | A character: appearance, biography, traits, relationships, voice, and the wardrobe in `costumes` | `characters`, in the project | `character_id` | `name`, `role`, `gender`, `age`, `voice`, `base_image` |
| `location` | A place, with its named camera angles in `angles` | `locations`, in the project | `uuid` | `name`, `location_type`, `description`, `primary_image` |
| `prop` | A prop | `props`, in the project | `id` | `name`, `category`, `description` |
| `costume` | An entry of the older project costume list. The wardrobe plot does not use it: a character's wardrobe is the `costumes` list inside the character | `costumes`, in the project | `uuid` | `name`, `character` |
| `vision_card` | A card on the Vision Board | `beats`, in the project | `id` | `title`, `board_id` |
| `vision_connector` | A cord between two Vision Board cards | `vision_connectors`, in the project | `id` | `from_card_id`, `to_card_id`, `label` |
| `film_style` | A look that the project, a scene or a shot can use | `film_styles`, in the project | `id` | `name`, `description` |
| `schedule_item` | A scheduled shoot of a scene | `schedule_items`, in the project | `id` | `scene_name`, `status`, `location` |
| `gantt_task` | A task on the production plan | `gantt_tasks`, in the project | `id` | `name`, `start_date`, `end_date`, `status`, `category` |
| `cast_member` | An actor cast as a character | `cast_members`, in the project | `id` | `actor_name`, `character_name` |
| `crew_member` | A member of the crew | `crew_members`, in the project | `id` | `name`, `role`, `department` |
| `team` | A unit or team | `teams`, in the project | `id` | `name`, `description` |
| `equipment` | A piece of equipment | `equipment_library`, in the project | `id` | `name`, `category` |
| `equipment_allocation` | Equipment reserved for the production or for named days | `equipment_allocations`, in the project | `id` | nothing besides `id` |
| `lighting` | A lighting set-up in the project's library list | `lighting`, in the project | `uuid` | `name` |
| `effect` | A special effect in the project's library list | `effects`, in the project | `uuid` | `name` |

Things that are part of another item are written through that item: a location's named angles (`angles`), a character's wardrobe (`costumes`), a scene's wardrobe plot (`costume_assignments`) and its props (`props`), a shot's filmed takes (`takes`). The budget is the project's own `project_budget` field. These have no kind and no tool: vision boards (`vision_boards`), the lighting, SFX and support cues of the Timeline (`light_cues`, `sfx_cues`, `support_cues`), and Timeline flags. Music tracks (`soundtracks`) belong to the `sound_music_*` tools.

### `project_overview`

Reads the open project at a glance: its name, genre, type, languages, picture size (`previewResolution`), reading speed (`readingSpeedWPM`) and length (`filmSeconds`); `counts` of sequences, scenes, lines, actions, shots, characters, locations, props, costumes, vision cards, schedule items and plan tasks; every sequence with its scenes in story order, each scene with its `id`, `name`, `location`, its numbers of `lines`, `actions`, `narrations` and `shots`, and its length in `seconds`; and the `id` and `name` of every character, location, prop and costume. Call it first.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `project_list`

Lists every item of one kind with its `id` and its main fields (the last column of the table above). Things inside scenes also carry the name of their `scene`. The result gives the `kind`, a sentence `about` it, the `total` and the `items`. A field with no value is left out, and a text longer than 400 characters is cut short.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | yes | Any kind in the table above; not `project` | What to list |
| `scene` | string | no | — | A scene, by id or name: only its lines, actions, narrations, notes or shots |
| `sequence` | string | no | — | A sequence, by id or name: only its scenes, or only the items inside its scenes |
| `limit` | integer | no | 1 to 2000; default 300 | How many at most |

### `project_get`

Reads one item with every field, as it is stored in the project file. With `kind: "project"` it returns the project's own fields, the budget (`project_budget`) among them, and none of its lists. A scene comes with the numbers of its lines, actions, narrations, notes and shots in place of the items themselves, and a sequence with the number of its scenes, unless `full` is true.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | yes | `project`, or any kind in the table above | The kind of item |
| `id` | string | no | — | Its id, or its name when the name is unique. Needed for every kind except `project` |
| `full` | boolean | no | default `false` | For a sequence or a scene: include everything inside it |

### `project_put`

Creates items or changes fields of items that exist. Give one change (`kind`, `id`, `value`) or several in `items`.

- **With an `id`** the fields in `value` are merged into that item. A field you leave out is untouched. `null` clears a field; a field that has a default goes back to it. An object, such as a scene's `costume_assignments`, is merged key by key. A list, such as a shot's `characters`, a location's `angles` or a character's `costumes`, is replaced whole: read the item with `project_get` and send the complete list.
- **Without an `id`** a new item is made and its id is returned. Give `scene` for a new line, action, narration, note or shot, and `sequence` for a new scene; a project with one sequence needs no `sequence`. To choose the new item's id yourself, put its id key in `value` (for example `"uuid": "scene-12"`); an id that is already in use is refused. A new item needs the keys the project file requires of its kind: a sequence, a scene, a character, a location, a `costume`, a `lighting` entry and an `effect` entry need a `name`; a `vision_connector` needs `from_card_id` and `to_card_id`.
- **A new line, action, narration, scene note or sound note goes at the end of its scene:** it is given the next `chronology_number` after everything already in the scene, unless you give one. `chronology_number` is the order in which a scene's lines and actions play; `index` and the position in the list do not decide it.
- **A new shot gets the next shot number** (`shot_id`): the highest in the project plus one. Shots are kept in the order of their list, so `index` places a new shot among the others. Nothing renumbers the shots in story order.
- **`kind: "project"`** sets the project's own fields, such as `name`, `genre`, `preview_resolution`, `reading_speed_wpm`, `default_film_style` and `project_budget`. It needs no `id`. The lists, and the stamps the app writes when it saves (`uuid`, `schema_version`, `saved_by_app_version`, `saved_by_platform`, `saved_at`), are refused here.
- **Several changes in `items` are applied in order, and all or none are kept.** A later change can use what an earlier one made, by an id you chose or by a unique name. When one change is refused, the answer says which ("change 2 of 3") and nothing is changed.

The result gives `ok`, `results` (one for each change, with `kind`, `id` and `created` or `changed`; a new line also gets its `chronology_number` and a new shot its `shot_id`) and a `note`.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | no | `project`, or any kind in the table above | The kind of item. Needed unless you give `items` |
| `id` | string | no | — | The item to change, by id or unique name. Leave it out to create |
| `scene` | string | no | — | For a new dialogue, action, narration, shot, sound note or scene note: the scene it goes in, by id or name |
| `sequence` | string | no | — | For a new scene: the sequence it goes in, by id or name |
| `index` | integer | no | 0 or more; default last | Where to put a new item in its list; 0 is first |
| `value` | object | no | — | The fields to set, with the project file's keys |
| `items` | list | no | — | Several changes at once: a list of objects, each with `kind`, `value` and, as needed, `id`, `scene`, `sequence` and `index` |

What is refused, with nothing changed:

| You send | The answer says |
|---|---|
| A field the kind does not have, such as `hair_colour` on a character | "“hair_colour” is not a field the app has here" |
| A value of the wrong type, or one the app changes when it reads it: text for a character's `age`, a `gender` of `Male` (it is stored in lower case), a shot's `duration` of `"3s"`, a trait under a name that is not its standard spelling | Which field "has the wrong kind of value", or "was not accepted as given" with what the app holds |
| A value outside a field's exact list, such as a plan task's `category`, or a date without a time and a zone | Which field "has a value the app does not accept" |
| A new item without a key it requires | The field it "needs" |
| An `id` that matches nothing, or a name that several items share | That there is no such item, or how many share the name, and which tool lists the ids |

What `project_put` does not do: it does not check that a name points at something, follow a rename, renumber shots or move a shot's picture folder, fill a schedule item from its scene, or make any picture, take or file. A path you store, such as a shot's `preview_image`, must be a file that is already inside the project folder, written relative to it.

### `project_move`

Moves an item to another place in its list, or into another scene (lines, actions, narration, notes, shots) or another sequence (scenes). The item keeps its id and every field. The result gives the item's new `index`.

For scenes and shots the list order is the story order, so this is how you reorder them. For lines, actions and narration the playing order is `chronology_number`, which this tool does not change: to reorder them inside a scene, set `chronology_number` with `project_put`. A line moved to another scene keeps its number, and a shot moved to another scene keeps links that now point at the old scene's lines: correct both with `project_put`.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | yes | Any kind in the table above; not `project` | The kind of item |
| `id` | string | yes | — | Its id, or its name when the name is unique |
| `index` | integer | no | 0 or more; default last | Its new place in the list; 0 is first |
| `scene` | string | no | — | Move it into this scene, by id or name |
| `sequence` | string | no | — | Move the scene into this sequence, by id or name |

### `project_delete`

Removes one item from the project. Deleting a sequence removes its scenes, and deleting a scene removes its lines, actions, notes and shots. Files on disk are left alone, and nothing that pointed at the item is changed: a shot keeps the id of a deleted line in its links, and lines keep the name of a deleted character. The result gives what was deleted in `was`. No tool undoes it: read the item with `project_get` first, and ask the person before you delete their work.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | yes | Any kind in the table above; not `project` | The kind of item |
| `id` | string | yes | — | Its id, or its name when the name is unique |

### `project_check`

Looks through the project for what would spoil pictures, sound or timing. The result gives the number of `findings`, a `summary` that counts them by problem, and up to 150 `items`, each with `about` (the kind), `where`, the `problem` and a `fix`. It changes nothing. Run it before you plan work and after you write.

| About | What it reports |
|---|---|
| A character | A gender that is not `male` or `female`; no reference picture, or one whose file is missing; no voice chosen |
| A location | No picture |
| A scene | No location, or a `location` that matches no location's name; no shots |
| A dialogue line | A speaker who is not a character; no emotion; not voiced; a take whose file is missing; a hand-set length shorter than its take, which cuts the take off |
| A shot | Linked to no line or action; links that point outside its scene; never shown, because there is no time for it; starts before the shot listed ahead of it; nobody in `characters`; a name in `characters` that is not a character; no picture, or one whose file is missing; no description |

With `scene`, only that scene's lines and shots are checked, and the characters and locations of the project are not.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | no | default the whole project | Check only this scene, by id or name |

### `project_timing`

Reports how long everything lasts, on the same clock the Timeline and Playback use (`03-timing.md`). A line lasts its hand-set length, else its voice take plus 0.3 seconds, else an estimate from its words; a shot is on screen with the lines and actions it is linked to. All times are seconds.

Without `scene` it gives the film's length (`filmSeconds`), the reading speed (`readingSpeedWPM`) and, for each scene, its `id`, `name`, `start`, length in `seconds`, how many lines are timed by their take, by their words and by hand (`linesByTake`, `linesByWords`, `linesByHand`), and how many `shots` it has and how many are never shown (`shotsNeverShown`).

With `scene` it gives that scene's `start` and `seconds`, its `items` in playing order (each line, action and narration with `kind`, `id`, the first words of its `text`, `start` from the scene's start and `seconds`; a line also has `who` and, when it has a take, `takeSeconds`; lines and actions have `by`) and its `shots` (each with its `shot` number, `id`, `start`, `seconds`, its planned length in `plannedSeconds` and whether it is `linked`). `by` says what decided a length: `hand` for a length set by hand, `take` for the voice take, `estimate` for a line timed from its words, `words` for an action timed from its words.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | no | default the whole film | A scene, by id or name: its lines, actions and shots with their times |

### `project_save`

Saves the open project to its file now. Without it, a change is saved by the app's autosave about half a second after it is made.

Read-only: no · Changes the project: yes (files) · Spends money: no

No parameters.

## Tools: sound overview and lines

The `sound_*` tools act on the open project, on the same rules as the **Sound** section of the app (`06-sound.md`). With no project open they are refused, except the four voice-engine tools (`sound_voice_engine`, `sound_voice_engine_set`, `sound_voice_model_download`, `sound_voice_model_remove`), which read nothing from a project. An outside agent still reaches those four only while a saved project is open, because the server runs only then. A scene is named by its name or its id; a dialogue line by its id from `sound_lines_list`.

### `sound_overview`

Reads the state of the project's sound in one call: the project's name and languages; how many lines there are and how many are voiced and directed; how many characters have a voice; the music tracks; the sound notes; a list of what is still missing; and the same counts for every scene, with each scene's id, name and sequence. Start here before any sound work.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `sound_lines_list`

Lists dialogue lines in story order. Each line has its `id`, `scene`, `character`, `text`, `tags`, `direction` (the line's emotion) and `take` (the path of its voice take; empty when it has none). The result also gives `total`.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | no | default the whole project | A scene, by name or id |
| `character` | string | no | — | Only this character's lines |
| `show` | choice | no | `all`, `unvoiced`, `voiced`, `undirected`; default `all` | Which lines |
| `limit` | integer | no | 1 to 1000; default 200 | How many lines at most |

### `sound_line_direct`

Writes one line's emotion: a direction to the voice, with the emotion and its strength, volume, pace and pauses ("low and shaken, holding back tears, slows on the last words"). Write it in English whatever the line's language. An empty direction clears it. The take is not re-made: call `sound_lines_voice` with `regenerate` for that.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |
| `direction` | string | yes | An empty string clears it | How the line is spoken |

### `sound_lines_direct`

Has the online text service read each scene and write an emotion for its lines, with the whole scene and each speaker's voice in view. Lines that already have one are kept unless `replace` is true. With no `scene` and no `lines` it covers the whole project. The result gives `written`, `scenesRead` and, when something went wrong, `problem`.

Read-only: no · Changes the project: yes (the project) · Spends money: yes, one online text request per scene; the text model on this Mac is never used for this

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | no | default the whole project | A scene, by name or id |
| `lines` | list | no | default every line in the scene, or in the project | Line ids |
| `replace` | boolean | no | default `false` | Write over emotions that are already there |

### `sound_lines_voice`

Makes voice takes for lines, each in its character's voice and following its emotion. You must give a scene, a character or line ids: there is no whole-project default. By default only lines with no take are voiced. One call voices at most 60 lines; the result's `remaining` says how many are left, so call again. Characters with no voice are cast first. The result gives `voiced`, `failed`, `skipped`, `directed`, `estimatedCost`, `onThisMac`, `remaining` and, when something went wrong, `problem`.

Read-only: no · Changes the project: yes (the project, and voice files) · Spends money: yes, about $0.30 per 1,000 characters when dialogue is voiced online; no when it is voiced on this Mac. With `direct` true it also spends one online text request per scene that has lines without an emotion

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | no | — | A scene, by name or id |
| `character` | string | no | — | Only this character's lines |
| `lines` | list | no | — | Line ids. Overrides `scene` and `character` |
| `regenerate` | boolean | no | default `false` | Re-make takes that already exist. The new sound is written over the old file |
| `direct` | boolean | no | default `true` | First write an emotion, from the scene, for lines that have none |

The switch in the Sound section's settings that turns directing-before-voicing on or off does not apply to this tool: only `direct` does.

### `sound_line_voice_plan`

Says, for one line and with the settings as they are, which service and model will speak it (`service`, `model`, `where`), whether that is free (`free`), and the line's `emotion`. For a model on this Mac it also gives `told`: exactly what the model will be given. For Qwen3-TTS that is the language and the voice description built from the character (gender, age, cast voice, tone, personality, pace, accent, style) with the line's emotion. For svara-TTS it is the language voice, the emotion tag and the text. `problem` says what is missing when the line cannot be voiced; `warning` says when the character's gender is not set. Read it before voicing, to check that a character will sound right.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |

## Tools: voices and voice engine

### `sound_voices_list`

Lists every character with `id`, `name`, `role`, `gender`, `age` (in years), `voice`, the voice the app would choose for a character without one (`wouldGet`), `tone`, `personality`, `pace`, `accent`, `voiceAge`, `style` and the number of `lines` they speak. It also lists every voice that can be cast, as women's, men's and other voices. For a character's other fields use `project_get` with `kind: "character"`.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `sound_voice_set`

Casts a character and shapes how they sound. These are the fields of the character's Voice page in the app. Give only what changes; an empty string clears a field. Every later take of this character uses the new values; takes that exist are not re-made. It cannot create a character: `project_put` with `kind: "character"` does that, and writes every other field of a character.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `character` | string | yes | — | The character, by name or id |
| `voice` | string | no | A voice from `sound_voices_list`, such as Kore or Charon | The cast voice |
| `tone` | string | no | One or more of Warm, Cold, Authoritative, Gentle, Intense, Playful, Serious, Mysterious, Defiant, Weary, Bright, separated by commas | The voice's tone |
| `personality` | string | no | One of Confident, Nervous, Sarcastic, Cheerful, Melancholic, Aggressive, Calm, Dramatic | The voice's personality |
| `pace` | string | no | One of Very Slow, Slow, Normal, Moderate, Fast, Rapid | How fast they speak |
| `accent` | string | no | For example British, Kerala Malayalam, New York | Accent |
| `age` | string | no | Young, Middle-aged or Elderly | How old the voice sounds |
| `gender` | string | no | `male`, `female`, `neutral` or `other` | The character's gender. A voice model on this Mac needs `male` or `female` to know whose voice to make |
| `years` | number | no | A whole number from 0 to 150 | The character's age in years. A voice model on this Mac builds the voice from it |
| `style` | string | no | — | Free notes on the voice, such as "calm and low, never raises it" |

### `sound_voices_cast`

Gives every character with no voice one of their own, chosen by gender and age, avoiding voices that other characters hold. Characters already cast are untouched.

Read-only: no · Changes the project: yes (the project) · Spends money: no

No parameters.

### `sound_voice_engine`

Reads which voice service speaks dialogue now (`service`: `google`, `elevenlabs`, or `device` for a model on this Mac; `onThisMac`), and for each downloadable voice model whether it is downloaded, its size, the languages it speaks and whether it is the preferred one. Qwen3-TTS Voice Design builds each character's voice from their description and speaks English and nine other major languages. svara-TTS speaks Indian languages, with one man's and one woman's voice in each. It reads nothing from the project.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `sound_voice_engine_set`

Sets the app-wide voice service for dialogue, and which model on this Mac speaks lines that either model could. A line written in an Indian script always goes to svara-TTS, whatever is preferred. Give at least one of the two parameters. It returns the same answer as `sound_voice_engine`. It does not touch the project.

Read-only: no · Changes the project: no (app-wide: the setting applies to every project and to the person's own voicing) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `service` | choice | no | `google`, `elevenlabs`, `device` | `google` and `elevenlabs` are online and paid; `device` is a downloaded model on this Mac and free |
| `preferred` | choice | no | `qwen`, `svara` | The model on this Mac for lines either could speak |

### `sound_voice_model_download`

Downloads a voice model to this Mac, so that dialogue can be voiced without a server. It returns when the download is finished, which takes minutes; a model already here returns at once. It needs the download's size plus 2 GB of free disk space. It does not touch the project.

Read-only: no · Changes the project: no (app-wide: files on this Mac) · Spends money: no; it uses about 3.1 to 3.6 GB of disk space

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `model` | choice | yes | `qwen`, `svara`, `copy` | `qwen`: Qwen3-TTS Voice Design, about 3.1 GB. `svara`: svara-TTS, about 3.6 GB with its decoder. `copy`: the voice-copying model, about 3.1 GB |

Downloading `copy` changes nothing today: the model copies a character's chosen voice from a take, and no screen and no tool sets a chosen voice yet.

### `sound_voice_model_remove`

Deletes a downloaded voice model's files from this Mac. It can be downloaded again. Takes already made with it are kept. It does not touch the project.

Read-only: no · Changes the project: no (app-wide: files on this Mac) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `model` | choice | yes | `qwen`, `svara`, `copy` | Which model |

## Tools: takes and performing

### `sound_takes_list`

Lists every performance of a dialogue line that has been kept: which is in use (`inUse`), and for each take its `id`, `file`, `kind`, the `direction` it was made with, what was `asked` for and when it was `made`. It also gives the line's direction as a whole and the directions given to phrases of it.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |

### `sound_line_perform`

Has a dialogue line spoken again with a direction for one phrase of it ("the voice breaking, close to tears" on "then whose is it"), or, with no phrase, for the whole line. The direction is in plain words: the emotion and its strength, volume, pace, a pause or a breath, a word to lean on. It returns `count` answers as takes that are not yet in use. Measure them with `sound_file_info` (give the take's `file` as `path`) and choose one with `sound_take_use`. Answers from an earlier call for the same line that were not chosen are deleted.

Read-only: no · Changes the project: yes (files: new takes; the line itself changes only when a take is chosen) · Spends money: yes, one voice call per answer, each about $0.30 per 1,000 characters, when dialogue is voiced online; no when it is voiced on this Mac

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |
| `direction` | string | yes | — | How it should be spoken |
| `phrase` | string | no | — | The words of the line the direction is for, as written in the line. Leave it out to direct the whole line |
| `count` | integer | no | 1 to 5; default 3 | How many answers to make |

### `sound_take_use`

Makes one of a line's kept takes the take in use. With a `phrase`, only those words are taken from it and joined into the take in use with a short blend, leaving the rest of the performance as it was. Without one, the whole take replaces it. The line's emotion is updated to the direction the take was made with. The take that was in use stays in the list; answers that were not chosen are deleted.

Read-only: no · Changes the project: yes (the project, and voice files) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |
| `take` | string | yes | — | The take's id from `sound_takes_list` or `sound_line_perform`, such as `take-3` |
| `phrase` | string | no | — | Take only these words from it |

### `sound_line_clear_take`

Forgets a line's voice take, so that the line counts as unvoiced again. The file stays in the project folder.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |

### `sound_line_words`

Says where each word of a dialogue line falls in its voice take, in seconds, and where the pauses are. Use it to choose a phrase to direct, or to place an edit between words. The times are an estimate made from the pauses in the sound: close enough to choose a phrase, not to cut on a syllable. The line must have a take.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | yes | — | The line's id |

## Tools: music

A music track belongs to the project: it plays under the timeline in Playback, and after `sources_rescan` it is offered to the edit as a source with the role `music`. Nothing in the app composes music: the file must already be on this Mac.

### `sound_music_list`

Lists the project's music tracks (`id`, `name`, `start`, `length`, `level`, `muted`, `file`) and every music cue written into a scene.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `sound_music_add`

Brings a music file on this Mac into the project as a track. The file is copied into `assets/audio/soundtracks/`.

Read-only: no · Changes the project: yes (the project, and files) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `path` | string | yes | — | The file, as an absolute path. `~` is expanded |
| `name` | string | no | default the file's name | A name for the track |
| `start` | seconds | no | 0 or more; default 0 | Where it starts on the project's timeline |
| `level` | number | no | 0 to 1; default 1 | Level |

### `sound_music_update`

Renames a track, sets its level, mutes it, or moves where it starts. Give at least one thing to change.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `track` | string | yes | — | The track, by name or id |
| `name` | string | no | — | New name |
| `level` | number | no | 0 to 1 | Level |
| `muted` | boolean | no | — | Mute or unmute |
| `start` | seconds | no | 0 or more | Where it starts on the project's timeline |

### `sound_music_remove`

Takes a music track off the project's timeline. The file stays in the project folder.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `track` | string | yes | — | The track, by name or id |

## Tools: sound notes

A sound note is a sound written into a scene. There are four kinds: `ambient` (a bed under the scene), `music` (a cue for the composer), `effects` (a spot sound) and `dialogue_sfx` (a treatment of a voice, such as a phone or a radio).

### `sound_notes_list`

Lists the sounds written into scenes, each with its `id`, `scene`, `kind`, `description`, `file`, `level`, `loop`, `fadeIn` and `fadeOut`.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | no | default the whole project | A scene, by name or id |
| `kind` | choice | no | `ambient`, `music`, `effects`, `dialogue_sfx` | Only this kind |

### `sound_note_add`

Writes a sound into a scene: what is heard and what it does for the moment ("rain on a tin roof, steady, closing the room in"). It returns the new note's id as `note_id`.

Read-only: no · Changes the project: yes (the project; with `file`, also a copied file) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `scene` | string | yes | — | The scene, by name or id |
| `description` | string | yes | — | The sound |
| `kind` | choice | no | `ambient`, `music`, `effects`, `dialogue_sfx`; default `ambient` | What kind of sound |
| `level` | integer | no | 0 to 100; default 100 | Level |
| `loop` | boolean | no | default `false` | Repeats for as long as it runs |
| `fadeIn` | seconds | no | 0 or more; default 0 | Fade in |
| `fadeOut` | seconds | no | 0 or more; default 0 | Fade out |
| `file` | string | no | — | A sound file on this Mac to attach, as an absolute path. It is copied into the project |

### `sound_note_update`

Changes a sound note's description, kind, level, loop or fades, or attaches a sound file to it. Give at least one thing to change.

Read-only: no · Changes the project: yes (the project; with `file`, also a copied file) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `note` | string | yes | — | The note's id from `sound_notes_list` |
| `description` | string | no | — | The sound |
| `kind` | choice | no | `ambient`, `music`, `effects`, `dialogue_sfx` | What kind of sound |
| `level` | integer | no | 0 to 100 | Level |
| `loop` | boolean | no | — | Repeats for as long as it runs |
| `fadeIn` | seconds | no | 0 or more | Fade in |
| `fadeOut` | seconds | no | 0 or more | Fade out |
| `file` | string | no | — | A sound file to attach, as an absolute path; it is copied into the project. An empty string detaches the file |

### `sound_note_remove`

Deletes a sound note from its scene. An attached file stays in the project folder.

Read-only: no · Changes the project: yes (the project) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `note` | string | yes | — | The note's id |

## Tools: sound files

These three tools work on one sound in the project. Name it with exactly one of `line`, `track`, `note` or `path`. A `path` is relative to the project folder and must stay inside it.

### `sound_file_info`

Gives the facts about one sound: its length (`seconds`), `sampleRate` and `channels`, its loudest moment (`peakDb`) and average level (`levelDb`) in dB, where its pauses are (up to 60, for placing edits between words), and whether its first version is kept (`firstVersionKept`).

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | no | — | A dialogue line's id: its voice take |
| `track` | string | no | — | A music track, by name or id |
| `note` | string | no | — | A sound note's id: its sound file |
| `path` | string | no | — | A sound file's path inside the project folder |

### `sound_file_edit`

Changes one sound and saves it: a list of edits applied in order, the same edits the waveform editor in the app makes. Times are seconds from the start of the sound as it is when that edit runs, so an earlier `delete` moves everything after it. The first version of the file is kept and can be put back with `sound_file_restore`.

Read-only: no · Changes the project: yes (a sound file is rewritten; the line, track or note is pointed at it) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | no | — | A dialogue line's id: its voice take |
| `track` | string | no | — | A music track, by name or id |
| `note` | string | no | — | A sound note's id: its sound file |
| `path` | string | no | — | A sound file's path inside the project folder |
| `edits` | list | yes | At least one edit | The edits, in order, each an object with an `op`: `{"op": "fade_in", "from": 0, "to": 0.3}`, `{"op": "gain", "db": 3}` |

| `op` | Other fields | What it does |
|---|---|---|
| `delete` | `from`, `to` (both needed) | Removes that stretch |
| `keep` | `from`, `to` (both needed) | Keeps only that stretch |
| `silence` | `from`, `to` (both needed) | Makes that stretch silent |
| `pause` | `from`; `seconds` (needed, more than 0) | Inserts silence of that length at `from` |
| `gain` | `db` (needed); `from`, `to` optional | Makes that stretch, or the whole sound, louder (positive) or quieter (negative) |
| `fade_in` | `from`, `to` optional | Fades in over that stretch, or over the first half second |
| `fade_out` | `from`, `to` optional | Fades out over that stretch, or over the last half second |
| `normalize` | `db` optional, default -1; `from`, `to` optional | Raises or lowers the sound so that its peak is at `db` |
| `reverse` | `from`, `to` optional | Reverses that stretch, or the whole sound |
| `trim_silence` | None | Cuts the silent ends |
| `speed` | `rate` (0.5 to 2, default 1) and `semitones` (default 0), one or both | Changes the speed of the whole sound without changing its pitch, and its pitch by `semitones` |

### `sound_file_restore`

Undoes every saved edit to a sound: the first version, kept beside the file, is put back. It is refused when no first version is kept.

Read-only: no · Changes the project: yes (a sound file is rewritten; the line, track or note is pointed at it) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `line` | string | no | — | A dialogue line's id: its voice take |
| `track` | string | no | — | A music track, by name or id |
| `note` | string | no | — | A sound note's id: its sound file |
| `path` | string | no | — | A sound file's path inside the project folder |

## Tools: reports

### `sound_report`

Writes one of the lists a sound team is handed, as a CSV file. It returns the `path` and the number of `rows`. Without `path` the file goes in the project's `exports` folder as `dialogue-list.csv`, `voice-cast.csv`, `music-cue-sheet.csv` or `sound-cue-list.csv`, and replaces a file of that name.

Read-only: no · Changes the project: yes (files) · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | yes | `dialogue`, `voices`, `music`, `sound` | `dialogue`: every line with its speaker, emotion and take. `voices`: the cast and how each sounds. `music`: the tracks and music cues. `sound`: ambience and effects |
| `path` | string | no | default the project's `exports` folder | Where to write it. `~` is expanded |

## Tools: guides

The three `manual_*` tools read this user manual: the same chapters a person reads in the app. They read nothing from the project, but like every tool they can be reached only while the server runs, which is while a saved project is open. `editing_guide` and `tools_list` are about the Editor only.

### `manual_index`

Lists every chapter of the user manual with its `id`, `title`, one-line `summary` and its sections (each with a `slug` and a `title`). Read it first to learn what the app can do and where each task is explained.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `manual_read`

Returns a chapter of the user manual, or one section of it, as Markdown. A section is everything under one second-level heading; its address is the chapter's id, `#`, and the section's slug, for example `agents#tools-clips`. A chapter of up to 24,000 characters is returned whole. A longer chapter is returned as its opening and the list of its sections, with a note to read the section you need. An unknown chapter or section is refused with the list of valid ones.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `chapter` | string | yes | A chapter id from `manual_index`, such as `sound`; or a full address, such as `sound#voice-lines` | The chapter to read, or the section when an address is given |
| `section` | string | no | A section's slug from `manual_index` | One section of the chapter. Without it you get the whole chapter when it is short, otherwise its opening and its list of sections |

### `manual_search`

Finds the sections of the user manual that best match some words. Every word must appear in the section; a word in a heading counts for more. Each result has an `address` (give it to `manual_read` as `chapter`), the chapter's and the section's titles, and an `excerpt`.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `query` | string | yes | — | What to look for, in a few words: "fit line length to take", "location angle" |
| `limit` | integer | no | 1 to 20; default 6 | How many sections at most |

### `editing_guide`

Returns the Editor's working method and craft guide: how to build an edit step by step, how to check your work, and the editorial rules a professional follows. Read it once before a substantial edit.

Read-only: yes · Changes the project: no · Spends money: no

No parameters.

### `tools_list`

Lists the effect, transition and preset types that `effect_add` and `transition_add` accept, with each one's parameters, ranges and defaults. It includes installed plug-ins. It does not list the 118 tools: `tools/list` in the protocol does that.

Read-only: yes · Changes the project: no · Spends money: no

| Parameter | Type | Required | Allowed values or default | Meaning |
|---|---|---|---|---|
| `kind` | choice | no | `effect`, `transition`, `preset` | Only this kind |
| `category` | string | no | For example Colour, Blur, Stylize, Keying, Transitions | Only this category |

## Recipes

Each recipe names the tools in order. Ids in angle brackets come from the earlier calls.

### Build a scene from nothing

This writes a new scene with its place, its people, its lines and its shots, and then checks it. Everything here is free and takes effect at once. It makes no picture and no voice: those follow, and the pictures need a person.

1. `project_overview`. Note the sequence the scene goes in, and the names of the characters and locations that exist, so that you reuse them and do not make a second "Noor".
2. Read the keys you are about to write: `manual_read` with `{"chapter": "project-file#sequences-and-scenes"}`, then `project-file#dialogue-actions-and-narration`, `project-file#shots-and-takes`, `project-file#characters` and `project-file#locations-and-angles`.
3. Tell the person what you are about to add, and wait for their answer.
4. Create the place, the scene and any missing characters in one call. The scene's `location` is the location's `name`, letter for letter. Give a character the gender `male` or `female` and an age: voices and pictures depend on them.

   ```json
   {"items": [
     {"kind": "location", "value": {"name": "Harbour Office", "location_type": "indoor",
       "description": "A cramped wooden office above the quay. One desk, a wall of pigeonholes, a single window onto the water."}},
     {"kind": "scene", "sequence": "Act 1", "value": {"name": "The Ledger", "location": "Harbour Office",
       "time_of_day": "Night", "weather": "Storm", "description": "Noor finds the page her father cut out."}},
     {"kind": "character", "value": {"name": "Idris", "gender": "male", "age": 61, "build": "Stocky",
       "hair_color": "grey", "distinguishing_features": "A scar through the left eyebrow"}}
   ]}
   ```

5. Create the lines and actions in the order they play, in one call. Each is put at the end of the scene, so the order of the list is the order of the scene. Give every line its `delivery` (its emotion). Give an action a `manual_duration` when the event needs a set time on screen. Keep the `id` of each result: the shots need them.

   ```json
   {"items": [
     {"kind": "action", "scene": "The Ledger", "value": {"description": "Noor pulls the ledger from the pigeonhole and opens it on the desk.", "characters": ["Noor"], "manual_duration": 5}},
     {"kind": "dialogue", "scene": "The Ledger", "value": {"character": "Noor", "text": "There's a page missing.", "delivery": "quiet, to herself, the last word falling"}},
     {"kind": "dialogue", "scene": "The Ledger", "value": {"character": "Idris", "text": "There always was.", "delivery": "flat and tired, without looking up"}}
   ]}
   ```

6. Create the shots in shot order, in one call. In each, describe what the camera sees and name everyone in the frame; list the same people in `characters` and set `cast_is_explicit` to true; choose `shot_type` and `camera_angle` from the values in the Shots table of `12-project-file.md`; and link the shot to the lines and actions it covers, with the ids from step 5. Give a `duration` to a shot you link to nothing.

   ```json
   {"items": [
     {"kind": "shot", "scene": "The Ledger", "value": {"description": "Noor stands at the desk in the lamplight and opens the ledger.",
       "characters": ["Noor"], "cast_is_explicit": true, "shot_type": "WS", "camera_angle": "Eye Level",
       "linked_action_ids": ["<action id>"]}},
     {"kind": "shot", "scene": "The Ledger", "value": {"description": "Noor looks down at the torn edge of the page.",
       "characters": ["Noor"], "cast_is_explicit": true, "shot_type": "CU", "camera_angle": "High",
       "linked_dialogue_ids": ["<first line id>"]}},
     {"kind": "shot", "scene": "The Ledger", "value": {"description": "Idris sits in the doorway, coat still wet, watching Noor.",
       "characters": ["Idris"], "cast_is_explicit": true, "shot_type": "MS", "camera_angle": "Eye Level",
       "linked_dialogue_ids": ["<second line id>"]}}
   ]}
   ```

7. `project_check` with `{"scene": "The Ledger"}`. Fix what you can with `project_put`: a speaker or a cast name that matches no character, a location that matches no location, a shot linked to nothing. Then `project_check` with no arguments, for the new character and location.
8. `project_timing` with `{"scene": "The Ledger"}`. Every shot should have more than 0 `seconds`, the shots should start in shot order, and the scene's length should be what the scene needs. Until the lines are voiced their lengths are estimates from the words.
9. `project_save`.
10. Tell the person what you made and what is still missing. The findings "no reference picture", "no picture" and "not voiced" are expected: a person generates the character's base picture, the location's picture and each shot preview in the app, and you can cast and voice the lines with the sound tools (the next recipe).

What makes this fiddly: nothing checks a name when you write it, so one changed letter in `character`, `characters` or `location` unlinks the item without a refusal; only `project_check` shows it. And a refused change in `items` cancels the whole call: read which change was refused, correct it, and send the call again.

### Voice a scene on this Mac and check it

Voicing on this Mac is free and sends nothing to a server. It needs a downloaded voice model and, for each speaker, a gender of `male` or `female`.

1. `sound_voice_engine`. Read `service`, and for each model `downloaded`.
2. If no model is downloaded, ask the person: a model takes about 3.1 to 3.6 GB and some minutes. Then `sound_voice_model_download` with `{"model": "qwen"}`. Use `"svara"` when the lines are written in an Indian script.
3. If `service` is not `device`, tell the person that the setting is app-wide, and then `sound_voice_engine_set` with `{"service": "device"}`.
4. `sound_overview`, to find the scene's name or id.
5. `sound_voices_list`. For each speaker in the scene check `gender` and `age`. Fix what is missing with `sound_voice_set`, for example `{"character": "<name>", "gender": "female", "years": 34, "tone": "Warm, Weary"}`.
6. `sound_lines_list` with `{"scene": "<scene>", "show": "unvoiced"}`.
7. For two or three of the lines, `sound_line_voice_plan` with `{"line": "<line id>"}`. Check that `free` is true and that there is no `problem` or `warning`, and read `told`.
8. Decide about the emotions. Either write them yourself with `sound_line_direct` (free), or accept one online text request for the scene.
9. `sound_lines_voice` with `{"scene": "<scene>", "direct": false}`. Check `onThisMac` is true, `estimatedCost` is 0 and `failed` is 0. If `remaining` is more than 0, call again.
10. Check the result. `sound_lines_list` with `show: "unvoiced"` should now be empty for the scene. For each line, `sound_file_info` with `{"line": "<line id>"}`, and compare `seconds`, `peakDb` and `levelDb` across the lines: a take that is far shorter than its words need, much quieter than the others, or peaking at 0 dB stands out.
11. If a line is wrong, `sound_line_perform` with `{"line": "<line id>", "direction": "<how>", "count": 2}`, measure the answers, and `sound_take_use` with the one you choose.
12. Tell the person which lines you voiced and that you measured them but could not hear them. Ask them to listen in the **Sound** section.

### Add music under a scene and duck it under dialogue

Ducking is done in the edit. It needs the scene's voice clips on one audio track of the timeline and the music on another.

1. Ask the person for the path of the music file on this Mac.
2. `sound_music_add` with `{"path": "<file>", "name": "<name>"}`. The music is now a track of the project.
3. `sources_rescan`, then `sources_list` with `{"role": "music"}` for the music's source id.
4. `timeline_get_state`. Find the audio track that holds the scene's voice clips, and the time where the scene starts and ends. If the voices are not on the timeline yet, do steps 2 to 6 of the next recipe first.
5. `track_add` with `{"kind": "audio", "name": "Music"}`. Keep the `trackId`.
6. `clip_insert` with `{"sourceId": "<music>", "mode": "overwrite", "at": <scene start>, "duration": <scene length>, "trackId": "<music track>"}`. Keep the `clipId`.
7. `audio_duck` with `{"musicTrackId": "<music track>", "voiceTrackId": "<voice track>", "amountDb": -12}`. Check `duckedClips` is at least 1.
8. `audio_fade` with `{"clipId": "<music clip>", "fadeIn": 1, "fadeOut": 2}`.
9. `audio_measure_loudness` and `timeline_check`. Dialogue should peak around -12 to -6 dBFS, and the whole mix should stay under -1 dBFS.
10. Tell the person what you did and that you measured the mix but could not hear it.

`audio_duck` lowers the music under every clip on the voice track, so keep only voices on that track. Ducking in the edit does not change Playback: there the music track plays at the level set with `sound_music_update`.

### Build a rough cut from a scene's pictures and takes and export it

1. `sources_rescan`.
2. `sources_list` with `{"role": "still", "search": "<scene name>"}` for the scene's pictures; the names say which is a preview and which a storyboard picture, and the context gives the shot number. Use `role: "footage"` for takes that were filmed (the context gives take and rating), `role: "generated"` for generated shot videos, and `role: "voice"` for the scene's voice takes (each carries its line's words as text).
3. `source_view` on the sources you mean to use.
4. `timeline_get_state`. If the frame size or frame rate is wrong for the film, `timeline_set_settings`.
5. `timeline_apply_edits` with one `clip_insert` for each shot, in shot order: `{"tool": "clip_insert", "args": {"sourceId": "<picture or take>", "mode": "append", "duration": <seconds>}}`. A still needs a `duration`, or it lasts 4 seconds. Leave 0.25 to 0.5 seconds of spare footage at the ends of video clips you mean to dissolve.
6. Place the voices. `sound_lines_list` with `{"scene": "<scene>"}` gives the lines in story order. Then `timeline_apply_edits` with one `clip_insert` for each voice source: `{"sourceId": "<voice>", "mode": "overwrite", "at": <seconds>, "trackId": "<audio track>"}`. The result gives each clip's `start` and `end`; use them to place the next one.
7. Adjust: `clip_trim` to fit pictures to the lines, `motion_ken_burns` on stills, `clip_add_title`, `color_grade`, `transition_add`.
8. `timeline_check`, then `render_contact_sheet` across the whole timeline, then `audio_measure_loudness`. Fix what they report.
9. Ask the person, then `export_movie` with `{"preset": "h264"}`. Report the `path` from the result.

To time the pictures, call `project_timing` with `{"scene": "<scene>"}` before step 5: it gives, for each shot, when it starts in the scene and how many `seconds` it is on screen, and for each line when it plays. `project_list` with `{"kind": "shot", "scene": "<scene>"}` gives each shot's `linked_dialogue_ids` and its planned `duration`. A source's context carries the shot number, so the two match up. What makes this fiddly: a shot linked to nothing gets only a share of the time left over, and the times are estimates from the words until the lines are voiced.

## Known limits

- **No approval, cost gate or plan check.** A call that spends money runs at once, and so does a call that changes or deletes part of the project. Compare the in-app Assistant, which shows every change and spend on a card first. `project_put` writes production items on any plan, although the app's **Production** section is locked below Creator.
- **No tool presses a Generate button, and none makes video.** `picture_generate` makes a loose picture, and `project_put` can store its path on a shot, a character, a location or a prop. That is a way round, not the app's own generation, and it has not been tested: see "What you cannot do today".
- **`project_put` does not check names and does not follow a rename.** A line whose `character`, or a scene whose `location`, matches nothing is accepted. After you change a `name`, rewrite everything that points at it yourself, in the same `items` call. `project_check` reports names that match nothing for speakers, shot casts and scene locations only.
- **`project_move` does not reorder a scene's lines.** The playing order of lines, actions and narration is `chronology_number`, which only `project_put` sets.
- **Shots are not renumbered.** A new shot gets the highest shot number plus one, wherever it is put, and moving a shot changes no number. Only the app's own reorder (**Move Up**, **Move Down** in the Outline) renumbers shots in story order and moves their picture folders.
- **`project_delete` cleans up nothing else.** Links, names and files that pointed at the deleted item stay as they were.
- **`project_list` shows less than its kinds suggest for nine kinds.** The listing of `scene_note`, `costume`, `vision_card`, `schedule_item`, `cast_member`, `equipment`, `equipment_allocation`, `lighting` and `effect` asks for some fields under names those items do not have (for example a schedule item's date is `shoot_date`, and a note's words are `content`), so those fields are missing from the list. `project_get` returns every field.
- **`project_check` does not look at everything.** It does not check props, the wardrobe plot, the vision board or production items.
- **`project_save` does not report a failed save.** It answers that the project is saved even when the project file could not be written.
- **The cue lists, vision boards and Timeline flags have no tool.** With `kind: "project"`, `project_put` refuses `light_cues`, `sfx_cues`, `support_cues` and `vision_boards` and says to use the kind for that list, but no such kind exists.
- **A change made from outside is not recorded for undo while the Script section is on screen.** At any other time the person can undo it in the app with ⌘Z.
- **The manual tools are not loaded up front.** In Claude Code only the ten tools named in "How calls behave" are loaded at the start; `manual_index`, `manual_read` and `manual_search` are found by tool search, as the connection instructions tell the agent to do.
- **The server's title is still the Editor's.** It introduces itself as "Directors Chair Editor", and its pause message speaks of "Agent control of the Editor", although 30 of its tools work on the project's sound (three of them change app-wide voice settings and files), nine read and write the project itself, and three read the manual.
- **Turning the switch off does not stop a running server.** **Allow Claude to edit the timeline** is read when a project opens. Turned off while a project is open, calls keep working until the project is closed and opened again. To stop an agent at once, use **Pause agent control** in **Editor › Live**. The text under the switch says "Turn it off and no agent can change an edit".
- **The port can move.** If 47823 is busy the server takes one of the next nine ports, and a registration made earlier points at the wrong one.
- **Published ranges are mostly not enforced.** Only effect `params`, the `params` of `transition_add` and `color_grade` values are checked strictly. A misspelled parameter name is ignored without a message.
- **Some published defaults differ from what happens.** `motion_zoom` and `motion_rotate` start from the clip's present value, not from 1 and 0. `clip_add_title` does not use the playhead. `clip_insert` puts linked sound on a free audio track, not always the first. `timeline_get_state` with no `trackId` returns all tracks. A frame rate is rounded to a whole number unless it is one of the fractional broadcast rates.
- **`clip_freeze_frame` does not freeze a frame.** It sets the length of a still, title, colour or adjustment clip. No tool freezes a frame of video.
- **Undo is in memory only.** The 200 undo steps are lost when the project closes. The source list is never undone. Changes to the project and to its sound have no undo tool.
- **Sources do not refresh by themselves.** New takes, pictures and music appear only after `sources_rescan`.
- **Export has no progress and no cancel**, always covers the whole timeline, and replaces a file at the same path.
- **Two prices for dialogue voices.** Every voicing tool estimates $0.30 per 1,000 characters, while the usage figure in the app's toolbar counts speech at $0.015 per 1,000 characters. The server's accounting decides what is charged.
- **Writing emotions always goes online.** `sound_lines_direct`, and `sound_lines_voice` with `direct` true, send a text request to an online service even when text is set to this Mac in Settings.
- **`sound_lines_voice` with `regenerate` writes over the old take.** Use `sound_line_perform` and `sound_take_use` when the old take should be kept.
- **`sound_file_restore` works for WAV files only.** An edit to a sound in another format is written to a new WAV file, and no first version is kept for it.
- **The voice-copying model does nothing yet.** `sound_voice_model_download` accepts `copy`, but nothing sets the chosen voice it would copy.
- **`picture_generate` cannot be made to report its cost first**, and its pictures stay loose in the edit's sources until you store a path with `project_put`.
- **Marker colours are stored but not returned**, and a marker cannot be changed.

## See also

- `01-getting-started.md`: creating and saving a project, which must happen before an agent can connect.
- `03-timing.md`: how the app works out the lengths that `project_timing` reports.
- `05-shots-and-storyboard.md`: shots, and the shot previews and storyboard pictures that only a person can make.
- `06-sound.md`: the Sound section that the `sound_*` tools mirror.
- `07-editor.md`: the Editor, its Live, Sources and Tools tabs, and the edit.
- `09-ai-services.md`: the AI services the spending tools use, and running them on this Mac.
- `10-assistant.md`: the in-app Assistant and its own tools.
- `12-project-file.md`: every key the project tools take, and what is in the project folder.
- `13-making-a-film.md`: the whole path from idea to export, and who does each step.

