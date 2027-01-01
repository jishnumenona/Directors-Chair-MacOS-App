---
id: project-file
title: "Reference: the project file and folder"
summary: Read or write a project's project.json and its folder by hand or by script, knowing every key, its allowed values, and what stops a file opening.
order: 120
---

# Reference: the project file and folder

A DirectorsChair project is a folder on disk. One file in it, `project.json`, holds the whole film as text: the script, the shots, the characters, the schedule and the budget. Every picture, sound and video is a separate file in the same folder, and the JSON holds only the path to it.

This chapter lists every key of that file, the values each one accepts, how the parts point at each other, and where the media files go. Read it when you need to inspect a project without the app, to write or repair one with a script, or to change the open project as an agent: the keys here are the keys the agent's project tools take. You do not need it for everyday work in the app.

> **For agents:** do not write `project.json` while the project is open in the app. Use the project tools (MCP): `project_overview`, `project_list` and `project_get` read the open project with the keys of this chapter, `project_put`, `project_move` and `project_delete` change it, `project_check` and `project_timing` check and time it, and `project_save` saves it. They change the project at once, with no approval, and spend nothing. See [Changing the project through the app](#changing-the-project-through-the-app). No tool makes the app load a file again, and writing the file directly is a job done on disk while the project is closed in the app: see [Writing a project file outside the app](#writing-a-project-file-outside-the-app).

## At a glance

| Part of the file | Top-level keys | Described in |
|---|---|---|
| Identity, format version, title and settings, front page | `uuid`, `schema_version`, `saved_*`, `name`, `description`, `genre`, `status`, `preview_resolution`, `overview_*`, and others | [Project and settings](#project-and-settings) |
| Looks | `film_styles`, `default_film_style` | [Project and settings](#project-and-settings) |
| Script revision rounds | `script_revision_color`, `script_revision_history`, `script_revision_baseline` | [Project and settings](#project-and-settings) |
| The script: sequences, scenes | `sequences` | [Sequences and scenes](#sequences-and-scenes) |
| Lines, actions, narration, scene notes | inside each scene | [Dialogue, actions and narration](#dialogue-actions-and-narration) |
| Shots, their pictures, video and filmed takes | inside each scene | [Shots and takes](#shots-and-takes) |
| Characters | `characters` | [Characters](#characters) |
| Locations, named angles, camera placement | `locations` | [Locations and angles](#locations-and-angles) |
| Props, costumes, lighting and effects lists | `props`, `costumes`, `lighting`, `effects`, and `costumes` inside each character | [Props, costumes and the wardrobe plot](#props-costumes-and-the-wardrobe-plot) |
| Vision board | `beats`, `vision_boards`, `vision_connectors` | [The vision board](#the-vision-board) |
| Voices, music, sound notes | `soundtracks`, and inside scenes and characters | [Sound](#sound) |
| Schedule, plan, people, money, equipment, cue lanes | `schedule_items`, `gantt_tasks`, `cast_members`, `crew_members`, `teams`, `project_budget`, `equipment_library`, `equipment_allocations`, `light_cues`, `sfx_cues`, `support_cues` | [Production](#production) |
| The Editor's cut | not in `project.json`: the file `editor/edit.json` | [The Editor's own files](#the-editors-own-files) |
| Where every media file goes | folders | [The folder layout](#the-folder-layout) |
| Which key points at which | all | [How things are linked](#how-things-are-linked) |
| What decides how long things last | lines, actions, shots | [How timing is stored](#how-timing-is-stored) |
| Changing the open project as an agent | all | [Changing the project through the app](#changing-the-project-through-the-app) |
| Rules for a hand-written file | all | [Writing a project file outside the app](#writing-a-project-file-outside-the-app) |
| What pictures and voices need | scenes, shots, characters, locations | [What generation needs to be filled in](#what-generation-needs-to-be-filled-in) |

## Changing the project through the app

An agent connected to the app's MCP server should change a project with the project tools, not by writing the file. The app keeps the open project in memory and saves it after every change. It does not watch `project.json`, so its next save writes over an edit made to the file from outside. The project tools change the project the app holds, and the change shows on screen at once.

**Where:** over MCP, while a saved project is open in the app (`11-agents-and-mcp.md`, section "Tools: the project"). There is nothing to press in the app.

| To do this | Use |
|---|---|
| See the whole project, with the ids of its scenes, characters, locations and props | `project_overview` |
| List every item of one kind, or read one item with every key | `project_list`, `project_get` |
| Create an item, or change keys of one that exists | `project_put` |
| Reorder scenes or shots, or move an item to another scene or sequence | `project_move` |
| Remove an item | `project_delete` |
| Find links that do not hold and things that are missing | `project_check` |
| Read the lengths the keys add up to | `project_timing` |
| Write the file now | `project_save` |

The keys in this chapter are the keys those tools take and return. Each tool names an item by its `kind` and its id:

| `kind` | Section of this chapter | Id key |
|---|---|---|
| `project` (the top-level keys that are not lists) | [Project and settings](#project-and-settings); the budget in [Production](#production) | none |
| `sequence`, `scene` | [Sequences and scenes](#sequences-and-scenes) | `uuid` |
| `dialogue`, `action`, `narration`, `scene_note` | [Dialogue, actions and narration](#dialogue-actions-and-narration) | `uuid` |
| `sound_note` | [Sound](#sound) | `uuid` |
| `shot` | [Shots and takes](#shots-and-takes) | `uuid` |
| `character` (the wardrobe is its `costumes` list) | [Characters](#characters); [Props, costumes and the wardrobe plot](#props-costumes-and-the-wardrobe-plot) | `character_id` |
| `location` (named angles are its `angles` list) | [Locations and angles](#locations-and-angles) | `uuid` |
| `prop`; `costume` (the project costume list); `lighting`, `effect` | [Props, costumes and the wardrobe plot](#props-costumes-and-the-wardrobe-plot) | `id` for a prop, `uuid` for the others |
| `vision_card` (the list `beats`), `vision_connector` | [The vision board](#the-vision-board) | `id` |
| `film_style` | [Project and settings](#project-and-settings) | `id` |
| `schedule_item`, `gantt_task`, `cast_member`, `crew_member`, `team`, `equipment` (the list `equipment_library`), `equipment_allocation` | [Production](#production) | `id` |

How writing through `project_put` differs from writing the file:

- **Keys are merged.** You send only the keys you change. A key you leave out is untouched, `null` clears a key, an object is merged key by key, and a list is replaced whole.
- **Every change is read back by the app before it is kept.** What would stop a file opening (a wrong type, a value outside an exact list, a date without a time) is refused and nothing changes. So is a key the app does not have, and a value the app would not keep as you wrote it: the older spellings that the app accepts in a file, such as a shot's `lens: "50mm"` or `duration: "3s"`, are refused here.
- **Ids are made for you.** A new item gets an id, which the answer returns; or you choose it by putting the id key in the value. A new line, action, narration or note gets the next `chronology_number` in its scene, and a new shot the next `shot_id`.
- **Links are still yours to keep.** Names are not checked when you write them, and a rename follows nowhere: the rules in [How things are linked](#how-things-are-linked) apply as they do to a file. `project_check` reports a scene whose `location` matches no location, a speaker or a shot's cast member who is not a character, and a shot whose links are not in its scene.
- **Media is not made.** A path key such as `preview_image`, `base_image` or `audio_file_path` can be set, and the file must already be inside the project folder. No project tool makes, copies or deletes a file.

These parts of the file have no kind and cannot be written with the project tools: `vision_boards`, `light_cues`, `sfx_cues`, `support_cues`, and the stamps `uuid`, `schema_version` and `saved_*`. Music (`soundtracks`) is written by the `sound_music_*` tools. Files beside `project.json` (`markers.json`, `takes.json`, `sketch_studio.json`) are not reached by the project tools; `editor/edit.json` is written by the timeline tools.

**What it saves:** the open project. The app's autosave writes `project.json` about half a second after a change, and `project_save` writes it at once.

**Cost and plan:** free. No plan is checked: the production kinds can be read and written on any plan.

> **For agents:** `project_put` (MCP) takes one change (`kind`, `id`, `value`) or several in `items`, which are all kept or all refused. It changes the project at once, with no approval, and spends nothing; no tool undoes it (the person can, with **Edit › Undo Agent Change**). Full parameters and a worked example are in `11-agents-and-mcp.md` (`agents#tools-the-project`, and the recipe "Build a scene from nothing"). The in-app Assistant has its own, separate tools (`10-assistant.md`).

## The folder layout

A project is a folder at `~/Directors Chair/<user name>/<Project Name>/`. The app works out the project's location from where `project.json` sits: no absolute path is stored in the file, so a project folder can be moved or copied as a whole.

```
<Project Name>/
├── project.json                 the whole project document
├── markers.json                 Timeline flags you placed (not inside project.json)
├── .backups/                    the last five earlier copies of project.json
├── .snapshots/                  restore points
├── .example                     empty marker: installed from the examples
├── assets/
│   ├── icons/                   the project icon
│   ├── characters/<Name>/       face/, body/, costumes/<Costume>/
│   ├── locations/<Name>/        primary and variation pictures, angles/, floor plan
│   ├── props/<Name>/            concept pictures
│   ├── scenes/<Scene name>/     the scene preview picture
│   ├── shots/shot_<N>/          the shot preview, its history, sketches, keyframes, video/
│   ├── studio/<subject>/        Studio work for anything that is not a shot
│   ├── visionboard/             vision board pictures
│   ├── audio/
│   │   ├── dialogues/           one voice file per line, and takes/<line uuid>/
│   │   ├── voices/<character id>/   a character's chosen voice, and the takes it was chosen from
│   │   ├── sound/               files attached to sound notes
│   │   └── soundtracks/         imported music
│   ├── editor/                  imports/ and generated/ for the Editor
│   └── proxies/                 small copies of video for smooth playback
├── editor/
│   ├── edit.json                the Editor's cut
│   └── analysis/                stabiliser measurements
├── posters/                     poster pictures
├── footage/                     takes recorded from a camera
└── exports/                     exported movies and lists
```

### Files beside the project file

| Path | What it is |
|---|---|
| `project.json` | The whole project document. Pretty-printed, keys sorted alphabetically |
| `.backups/project_<time>.json` | The previous `project.json`, copied before each save. The newest five are kept |
| `.snapshots/snapshot-<date>-<time>-<auto or user>-<label>.json` | Restore points (see `01-getting-started.md`) |
| `.example` | An empty file that marks a project installed from the examples |
| `markers.json` | The flags you placed on the Timeline. A list of markers, each with a time in seconds, a label, a colour and an icon |
| `editor/edit.json` | The Editor's cut: see [The Editor's own files](#the-editors-own-files) |
| `editor/analysis/` | Camera-path measurements made by the Editor's stabiliser |
| `posters/<file>` | Poster pictures, listed in `overview_poster_paths` |
| `footage/<Scene>/<shot folder>/Take_<NNN>.mov` | Takes recorded from a camera or capture card |
| `exports/` | Movie exports and the Sound section's CSV lists go here by default |

### Path conventions under the assets folder

Every path stored in `project.json` is relative to the project folder and uses forward slashes, for example `assets/shots/shot_12/latest.png`. The app reads the stored path first; the conventions below are what the app itself writes.

| Path under the project folder | What it holds | Key that points at it |
|---|---|---|
| `assets/icons/<file>` | The project icon | `project_icon` |
| `assets/characters/<Name>/face/front.png` | A character's generated base picture and its generated Front angle (the same file) | `characters[].base_image`, `image_front` |
| `assets/characters/<Name>/face/base.png` | An uploaded or pasted base picture | `characters[].base_image` |
| `assets/characters/<Name>/face/three_quarter_left.png`, `three_quarter_right.png`, `profile.png`, `profile_right.png` | Angle pictures | `image_three_quarter_left`, `image_three_quarter_right`, `image_profile_left`, `image_profile_right` |
| `assets/characters/<Name>/body/back.png` | The Back angle | `image_back` |
| `assets/characters/<Name>/costumes/<Costume>/front.png` and the other costume angles | Costume pictures | `characters[].costumes[].image_front` and the other costume picture keys; `costumes[].image` |
| `assets/characters/<Name>/costumes/<Costume>/references/ref_<id>.png` | Outfit reference photos | `characters[].costumes[].reference_images[].image_path` |
| `assets/locations/<Name>/primary.png` | The generated primary picture | `locations[].primary_image`, `images` |
| `assets/locations/<Name>/<variation>.png` | Variation pictures such as `night.png` or `golden_hour.png`. The file name matters: a scene's time of day picks the file whose name contains it | `locations[].images` |
| `assets/locations/<Name>/angles/<angle id>/preview_<time>.png` | A kept picture of a named angle | `locations[].angles[].image` |
| `assets/locations/<Name>/floor_plan_<time>.png` | A kept floor plan | `locations[].floor_plan_image` |
| `assets/props/<Name>/concept_<number>.png` | A prop's concept picture | `props[].thumbnail` |
| `assets/stage/stage.json` | The list of the project's 3D models in the Stage view: name, kind, file, size | none: found by folder |
| `assets/stage/<id>/<file>`, `thumb.jpg` | A 3D model as it was brought in, and its small picture | none: listed in `assets/stage/stage.json` |
| `assets/scenes/<Scene name>/overview_latest.png` | The scene preview picture | `scene_overview_image` |
| `assets/shots/shot_<N>/latest.png` | The **shot preview** | `shots[].preview_image` |
| `assets/shots/shot_<N>/preview_<time>.png`, `prompt.txt`, `prompt_<time>.txt` | Earlier previews and the words that made them | none: found by folder |
| `assets/shots/shot_<N>/storyboard_latest.png`, `storyboard_<time>.png` | The storyboard sketch drawn from words on this Mac | `shots[].storyboard_image` |
| `assets/shots/shot_<N>/sketch_latest.png` | Your hand sketch from the Studio | `shots[].sketch_image` |
| `assets/shots/shot_<N>/sketch_studio.json` | The Studio's saved drawing, tags and words for the shot | none |
| `assets/shots/shot_<N>/keyframes/<file>` | Video keyframe pictures | `shots[].video_keyframes[].imagePath` |
| `assets/shots/shot_<N>/video/<service folder>/take_<n>.mp4` | Generated clips | `shots[].video_path` |
| `assets/shots/shot_<N>/preview_take.png` | A preview shown beside a frame of a filmed take | none |
| `assets/studio/<subject>/sketch_studio.json` | Studio work for a character, costume, location, prop, scene, poster, keyframe or vision card | none |
| `assets/visionboard/<file>` | Vision board pictures | `beats[].image_path`, `image_paths` |
| `assets/audio/dialogues/<line uuid>.wav` | The voice take in use for a line | `dialogues[].audio_file_path` |
| `assets/audio/dialogues/takes/<line uuid>/takes.json`, `take-<n>.wav` | The kept takes of a line and their index | none: not in `project.json` |
| `assets/audio/dialogues/<line uuid>.maker.json` | Who made the line's take in use: the service, the model, the voice and when | none: not in `project.json` |
| `assets/audio/voices/<character id>/voice.wav` | A character's chosen voice: the take, or the kept part of a recording, that every later line voiced on this Mac copies | `characters[].voice_reference` |
| `assets/audio/voices/<character id>/candidate-<n>.wav`, `candidates.txt` | The takes to choose a voice from (1 to 6), and the words spoken in them | none: not in `project.json` |
| `assets/audio/sound/<file>` | Sound files attached to sound notes | `sound_notes[].audio_file_path` |
| `assets/audio/soundtracks/<file>` | Imported music | `soundtracks[].audio_file_path` |
| `assets/editor/imports/`, `assets/editor/generated/` | Files brought into the Editor, and pictures generated for it | sources in `editor/edit.json` |
| `assets/proxies/` | Small copies of video for smooth playback | none |

### Folder names made from names

Folder names are built from the item's name, and each kind has its own rule. A script that writes pictures must either follow the rule or store the path of whatever it wrote: the stored path is what the app reads first. The rules matter when the app writes a new picture, when it looks in a folder for pictures that have no stored path (location variations by time of day, a character's face and body sets), and when shots are renumbered.

| Kind | Rule | Example |
|---|---|---|
| Character | Spaces and `/ \ : ( )` become `_`; quotes are removed; repeated `_` become one | "Dr. Sen" gives `Dr._Sen` |
| Location | The same replacements; apostrophes and double quotes are removed | "Mira's Den" gives `Miras_Den` |
| Scene | Spaces and `/ \ :` become `_`; every character that is not a letter, a digit, `_` or `-` is removed; repeated `_` become one; at most 80 characters | "Memory Layer II - The Houseboat Table" gives `Memory_Layer_II_-_The_Houseboat_Table` |
| Shot | `shot_<N>`, where N is the shot's `shot_id`. When shots are renumbered the app renames the folders and rewrites the stored paths | shot 12 gives `shot_12` |
| Studio subject | Letters, digits, `-` and `_` are kept; every other character becomes `_` | `location-Harbour-angle-<id>` |

### What syncs to the cloud

Everything in the project folder syncs except the top-level folders `.backups`, `exports` and `footage`, and any file or folder whose name starts with a dot. The media under `assets/` does sync.

## How to read the key tables

Each table has the same five columns.

| Column | Meaning |
|---|---|
| Key | The JSON key, exactly as written in the file |
| Type | `string`, `int` (whole number), `number`, `bool`, `[string]` (a list), `{string: string}` (an object of named values), `date` (see below), or `path` (a string holding a path relative to the project folder) |
| Required | **required**: a file without the key does not open. optional: leave it out and the default is used |
| Allowed values | What the app's own controls write, with the default in brackets. Unless the row says "exact", the file accepts any string and nothing checks it |
| Meaning | What it is, and what it links to |

Rules that hold for every table:

- **Almost everything is optional.** A short hand-written file opens. The few required keys are marked in bold and listed again in "Writing a project file outside the app".
- **Wrong types stop the file opening.** A key that is present must hold the right kind of value: text where a number belongs, or a list where an object belongs, makes the whole project fail to open, unless the row says the key is forgiving.
- **Dates.** A key of type `date` must be a full ISO 8601 time with seconds and a zone and no fractions of a second, for example `2026-12-27T10:15:00Z`. Anything else, such as `2026-12-27` alone, makes the whole project fail to open. Many keys with "date" in their name are plain strings: those are not checked and cannot break the file.
- **Exact values.** A row marked "exact" accepts only the listed spellings. Any other value makes the whole project fail to open.
- **Unknown keys.** Keys the app does not know are ignored when the file is read and are gone after the app's next save.
- **Ids.** "A scene's id" means the scene's `uuid`; the same for a line, an action, a narration and a shot.

## Project and settings

The top level of `project.json` is the project itself. Its settings are ordinary top-level keys: there is no separate settings object. You edit most of them on the **Project Settings** screen (see `01-getting-started.md`).

### Format version

| `schema_version` | What it added |
|---|---|
| 1 | The first versioned files. A file with no `schema_version` is read as 1 |
| 2 | Shot sketches and Studio state, the "saved by" stamps, pictures kept from the iPad. This is the current version |

Every save writes `schema_version` 2 and stamps `saved_by_app_version`, `saved_by_platform` and `saved_at`. The app refuses to open a file whose `schema_version` is higher than the one it supports. A version 1 file opens as it is and becomes version 2 at its first save.

### Top-level keys

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The project's title |
| `uuid` | string | optional | (a new id) | The project's identity for sync. It does not change when the project is renamed |
| `schema_version` | int | optional | 1, 2 (1 when missing) | The format version |
| `saved_by_app_version`, `saved_by_platform`, `saved_at` | string | optional | (none) | Written by the app at every save: the app's version, `macOS` or `iPadOS`, and the time |
| `description`, `director`, `production_company`, `genre`, `project_notes` | string | optional | (empty) | Free text |
| `project_type` | string | optional | any (`Skit`) | Free text, for example "Short Film" |
| `target_duration` | string | optional | (empty) | Free text such as "10 minutes". No timing rule reads it |
| `budget` | string | optional | (empty) | A free-text headline figure. The real budget is `project_budget` |
| `start_date`, `end_date` | string | optional | (empty) | Dates as text, for example `2026-08-03` |
| `status` | string | optional | Analysis, Pre-production, Production, Post-production, Completed (`Pre-production`) | The project's stage |
| `project_icon` | path | optional | (empty) | The icon picture |
| `languages` | [string] | optional | (`["English"]`) | Languages used in dialogue. No screen edits it |
| `preview_resolution` | string | optional | `720p` (1280 × 720), `1080p` (1920 × 1080), `4k` (3840 × 2160) (`1080p`) | The size every generated shot, scene and location preview is delivered at. Always 16:9. An unknown value is read as `1080p` |
| `picture_look` | string | optional | `sketch`, `comic`, `realistic` (none) | The look of this project's pictures, set in Project Settings under **GENERATED PREVIEWS**. It also decides who draws the project's pictures while it is open, whatever is chosen in **Settings › AI Services**: `sketch` and `comic` the built-in picture model, `realistic` the person's own ComfyUI. With the key absent, the project follows the app: the picture service chosen in **Settings › AI Services** and, for the built-in model, the **Look** chosen there. `realistic` on a Mac where no ComfyUI workflows folder is chosen is read as absent for the service: nothing is refused. Any other text is kept and read as absent |
| `reading_speed_wpm` | int | optional | 80 to 260 (none) | The reading speed, in words a minute, that times lines with no voice take and no length set by hand. Saved when you change **WPM:** on the Timeline. With the key absent, the app uses the **Words Per Minute** setting of the Mac it runs on (180 unless changed), and the app leaves the key out while **WPM:** equals that setting. A value outside the range is pulled into it |
| `default_film_style` | string | optional | (none) | The `id` of a look: one of `film_styles` or a built-in look |
| `film_styles` | list | optional | (empty) | The project's own looks: see below |
| `default_expense_department`, `default_expense_account_code` | string | optional | (empty) | Defaults for new expenses |
| `overview_poster_paths` | [path] | optional | (empty) | Poster pictures |
| `overview_poster_current_index` | int | optional | (0) | Which poster shows |
| `overview_poster_custom` | bool | optional | (false) | True when you uploaded the poster |
| `overview_poster_path` | path | optional | (none) | An older single poster path, replaced by `overview_poster_paths` |
| `overview_tagline`, `overview_logline`, `overview_summary` | string | optional | (empty) | The pitch texts on the Overview |
| `overview_summary_generated_at` | string | optional | (none) | When the summary was written, as text |
| `overview_mood_analysis` | {string: number} | optional | (none) | Mood name to weight, 0 to 1 |
| `script_revision_color`, `script_revision_history`, `script_revision_baseline` | string, list, {string: string} | optional | (none, empty, empty) | Script lock and revision rounds: see below |
| `user_manager` | object | optional | (none) | A placeholder: `{ "users": [string] }`. Nothing uses it |
| `sequences`, `characters`, `locations`, `props`, `costumes`, `lighting`, `effects`, `beats`, `vision_boards`, `vision_connectors`, `schedule_items`, `gantt_tasks`, `cast_members`, `crew_members`, `teams`, `equipment_library`, `equipment_allocations`, `soundtracks`, `light_cues`, `sfx_cues`, `support_cues` | lists | optional | (empty) | The project's content: see "At a glance" for the section of each |
| `project_budget` | object | optional | (none) | The budget: see [Production](#production) |

These are not in the file because they belong to the app on this Mac, not to the project: which AI service does which job, the app's own look for pictures drawn on this Mac, and keyboard shortcuts. One exception: a project can carry its own picture look in `picture_look`, and that look also decides which service draws the project's pictures. Comments are not in the file either.

```json
{
  "name": "The Keeper's Light",
  "schema_version": 2,
  "uuid": "6F1B1C2E-9A41-4C55-9E0B-2B7C1D4E8F10",
  "genre": "Drama",
  "project_type": "Short Film",
  "status": "Pre-production",
  "languages": ["English"],
  "preview_resolution": "1080p",
  "default_film_style": "preset-golden-naturalism",
  "overview_logline": "A lighthouse keeper's daughter learns why the lamp was never allowed to go out.",
  "characters": [],
  "locations": [],
  "sequences": []
}
```

### Looks

A look is one entry of `film_styles`. Three keys hold a look's `id`: the project's `default_film_style`, a scene's `style_override` and a shot's `style_override`. The look used for a shot is the shot's, else the scene's, else the project's. Each id is looked up in the project's `film_styles` first and then among the built-in looks, which need no entry in the file: `preset-cinematic-standard`, `preset-film-noir`, `preset-golden-naturalism`, `preset-teal-orange`, `preset-doc-16mm`, `preset-neon-noir`, `preset-anime`, `preset-mono-classic`.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id) | What `default_film_style` and `style_override` hold. Write it |
| `name` | string | optional | (`Untitled Style`) | The look's name |
| `description` | string | optional | (empty) | Free text |
| `is_preset` | bool | optional | (false) | True for a built-in look |
| `rendering_style` | string | optional | realistic, cartoon, anime, puppet, stop-motion (`realistic`) | How the picture is rendered |
| `texture_quality` | string | optional | smooth, grainy, painterly, sketchy, pixelated, rough, soft (`smooth`) | Surface texture |
| `color_palette` | [string] | optional | hex codes (empty) | The look's colours |
| `color_grading` | string | optional | neutral, cinematic, warm, cool, desaturated, vibrant, vintage, modern (`neutral`) | The grade |
| `contrast_level` | string | optional | low, medium, high, dramatic (`medium`) | Contrast |
| `film_grain`, `vignette`, `chromatic_aberration` | bool | optional | (false) | Lens and film effects |
| `lens_distortion` | string | optional | none, subtle, pronounced (`none`) | Lens distortion |
| `ai_style_prompt` | string | optional | (empty) | Words added to picture and video requests. When set, it is used in place of the structured keys above |
| `negative_prompt` | string | optional | (empty) | What to avoid |
| `reference_images` | [path] | optional | (empty) | Reference pictures for the look |
| `created_at`, `updated_at` | date | optional | (none) | Full ISO 8601 times |
| `author` | string | optional | (none) | Who made it |

### Script revision rounds

`script_revision_color` is absent while the script is an unlocked working draft. After the script is locked it holds the current round's colour. Each entry of `script_revision_history` is one round:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | any | The round's id |
| `color` | string | **required** | White (the locked base), then Blue, Pink, Yellow, Green, Goldenrod, Buff, Salmon, Cherry, then "2nd Blue" and so on | The round's colour |
| `started` | string | **required** | an ISO 8601 time as text | When the round began |
| `changed_scene_numbers` | [string] | **required** | locked scene numbers (an empty list for the lock itself) | The scenes this round changed |

`script_revision_baseline` holds what each scene looked like when the current round began, in a form only the app writes. Do not write it by hand: lock the script in the app instead (see `02-writing.md`).

## Sequences and scenes

The script is the list `sequences`. Each sequence (an act) holds its scenes in story order, and each scene holds its lines, actions, narration, notes, sound notes and shots.

### Sequence

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The sequence's name, for example "Act I" |
| `uuid` | string | optional | (a new id) | Identity |
| `description` | string | optional | (none) | Free text |
| `scenes` | list | optional | (empty) | The scenes, in story order |
| `location` | string | optional | (none) | A location name. A new schedule entry falls back to it when its scene has no location; no timing or picture rule reads it |

### Scene

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The scene's name. Also names its picture folder `assets/scenes/<Scene name>/` |
| `uuid` | string | optional | (a new id) | Identity. Schedule entries, costumes, vision cards, expenses and light cues point at it. Write it |
| `description`, `notes` | string | optional | (empty) | Free text |
| `dialogues`, `actions`, `narrations`, `scene_notes` | lists | optional | (empty) | See [Dialogue, actions and narration](#dialogue-actions-and-narration) |
| `sound_notes` | list | optional | (empty) | See [Sound](#sound) |
| `shots` | list | optional | (empty) | See [Shots and takes](#shots-and-takes) |
| `location` | string | optional | (none) | The `name` of one of `locations`. Matched by exact name, upper and lower case ignored. Read "Known limits" before you put a slug line here |
| `time_of_day` | string | optional | Day, Night, Golden Hour, Blue Hour, Overcast, or any text (none) | Goes into picture requests, and picks the location picture whose file name contains it |
| `weather` | string | optional | Clear, Rain, Fog, Snow, Storm, or any text (none) | Goes into picture requests |
| `props` | [string] | optional | (empty) | Prop names, matched to `props[].name` with case ignored |
| `primary_character` | string | optional | (none) | A character name. That character's bubbles sit on the left in **Bubble** |
| `costume_assignments` | {string: string} | optional | (none) | The wardrobe plot for this scene: character name to the `costume_id` of one of that character's costumes. A character with no entry wears their active or first costume |
| `production_status` | string | optional | Planning, Scheduled, Ready, Shooting, Shot, Complete (`Planning`) | The scene's production stage |
| `style_override` | string | optional | (none) | The `id` of a look for this scene |
| `scene_overview_image` | path | optional | (none) | The scene preview picture |
| `scene_storyboard_image` | path | optional | (none) | The storyboard sketch of the scene, drawn on this Mac |
| `scene_overview_prompt`, `scene_overview_summary` | string | optional | (none) | The words that made the scene preview, and a summary of the scene |
| `scene_emotional_analysis` | {string: number} | optional | (none) | Emotion name to weight |
| `location_images` | list | optional | (empty) | Generated location pictures kept on the scene: see below |
| `location_context` | {string: string} | optional | (none) | A stored AI reading of the place |
| `locked_number` | string | optional | (none) | The scene number frozen when the script was locked, for example "22" or "22A" |
| `revision_color` | string | optional | (none) | The revision round that last changed the scene |
| `stage` | {string: string} | optional | (empty) | A placeholder. Nothing uses it |

```json
{
  "uuid": "A3D2C9F0-1B7E-4E0A-8C3D-5F6A7B8C9D01",
  "name": "The Lamp Room",
  "description": "Noor finds the logbook her father hid.",
  "location": "Lighthouse Lamp Room",
  "time_of_day": "Night",
  "weather": "Storm",
  "primary_character": "Noor",
  "props": ["Logbook", "Oil Lamp"],
  "costume_assignments": { "Noor": "noor_oilskin_4f2a9c1d" },
  "production_status": "Planning",
  "dialogues": [],
  "actions": [],
  "shots": []
}
```

### Location pictures kept on a scene

Each entry of a scene's `location_images` is one generated picture of the place with the settings that made it. Every key is optional.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`scene_loc_img_` and 12 characters) | The picture's id |
| `scene_id` | string | optional | (empty) | The scene's id |
| `image_path` | path | optional | (empty) | The picture |
| `location_name`, `location_type` | string | optional | (empty) | The place's name and kind, as text copies |
| `indoor_outdoor` | string | optional | Indoor, Outdoor (`Indoor`) | Inside or outside |
| `description`, `user_notes` | string | optional | (empty) | Free text |
| `camera_angle`, `aperture` | string | optional | (`Medium`, `f/2.8`) | Camera settings |
| `lens_mm` | int | optional | (35) | Lens in millimetres |
| `time_of_day`, `weather` | string | optional | (`Day`, `Clear`) | Conditions |
| `lighting_style`, `color_temperature` | string | optional | (`Natural`, `5600K Daylight`) | Light |
| `aspect_ratio`, `color_grading`, `depth_of_field` | string | optional | (`16:9`, `Cinematic`, `Medium`) | Frame and grade |
| `full_prompt`, `negative_prompt`, `model_used` | string | optional | (empty, empty, a model name) | What made the picture |
| `generation_timestamp`, `created_date` | string | optional | (now) | Times as text, not checked |
| `is_favorite` | bool | optional | (false) | Marked as a favourite |
| `file_size_bytes`, `image_width`, `image_height` | int | optional | (0) | The file's size |

## Dialogue, actions and narration

A scene's script is three lists: `dialogues` (spoken lines), `actions` and `narrations`. Scene notes (`scene_notes`) sit beside them. None of these has a required key.

The order inside a scene is `chronology_number`: one run of numbers shared by lines, actions and narrations (and by notes and sound notes). The order of the entries in the JSON lists does not decide the playing order.

### Dialogue line

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `uuid` | string | optional | (a new id) | The line's id. Shots link to it, attached items point at it, and the voice file is named after it. Write it |
| `character` | string | optional | (empty) | The speaker: a character's `name`, spelled exactly |
| `text` | string | optional | (empty) | The words |
| `delivery` | string | optional | (none) | The line's **emotion**: how it is spoken, as a direction to the voice, for example "low and shaken, slows on the last words". Without it the line is voiced from `tags` |
| `marked_text` | string | optional | (none) | The line's own words with momentary sounds marked in them, for a voice model that reads such marks (Google's Gemini 3.8 voices): "I'll come. `<sigh>` Tomorrow." The tags are English, in angle brackets. Absent when the line has no marks. It never replaces `text`, and it is ignored when it no longer holds exactly the words of `text` (spaces apart), so a line edited after it was marked is spoken as written |
| `tags` | [string] | optional | (empty) | Short tone words |
| `costumes`, `effects` | [string] | optional | (empty) | Costume pieces and effect cues for this line, as names |
| `chronology_number` | int | optional | (0) | Order inside the scene |
| `global_chronology_number` | int | optional | (0) | Order across the whole project |
| `audio_file_path` | path | optional | (none) | The voice take in use, normally `assets/audio/dialogues/<uuid>.wav`. When the line has no `manual_duration`, the line lasts as long as this file plays, plus 0.15 s |
| `manual_duration` | number | optional | seconds, above 0 (none) | The line's length, set by hand. It wins over the take's length and over the word-count estimate |
| `manual_start_time` | number | optional | seconds from the start of the film (none) | A start placed by hand on the Timeline. **Playback** ignores it |

### Action and narration

The two have the same keys except for the text: `description` on an action, `text` on a narration.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `uuid` | string | optional | (a new id) | The item's id. Shots link to it. Write it |
| `description` (action) or `text` (narration) | string | optional | (empty) | The words |
| `characters` | [string] | optional | (empty) | Names of the characters involved |
| `tags`, `costumes`, `effects` | [string] | optional | (empty) | Tone words, costume pieces, effect cues |
| `color`, `text_color` | string | optional | hex (empty: the theme's colour) | Bubble colours |
| `chronology_number`, `global_chronology_number` | int | optional | (0) | Order, as for a line |
| `parent_dialogue_id` | string | optional | (none) | A line's `uuid` in the same scene. When set, the item is attached to that line and takes no time of its own |
| `manual_duration` | number | optional | seconds, above 0 (none) | The item's length, set by hand. Forgiving: a value of the wrong type is ignored, not an error |
| `manual_start_time` | number | optional | seconds from the start of the film (none) | A start placed by hand on the Timeline |

### Scene note

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `uuid` | string | optional | (a new id) | The note's id |
| `note_type` | string | optional | text, image, link, youtube (`text`) | What `content` holds |
| `content` | string | optional | (empty) | The text, a web address, or a file path |
| `title` | string | optional | (empty) | The note's title |
| `metadata` | {string: string} | optional | (empty) | Extra details, for example about a video |
| `chronology_number` | int | optional | (0) | Order inside the scene |
| `parent_dialogue_id` | string | optional | (none) | A line's `uuid`: attaches the note to that line |

```json
{
  "dialogues": [
    {
      "uuid": "D1A5E0B2-0001-4AAA-9000-000000000001",
      "character": "Noor",
      "text": "He wrote the same line every night. For thirty years.",
      "delivery": "quiet, reading it for the first time, catching on the last words",
      "marked_text": "He wrote the same line every night. <short pause> For thirty years.",
      "tags": ["hushed"],
      "chronology_number": 2,
      "audio_file_path": "assets/audio/dialogues/D1A5E0B2-0001-4AAA-9000-000000000001.wav",
      "manual_duration": 4.6
    }
  ],
  "actions": [
    {
      "uuid": "AC71E0B2-0002-4AAA-9000-000000000002",
      "description": "Noor climbs the last turn of the stair and sets the oil lamp on the floor.",
      "characters": ["Noor"],
      "chronology_number": 1,
      "manual_duration": 7.0
    }
  ],
  "narrations": []
}
```

## Shots and takes

A scene's `shots` are its planned camera shots. A shot has no location of its own: it uses its scene's. No key of a shot is required.

### Shot

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `uuid` | string | optional | (a new id) | The shot's id. Other shots, schedule entries, vision cards and expenses point at it. Write it |
| `shot_id` | int | optional | (0) | The number shown as "Shot #N", unique across the project. Also names the folder `assets/shots/shot_<N>/`. The app renumbers shots 1 to N in story order after a reorder |
| `description` | string | optional | (empty) | What the shot shows. Picture requests are built from it. In an old file with no `description`, a `notes` value is read as the description |
| `notes` | string | optional | (empty) | Your own notes. Not sent to picture requests |
| `camera_description` | string | optional | (empty) | The camera direction in your own words, added to the picture request |
| `characters` | [string] | optional | (empty) | The shot's cast, by character name |
| `cast_is_explicit` | bool | optional | (false) | True: `characters` is the whole cast, even when empty. False: characters named in `description` are added |
| `reference_shot_ids` | [string] | optional | (empty) | `uuid`s of other shots whose pictures travel with this shot's picture request, for continuity |
| `status` | string | optional | Planning, Ready, Shooting, Review, Approved, Not Good (`Planning`) | The shot's stage. Set from take ratings when takes change |
| `camera_angle` | string | optional | Eye Level, Low, High, Dutch, Bird's Eye, Worm's Eye, POV (`Medium`) | The default `Medium` is not one of the app's choices |
| `shot_type` | string | optional | ECU, CU, MCU, MS, MWS, WS, EWS, OTS, 2S, 3S, Group, Insert, Cutaway, POV, Reaction (`Standard`) | The default `Standard` is not one of the app's choices |
| `movement` | string | optional | Static, Pan Left, Pan Right, Tilt Up, Tilt Down, Dolly In, Dolly Out, Dolly Left, Dolly Right, Tracking, Crane Up, Crane Down, Handheld, Steadicam, Zoom In, Zoom Out, Push In, Pull Out, Arc Left, Arc Right, Whip Pan (`Static`) | Camera movement |
| `lens_mm` | int | optional | 16, 24, 28, 35, 50, 85, 100, 135, 200, or any whole number (50) | Lens in millimetres. An old `lens: "50mm"` is also read |
| `aperture` | string | optional | f/1.2 to f/16 (`f/2.8`) | Aperture |
| `lighting_style` | string | optional | Soft key, Hard key, Low-key, High-key, Backlit rim, Silhouette, Practical sources, Candlelight, Neon glow (none) | The key-light mood |
| `duration` | number | optional | seconds (none) | The shot's planned length. For timing it is used only when the shot is linked to no line, action or narration: it then sets the shot's share of the time the linked shots leave free. A string such as "3s" is also read |
| `timeline_position` | number | optional | seconds from the start of the film (none) | A start placed by hand on the Timeline |
| `linked_dialogue_ids`, `linked_action_ids`, `linked_narration_ids` | [string] | optional | (empty) | `uuid`s of lines, actions and narrations in the same scene that this shot covers. All three place the shot in time: it is on screen from the start of the earliest linked item to the end of the latest. An id of an action or narration that has a `parent_dialogue_id` does not count |
| `style_override` | string | optional | (none) | The `id` of a look for this shot |
| `location_angle_id` | string | optional | (none) | The `id` of one of the scene location's `angles` |
| `preview_image` | path | optional | (none) | The **shot preview**, normally `assets/shots/shot_<N>/latest.png` |
| `storyboard_image` | path | optional | (none) | The storyboard sketch drawn from words on this Mac. The Storyboard grid shows it only while the shot has no `preview_image` |
| `sketch_image` | path | optional | (none) | Your hand sketch from the Studio |
| `reference_media` | list | optional | (empty) | Reference pictures and videos: see below |
| `takes` | list | optional | (empty) | Filmed takes: see below |
| `video_path` | path | optional | (none) | The generated clip |
| `video_keyframes` | list | optional | (none) | Keyframe pictures for video: see below |
| `video_prompt`, `video_provider`, `video_generation_job_id` | string | optional | (none) | The last video request: its words, its service and its job |
| `video_quality` | string | optional | Standard, High, Ultra (none) | Video quality |
| `video_resolution` | string | optional | 720p, 1080p (none) | Video size |
| `video_duration` | number | optional | seconds (none) | The clip's length, kept in step with `duration` |
| `item_chronology` | int | optional | (0) | Stored only. Nothing reads it |

### Reference media

Each entry of `reference_media` needs all five keys.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | any | The entry's id |
| `type` | string | **required** | exact: `image`, `video` | What the file is |
| `path` | path | **required** | | The file |
| `caption` | string | **required** | any, may be empty | A caption |
| `timestamp` | date | **required** | a full ISO 8601 time | When it was added |

### Video keyframes

The keys of a keyframe are spelled differently from the rest of the file: `imagePath` and the keys of an annotation are in camel case, and only `custom_prompt` uses an underscore.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | any | The keyframe's id |
| `position` | number | **required** | 0.0 (start) to 1.0 (end) | Where in the clip the keyframe sits |
| `imagePath` | path | optional | (none) | The keyframe picture |
| `label` | string | optional | (empty) | "Start", "End" or your own label |
| `timestamp` | number | optional | seconds (0) | The time inside the clip |
| `custom_prompt` | string | optional | (none) | Your own words for this keyframe |
| `annotations` | list | optional | (none) | Pins on the picture. Each needs `id`, `normalizedX` and `normalizedY` (0 to 1), `text` and `number`; `radius` is optional |

### Filmed take

These are the takes of a shot filmed on set. The kept voice takes of a dialogue line are a different thing and are not in `project.json`: see [Sound](#sound).

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | any | The take's id |
| `take_number` | int | optional | (1) | Take number |
| `rating` | string | optional | exact: `None`, `Circle`, `Alt`, `NG` (`None`) | The rating. Any circled take makes the shot Approved; all NG makes it Not Good; otherwise Review |
| `notes` | string | optional | (empty) | Notes on the take |
| `tags` | [string] | optional | (empty) | Tags |
| `start_timestamp`, `end_timestamp` | date | optional | (none) | When recording started and ended |
| `captured_video_path` | path | optional | (none) | The recorded clip |
| `thumbnail_path` | path | optional | (none) | A set frame of the take, written by the iPad app |
| `duration_seconds` | number | optional | (none) | The take's length |
| `camera_source_file_name`, `external_audio_file_name` | string | optional | (none) | The matching camera file and sound file |
| `camera_clip_name`, `camera_resolution`, `camera_frame_rate`, `camera_iso`, `camera_aperture`, `camera_white_balance`, `camera_timecode`, `camera_lut`, `camera_focus_mode` | string | optional | (none) | Details read off the camera |
| `use_audio_from_video` | bool | optional | (false) | Use the clip's own sound |
| `is_audio_video_synced` | bool | optional | (none) | Whether picture and sound have been synced |
| `sync_offset`, `sync_tone_recording_offset` | number | optional | (none) | Sync offsets in seconds |
| `sync_tone_played_at` | date | optional | (none) | When the sync tone was played |
| `sync_tone_timestamps`, `sync_tone_confidences` | [number] | optional | (none) | Sync tone detections |
| `action_timestamp`, `cut_timestamp`, `action_confidence`, `cut_confidence` | number | optional | (none) | Where "Action" and "Cut" were heard |
| `detected_action_word`, `detected_cut_word` | string | optional | (none) | The words heard |

```json
{
  "uuid": "5B07E0B2-0003-4AAA-9000-000000000003",
  "shot_id": 12,
  "description": "Noor kneels by the lamp housing and lifts the logbook out of the oilcloth.",
  "camera_description": "low, level with the lamp, looking up at her face",
  "characters": ["Noor"],
  "cast_is_explicit": true,
  "shot_type": "MCU",
  "camera_angle": "Low",
  "movement": "Push In",
  "lens_mm": 50,
  "aperture": "f/2.8",
  "lighting_style": "Practical sources",
  "duration": 6,
  "linked_dialogue_ids": ["D1A5E0B2-0001-4AAA-9000-000000000001"],
  "preview_image": "assets/shots/shot_12/latest.png",
  "status": "Review",
  "takes": [
    { "id": "take-12-1", "take_number": 1, "rating": "NG", "notes": "Lamp flickered." },
    { "id": "take-12-2", "take_number": 2, "rating": "Alt" }
  ]
}
```

## Characters

Each entry of `characters` is one character. The rest of the project points at a character by its `name`, not by its id, so the name must be spelled the same everywhere.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The name every other part of the file uses to point at this character |
| `character_id` | string | optional | (the name in lower case with spaces as `_`) | The record's id |
| `role` | string | optional | Protagonist, Antagonist, Supporting, or any text (`Supporting`) | The character's part in the story |
| `color`, `text_color` | string | optional | hex (`#3498db`, `#ffffff`) | The bubble's colour and its text colour |
| `about` | string | optional | (empty) | A short description |
| `gender` | string | optional | male, female, neutral, other (`neutral`) | Used for voice casting and picture requests. Put into lower case when the file is read |
| `age` | int | optional | a whole number (30) | Age in years. A number written as text, such as `"34"`, is also read; any other text becomes 30 |
| `build` | string | optional | Slim, Athletic, Average, Stocky, Heavy (`Average`) | Body build |
| `height_cm`, `weight_kg` | number | optional | (none) | Height and weight |
| `hair_color` | string | optional | a colour word or hex (`#000000`) | Hair colour. Write a word: see "What generation needs to be filled in" |
| `hair_style`, `hair_length` | string | optional | any; length: Bald, Short, Medium, Long, Very Long (`Short`, `Short`) | Hair |
| `eye_color` | string | optional | hex (`#8B4513`) | Eye colour as a swatch |
| `eye_color_description` | string | optional | a colour word (`Brown`) | Eye colour in words |
| `eye_shape`, `facial_structure` | string | optional | any (`Almond`, `Oval`) | Face |
| `skin_tone` | string | optional | a colour word or hex (`#f5deb3`) | Skin tone. Write a word |
| `ethnicity`, `distinguishing_features` | string | optional | (empty) | Free text |
| `costume`, `background_setting` | string | optional | (none) | An older one-line clothing description, and a setting for portraits |
| `avatar` | path | optional | (none) | The small portrait. Where a small picture of the character is shown, the app uses `avatar`, else `base_image`, else `image_front` |
| `base_image` | path | optional | (none) | The master reference picture |
| `base_image_prompt` | string | optional | (none) | The words that made it |
| `image_front`, `image_three_quarter_left`, `image_three_quarter_right`, `image_profile_left`, `image_profile_right`, `image_back`, `image_back_three_quarter_left`, `image_back_three_quarter_right`, `image_face_closeup_front`, `image_face_closeup_three_quarter`, `image_face_closeup_profile`, `image_action_pose` | path | optional | (none) | The angle pictures |
| `face_image_front`, `face_image_three_quarter_left`, `face_image_three_quarter_right`, `face_image_profile` | path | optional | (none) | A face set |
| `body_image_front`, `body_image_three_quarter_left`, `body_image_three_quarter_right`, `body_image_profile` | path | optional | (none) | A body set |
| `costume_image_front`, `costume_image_three_quarter_left`, `costume_image_three_quarter_right`, `costume_image_profile` | path | optional | (none) | A body set in costume |
| `costume_transformation_prompt` | string | optional | (none) | The words that made the costume set |
| `image_style` | string | optional | Photorealistic, Cinematic, Illustration, Anime, Comic Book, Watercolor, Oil Painting, 3D Render (`Photorealistic`) | The style of the character's pictures |
| `image_prompts` | {string: string} | optional | (none) | Picture key to the words that made that picture |
| `image_annotations` | object | optional | (none) | Older pin data on pictures |
| `overview_portrait`, `overview_html` | path, string | optional | (none) | The character sheet's portrait and text |
| `costumes` | list | optional | (none) | The character's wardrobe: see [Props, costumes and the wardrobe plot](#props-costumes-and-the-wardrobe-plot) |
| `active_costume_index` | int | optional | (none) | Which entry of `costumes` the character wears when a scene assigns none |
| `voice` | string | optional | (none) | The voice's name for the voice service (see `06-sound.md`) |
| `voice_style` | string | optional | (none) | How the voice sounds, in your own words |
| `voice_pace` | string | optional | Very Slow, Slow, Normal, Moderate, Fast, Rapid (none) | Speaking pace |
| `voice_accent` | string | optional | (none) | Accent |
| `voice_tone` | string | optional | tones separated by commas: Warm, Cold, Authoritative, Gentle, Intense, Playful, Serious, Mysterious, Defiant, Weary, Bright (none) | Tone |
| `voice_age` | string | optional | Young, Middle-aged, Elderly (none) | The voice's age |
| `voice_personality` | string | optional | Confident, Nervous, Sarcastic, Cheerful, Melancholic, Aggressive, Calm, Dramatic (none) | Personality of the voice |
| `voice_reference` | path | optional | (none) | The character's chosen voice: a sound file, `assets/audio/voices/<character id>/voice.wav`. Every later line of the character that is voiced on this Mac copies it. Written by the app when a voice is chosen (see `04-story-design.md`, "Choose a voice for a character"); absent when none is chosen |
| `voice_reference_text` | string | optional | (none) | The words spoken in that take. The voice-copying model needs them with the take. Absent for a recording kept without its words, which only the voice changer uses: lines are then still spoken from the description |
| `voice_reference_description` | string | optional | (none) | The voice description the take was made from. The app compares it with the present description, to say when the description has changed since the voice was chosen. Absent when the voice is a recording |
| `voice_reference_recording` | string | optional | (none) | The name of the sound file the voice was taken from, when the voice is a recording of a person brought in by the owner (see `04-story-design.md`, "Use a recording of an actor as the voice"). Its presence is what says the voice is a recording and not a take the app made. Absent otherwise |
| `traits` | {string: number} | optional | 0 to 100 for each facet (all 25 facets at 50) | Personality. Forgiving: a list of facet names is also read (each named facet becomes 75), and anything else becomes all 50 |
| `legacy_traits` | {string: number} | optional | (none) | Trait names that are not facets, moved here when the file is read |
| `traits_last_calibrated` | date | optional | (none) | When the traits were last analysed |
| `traits_confidence_score` | number | optional | 0 to 100 (none) | How sure the analysis was |
| `traits_data_sources` | [string] | optional | (empty) | Ids of the scenes the analysis read |
| `traits_ai_reasoning` | string | optional | (none) | The analysis in words |
| `traits_ai_ranges` | object | optional | (none) | Facet name to a low and a high value |
| `full_name`, `nickname`, `occupation`, `affiliation`, `background_story` | string | optional | (none) | Biography |
| `primary_goal`, `secondary_goal`, `hidden_motivation`, `primary_fear`, `weakness`, `flaw`, `character_arc_notes` | string | optional | (none) | Wants, fears and arc |
| `relationships` | {string: string} | optional | (none) | The other character's name to a description. Forgiving: a list here is ignored |
| `first_appearance_scene_id`, `last_appearance_scene_id` | string | optional | (none) | Scene ids |
| `scene_appearances` | [string] | optional | (none) | Scene ids |
| `total_dialogue_lines`, `total_screen_time_seconds` | int, number | optional | (none) | Stored counts. It is not confirmed that the app keeps them current |
| `created_at`, `updated_at` | date | optional | (none) | Full ISO 8601 times |
| `version` | int | optional | (none) | A version number for the record |

The 25 facets of `traits`, in five groups:

| Group | Facets |
|---|---|
| Openness | Creativity, Curiosity, Imagination, Open-mindedness, Artistic Interest |
| Conscientiousness | Organization, Diligence, Reliability, Self-discipline, Ambition |
| Extraversion | Sociability, Energy, Assertiveness, Enthusiasm, Talkativeness |
| Agreeableness | Empathy, Cooperation, Trust, Kindness, Politeness |
| Neuroticism | Anxiety, Moodiness, Sensitivity, Irritability, Self-consciousness |

Facet names are matched without regard to case, spaces, hyphens or underscores, so `self_discipline` is read as `Self-discipline`. Missing facets are added at 50. A name that is not a facet is dropped if it sits at exactly 50 and moved to `legacy_traits` otherwise.

```json
{
  "name": "Noor",
  "character_id": "noor",
  "role": "Protagonist",
  "gender": "female",
  "age": 27,
  "build": "Slim",
  "hair_color": "black",
  "hair_style": "Braided",
  "hair_length": "Long",
  "eye_color": "#3B2A1E",
  "eye_color_description": "Dark brown",
  "skin_tone": "warm brown",
  "distinguishing_features": "a thin scar through the left eyebrow",
  "occupation": "Harbour pilot",
  "base_image": "assets/characters/Noor/face/front.png",
  "image_front": "assets/characters/Noor/face/front.png",
  "voice_pace": "Slow",
  "voice_tone": "Warm, Weary",
  "traits": { "Curiosity": 80, "Trust": 35, "Self-discipline": 70 },
  "relationships": { "Idris": "Her father. She has not forgiven him." }
}
```

## Locations and angles

Each entry of `locations` is one place. A scene points at its place by name (`scenes[].location`). A location can hold named camera angles; a shot points at one of them by the angle's `id` (`shots[].location_angle_id`).

### Location

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | What a scene's `location` must match |
| `uuid` | string | optional | (a new id) | The record's id |
| `description` | string | optional | (empty) | What the place looks like. The first 200 characters go into picture requests |
| `notes` | string | optional | (empty) | Free text |
| `parent_location` | string | optional | (none) | Another location's name, for a place inside a place |
| `location_type` | string | optional | indoor, outdoor, mixed (`mixed`) | Inside or outside |
| `tags` | [string] | optional | (empty) | Tags |
| `address`, `gps_coordinates` | string | optional | (empty) | The real place, and "latitude, longitude" |
| `images` | [path] | optional | (empty) | Every picture of the place |
| `primary_image` | path | optional | (none) | The picture used as the place's reference. It should be one of `images` |
| `reference_images` | [path] | optional | (empty) | Mood and style references |
| `angles` | list | optional | (empty) | Named camera angles: see below |
| `floor_plan_image` | path | optional | (none) | The floor plan picture |
| `floor_plan_data` | {string: string} | optional | (none) | Floor plan layout data. Its contents are not documented |
| `dimensions` | {string: number} | optional | `width`, `length`, `height` in metres (none) | The place's size |
| `style_attributes` | {string: string} | optional | (empty) | Texture, mood, palette, architecture |
| `cinematography_defaults` | {string: string} | optional | (empty) | Preferred angles and lighting |
| `attributes` | {string: string} | optional | (empty) | Older free-form details such as time of day and weather |
| `cinema_scene_data`, `cinema_background_image`, `cinema_reference_image`, `cinema_floor_plan_image`, `cinema_environment_variations` | objects and paths | optional | (none, empty) | Older virtual-camera data. It is not confirmed that any screen still writes them |

### Named angle

Each entry of a location's `angles` is one camera angle on the place. In the app and in mentions it is written `#Place / Angle`.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id at every load when missing) | What a shot's `location_angle_id` holds. Write it |
| `name` | string | optional | (empty) | The angle's name |
| `description` | string | optional | (empty) | What the camera sees |
| `image` | path | optional | (none) | The kept picture of the angle. Absent until the Studio keeps one |
| `camera` | object | optional | (none) | Where the camera stands, for an angle placed on a picture: see below |
| `created_at` | date | optional | (now) | A full ISO 8601 time |

### Camera placement

The `camera` object of an angle. Every key is optional.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `base_picture` | path | optional | (empty) | The location picture or floor plan the camera was placed on |
| `is_floor_plan` | bool | optional | (false) | True when `base_picture` is the floor plan |
| `x`, `y` | number | optional | 0 to 1 (0.5) | The camera's position as a fraction of the picture, measured from the top left |
| `target_x`, `target_y` | number | optional | 0 to 1 (0.5) | The point the camera aims at |

```json
{
  "name": "Lighthouse Lamp Room",
  "uuid": "10CA7E0B-0004-4AAA-9000-000000000004",
  "description": "A round iron room at the top of the tower. A great brass lamp fills the centre; storm glass all round; a narrow gallery door.",
  "location_type": "indoor",
  "images": [
    "assets/locations/Lighthouse_Lamp_Room/primary.png",
    "assets/locations/Lighthouse_Lamp_Room/night.png"
  ],
  "primary_image": "assets/locations/Lighthouse_Lamp_Room/primary.png",
  "angles": [
    {
      "id": "A9613E0B-0005-4AAA-9000-000000000005",
      "name": "From the stair",
      "description": "Looking up from the last turn of the stair, the lamp against the glass.",
      "image": "assets/locations/Lighthouse_Lamp_Room/angles/A9613E0B-0005-4AAA-9000-000000000005/preview_20261227_101500.png",
      "camera": {
        "base_picture": "assets/locations/Lighthouse_Lamp_Room/primary.png",
        "is_floor_plan": false,
        "x": 0.2, "y": 0.8, "target_x": 0.55, "target_y": 0.4
      },
      "created_at": "2026-12-27T10:15:00Z"
    }
  ]
}
```

## Props, costumes and the wardrobe plot

### Prop

Each entry of `props` is one prop. A scene lists its props by name in `scenes[].props`. A shot has no props key: a prop reaches a shot only through a `$Prop` mention in the shot's text. Every key is optional.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`prop_` and 12 characters, new at every load when missing) | The record's id. Write it |
| `name` | string | optional | (empty) | What a scene's `props` entries must match |
| `thumbnail` | path | optional | (none) | The prop's concept picture |
| `description`, `detailed_specs` | string | optional | (empty) | How it looks; how it is built |
| `category` | string | optional | Weapon, Furniture, Food, Document, or any text (empty) | Kind of prop |
| `tags` | [string] | optional | (empty) | Tags |
| `acquisition_type` | string | optional | Own, Rental, Purchase, Build, Borrow (none) | How you get it |
| `source` | string | optional | (none) | The vendor or owner |
| `acquisition_cost`, `rental_daily_rate`, `deposit_amount` | number | optional | (none) | Money. Not linked to the budget |
| `rental_start_date`, `rental_end_date`, `purchase_date`, `return_date` | string | optional | (none) | Dates as text, not checked |
| `quantity`, `quantity_hero`, `quantity_stunt` | int | optional | (none) | How many |
| `storage_location`, `barcode_id` | string | optional | (none) | Where it is kept |
| `continuity_states` | list | optional | (none) | The prop's condition scene by scene: see below |
| `continuity_notes` | string | optional | (none) | Continuity notes |
| `continuity_critical` | bool | optional | (none) | True when continuity matters for this prop |
| `props_master_id`, `props_master_name` | string | optional | (none) | A crew member's `id`, and their name as a text copy |
| `requires_fabrication` | bool | optional | (none) | True when the prop must be built |
| `fabrication` | object | optional | (none) | Build details: see below |
| `scene_names` | [string] | optional | (none) | Names of the scenes the prop is in. A second record of the same fact as `scenes[].props`; it is not confirmed that the app keeps the two in step |
| `first_appearance_scene`, `last_appearance_scene` | string | optional | (none) | Scene names |
| `reference_photos` | [path] | optional | (empty) | Reference photos |
| `receipt_path` | path | optional | (none) | A receipt |
| `notes`, `handling_instructions`, `safety_notes` | string | optional | (empty) | Free text |
| `status` | string | optional | Available, In Use, Damaged, Lost, Returned (none) | Where the prop stands |
| `created_date`, `modified_date` | string | optional | (none) | Dates as text |

A continuity state (an entry of `continuity_states`): `id` (default `cont_` and 12 characters), `scene_name` (a scene's name), `condition` (Pristine, Aged, Damaged, Destroyed, Hero, Stunt; default `Pristine`), `description`, `reference_photos` (paths), `notes`, `created_date` (text). All optional.

The `fabrication` object: `materials_needed` (list of text), `dimensions`, `weight`, `construction_notes`, `reference_images` (paths), `blueprints_path`, `estimated_build_time`, `builder_assigned` (a crew member's name), `completion_status` (Not Started, In Progress, Complete; default `Not Started`). All optional.

### Wardrobe costume

A character's wardrobe is the list `costumes` inside that character. This is the detailed costume record, and the only one the wardrobe plot uses.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The costume's name |
| `costume_id` | string | optional | (the name in lower case with `_`, then `_` and 8 random characters: a different id at every load when missing) | What a scene's `costume_assignments` holds. Always write it |
| `description` | string | optional | (empty) | What the costume is |
| `image_front`, `image_three_quarter_left`, `image_three_quarter_right`, `image_profile`, `image_back`, `image_full_body` | path | optional | (none) | The costume's pictures |
| `era`, `style_category`, `primary_fabric` | string | optional | (none) | Period, style, fabric |
| `color_palette` | [string] | optional | hex codes (none) | Colours |
| `garment_top`, `garment_bottom`, `footwear`, `outerwear`, `headwear` | string | optional | (none) | The garments |
| `accessories` | [string] | optional | (none) | Accessories |
| `status` | string | optional | Concept, Sourcing, Fitting, Ready, Retired (none; a costume made in the app starts at `Concept`) | Where the costume stands |
| `scene_ids` | [string] | optional | (none) | Ids of the scenes it is worn in |
| `change_number` | int | optional | 1, 2, 3 (none) | Wardrobe change number |
| `script_day` | string | optional | for example "Day 2" (none) | The story day |
| `sfx_requirements`, `director_notes` | string | optional | (none) | Free text |
| `reference_images` | list | optional | (none) | Outfit photos. Each entry needs all of `id`, `label` and `image_path` |
| `transformation_prompt` | string | optional | (none) | The words that put the character into the costume |
| `created_at` | date | optional | (none) | A full ISO 8601 time |

### Project costume list

The top-level `costumes` list is an older, simple list, separate from the wardrobes inside characters. The wardrobe plot does not use it.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The costume's name |
| `uuid` | string | optional | (a new id) | The record's id |
| `character` | string | optional | (none) | A character's name |
| `image` | path | optional | (none) | A picture |
| `notes` | string | optional | (empty) | Free text |

### The wardrobe plot

The wardrobe plot is not a list of its own. It is three things read together:

1. each character's `costumes`, each with a `costume_id`;
2. each scene's `costume_assignments`: character name to `costume_id`. A character with no entry in a scene wears their active costume (`active_costume_index`) or their first;
3. on each costume, `scene_ids`, `change_number` and `script_day`, which describe the same plot from the costume's side.

It is not confirmed that the app keeps 2 and 3 in step, so a script should write both.

```json
{
  "characters": [
    {
      "name": "Noor",
      "costumes": [
        {
          "costume_id": "noor_oilskin_4f2a9c1d",
          "name": "Oilskin",
          "description": "A long yellow oilskin coat, patched at the elbow, over a grey wool jumper.",
          "outerwear": "Yellow oilskin coat",
          "footwear": "Black rubber boots",
          "status": "Ready",
          "scene_ids": ["A3D2C9F0-1B7E-4E0A-8C3D-5F6A7B8C9D01"],
          "change_number": 2,
          "image_front": "assets/characters/Noor/costumes/Oilskin/front.png"
        }
      ]
    }
  ],
  "props": [
    {
      "id": "prop_7c1e02b9a4d3",
      "name": "Logbook",
      "category": "Document",
      "description": "A salt-stained keeper's logbook bound in black oilcloth.",
      "thumbnail": "assets/props/Logbook/concept_1.png"
    }
  ]
}
```

### Lighting and effects lists

The top-level `lighting` and `effects` lists are simple libraries. No screen in the app that can be reached today edits `lighting`, and it is not confirmed which screen writes `effects`. The top-level `effects` key is this library, not the Editor's effects.

| List | Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|---|
| `lighting` | `name` | string | **required** | any | The light's name |
| `lighting` | `uuid` | string | optional | (a new id) | The record's id |
| `lighting` | `type` | string | optional | Spot, Flood, Key, Fill, Back (`Spot`) | Kind of light |
| `lighting` | `color` | string | optional | hex (`#ffffff`) | Colour |
| `lighting` | `intensity` | number | optional | 0.0 to 1.0 (1.0) | Brightness |
| `lighting` | `position` | string | optional | Front, Back, Side (`Front`) | Where it stands |
| `lighting` | `notes` | string | optional | (empty) | Free text |
| `effects` | `name` | string | **required** | any | The effect's name |
| `effects` | `uuid` | string | optional | (a new id) | The record's id |
| `effects` | `category` | string | optional | Atmospheric, Smoke, Rain, Fog, Particle (`Atmospheric`) | Kind of effect |
| `effects` | `params` | object | optional | (empty) | Settings. Forgiving: values may be text, numbers or true/false, and all are stored as text |
| `effects` | `notes` | string | optional | (empty) | Free text |

## The vision board

Three top-level lists hold the vision boards: `beats` (the cards), `vision_boards` (the boards) and `vision_connectors` (the cords between cards). The key for the cards is `beats`, an old name that every saved project uses: do not rename it.

### Card

Every key of a card is optional.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id at every load when missing) | The card's id. Connectors and `stuck_to` point at it. Write it |
| `card_type` | string | optional | image, text, color_palette, video, texture, lighting, location, frame, shot_strip, link (`image`) | What kind of card it is. An unknown value loads; how it is drawn is not confirmed |
| `board_id` | string | optional | (`master`) | The `id` of the board the card is on |
| `title`, `description` | string | optional | (empty) | The card's title and description |
| `text` | string | optional | (empty) | The body of a text card |
| `text_style` | string | optional | title, section, quote, caption, note, tag (none) | How the text is set |
| `text_color` | string | optional | hex (`#FFFFFF`) | Text colour |
| `image_path` | path | optional | (none) | The card's picture |
| `image_paths` | [path] | optional | (empty) | The pictures of a shot-strip card, in order |
| `video_url`, `source_url`, `credit` | string | optional | (none) | A video address; where the reference came from; who to credit |
| `reference_note` | string | optional | (none) | A caption, for example "35mm anamorphic · backlit · dusk" |
| `color_palette` | [string] | optional | hex codes (empty) | The colours of a palette card |
| `size` | string | optional | small, medium, large (`medium`) | Card size |
| `paper` | string | optional | cream, bond, kraft, newsprint, ruled, graph, sticky, aged (none: cream) | The paper it is on |
| `department` | string | optional | cinematography, production_design, costume, makeup, lighting, vfx, sound, general (none) | Which department it is for |
| `pinned` | bool | optional | (false) | Pinned in place |
| `canvas_x`, `canvas_y` | number | optional | (none: placed automatically) | Position on the wall |
| `canvas_width`, `canvas_height` | number | optional | (none) | Size on the wall |
| `z_order` | number | optional | (0) | Stacking order: higher is on top |
| `rotation` | number | optional | degrees (none: flat) | Tilt |
| `stuck_to` | string | optional | (none) | Another card's `id`. A card stuck to another moves with it |
| `linked_scene_id` | string | optional | (none) | A scene's id |
| `linked_shot_id` | string | optional | (none) | A shot's id. When set, `linked_scene_id` should hold that shot's scene |
| `linked_label` | string | optional | (none) | The label shown for the link, for example "SC 12" |
| `character` | string | optional | (none) | A character's name |
| `sequence_name`, `scene_name` | string | optional | (none) | An older link by name |
| `position` | int | optional | (0) | Order in the older list layout |
| `tags`, `props`, `costumes`, `effects` | [string] | optional | (empty) | Older lists. It is not confirmed that any board screen still shows them |

### Board

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | any | What a card's `board_id` holds |
| `name` | string | **required** | any | The board's name |
| `texture` | string | optional | plaster, cork, linen, felt (none: plaster) | The wall's material. An unknown value falls back to plaster |

A card whose `board_id` names a board that is missing from `vision_boards` still loads.

### Connector

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | any | The connector's id |
| `from_card_id`, `to_card_id` | string | **required** | card ids | The two cards it joins |
| `board_id` | string | optional | (`master`) | The board it is on |
| `label` | string | optional | (empty) | The text on the cord |
| `thread` | string | optional | crimson, ink, navy, forest, mustard, jute, cotton, violet (none: crimson) | The cord's colour |
| `thickness` | number | optional | (none: standard) | The cord's weight |

```json
{
  "vision_boards": [{ "id": "master", "name": "Look", "texture": "cork" }],
  "beats": [
    {
      "id": "card-lamp-01",
      "card_type": "image",
      "board_id": "master",
      "title": "Lamp light on wet glass",
      "image_path": "assets/visionboard/lamp_glass.png",
      "reference_note": "practical only · amber against blue",
      "canvas_x": 120, "canvas_y": 80,
      "linked_scene_id": "A3D2C9F0-1B7E-4E0A-8C3D-5F6A7B8C9D01",
      "linked_label": "SC 4"
    },
    {
      "id": "card-palette-01",
      "card_type": "color_palette",
      "board_id": "master",
      "title": "Night interior",
      "color_palette": ["#0B1D2A", "#C8862A", "#F2E3C6"]
    }
  ],
  "vision_connectors": [
    { "id": "cord-01", "from_card_id": "card-palette-01", "to_card_id": "card-lamp-01", "label": "night interiors", "thread": "mustard" }
  ]
}
```

## Sound

Sound is stored in four places: on each character (the voice), on each dialogue line (the voice take in use), in the top-level `soundtracks` list (music), and in each scene's `sound_notes`. There is no separate list of music cues: a piece of music is a soundtrack, and a note about music is a sound note with `sound_type` set to `music`. The `sfx_cues` list is about effects on set, not sound: see [Production](#production).

### A line's voice and its takes

A character's voice is the `voice` and `voice_*` keys in [Characters](#characters). A line's **emotion** is its `delivery` key. Sounds marked inside a line's words, for Google's Gemini 3.8 voices, are its `marked_text` key: see [Dialogue, actions and narration](#dialogue-actions-and-narration).

The take in use for a line is one file, `assets/audio/dialogues/<line uuid>.wav`, pointed at by the line's `audio_file_path`. Nothing else about takes is in `project.json`. The earlier takes of a line are kept in `assets/audio/dialogues/takes/<line uuid>/` as `take-1.wav`, `take-2.wav` and so on, with an index file `takes.json`:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `takes` | list | **required** | | The kept takes: see the next rows |
| `takes[].id` | string | **required** | `take-<n>` | The take's id |
| `takes[].file` | path | **required** | | The take's sound file |
| `takes[].direction` | string | **required** | may be empty | How it was to be spoken, as the voice was told |
| `takes[].note` | string | **required** | may be empty | What was asked for, in a few words |
| `takes[].kind` | string | **required** | voiced, edited, answer, changed, recorded | How the take was made. `answer` is a take made for a request and not yet chosen. `changed` is a take made by the voice changer from another take of the line. `recorded` is a sound file of the person's own, used as the take |
| `takes[].made` | date | **required** | a full ISO 8601 time | When it was made |
| `takes[].phrase`, `takes[].base` | object, string | optional | (none) | For an answer: the phrase that was directed (`words`, `direction`) and the whole-line direction it was made with |
| `takes[].source` | string | optional | (none) | For a changed take: the `id` of the take it was made from. Putting the original back makes that take the one in use |
| `takes[].reference` | string | optional | (none) | For a changed take: a short mark of the reference recording it was changed to (twelve hex digits, from the file's contents). The app compares it with the character's present reference to tell which takes are in that voice |
| `takes[].maker` | object | optional | (none) | Who made the take: `service` (google, elevenlabs, device, file, changer), `model`, `modelId`, `voice`, `online`, `made`, and where they apply `file`, `from`, `reference`, `edited`, `joined`; `bytes` and `mark` name the sound it describes. Absent on a take kept before the app recorded this |
| `current` | string | optional | (none) | The `id` of the take in use |
| `base` | string | **required** | may be empty | How the whole line is spoken |
| `phrases` | list | **required** | may be empty | Directions for parts of the line, each with `words` and `direction` |

The app writes this file. A `takes.json` that cannot be read is treated as no kept takes. A changed take is a WAV file at 44.1 kHz. Takes voiced by Google or on this Mac are at 24 kHz. A take made from a file of the person's own keeps the file's sample rate.

Who made the take in use is kept beside it, in `assets/audio/dialogues/<line uuid>.maker.json`: an object with `maker` (the same keys as `takes[].maker`) and, while an edited sound's first version is kept, `first`, the maker of that first version. The app believes the record only while `bytes` and `mark` match the sound file, so a sound replaced by hand reads as not recorded. The app writes this file; do not write it by hand.

### Soundtrack

Each entry of `soundtracks` is one imported music, ambience or effects file placed on the Timeline. Every key is optional.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id) | The track's id |
| `name` | string | optional | (`Soundtrack`) | The track's name |
| `audio_file_path` | path | optional | (empty) | The sound file, normally under `assets/audio/soundtracks/` |
| `start_time_offset` | number | optional | seconds (0) | Where the track starts, from the start of the film |
| `duration` | number | optional | seconds (0) | The length of the sound. Stored, not measured when the file is read: a script must write the real length |
| `volume` | number | optional | 0 to 1 (1.0) | Level |
| `is_muted` | bool | optional | (false) | Muted |
| `fade_in`, `fade_out` | number | optional | seconds, never negative (0) | Playback brings the track up to its level over the fade in, and down to silence over the fade out at its end |
| `color` | string | optional | hex (`#00BCD4`) | The waveform's colour |
| `waveform_samples` | [number] | optional | (empty) | About 4,096 loudness values worked out when the file is imported in the app. With an empty list no waveform is drawn; it is not confirmed that the app works them out later |
| `sort_order` | int | optional | (0) | Order among the tracks |

### Sound note

Each entry of a scene's `sound_notes` describes a sound the scene needs and can carry a sound file. Every key is optional.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `uuid` | string | optional | (a new id) | The note's id |
| `description` | string | optional | (empty) | The sound, in words |
| `sound_type` | string | optional | ambient, music, effects, dialogue_sfx (`ambient`) | Kind of sound |
| `audio_file_path` | path | optional | (none) | The attached sound file, normally under `assets/audio/sound/` |
| `volume` | int | optional | 0 to 100 (100) | Level. A value outside the range is pulled into it |
| `loop` | bool | optional | (false) | Repeat the sound for as long as it runs |
| `fade_in_duration`, `fade_out_duration` | number | optional | seconds, never negative (0) | Fades |
| `start_time`, `end_time` | number | optional | seconds (none) | When the sound starts and ends, as seconds of the whole film. Used only when the note is attached to no line and has no anchor and no pin |
| `chronology_number` | int | optional | (0) | Order inside the scene |
| `parent_dialogue_id` | string | optional | (none) | A line's `uuid`: attaches the note to that line, and it starts with the line |
| `anchor_id` | string | optional | (none) | What the note is held against: the `uuid` of a line, action or narration of its scene, or the scene's own `uuid`. It starts `anchor_offset` seconds from that item's `anchor_edge` and moves with it. An id that is no longer in the scene is ignored |
| `anchor_edge` | string | optional | start, end (`start`) | Which edge of the anchor |
| `anchor_offset` | number | optional | seconds; negative is before the edge (0) | How far from that edge |
| `manual_start_time` | number | optional | seconds of the whole film (none) | A pin: the note starts at this second and stays there. It wins over an anchor |
| `manual_duration` | number | optional | seconds (none) | How long it runs, set by trimming the note on the Timeline |
| `tags` | [string] | optional | (empty) | Tags |
| `reference_url` | string | optional | (none) | A reference recording |
| `timestamp_start`, `timestamp_end` | string | optional | for example "01:23" (none) | The part of the reference that matters |

```json
{
  "soundtracks": [
    {
      "id": "8E3C2A10-0006-4AAA-9000-000000000006",
      "name": "Storm theme",
      "audio_file_path": "assets/audio/soundtracks/8E3C2A10-0006-4AAA-9000-000000000006.mp3",
      "start_time_offset": 12.0,
      "duration": 94.5,
      "volume": 0.6
    }
  ],
  "sound_notes": [
    {
      "uuid": "50AD7E0B-0007-4AAA-9000-000000000007",
      "description": "Wind through the gallery door, rising",
      "sound_type": "ambient",
      "audio_file_path": "assets/audio/sound/gallery_wind.wav",
      "volume": 70,
      "loop": true,
      "fade_in_duration": 1.5,
      "parent_dialogue_id": "D1A5E0B2-0001-4AAA-9000-000000000001"
    }
  ]
}
```

In the example, `sound_notes` belongs inside a scene and `soundtracks` at the top level.

> **For agents:** the `sound_*` MCP tools write these parts for you and keep the files and keys in step: `sound_voice_set` (a character's voice keys), `sound_line_direct` (a line's `delivery`, and its `marked_text`, which the tool checks against the line's words and against the sounds the voice model knows), `sound_lines_voice` and `sound_take_use` (a line's take and `audio_file_path`), `sound_music_add` and `sound_music_update` (`soundtracks`), `sound_note_add` and `sound_note_update` (`sound_notes`). They change the open project; some spend money. See `11-agents-and-mcp.md`. `project_put` (MCP) writes every other key here: for example a line's `manual_duration` with `kind: "dialogue"` (`null` clears it), or a sound note's `start_time` with `kind: "sound_note"`.

## Production

Production planning is stored in top-level lists. Every key in this section is optional unless marked.

> **For agents:** `project_list`, `project_get`, `project_put` and `project_delete` (MCP) read and write these lists with `kind: "schedule_item"`, `"gantt_task"`, `"cast_member"`, `"crew_member"`, `"team"`, `"equipment"` or `"equipment_allocation"`; the budget is the `project_budget` key of `kind: "project"`, whose lists (`categories`, `expenses`, `purchase_orders`) are replaced whole. They change the project at once and spend nothing, and no plan is checked, although the app's **Production** section needs the Creator plan. The three cue lists have no tool. The in-app Assistant has its own production tools (see `10-assistant.md`).

### Schedule entry

There is no separate "shooting day" record. A shooting day is every entry of `schedule_items` that has the same `shoot_date`.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`sched_` and 12 characters, new at every load when missing) | The entry's id. Plan tasks and other entries point at it. Write it |
| `scene_id` | string | optional | (none) | The scene's id |
| `scene_name`, `sequence_name` | string | optional | (empty) | Text copies for display |
| `shot_ids` | [string] | optional | (empty) | Ids of the shots to film. The app fills it with every shot of the scene |
| `shoot_date` | string | optional | `YYYY-MM-DD` (none) | The day. An entry with no date never appears on the plan |
| `time_slot` | string | optional | Morning, Afternoon, Evening, Night, Full Day (`Full Day`) | Part of the day |
| `estimated_duration_hours` | number | optional | hours (4.0) | How long it takes. On the plan: hours ÷ 8, rounded up, at least 1 day |
| `status` | string | optional | Planned, Scheduled, In Progress, Complete, Cancelled, Postponed; the plan also knows Confirmed and Shot (`Planned`) | Where the entry stands |
| `location` | string | optional | (empty) | A location's name |
| `location_address`, `location_gps` | string | optional | (empty) | The real place |
| `required_actors` | [string] | optional | (empty) | Character names. The app fills it with the scene's speaking characters |
| `required_crew` | [string] | optional | (empty) | Crew members' names or roles |
| `required_equipment` | [string] | optional | (empty) | Equipment, as text. Whether names or ids is not confirmed |
| `required_props` | [string] | optional | (empty) | Prop names, copied from the scene's `props` |
| `call_time`, `wrap_time` | string | optional | `HH:MM` (none) | Call and wrap |
| `production_notes`, `weather_requirements`, `backup_plan`, `special_requirements` | string | optional | (empty) | Free text |
| `estimated_cost` | number | optional | (0) | Expected cost. Not linked to the budget |
| `actual_cost` | number | optional | (none) | Real cost |
| `completion_percentage` | int | optional | 0 to 100 (0) | Progress |
| `priority` | int | optional | 1 (highest) to 5 (3) | Priority |
| `depends_on` | [string] | optional | (empty) | Ids of other schedule entries |
| `color` | string | optional | hex (none) | Calendar colour |
| `created_date`, `modified_date`, `created_by` | string | optional | (now, now, empty) | Record details, as text |

### Plan task

Each entry of `gantt_tasks` is one task on the production plan.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`gantt_` and 12 characters, new at every load when missing) | The task's id. Write it |
| `name`, `task_description`, `notes` | string | optional | (empty) | The task |
| `category` | string | optional | exact: `Shooting`, `Pre-Production`, `Post-Production`, `Props`, `Wardrobe`, `Locations`, `Cast/Talent`, `Crew`, `Equipment`, `VFX`, `Sound`, `Custom` (`Custom`) | The task's category, which also sets its default colour |
| `is_milestone` | bool | optional | (false) | A milestone |
| `schedule_item_id` | string | optional | (none) | A schedule entry's `id`. A task linked this way is a copy of its schedule entry: the app overwrites its name, dates, length, status, progress, priority, location, people, equipment, props, notes and costs from the entry. Leave it out for a free-standing task |
| `start_date` | string | optional | `YYYY-MM-DD` (empty) | Start |
| `end_date` | string | optional | `YYYY-MM-DD` (none) | End. When absent, the end is the start plus `duration_days` minus one |
| `duration_days` | int | optional | (1) | Length in days |
| `depends_on` | [string] | optional | (empty) | Ids of other tasks |
| `dependency_type` | string | optional | (`FS`) | Stored only. Nothing reads it |
| `parent_task_id` | string | optional | (none) | Another task's id, for grouping |
| `status` | string | optional | Not Started, In Progress, Complete, On Hold, Cancelled (`Not Started`) | Where the task stands |
| `completion_percentage` | int | optional | 0 to 100 (0) | Progress |
| `priority` | int | optional | 1 to 5 (3) | Priority |
| `assigned_cast_ids`, `assigned_crew_ids` | [string] | optional | (empty) | Ids of cast members and crew members |
| `assigned_character_names` | [string] | optional | (empty) | Character names |
| `required_prop_ids`, `required_equipment_ids` | [string] | optional | (empty) | Ids of props and of equipment items |
| `location_names`, `costume_names` | [string] | optional | (empty) | Location names and costume names |
| `custom_tags` | [string] | optional | (empty) | Tags |
| `color` | string | optional | hex (none: the category's colour) | Bar colour |
| `estimated_cost` | number | optional | (0) | Expected cost |
| `actual_cost` | number | optional | (none) | Real cost |
| `sort_order` | int | optional | (0) | Order in the list |
| `created_date`, `modified_date` | string | optional | `YYYY-MM-DD` (today) | Record dates, as text |

### Cast member

Each entry of `cast_members` is a performer. A cast member is tied to a character by `character_name`.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`cast_` and 12 characters, new at every load when missing) | The record's id. Teams and plan tasks point at it. Write it |
| `actor_name` | string | optional | (empty) | The performer |
| `character_name` | string | optional | (empty) | A character's name, spelled exactly |
| `character_description` | string | optional | (empty) | Free text |
| `role_type` | string | optional | Principal, Supporting, Background, Extra, Stunt Double (`Principal`) | Kind of role |
| `union_status` | string | optional | SAG-AFTRA, Non-Union, Equity (`Non-Union`) | Union |
| `payment_type` | string | optional | Daily Rate, One Time (`Daily Rate`) | How they are paid |
| `daily_rate`, `one_time_payment`, `overtime_rate` | number | optional | (0) | Pay |
| `email`, `phone`, `address` | string | optional | (empty) | Contact |
| `emergency_contact_name`, `emergency_contact_phone`, `emergency_contact_relationship` | string | optional | (empty) | Emergency contact |
| `agent_name`, `agent_company`, `agent_phone`, `agent_email` | string | optional | (empty) | Agent |
| `height`, `hair_color`, `eye_color`, `wardrobe_size`, `wardrobe_notes`, `special_requirements` | string | optional | (empty) | The performer's own details |
| `photo_path` | path | optional | (empty) | A photo |
| `availability_notes`, `notes`, `contract_notes` | string | optional | (empty) | Free text |
| `contract_signed`, `contract_managed_externally` | bool | optional | (false) | Contract state |
| `external_management_system` | string | optional | (empty) | Where the contract is managed |
| `created_date`, `modified_date` | string | optional | (now) | Record dates, as text |

### Crew member

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`crew_` and 12 characters, new at every load when missing) | The record's id. Write it |
| `name` | string | optional | (empty) | The person. A schedule entry's `required_crew` is matched against this |
| `role` | string | optional | Director, DP, Gaffer, Sound, Editor, or any text (empty) | The job. Also matched against `required_crew` |
| `department` | string | optional | Camera, Lighting, Sound, Art, Wardrobe, Makeup, Post, or any text (`Production`) | Department |
| `employment_type` | string | optional | Staff, Freelance, Intern, Volunteer (`Freelance`) | Kind of engagement |
| `payment_type` | string | optional | Daily Rate, One Time (`Daily Rate`) | How they are paid |
| `daily_rate`, `one_time_payment`, `overtime_rate`, `kit_fee` | number | optional | (0) | Pay |
| `email`, `phone`, `emergency_contact`, `emergency_phone` | string | optional | (empty) | Contact |
| `start_date`, `end_date` | string | optional | (none) | Dates as text |
| `skills`, `equipment_owned` | [string] | optional | (empty) | What they can do and bring |
| `certifications`, `availability_notes`, `notes` | string | optional | (empty) | Free text |
| `photo_path` | path | optional | (empty) | A photo |
| `contract_signed`, `w9_received`, `contract_managed_externally` | bool | optional | (false) | Paperwork |
| `external_management_system` | string | optional | (empty) | Where the paperwork is managed |
| `created_date`, `modified_date` | string | optional | (now) | Record dates, as text |

### Team

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`team_` and 12 characters) | The team's id |
| `name`, `description`, `notes` | string | optional | (empty) | The team |
| `team_type` | string | optional | Shooting Unit, Department, Special Team (`Shooting Unit`) | Kind of team |
| `cast_member_ids` | [string] | optional | (empty) | Ids of cast members |
| `crew_member_ids` | [string] | optional | (empty) | Ids of crew members |
| `team_lead_id` | string | optional | (none) | A crew member's id |
| `created_date`, `modified_date` | string | optional | (now) | Record dates, as text |

No other part of the file points at a team.

### Budget and expenses

`project_budget` is one object. The separate top-level `budget` key is only a line of free text.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `total_budget` | number | optional | (0) | The whole budget |
| `currency` | string | optional | a currency code (`USD`) | Currency |
| `contingency_percentage` | number | optional | a fraction (0.10) | Contingency: 0.10 is 10 % |
| `fringe_rate` | number | optional | a fraction (0.30) | Fringe rate |
| `ai_budget_limit` | number | optional | (0) | A limit for AI services |
| `ai_production_estimates` | {string: number} | optional | (none) | Estimates of AI video cost |
| `categories` | list | optional | (empty) | The budget lines: see below |
| `expenses` | list | optional | (empty) | Money spent: see below |
| `purchase_orders` | list | optional | (empty) | Purchase orders: see below |

A budget line (an entry of `categories`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `name` | string | **required** | any | The line's name. An expense's `category` holds this name |
| `id` | string | optional | (a new id) | The line's id |
| `allocated`, `spent` | number | optional | (0) | Budgeted and actual |
| `description` | string | optional | (empty) | Free text |
| `category_group` | string | optional | ATL, BTL, Post, Other (empty) | Which part of the top sheet it belongs to |
| `account_code` | string | optional | for example `1100` (empty) | Account code |
| `is_custom` | bool | optional | (false) | A line you added |

An expense (an entry of `expenses`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id) | The expense's id |
| `date` | string | optional | `YYYY-MM-DD` (today) | The day, as text |
| `category` | string | optional | (empty) | A budget line's name |
| `amount` | number | optional | (0) | The amount |
| `description`, `vendor` | string | optional | (empty) | What it was for and who was paid. `vendor` is free text |
| `department`, `account_code` | string | optional | (empty) | Accounting details |
| `payment_method` | string | optional | Check, Card, PettyCash, Wire, PO (`Card`) | How it was paid |
| `status` | string | optional | Pending, Approved, Paid (`Pending`) | Where it stands |
| `purchase_order_id` | string | optional | (none) | A purchase order's `id` |
| `scene_id`, `shot_id` | string | optional | (none) | A scene's id; a shot's id |
| `equipment_id` | string | optional | (none) | An equipment item's `id` |
| `location_id` | string | optional | (none) | A location. Whether it holds the location's `uuid` or name is not confirmed |
| `receipt_path` | path | optional | (none) | A receipt picture or PDF |
| `is_qualifying_expense` | bool | optional | (false) | Counts toward a tax incentive |
| `added_by` | string | optional | (empty) | Who entered it |

A purchase order (an entry of `purchase_orders`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id) | What an expense's `purchase_order_id` holds |
| `po_number` | string | optional | for example `PO-001` (empty) | The order's number |
| `vendor`, `department`, `account_code`, `description`, `notes`, `approved_by` | string | optional | (empty) | Details |
| `amount` | number | optional | (0) | The amount |
| `status` | string | optional | Draft, Approved, Committed, Paid, Cancelled (`Draft`) | Where it stands |
| `date_created` | string | optional | `YYYY-MM-DD` (today) | Created |
| `date_approved`, `date_paid` | string | optional | (none) | Approved and paid, as text |
| `scene_id` | string | optional | (none) | A scene's id |
| `attachments` | [path] | optional | (empty) | Attached files |

### Equipment

An equipment item (an entry of `equipment_library`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`equip_` and 12 characters, new at every load when missing) | The item's id. Allocations, plan tasks and expenses point at it. Write it |
| `name` | string | optional | (empty) | The item |
| `category` | string | optional | Camera, Lighting, Sound, Grip, Electric, G&E, Post, or any text (`Camera`) | Kind of equipment |
| `subcategory`, `manufacturer`, `model`, `description`, `serial_number` | string | optional | (empty) | Details |
| `quantity_owned`, `quantity_available` | int | optional | (0) | How many |
| `is_rental` | bool | optional | (false) | Rented |
| `rental_company` | string | optional | (empty) | Who it is rented from |
| `rental_daily_rate`, `rental_weekly_rate` | number | optional | (0) | Rental cost |
| `specs` | {string: string} | optional | (empty) | Specifications. Every value must be text |
| `condition` | string | optional | Excellent, Good, Fair, Needs Repair (`Good`) | Condition |
| `purchase_date`, `last_maintenance_date`, `next_maintenance_due` | string | optional | (none) | Dates as text |
| `storage_location`, `notes` | string | optional | (empty) | Free text |
| `responsible_crew_member_id` | string | optional | (none) | A crew member's id |
| `responsible_crew_member_name` | string | optional | (empty) | Their name, as a text copy |
| `rental_managed_externally` | bool | optional | (false) | Rental handled elsewhere |
| `external_management_system` | string | optional | (empty) | Where |
| `created_date`, `modified_date` | string | optional | (now) | Record dates, as text |

An allocation (an entry of `equipment_allocations`) reserves an item for the whole production or for named days:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (`alloc_` and 12 characters) | The allocation's id |
| `equipment_item_id` | string | optional | (empty) | An equipment item's `id` |
| `allocation_mode` | string | optional | exact: `full_production`, `specific_days` (`full_production`) | Whole production or named days |
| `allocated_dates` | [string] | optional | `YYYY-MM-DD` (empty) | The days, for `specific_days`. An allocation applies on a shooting day when this list contains that day's `shoot_date` text |
| `quantity_allocated` | int | optional | (1) | How many |
| `notes` | string | optional | (empty) | Free text |

### Light, SFX and support cues

Three top-level lists hold timed cues drawn as lanes on the Timeline: `light_cues`, `sfx_cues` (effects on set such as smoke and rain, not sound) and `support_cues` (stage work such as a prop move). In all three, `start_time` and `duration` are seconds on the whole film, and several keys accept exact values only.

All three share these keys:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | optional | (a new id) | The cue's id |
| `name` | string | optional | (`New Light Cue`, `New SFX Cue`, `New Support Cue`) | The cue's name |
| `cue_number` | string | optional | (`Q1`, `FX1`, `S1`) | The cue's number |
| `start_time` | number | optional | seconds (0) | When it starts |
| `duration` | number | optional | seconds (5.0) | How long it lasts |
| `notes` | string | optional | (empty) | Free text |
| `marker_color` | string | optional | hex (`#FFD60A`, `#FF6B35`, `#2DD4BF`) | Lane colour |
| `is_active` | bool | optional | (true) | Switched on |
| `linked_cue_ids` | [string] | optional | (empty) | Ids of other cues |

A light cue also has:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `workflow` | string | optional | exact: `Cinema`, `Theater` (`Cinema`) | Film set or stage |
| `fixture_type` | string | optional | exact: `Key Light`, `Fill Light`, `Back Light`, `Practical`, `Bounce`, `Kicker`, `Fresnel`, `Ellipsoidal`, `PAR`, `LED Panel`, `Follow Spot`, `Cyclorama`, `Gobo`, `Moving Head`, `Spot`, `Flood`, `Custom` (`Key Light`) | The lamp |
| `position` | string | optional | exact: `Front High`, `Front Low`, `Side Left`, `Side Right`, `Back High`, `Back Low`, `Overhead`, `Floor/Up`, `Follow Spot Booth`, `Custom` (`Front High`) | Where it stands |
| `transition_in`, `transition_out` | string | optional | exact: `Cut`, `Fade In`, `Fade Out`, `Crossfade`, `Snap`, `Bump`, `Slow Build` (`Cut`) | How it comes and goes |
| `motivation` | string | optional | exact: `Window`, `Lamp`, `Fire/Candle`, `Moonlight`, `Sunlight`, `Neon Sign`, `Screen/TV`, `Street Light`, `Natural Ambient`, `Unmotivated` (`Unmotivated`) | What the light is meant to be |
| `scene_id`, `scene_name` | string | optional | (none) | A scene's id and name |
| `intensity` | number | optional | 0 to 1 (1.0) | Brightness |
| `intensity_end` | number | optional | 0 to 1 (none) | Brightness at the end |
| `color` | string | optional | hex (`#FFFAF0`) | Colour |
| `color_temperature` | int | optional | kelvin (none) | Colour temperature |
| `fade_in_duration`, `fade_out_duration` | number | optional | seconds (0) | Fades |
| `gel_filter`, `position_custom`, `diffusion`, `flags_and_cutters`, `gobo_pattern`, `follow_spot_operator`, `focus_target` | string | optional | (none) | Rigging details |
| `angle`, `elevation`, `gobo_rotation` | number | optional | (none) | Aim |
| `dmx_channel`, `dmx_universe` | int | optional | (none) | DMX address |
| `sort_order` | int | optional | (0) | Order in the lane |

An SFX cue also has:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `effect_type` | string | optional | exact: `Smoke`, `Hologram`, `Pyrotechnics`, `Rain`, `Snow`, `Wind`, `Confetti`, `Laser`, `Projection`, `Strobe`, `Bubbles`, `Custom` (`Smoke`) | The effect |
| `intensity_profile` | string | optional | exact: `Constant`, `Ramp Up`, `Ramp Down`, `Pulse`, `Burst`, `Wave` (`Constant`) | How the strength changes |
| `placement` | string | optional | exact: `Full Stage`, `Center Stage`, `Stage Left`, `Stage Right`, `Overhead`, `Floor`, `Background`, `Foreground`, `Custom` (`Full Stage`) | Where it happens |
| `transition_in`, `transition_out` | string | optional | exact: `Cut`, `Fade In`, `Fade Out`, `Crossfade`, `Burst`, `Gradual` (`Fade In`, `Fade Out`) | How it comes and goes |
| `intensity` | number | optional | 0 to 1 (0.8) | Strength |
| `intensity_end` | number | optional | 0 to 1 (none) | Strength at the end |
| `coverage` | number | optional | 0 to 1 (1.0) | How much of the area it covers |
| `color` | string | optional | hex (`#FF6B35`) | Colour |
| `fade_in_duration`, `fade_out_duration` | number | optional | seconds (1.0) | Fades |
| `requires_ventilation`, `operator_required` | bool | optional | (false) | Safety needs |
| `safety_notes` | string | optional | (empty) | Safety notes |

A support cue also has:

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `action_type` | string | optional | exact: `Prop Move`, `Scene Change`, `Costume Change`, `Curtain`, `Rigging`, `Cleaning`, `Furniture Reset`, `Set Dressing`, `Quick Change`, `Custom` (`Prop Move`) | The job |
| `priority` | string | optional | exact: `Critical`, `High`, `Medium`, `Low` (`Medium`) | Priority |
| `stage_area` | string | optional | exact: `Stage Left`, `Stage Right`, `Center Stage`, `Upstage`, `Downstage`, `Backstage`, `Wings`, `Fly Loft`, `Orchestra`, `Custom` (`Backstage`) | Where |
| `assigned_to`, `equipment` | string | optional | (empty) | Who does it and with what, as text |
| `safety_notes` | string | optional | (empty) | Safety notes |

```json
{
  "schedule_items": [
    {
      "id": "sched_3a9f10c27b5e",
      "scene_id": "A3D2C9F0-1B7E-4E0A-8C3D-5F6A7B8C9D01",
      "scene_name": "The Lamp Room",
      "shoot_date": "2027-02-14",
      "time_slot": "Night",
      "estimated_duration_hours": 6,
      "status": "Planned",
      "location": "Lighthouse Lamp Room",
      "required_actors": ["Noor"],
      "required_props": ["Logbook", "Oil Lamp"]
    }
  ],
  "gantt_tasks": [
    {
      "id": "gantt_91b2c3d4e5f6",
      "name": "Build the lamp housing",
      "category": "Props",
      "start_date": "2027-01-20",
      "duration_days": 10,
      "status": "In Progress",
      "completion_percentage": 40,
      "assigned_crew_ids": ["crew_5d6e7f809a1b"]
    }
  ],
  "crew_members": [
    { "id": "crew_5d6e7f809a1b", "name": "Asha Varma", "role": "Production Designer", "department": "Art", "daily_rate": 450 }
  ],
  "project_budget": {
    "total_budget": 60000,
    "currency": "USD",
    "categories": [
      { "id": "cat-art", "name": "Art Department", "allocated": 9000, "category_group": "BTL" }
    ],
    "expenses": [
      { "id": "exp-001", "date": "2027-01-22", "category": "Art Department", "amount": 640, "description": "Brass sheet and fittings", "vendor": "Harbour Metals", "status": "Paid" }
    ]
  },
  "light_cues": [
    { "id": "cue-l1", "name": "Lamp ignites", "cue_number": "Q1", "fixture_type": "Practical", "motivation": "Lamp", "start_time": 41.5, "duration": 8, "transition_in": "Slow Build" }
  ]
}
```

## The Editor's own files

The Editor's cut is not in `project.json`. It is one file, `editor/edit.json`, in the project folder. A project has one edit. The app opens it with the project and saves it after every change.

Three things differ from `project.json`:

- **Keys are in camel case** (`sourceId`, `frameRate`), not with underscores.
- **Every key is required** in every object unless the table says optional. There are no defaults for missing keys.
- **A file that cannot be read is not reported.** The app starts a new empty edit, named after the project, with one video track "V1" and one audio track "A1", and its next save replaces your file.

Times are whole numbers of ticks, 240,000 to a second: 2.5 seconds is 600000. The file's own format number is `schemaVersion`, now 1; it has nothing to do with the project's `schema_version`.

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `schemaVersion` | int | **required** | 1 | The edit's format version |
| `id` | string | **required** | `edit_` and 8 characters | The edit's id |
| `name` | string | **required** | any | The edit's name |
| `brief` | string | **required** | may be empty | What you asked for from this edit: context for an agent |
| `revision` | int | **required** | 0 and up | Goes up by one with every change |
| `settings` | object | **required** | | `width`, `height` (pixels), `frameRate` (`numerator`, `denominator`), `sampleRate`, `backgroundColor` (hex); optional `dynamicRange`: `sdr`, `hlg` or `pq` |
| `sources` | list | **required** | may be empty | The material the edit can draw on: see below |
| `tracks` | list | **required** | | Video tracks stack bottom to top in list order; audio tracks mix: see below |
| `markers` | list | **required** | may be empty | Each: `id`, `time` (ticks), `name`, `color`, `note` |

A source (an entry of `sources`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | `src_` and 8 characters | What a clip's `sourceId` holds |
| `kind` | string | **required** | exact: `video`, `audio`, `image`, `text` | What it is |
| `name` | string | **required** | any | Its name |
| `path` | string | **required** | | Relative to the project folder when the file is inside it, absolute otherwise. Empty for text |
| `duration` | int | **required** | ticks | Its length. 0 for pictures and text |
| `width`, `height` | int | **required** | pixels | Picture size |
| `frameRate` | number | **required** | | Frames a second |
| `hasVideo`, `hasAudio` | bool | **required** | | What it carries |
| `audioChannels` | int | **required** | | Sound channels |
| `role` | string | **required** | footage, generated, still, music, sfx, voice, script, reference | What it is for |
| `origin` | string | **required** | take, shot, scene, character, location, soundtrack, import | Where it came from |
| `context` | {string: string} | **required** | may be empty | Story context: scene, shot, take, character, rating, notes |
| `tags` | [string] | **required** | may be empty | Tags |
| `text` | string | **required** | may be empty | The words, for a text source |
| `fileSize` | int | **required** | bytes | File size |
| `missing` | bool | **required** | | True when the file was not found |

A track (an entry of `tracks`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | `trk_` and 8 characters | The track's id |
| `kind` | string | **required** | exact: `video`, `audio` | Kind of track |
| `name` | string | **required** | for example `V1` | Its name |
| `enabled`, `locked`, `muted`, `solo` | bool | **required** | | Track switches |
| `gainDb` | number | **required** | decibels | Track level |
| `clips` | list | **required** | may be empty | Sorted by `start`, never overlapping: see below |
| `transitions` | list | **required** | may be empty | Each: `id`, `type`, `duration` (ticks), `params`; optional `fromClipId` and `toClipId`. With no `fromClipId` it is a fade in; with no `toClipId`, a fade out |

A clip (an entry of a track's `clips`):

| Key | Type | Required | Allowed values (default) | Meaning |
|---|---|---|---|---|
| `id` | string | **required** | `clip_` and 8 characters | The clip's id |
| `kind` | string | **required** | exact: `media`, `title`, `solid`, `adjustment` | Kind of clip |
| `sourceId` | string | optional | | The source it plays |
| `name`, `label`, `notes` | string | **required** | may be empty | Name, label and notes |
| `start`, `duration` | int | **required** | ticks | Position and length on the timeline |
| `sourceIn` | int | **required** | ticks | Where in the source the clip begins |
| `speed` | number | **required** | 1 is normal | Playing rate |
| `enabled`, `muted` | bool | **required** | | Clip switches |
| `linkId` | string | optional | | Clips with the same link id (a picture and its sound) move together |
| `transform` | object | **required** | | `x`, `y`, `scale`, `scaleX`, `scaleY`, `rotation`, `anchorX`, `anchorY`, `cropLeft`, `cropTop`, `cropRight`, `cropBottom`, `flipHorizontal`, `flipVertical`, and `fit` (exact: `fit`, `fill`, `stretch`, `none`) |
| `opacity` | number | **required** | 0 to 1 | Opacity |
| `blendMode` | string | **required** | | How it mixes with what is beneath |
| `effects` | list | **required** | may be empty | Each: `id`, `type`, `enabled`, `params` |
| `title` | object | optional | | For a title clip: `text` and its type settings |
| `color` | string | **required** | hex | The colour of a solid clip |
| `gainDb`, `pan` | number | **required** | | Sound level and left-right position |
| `fadeIn`, `fadeOut` | int | **required** | ticks | Sound fades |
| `keyframes` | object | **required** | may be empty | Property path (for example `transform.scale`, `opacity`, `gainDb`) to a list of keyframes, each with `time` (ticks from the clip's start), `value`, `interpolation` (exact: `linear`, `hold`, `easeIn`, `easeOut`, `easeInOut`, `bezier`) and optional `bezier` |
| `reversed` | bool | optional | | Plays the source backwards |
| `stabilization` | object | optional | | `analysisId` (a file in `editor/analysis/`), `strength`, `smoothing`, `zoom` |

```json
{
  "schemaVersion": 1,
  "id": "edit_3f9a1c2b",
  "name": "The Keeper's Light",
  "brief": "",
  "revision": 0,
  "settings": {
    "width": 1920,
    "height": 1080,
    "frameRate": { "numerator": 24, "denominator": 1 },
    "sampleRate": 48000,
    "backgroundColor": "#000000"
  },
  "sources": [],
  "tracks": [
    { "id": "trk_a1b2c3d4", "kind": "video", "name": "V1", "enabled": true, "locked": false, "muted": false, "solo": false, "gainDb": 0, "clips": [], "transitions": [] },
    { "id": "trk_e5f6a7b8", "kind": "audio", "name": "A1", "enabled": true, "locked": false, "muted": false, "solo": false, "gainDb": 0, "clips": [], "transitions": [] }
  ],
  "markers": []
}
```

Because every key of every clip is required and a mistake empties the edit without a message, build the cut with the timeline tools and not by writing this file.

> **For agents:** the timeline MCP tools (`timeline_get_state`, `clip_insert`, `timeline_apply_edits` and the rest) read and change `editor/edit.json` for you, in seconds, with undo. They cost nothing. See `11-agents-and-mcp.md`.

## How things are linked

Some links are by name and some by id. A link by name works only while the two spellings are identical; a link by id works only while the id is written in the file.

### Links by name

| From | Key | Points at | Match |
|---|---|---|---|
| Dialogue line | `character` | a character | `characters[].name`, exact |
| Action, narration | `characters` | characters | name, exact |
| Shot | `characters` | characters | name, case ignored |
| Scene | `primary_character` | a character | name, exact |
| Scene | keys of `costume_assignments` | characters | name, exact |
| Character | keys of `relationships` | other characters | name |
| Project costume list | `costumes[].character` | a character | name |
| Cast member | `character_name` | a character | name, exact |
| Vision card | `character` | a character | name |
| Schedule entry | `required_actors` | characters | name |
| Plan task | `assigned_character_names` | characters | name |
| Scene | `location` | a location | `locations[].name`, exact, case ignored |
| Sequence | `location` | a location | name |
| Location | `parent_location` | another location | name |
| Schedule entry | `location` | a location | name |
| Plan task | `location_names` | locations | name |
| Scene | `props` | props | `props[].name`, case ignored |
| Schedule entry | `required_props` | props | name |
| Prop | `scene_names`, `first_appearance_scene`, `last_appearance_scene`, `continuity_states[].scene_name` | scenes | scene name |
| Schedule entry | `required_crew` | crew members | name or role |
| Plan task | `costume_names` | costumes | name |
| Expense | `category` | a budget line | `categories[].name` |
| Equipment allocation | `allocated_dates` | shooting days | the same date text as a schedule entry's `shoot_date` |

### Links by id

| From | Key | Points at | Id it holds |
|---|---|---|---|
| Shot | `linked_dialogue_ids`, `linked_action_ids`, `linked_narration_ids` | lines, actions and narrations of the same scene | their `uuid` |
| Action, narration, scene note, sound note | `parent_dialogue_id` | a line of the same scene | the line's `uuid` |
| Shot | `reference_shot_ids` | other shots | their `uuid` |
| Shot | `location_angle_id` | an angle of the scene's location | `locations[].angles[].id` |
| Scene | values of `costume_assignments` | a costume in that character's wardrobe | `characters[].costumes[].costume_id` |
| Wardrobe costume | `scene_ids` | scenes | their `uuid` |
| Character | `first_appearance_scene_id`, `last_appearance_scene_id`, `scene_appearances`, `traits_data_sources` | scenes | their `uuid` |
| Project, scene, shot | `default_film_style`, `style_override` | a look | `film_styles[].id`, or a built-in look's id |
| Vision card | `board_id` | a board | `vision_boards[].id` |
| Vision card | `linked_scene_id`, `linked_shot_id` | a scene, a shot | their `uuid` |
| Vision card | `stuck_to` | another card | `beats[].id` |
| Connector | `from_card_id`, `to_card_id`, `board_id` | cards, a board | their `id` |
| Schedule entry | `scene_id`, `shot_ids` | a scene, shots | their `uuid` |
| Schedule entry | `depends_on` | other schedule entries | `schedule_items[].id` |
| Plan task | `schedule_item_id` | a schedule entry | `schedule_items[].id` |
| Plan task | `depends_on`, `parent_task_id` | other tasks | `gantt_tasks[].id` |
| Plan task | `assigned_cast_ids`, `assigned_crew_ids`, `required_prop_ids`, `required_equipment_ids` | cast members, crew members, props, equipment | their `id` |
| Team | `cast_member_ids`, `crew_member_ids`, `team_lead_id` | cast members, crew members, a crew member | their `id` |
| Prop | `props_master_id` | a crew member | `crew_members[].id` |
| Equipment item | `responsible_crew_member_id` | a crew member | `crew_members[].id` |
| Equipment allocation | `equipment_item_id` | an equipment item | `equipment_library[].id` |
| Expense | `purchase_order_id`, `scene_id`, `shot_id`, `equipment_id` | a purchase order, a scene, a shot, an equipment item | their id |
| Purchase order | `scene_id` | a scene | its `uuid` |
| Light cue | `scene_id` | a scene | its `uuid` |

### Links by file name and folder

| File or folder | Belongs to | Through |
|---|---|---|
| `assets/audio/dialogues/<uuid>.wav` and `takes/<uuid>/` | a dialogue line | the line's `uuid` |
| `assets/audio/voices/<character id>/` | a character | the character's `character_id` |
| `assets/shots/shot_<N>/` | a shot | the shot's `shot_id` |
| `assets/locations/<Name>/<variation>.png` | a scene at that place | the scene's `time_of_day` appearing in the file name |
| `assets/locations/<Name>/angles/<angle id>/` | a named angle | the angle's `id` |

### Renaming

Because characters, locations and props are linked by name, a rename has to rewrite every reference. When you rename in the app, it rewrites these:

- **A character:** `primary_character` on scenes, `character` on lines, `characters` on actions and narrations, `character` in the project costume list, `character_name` on cast members, `character` on vision cards.
- **A location:** `location` on sequences and scenes, `location` on schedule entries, `location_names` on plan tasks.

It is not confirmed that the app also rewrites a shot's `characters`, the keys of `costume_assignments`, the keys of `relationships`, a schedule entry's `required_actors` or a plan task's `assigned_character_names`. Check those after a rename. A script that renames something in the file must rewrite every one of these itself.

## How timing is stored

A project stores no running time. Every length you see in the app is worked out again each time from the keys below and from the voice files on disk. `03-timing.md` explains the rules in full and how to fix a project's pacing.

| Item | What decides its length, in this order |
|---|---|
| Dialogue line | 1. `manual_duration`, when above 0. 2. The length of the sound file at `audio_file_path`, plus 0.15 s, when the file exists and can be read. 3. An estimate from `text`: words ÷ reading speed × 60 seconds, plus 0.15 s for each comma or semicolon, 0.2 s for each `.`, `!` or `?`, 0.35 s for each ellipsis or dash, 0.4 s once for anything in brackets; never less than 0.6 s |
| Action | 1. `manual_duration`, when above 0. 2. The time its `description` takes to read at 240 words a minute, never less than 1.5 s and never more than 8 s |
| Narration | 1. `manual_duration`, when above 0. 2. The larger of 1.5 s and the same estimate as a line |
| Action or narration with `parent_dialogue_id` | It takes no time of its own: it rides on its line |
| Scene note | No time |
| Sound note | It adds no time to the scene. It is drawn over its line; or from `start_time` to `end_time`; or for 3 s at the end of the scene. `manual_duration` sets its drawn length |
| Scene | The sum of its lines, actions and narrations. A scene with none of them takes 5 s |
| Film | The sum of the scenes. The Timeline makes it longer if a soundtrack (`start_time_offset` plus `duration`) or a cue ends later |

The reading speed is the project's `reading_speed_wpm`, always kept between 80 and 260. When the key is absent it is the **Words Per Minute** setting of the Mac the app runs on, 180 unless changed. The pauses (0.15, 0.2 and 0.35 s), the 1.5 s floor for actions and narrations and the 3 s of a sound note are the values the app starts with; **Settings › Timeline** can change them on a Mac, and they are not stored in the project. The order of items in a scene is `chronology_number`.

A shot's time comes from what it is linked to:

| Shot | Starts | Lasts |
|---|---|---|
| Linked to lines, actions or narrations (`linked_dialogue_ids`, `linked_action_ids`, `linked_narration_ids`) | At the start of its earliest linked item | Until the end of its latest linked item. Its own `duration` is ignored |
| Linked to nothing | Unlinked shots that follow one another in the scene's `shots` list share the stretch between the placed shots either side of them (or the scene's edges), one after another in list order | Its share of that stretch, in proportion to the shots' `duration` values; equal shares when none has one. A shot with no `duration` beside shots that have one counts as the average of theirs |
| Linked to nothing, with `timeline_position` | At that second of the whole film | Its `duration` |
| Linked, with `timeline_position` | At that second of the whole film | The span of its linked items |

What this means for a file written outside the app:

- **A voiced line needs no `manual_duration`.** With the key absent, the line follows its take. A `manual_duration` wins over the take: if it is shorter than the take, the take is cut off in **Playback**; if longer, silence follows. To make a line follow its take again, remove the key (in the app: **Follow the voice take** on the line's block on the Timeline).
- **The take's length is read from the file, not stored.** A path in `audio_file_path` whose file is missing or cannot be read counts as no take, and the line falls back to the estimate.
- **`linked_action_ids` and `linked_narration_ids` place a shot as `linked_dialogue_ids` do,** for actions and narrations that stand on their own. A shot linked only to an action is on screen exactly while that action plays. A link to an item that has a `parent_dialogue_id`, or to an id that is not in the scene, places nothing.
- **`manual_start_time` on a line, action or narration is for the Timeline only.** The Timeline moves the item to that second; **Playback** ignores it. (On a sound note it is a pin that Playback follows.) It is a second of the whole film, so it goes stale when anything earlier changes length. The same is true of a shot's `timeline_position`.
- **`target_duration` is free text.** No rule reads it.
- **A shot's `duration` and the script's clock are separate.** The sum of the shots' `duration` values can differ from the length the lines and actions add up to, and nothing reconciles them. A script that writes a project should start from one timing table per scene and write the action lengths and the shot lengths from it.

## Writing a project file outside the app

You can write `project.json` with a text editor, a script or an agent. These rules keep the file loadable and its links working. An agent that can reach the app's MCP server should not write the file at all while the project is open: see [Changing the project through the app](#changing-the-project-through-the-app).

### Before you write

1. **Quit the app, or close the project, first.** The app keeps the open project in memory and saves it automatically after every change. It does not watch the file for changes made outside, so its next save writes over your edits. Open the project again after you have written the file.
2. **Work on a copy of the folder** when the change is large. The app keeps the five previous versions of `project.json` in `.backups/`, but that folder holds only `project.json`, not the media and not the other files listed below.
3. **Keep the files that live outside `project.json`.** `markers.json`, `editor/edit.json`, each line's `takes.json` and each `sketch_studio.json` hold project content of their own. Replacing `project.json` does not replace them, and a copy of `project.json` alone loses them.

### Keys a file must have

A file opens with only a `name`. Wherever one of these objects is present, its required keys must be too:

| Object | Required keys |
|---|---|
| The project | `name` |
| A sequence, a scene | `name` |
| A character | `name` |
| A wardrobe costume (`characters[].costumes[]`) | `name` |
| An outfit photo (`reference_images[]` of a wardrobe costume) | `id`, `label`, `image_path` |
| An entry of the project costume list, a location, an entry of `lighting`, an entry of `effects` | `name` |
| A filmed take | `id` |
| An entry of `reference_media` | `id`, `type`, `path`, `caption`, `timestamp` |
| A video keyframe | `id`, `position` |
| A keyframe annotation | `id`, `normalizedX`, `normalizedY`, `text`, `number` |
| A vision board | `id`, `name` |
| A connector | `id`, `from_card_id`, `to_card_id` |
| A budget line | `name` |
| A script revision round | `id`, `color`, `started`, `changed_scene_numbers` |

### Values that stop a project opening

One wrong value in any of these makes the whole project fail to open:

| Kind | Where | Allowed |
|---|---|---|
| Exact values | A take's `rating` | `None`, `Circle`, `Alt`, `NG` |
| Exact values | `reference_media[].type` | `image`, `video` |
| Exact values | A plan task's `category` | the twelve values in [Production](#production) |
| Exact values | An equipment allocation's `allocation_mode` | `full_production`, `specific_days` |
| Exact values | A light cue's `workflow`, `fixture_type`, `position`, `transition_in`, `transition_out`, `motivation` | the values in [Production](#production) |
| Exact values | An SFX cue's `effect_type`, `intensity_profile`, `placement`, `transition_in`, `transition_out` | the values in [Production](#production) |
| Exact values | A support cue's `action_type`, `priority`, `stage_area` | the values in [Production](#production) |
| Dates | Character `created_at`, `updated_at`, `traits_last_calibrated`; wardrobe costume `created_at`; angle `created_at`; look `created_at`, `updated_at`; take `start_timestamp`, `end_timestamp`, `sync_tone_played_at`; `reference_media[].timestamp` | a full ISO 8601 time such as `2026-12-27T10:15:00Z`: seconds and a zone, no fractions of a second |
| Version | `schema_version` | 1 or 2. A higher number is refused |
| Types | Any key | the type in its table. Text where a number belongs, or a list where an object belongs, fails, except on the keys marked forgiving |

Spelling and upper and lower case count in exact values: `Key light` is not `Key Light`.

### Ids to write yourself

When one of these ids is left out, the app makes a new one each time it reads the file, so nothing else in the file can point at it. Write them all:

- `characters[].costumes[].costume_id` (a scene's `costume_assignments` can never match a costume without it);
- `locations[].angles[].id` and `locations[].uuid`;
- `beats[].id`;
- `props[].id`;
- `schedule_items[].id`, `gantt_tasks[].id`;
- `cast_members[].id`, `crew_members[].id`, `equipment_library[].id`;
- the `uuid` of every scene, line, action, narration and shot that anything links to.

Ids must be unique within their list. A shot's `shot_id` must be unique across the whole project.

### Names and paths

- **Links by name need identical spelling.** A line's `character`, a shot's `characters`, the keys of `costume_assignments`, a scene's `location` and `props`: each must match the target's `name`. A few readers ignore upper and lower case (a scene's `location` and `props`, a shot's `characters`); do not rely on it. One changed letter unlinks the item without any message.
- **Paths are relative to the project folder**, with forward slashes and no leading slash. No absolute path belongs in `project.json`.
- **Every stored path should point at a file that exists.** Nothing checks this when the project opens.
- **Shot folders follow shot numbers.** If you renumber shots in the file, move `assets/shots/shot_<N>/` and rewrite the stored paths too, or shots show each other's pictures.

### What the app fills in or changes when it reads and saves

| What | When | What happens |
|---|---|---|
| Missing ids | Read | A new id is made for every missing optional `uuid` and `id`. A character's missing `character_id` becomes its name in lower case with `_` for spaces |
| `gender` | Read | Put into lower case |
| `age` | Read | A number written as text is read; other text becomes 30 |
| `traits` | Read | Facet names are put into their standard spelling, missing facets are added at 50, and names that are not facets move to `legacy_traits` |
| `relationships` written as a list | Read | Ignored: the character has none |
| A shot's `lens: "50mm"`, `duration: "3s"`, and `notes` with no `description` | Read | Read as `lens_mm` 50, `duration` 3, and the description |
| A sound note's `volume` and fades | Read | `volume` is pulled into 0 to 100; fades below 0 become 0 |
| `preview_resolution` | Read | An unknown value becomes `1080p` |
| Values in `effects[].params` | Read | Numbers and true/false become text |
| `schema_version`, `saved_by_app_version`, `saved_by_platform`, `saved_at` | Save | Stamped: the version becomes 2 |
| Key order and layout | Save | Keys are sorted alphabetically and the file is pretty-printed |
| Unknown keys | Save | Gone |
| The previous file | Save | Copied to `.backups/`; the newest five are kept |
| `shot_id` and shot folders | When shots are reordered in the app | Shots are renumbered 1 to N in story order; folders and stored paths move with them |
| A shot's `status` | When its takes change | Set from the ratings: Approved, Not Good or Review |
| A soundtrack's `duration` and `waveform_samples` | Never on read | Stored as written. A script must measure the file and write the length |

### Check a file

No command or tool in the app checks a project file without opening it. For a project that is open, `project_check` (MCP) reports the links by name and the missing files that matter most for pictures, sound and timing. For a file on disk, check in three steps:

1. **Is it valid JSON?** Run it through any JSON parser, for example `python3 -m json.tool project.json`. This catches commas and brackets, nothing more.
2. **Does the app open it?** This is the only complete check, because the app's own reader is the authority on keys, exact values and dates. Open the project from **Projects**. If it does not open, look first at the exact values and dates in the table above.
3. **Do the links hold?** The app does not check them. With a script of your own, confirm that every `character`, `location` and `props` name matches a record; that every id in the "Links by id" table exists; that `shot_id` values are unique; that every stored path exists; and, if lines are voiced and have a `manual_duration`, that no sound file is longer than its line.

> **For agents:** no tool checks a file on disk. Step 2 needs a person to open the project in the app. Do steps 1 and 3 yourself before you ask. Once the project is open, `project_check` (MCP) reports scenes whose `location` matches no location, speakers and shot casts that match no character, shot links that are not in the scene, missing take and picture files, and a `manual_duration` shorter than its take; it reads only and spends nothing. It does not check `props`, `costume_assignments`, the vision board or the production lists.

## What generation needs to be filled in

Pictures and voices are made from what the file says. When a key is empty or does not link, the app does not complain: the place, the person or the costume is left out of the request, and the picture comes out wrong. These are the keys to fill, as general rules. `05-shots-and-storyboard.md` and `06-sound.md` describe generation itself.

### For a shot preview

| Rule | Why |
|---|---|
| A scene's `location` is exactly the `name` of one of `locations` | The place's description, its picture and its angles are found by that name. A slug line such as "INT. KITCHEN - DAY" matches no location, so every shot of the scene loses its place |
| Every place the script uses has a location record | A scene whose place has no record has nothing to anchor its pictures |
| A location's `description` states the plain facts in its first 200 characters | Only the first 200 characters go into the request |
| A location has a `primary_image`, and variation pictures named after the times of day the scenes use: the scene's `time_of_day` in lower case with `_` for spaces (`night.png` for "Night", `golden_hour.png` for "Golden Hour") | The picture that matches the scene's time of day is found by its file name, in the folder named after the scene's `location` |
| A scene has `time_of_day` and `weather`, and a shot has a `lighting_style` where the key light matters | They are written into the request as its atmosphere, for example "night light, storm, low-key lighting". The time of day also picks the location picture |
| A shot lists its cast in `characters`, by exact character name, with `cast_is_explicit` true | Without a cast list the cast is whoever the `description` happens to name, and a description that names nobody puts nobody in the frame. At most four people are used |
| A shot's `description` says what is seen, in plain words, and nothing else | The description is the request. Notes about frame shape, such as "[2.39:1]", go into the request too: put them in `notes`. Previews are always 16:9 |
| A shot has `shot_type`, `camera_angle`, `lens_mm`, `movement`, and `camera_description` where it helps | They are written into the request. For the built-in picture model a `shot_type` that is one of the listed values is written in words (`CU` as "close-up, the face fills the frame"); any other text goes in as written. The words do not hold a close frame against the place's reference picture, so for a close shot also say in `description` what fills the frame (`05-shots-and-storyboard.md`, "Read or change the prompt") |
| A character's `hair_color` and `skin_tone` are colour words, and `eye_color_description` is set | The description of a person for a sketch drawn on this Mac leaves out hair and skin when the value starts with `#`. A hex code alone tells the picture nothing |
| A character has `gender`, `age`, `build`, `distinguishing_features` and `occupation` | They make up the description of the person |
| A character has a `base_image` and its angle pictures, and the files exist | They travel with the request as the reference for that person. Pictures of one person drawn separately, each from words alone, do not match each other, and shots made from them inherit the mismatch: make the angles from the base picture |
| Every wardrobe costume has a `costume_id`, a `name` that says what it is, a `description` and an `image_front`; every scene's `costume_assignments` names the costume each character wears | The scene's costume is the one whose `name` goes into the words and whose picture travels with the request. A character with no assignment wears their active costume, else their first |
| A scene's `props` holds the exact names of the props in it, and each prop has a `thumbnail` | A prop is found by name |
| A shot that should match another has that shot's `uuid` in `reference_shot_ids` | The other shot's picture travels with the request, which keeps place, light and wardrobe from frame to frame |
| A shot that uses a named angle has the angle's `id` in `location_angle_id`, and the angle has an `image` | The angle's picture replaces the location's general picture |
| For video: the project has a `default_film_style`, and any `style_override` is an id that exists | The look goes into the words of a shot's video and video keyframe requests. It does not go into the words of a shot preview, which always end with the same fixed description of a film still. The look is found by id, among the project's looks and then the built-in ones. An id that matches neither is passed over: a shot's falls back to the scene's, the scene's to the project's, and with none left there is no look |
| `preview_resolution` is set on purpose | Every generated preview is delivered at that size. Pictures you place in the folder yourself should have the same 16:9 shape |

Which service makes the pictures is a setting of the app on this Mac (see `09-ai-services.md`) unless the file has `picture_look`. That key is the one way a file chooses the service: `sketch` or `comic` has the built-in picture model draw the project's pictures, and `realistic` the person's own ComfyUI (free, but minutes a picture; on a Mac where no ComfyUI workflows folder is chosen, the app's service draws instead). Mixing services inside one project shows, so set `picture_look`: the project's pictures then stay in one look, from one service, whatever the app's settings are. A file cannot choose an online service.

### For voices

| Rule | Why |
|---|---|
| Every line's `character` is exactly a character's `name` | The voice is the speaker's |
| Every speaking character has `gender`, `age` and the voice keys the chosen voice service uses | They decide which voice speaks and how |
| For dialogue voiced on this Mac, each speaking character has a chosen voice (`voice_reference`, with its file in the folder) | Without one the voice is built afresh from the description for every line, and one character can sound like different people. Do not write these keys by hand: choose the voice in the app, or with `sound_voice_candidates` and `sound_voice_choose` (MCP), or bring in a recording with `sound_voice_sample` |
| A line that needs a particular reading has `delivery` | It is the direction given to the voice. Without it the line is voiced from its `tags` |
| A line that needs a sigh, a laugh or a pause at an exact place has `marked_text`, written with `sound_line_direct` (MCP) or in the Sound section, not by hand | Only Google's Gemini 3.8 voices read it. Written by hand it is not checked: a text whose words differ from `text`, or with a tag the model does not know, is ignored when the line is voiced |
| The voice file is at the path in the line's `audio_file_path`, and a voiced line has no `manual_duration` (or one at least as long as its take) | The line then lasts as long as its take. A shorter `manual_duration` cuts the take off: see [How timing is stored](#how-timing-is-stored) |

### For timing that plays right

| Rule | Why |
|---|---|
| Every action that needs a set amount of screen time has a `manual_duration` | Without it an action lasts as long as its words take to read, between 1.5 and 8 seconds, which is not the time the event needs on screen |
| Every shot that covers speech has its lines in `linked_dialogue_ids`, and every line is covered by a shot | A linked shot is on screen exactly while its lines play |
| A shot that covers only action has that action in `linked_action_ids`, and the action stands on its own (no `parent_dialogue_id`) | The shot is then on screen exactly while the action plays |
| A shot linked to nothing has a `duration`, and so has every other unlinked shot beside it; its place is checked in **Playback** | Unlinked shots share the time the linked shots leave free, in proportion to their `duration` values. Where the linked shots leave no time, an unlinked shot may not be seen |
| `chronology_number` is one clean run in each scene, with sound notes and scene notes numbered at the moment they belong to, or attached to a line with `parent_dialogue_id` | A sound note numbered after the script sits at the end of its scene |

## Known limits

- **A scene's `location` has two readers.** Picture requests match it against a location's name exactly. The script page and the scene cards read the same text as a slug line and split "INT. PLACE - TIME" into its parts. An ordinary location name gives a scene heading without INT. or EXT. and a time; a slug line gives no place for pictures. One way to serve both is to give the location the full slug line as its `name`, which needs one location record for each different slug line.
- **The film's length is not stored, and a take's length is not stored.** Both are worked out each time, the take's from its sound file. The sum of the shots' `duration` values can differ from the length the script adds up to, and nothing in the app reconciles the two.
- **Content lives outside `project.json`.** Timeline flags (`markers.json`), the edit (`editor/edit.json`), kept voice takes (`takes.json`), Studio drawings (`sketch_studio.json`) and each shot's earlier previews and request texts are separate files. Backups and snapshots hold `project.json` only.
- **Comments are not stored.** The file has no key for comments; a `comments` key written by hand is ignored and gone at the next save.
- **There is no vendor list.** An expense's `vendor` and a purchase order's `vendor` are free text.
- **There are two costume lists.** The top-level `costumes` and the wardrobes inside characters are separate, and the wardrobe plot uses only the second.
- **A plan task linked to a schedule entry shows no people or equipment.** The app copies the entry's character names, crew names, prop names and equipment text into the task's `assigned_cast_ids`, `assigned_crew_ids`, `required_prop_ids` and `required_equipment_ids`, which are then looked up as ids and match nothing. Put real ids only on free-standing tasks.
- **A new project's empty folders are mostly unused.** The app creates `characters/`, `locations/`, `props/`, `costumes/`, `vision_board/`, `posters/`, `audio/`, `exports/`, `.backups/` and `footage/`, but writes media under `assets/` (for example `assets/visionboard/`, not `vision_board/`).
- **A character's generated base picture and its generated Front angle are one file**, `face/front.png`.
- **Renaming may leave an old folder behind.** A picture's stored path keeps working after a rename, but the folder keeps its old name. This is not confirmed for every kind of item.
- **Keyframes and the edit use camel-case keys** in a file that otherwise uses underscores.
- **Some keys are stored and never read**, or are placeholders: a shot's `item_chronology`, a plan task's `dependency_type`, a scene's `stage`, the project's `user_manager`. `overview_poster_path` is an older key kept beside `overview_poster_paths`.
- **A soundtrack's `duration` and waveform are not measured when the file is read.** A hand-written soundtrack must carry its real length in `duration`.
- **An `editor/edit.json` that cannot be read is replaced by an empty edit** without a message.
- **Older files are not upgraded step by step.** A version 1 file is read as it is and saved as version 2. A file from a newer version of the app than yours is refused.
- **A few parts have no tool.** Over MCP an agent can read and write nearly every key in this chapter with the project tools, and voice, score and edit the project with the others. It cannot write vision boards (`vision_boards`), the cue lists (`light_cues`, `sfx_cues`, `support_cues`), Timeline flags or kept takes. Of the pictures and video that the path keys point at, `project_reference_pictures` (MCP) makes a character's base picture, a location's primary and time-of-day pictures, a costume's front picture, a prop's concept picture and a named angle's picture; `project_shot_pictures` (MCP) makes shot previews; and `assistant_run` (MCP) runs the in-app Assistant's tools for a character's angle views, scene and vision-board pictures and a video of a shot. A costume's other pictures, floor plans, keyframes and posters need a person, or files written while the project is closed.
- **`project_put` is stricter than the file reader.** A key the app does not know is ignored in a file and refused by `project_put`. An older spelling that a file may use (`lens`, a `duration` written as text, a `gender` with a capital letter) is read from a file and refused by `project_put`.

## See also

- `01-getting-started.md`: where projects live, saving, backups, snapshots, sync and **Project Settings**
- `02-writing.md`: sequences, scenes, lines and script revisions in the app
- `03-timing.md`: the timing rules in full and how to fix pacing
- `04-story-design.md`: characters, locations, props, costumes and the vision board
- `05-shots-and-storyboard.md`: shots, shot previews, the Studio, video and takes
- `06-sound.md`: voices, takes of a line, music and sound notes
- `07-editor.md`: the Editor and its cut
- `08-production.md`: schedule, plan, people, budget and equipment
- `09-ai-services.md`: which service makes pictures, voices and text, and what runs on this Mac
- `10-assistant.md`: the in-app Assistant's tools
- `11-agents-and-mcp.md`: the MCP tools and what they save
- `13-making-a-film.md`: the order of work for a whole film
