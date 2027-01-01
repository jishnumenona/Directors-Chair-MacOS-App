---
id: shots
title: Shots, storyboard pictures and video
summary: Plan each shot, give it a picture that matches your characters and places, animate it with Veo, and log and review the takes you film.
order: 50
---

# Shots, storyboard pictures and video

The **Shot List** is where a scene becomes a list of camera shots. Each shot has a description, a cast, camera settings, a picture, optionally a video clip and, once you film, its takes. Use it after the script and the story design exist, because a shot's picture is built from the pictures of your characters, costumes, locations and props.

Read "The two generated pictures of a shot" and "Getting consistent pictures" before you generate anything: most disappointing storyboards come from using the wrong one of the two pictures, or from missing reference pictures.

## At a glance

| You want to | Section |
|---|---|
| Open the Shot List, search and filter shots | Open the Shot List and find a shot |
| Create shots by hand, by import or through the Assistant | Add a shot |
| Write what a shot shows, with mentions and notes | Describe a shot |
| Say who is in the shot, where, in which costume, with which props | Set the cast, place and props of a shot |
| Choose angle, shot type, movement, lens, aperture, duration | Set the camera |
| Mark a shot Planning … Approved | Set a shot's status |
| Change the order, understand numbering, delete | Reorder, renumber and delete shots |
| Record which script lines a shot covers | Link a shot to script lines |
| Pin your own pictures and clips to a shot | Pin reference media to a shot |
| Understand the sketch and the preview, and which screen shows which | The two generated pictures of a shot |
| Make the shot's picture | Generate a shot preview |
| Know which reference pictures go to the image service | Which reference pictures are sent |
| Compare online, this Mac and ComfyUI | How the image services differ |
| See or edit the words that are sent | Read or change the prompt |
| Make a shot match finished shots | Keep continuity with other shots |
| Bring your own picture, browse versions, choose one | Start from, upload, download and choose a version |
| Read the film as a wall of pictures | Read the film in the Storyboard grid |
| Make the picture of every shot that has none, in one run | Make every missing shot picture |
| Sketch, tag, annotate and repair a picture | Compose or change a picture in the Studio |
| Know what the Studio sends to each service | What the Studio sends to each image service |
| Name the ways the camera sees a place | Name camera angles for a location |
| Put the camera down on a photo or plan | Place the camera to make an angle picture |
| Draw or import a top-down plan | Make a floor plan |
| Get matching characters, costumes and places | Getting consistent pictures |
| Turn a shot into a video clip | Make a video of a shot |
| Pin the first and last frame | Set video keyframes |
| Choose references, length and other options | Choose video references and settings |
| Leave a render running, cancel, resume | Follow, cancel and resume a video job |
| Pick among generated clips, play, export | Choose, play and export video takes |
| Record or log what you film | Log and record takes |
| Mark the keeper | Rate and review takes on a shot |
| Walk all footage, compare two takes | Review footage in Curation |
| Connect takes to camera cards and sound files | Match takes to camera and sound files |
| Let new clips file themselves | Ingest dailies from a watch folder |
| Hand the planned cut to an editing program | Export the shot list |

## Open the Shot List and find a shot

The Shot List shows one shot at a time as a page, with a list of all shots beside it.

**Where:** sidebar **Shot List** (⌘6 by default). You also arrive here when you double-click a shot label on the timeline, click a shot in the left **Outline**, or press **Open Shot List** on a scene page.

The Shot List follows the Timeline's playhead: while the film plays, or when you click the Timeline's ruler, the shot on screen at that moment is selected and scrolled to, in the list and in **Storyboard**. Selecting a shot yourself moves the playhead to where that shot begins. It holds still while you type in a field. See "See what the playhead is over in every view" in `03-timing.md`.

1. The toolbar holds a sidebar button (**Show Shot List** / **Hide Shot List**), four mode buttons shown as icons (**Shot List**, **Storyboard**, **Overhead View**, **Camera Settings**), **Progress:** with a bar, and the total length of all shots.
2. The list of shots is hidden when the section opens. Press the sidebar button to show it.
3. In the list, type in **Search shots...** or click a status chip (**All**, **Planning**, **Ready**, **Shooting**, **Review**, **Approved**, **Not Good**). Shots are grouped under their scene in story order; shots with no scene are under **Unassigned**.
4. Click a row to open the shot. Right-click a row for **Edit**, **Duplicate**, **Set Status** and **Delete**. ⌥-click a row to jump to the script for that shot.

The shot page shows, top to bottom: the header (**Shot #N**, the status badge, **Script**, **Edit**, **Duplicate**), the shot preview, **Description**, then the cards **NOTES**, **SHOT CONTEXT**, **LINKED SCRIPT** (only when the shot has links), **TAKES** (only when the status is Shooting or the shot has takes), **CAMERA**, **REFERENCE MEDIA** and **VIDEO GENERATION**. Each card collapses to one line; the app remembers which cards are open.

- The search matches the shot description and the camera angle only, not notes, cast or shot type.
- **Progress** is the share of shots whose status is Review or Approved.
- With more than 150 shots the scene groups start closed.

Shots also appear in the Outline, on each scene page (card **Shots (N)**), in **Scenes › Connections**, on the timeline (where moving or trimming a shot label sets its position and duration), in Playback and in the Editor's sources.

> **For agents:** `navigate` (Assistant) opens the Shot List with `view: "shotList"` and an optional `shot` number; `get_scene` (Assistant) reads a scene with its shots. Neither changes the project. Over MCP, `project_list` with `kind: "shot"` (and `scene` to narrow it) returns every shot with its id, number, description, camera fields, cast, links and the path of its preview, and `project_get` with `kind: "shot"` and `id` (the shot's id or its number) returns one shot in full, with the keys of `12-project-file.md`; both are read-only and spend nothing. `project_timing` with `scene` gives each shot's start and seconds. After `sources_rescan` (MCP), `sources_list` lists each shot's preview, storyboard sketch, keyframes, generated clips and take clips as sources with their scene and shot, and `source_view` returns the picture.

## Add a shot

There are three ways to add a shot by hand, and two ways with AI. They differ in where the new shot lands.

| Way | Where | The new shot lands |
|---|---|---|
| Type a description under a scene | Left **Outline** › expand a scene › **New Shot** | Last in that scene. Use this way to target a scene. |
| Open the edit sheet | Shot List sidebar › **+** (**Add New Shot**), or **Add Shot** when the list is empty | At the end of the **first scene of the first sequence**, whatever you were looking at. |
| Copy a shot | Shot header › **Duplicate**, or right-click a row › **Duplicate** | At the end of the first scene of the first sequence, with " (copy)" added to the description. |
| Import a screenplay | Projects screen › **Import Screenplay** | A full shot list for every scene of a new project. |
| Ask the Assistant | The AI Assistant chat | Last in the scene you name, after you approve. |

To add a shot to a chosen scene:

1. In the Outline, expand the scene and click **New Shot**.
2. Type the description in **Shot description** and press Return. Esc, or an empty description, cancels.
3. The app opens the Shot List with the new shot selected. Fill in the rest on the shot page.

A new shot's number is the highest existing number plus one, so a shot added to an early scene has a high number until the next reorder (see "Reorder, renumber and delete shots").

There is no button that breaks one scene into shots. Inside the app, AI creates shots only during a whole-screenplay import or one at a time through the Assistant; an outside agent can write a scene's shots itself (see the block below). The import makes one shot for each "SHOT n" marker in the screenplay; in a scene without markers it makes shots that cover the visual beats, at least one per scene.

**What it saves:** the shot, inside its scene. A duplicate copies everything, including takes and the paths of the original's pictures, so the two shots share picture files until you generate a new picture on the copy.

**Cost and plan:** adding by hand is free. Screenplay import always runs online on Google Gemini, whatever text service you chose; it cannot run on this Mac.

> **For agents:** `add_shot` (Assistant) adds one shot: `scene`, `description`, optional `shot_type` and `camera_angle` as free text. It changes the project, needs approval and is free. A scene's coverage needs one call per shot. `import_screenplay` (Assistant, `path` to a PDF) replaces the whole story structure and costs about $0.05. Over MCP, `project_put` with `kind: "shot"`, `scene` (id or name) and a `value` holding `description` and any other keys of a shot creates one; with `id` in place of `scene` it changes that shot. Several shots go in one call as `items`, applied in order, all or none. It changes the project at once, with no approval card and no plan check, and spends nothing. A new shot goes last in its scene (or at `index`) and gets the next shot number, the highest in the project plus one; the tools never renumber shots in story order. The keys are in `12-project-file.md`, the tool in "Tools: the project" in `11-agents-and-mcp.md`.

## Describe a shot

The description is the sentence the shot's pictures are made from: who does what, where.

**Where:** shot page › **Description**, under the preview.

1. Type the description. Keep it short and visual (see "Getting consistent pictures"). For a close shot, say what fills the frame: with the built-in picture model the **Shot Type** chip alone does not hold a close frame (see "Read or change the prompt").
2. Type a trigger to mention a story element; pick from the list with ↑↓ and Return or Tab. The pick becomes a pill with a thumbnail. Double-click a pill to open that element's page.
3. Add private notes in the **NOTES** card ("Add a note — anything you want to remember about this shot."). Notes take the same mentions.

| You type | It means | What saving does |
|---|---|---|
| `@Name` | a character | adds the character to the shot's cast |
| `#Name` | a location | becomes the scene's location, only if the scene has none |
| `#Place / Angle` | a named angle of a location (one space each side of the slash) | sets the shot's location angle |
| `$Name` | a prop | adds the prop to the scene's props |
| `&Shot #N` | another shot's preview | nothing in the project; offered for the shots in this shot's **Continuity** row |

The list that opens for `#` offers locations only. Type an angle mention in full.

**Edit** in the shot header opens a compact sheet (**Edit Shot #N**) with **Description**, **Status**, the six camera fields and **Duration (seconds)**. It has no notes, cast, location angle or references.

**What it saves:** the description and notes, about 0.4 seconds after you stop typing. Removing a mention from the text does not remove the character or prop it added. Notes travel with the shot into the EDL and Final Cut Pro exports as comments.

> **For agents:** `update_shot` (Assistant) changes a shot by number: `shot`, then any of `new_description`, `new_shot_type`, `new_camera_angle`, `new_status` (`Planning`, `Ready`, `Shooting`, `Review`, `Approved`). It changes the project and needs approval. Over MCP, `project_put` with `kind: "shot"` and the shot's `id` sets `description` and `notes` (and every other key of the shot) at once, with no approval, and spends nothing. It writes the text as given: a mention typed this way adds nobody to the cast and nothing to the scene, so set the shot's `characters` and the scene's `props` yourself.

## Set the cast, place and props of a shot

The **SHOT CONTEXT** card says who is in this shot and where it happens. Picture and video generation read it to choose the reference pictures.

**Where:** shot page › **SHOT CONTEXT**.

| Row | What you do | Stored on |
|---|---|---|
| **CHARACTERS** | **+** opens **Add to this shot**; the ✕ on a chip removes that person from this shot. At most 4 people. | the shot |
| **WARDROBE (THIS SCENE)** | Click a costume to assign it to its character for this scene. | the scene |
| **LOCATION** | The scene's location. With none set: **No location set** and a **+**. | the scene |
| Angle menu beside the location | **Any angle**, or one of the location's named angles. | the shot |
| **PROPS** | **+** picks from the Prop Shop, or type a new one. | the scene |
| **SOUNDS** | The scene's sound notes. | the scene |
| **SCENE SCRIPT** | Read-only: the scene's lines; lines linked to this shot are highlighted. | — |

Who counts as the shot's cast, for pictures:

- The names in **CHARACTERS**, then any project character whose full name or first name appears in the description.
- Once you add or remove anyone by hand, only the **CHARACTERS** list counts, even if it is empty.
- The scene's speakers are never added on their own.

Location, wardrobe, props and sounds belong to the scene: changing them on one shot changes them for every shot of that scene. The angle menu appears only when the scene's location has the same name as a location in Story Design (upper and lower case do not matter) and that location has at least one angle.

**Detect from Script** (wand icon) reads the script lines linked to the shot, or the whole scene when nothing is linked, and fills in the scene's location, props and characters. It uses the service chosen for **Text Generation**, so it is free when that runs on this Mac. It **replaces** the scene's location with a slug line such as "INT. KITCHEN - DAY". If your location is named "Kitchen", the scene no longer matches it: the angle menu disappears and the location's picture may stop reaching this scene's shots. Check the **LOCATION** chip after using it.

The card also has a paste button (a copied character, location, prop or costume) and **Connections** (see "Link a shot to script lines").

**What it saves:** the shot's cast and location angle on the shot; everything else on the scene.

> **For agents:** `project_put` (MCP) sets all of these, at once and with no approval. On the shot (`kind: "shot"`): `characters`, the cast by exact character name, with `cast_is_explicit: true` so that the list is the whole cast, and `location_angle_id`, the `id` of one of the location's angles. On the scene (`kind: "scene"`): `location` (the exact name of a location), `props` (prop names; the list is replaced whole, so send all of them) and `costume_assignments` (character name to the `costume_id` of one of that character's costumes; merged name by name). Names are not checked when you write them; `project_check` (MCP) reports the ones that match nothing. `update_scene_fields` (Assistant) sets a scene's `location`, `time_of_day` and `weather`; give `location` the exact name of the location in Story Design. No tool runs **Detect from Script**.

## Set the camera

The camera settings show in lists and summaries and go into the picture and video prompts.

**Where:** shot page › **CAMERA** (open by default). Hover a chip to read what it means; click to choose one per row.

| Control | Values |
|---|---|
| **Camera in your own words** | Free text. **Suggest** asks the Text Generation service for a one-line camera direction; press Tab or **Use it** to accept. |
| **Camera Angle** | Eye Level, Low, High, Dutch, Bird's Eye, Worm's Eye, POV |
| **Shot Type** | ECU, CU, MCU, MS, MWS, WS, EWS, OTS, 2S, 3S, Group, Insert, Cutaway, POV, Reaction |
| **Movement** | Static, Pan Left, Pan Right, Tilt Up, Tilt Down, Dolly In, Dolly Out, Dolly Left, Dolly Right, Tracking, Crane Up, Crane Down, Handheld, Steadicam, Zoom In, Zoom Out, Push In, Pull Out, Arc Left, Arc Right, Whip Pan |
| **Lens** | 16, 24, 28, 35, 50, 85, 100, 135, 200 mm |
| **Aperture** | f/1.2, f/1.4, f/1.8, f/2, f/2.8, f/4, f/5.6, f/8, f/11, f/16 |
| **Duration** | − / + in steps of 0.5 s, minimum 0.5 s |

A new shot starts with camera angle "Medium" and shot type "Standard". Neither is one of the chips, so both rows show nothing selected. They are placeholders, not framings: neither word goes into a picture prompt, so the prompt of such a shot says nothing about shot type or camera angle. Choose a chip in both rows on every shot. Shots made by screenplay import carry words such as "Low Angle" or "Extreme Close-up" that are not chips either.

For a picture drawn by the built-in model, the **Shot Type** chip is sent in words, not letters: CU becomes "close-up, the face fills the frame". The full list, and how far the words move the frame, is in "Read or change the prompt".

**Camera presets.** Toolbar mode **Camera Settings** › **Camera Presets**: click a preset (for example **Close-Up**, **Over The Shoulder**, **Dolly In**, **Low Angle Hero**). The next shot you create with **+** starts with that preset's angle, lens, aperture, shot type and movement. A preset cannot be applied to an existing shot, and the selection is forgotten when the app quits.

**Look and key light of one shot.** These sit in the video card: **VIDEO GENERATION** › **VIDEO SETTINGS** › **Look & Lighting**. The look affects video and video keyframes only, never the shot preview. The key light (**Key Mood**) is also written into the shot preview's standard prompt, in its **Atmosphere** part (see "Read or change the prompt" and "Choose video references and settings").

**What it saves:** the seven fields on the shot. The duration shows "2.0s" on a shot with no duration, but nothing is saved until you press − or +.

**Cost and plan:** **Suggest** uses the Text Generation service; it is free when that runs on this Mac. A suggestion is fetched on its own whenever a shot with empty camera words is shown with this card open.

> **For agents:** `update_shot` (Assistant) can set `new_shot_type` and `new_camera_angle` as free text; use the chip words above so the chips show them. Over MCP, `project_put` with `kind: "shot"` and the shot's `id` sets `shot_type`, `camera_angle`, `movement`, `lens_mm` (a whole number), `aperture`, `duration` (seconds), `camera_description` (the camera words) and `lighting_style` (the key light), at once and with no approval. The values are stored as given and not checked against the chips: write the chip words exactly. No tool runs **Suggest** or applies a camera preset.

## Set a shot's status

The status says where a shot stands: **Planning**, **Ready**, **Shooting**, **Review**, **Approved** or **Not Good**.

**Where:** the badge next to **Shot #N**; right-click a row › **Set Status**; the **Status** row of the edit sheet.

- Setting **Shooting** is what makes the **TAKES** card appear on a shot with no takes.
- Once a shot has takes, the app sets the status itself: any take rated Circle makes it **Approved**; all takes rated NG make it **Not Good**; otherwise **Review**. A status you set by hand is overwritten the next time a take is added, rated or edited.
- Adding the first take moves a shot from Shooting to Review at once.

> **For agents:** `update_shot` (Assistant) with `new_status`; it accepts `Planning`, `Ready`, `Shooting`, `Review` and `Approved`, not `Not Good`. `project_put` (MCP) with `kind: "shot"` sets `status` to any of the six words, at once and with no approval. On a shot that has takes, the app sets the status again from the ratings the next time a take is added, rated or edited.

## Reorder, renumber and delete shots

A shot's number is its place in the story. The folder that holds a shot's pictures is named after that number.

**Where:** left **Outline** › right-click a shot › **Move Up** / **Move Down** / **Delete Shot**. In the Shot List: right-click a row › **Delete**.

1. To reorder, use **Move Up** or **Move Down** in the Outline. Each move shifts the shot one place inside its scene.
2. After each move the app renumbers every shot in the project 1…N in story order and moves each shot's picture folder to match.
3. To delete, confirm the alert. The other shots keep their numbers, leaving a gap, until the next reorder.

- Adding, duplicating and deleting do not renumber. One **Move Up** followed by **Move Down** brings the whole project back to 1…N.
- The app has no action that moves a shot to another scene. An outside agent can (see the block below).
- Deleting a shot leaves its folder of pictures, clips and takes on disk.
- Anything outside the app that refers to a shot's folder by number goes stale after a reorder.

**What it saves:** the new order and numbers; the renamed folders under `assets/shots/`.

> **For agents:** `project_move` (MCP) with `kind: "shot"` and `id` moves a shot to `index` in its scene (0 is first; last when left out), or into another `scene`. `project_delete` (MCP) with `kind: "shot"` and `id` removes it and leaves its folder on disk; no tool undoes a delete, so read the shot with `project_get` first. Both change the project at once, with no approval. Neither renumbers: the shots keep their numbers, and no tool renumbers the project in story order or moves a shot's picture folder. A person does that with **Move Up** / **Move Down** in the app. Do not write `shot_id` on a shot that has pictures: its folder is named after the number.

## Link a shot to script lines

Links record which dialogue, action and narration lines a shot covers.

**Where:** **Scenes** › tab **Connections**. From a shot: **SHOT CONTEXT** › **Connections** (⌘[ returns to the shot).

1. Drag from the dot beside a script line onto a shot card, or right-click a line › **Connect to Shot**.
2. To remove a link, hover it and click its ×, or select it and press ⌫. ⌘Z undoes any link change.
3. On the shot page the **LINKED SCRIPT** card lists the linked lines; **Script** on a row jumps to that line.

Linking a dialogue also links the action and narration lines under it. **Detect from Script** reads the linked lines first, and the video prompt quotes up to three linked dialogue lines and two linked actions.

**What it saves:** the linked line ids on the shot.

> **For agents:** `project_put` (MCP) with `kind: "shot"` and the shot's `id` sets `linked_dialogue_ids`, `linked_action_ids` and `linked_narration_ids` to the `uuid`s of lines, actions and narrations of the same scene (read them with `project_list`, `kind: "dialogue"` and `scene`). Each list is replaced whole, and the tool adds nothing by itself: to cover the actions under a line, list them too. The links are what place a shot in time; check the result with `project_timing` and `project_check` (MCP). It changes the project at once and spends nothing. Screenplay import fills the links for the shots it creates.

## Pin reference media to a shot

Reference media are your own pictures and clips, kept with a shot for the crew to look at.

**Where:** shot page › **REFERENCE MEDIA** › **Add**, or drag files onto **Drop images or click to add**.

1. Add one or more image or movie files.
2. Hover a picture and press **Use as Preview** to make it the shot's picture, or click it for a larger view with **Use as Shot Preview** and **Open in Finder**.

Reference media are **not** sent when a shot preview is generated. The only generation that can use them is video, where one can be picked as the optional third reference.

**What it saves:** a list of files on the shot. The app stores where each file is on this Mac and does not copy it into the project, so the entry breaks if the file moves and does not travel with a synced project. **Use as Preview** does copy the picture into the shot's folder.

> **For agents:** no tool adds a file or presses **Use as Preview**. The list itself is the shot's `reference_media` key, which `project_put` (MCP, `kind: "shot"`) can write: the list is replaced whole and every entry needs `id`, `type` (`image` or `video`), `path`, `caption` and `timestamp`. It copies no file.

## The two generated pictures of a shot

A shot can carry two different generated pictures, made by two different buttons. They are not versions of each other, and they are shown in different places.

| | **Shot preview** | **Storyboard sketch** |
|---|---|---|
| Made by | **Generate** / **Regenerate**, the Studio, **Upload** or **Start from**, all on the shot page | The small pencil button on a card in **Storyboard** mode |
| Drawn by | The project's image service: the one its look decides, otherwise the one chosen in Settings (see "How the image services differ") | Always the built-in picture model on this Mac, whatever service or look is chosen |
| Reference pictures | Yes: the place, the people, their costumes, props, other shots | **None.** It is drawn from words only |
| Will it match your characters and places | Yes, as far as the service allows | No. Each sketch invents its own faces, clothes and rooms |
| Used as a reference for other shots | Yes (the **Continuity** row, the Studio Library) | No |
| Used as the first frame of the shot's video | Yes | No |
| Can be replaced or removed | Replace by generating, uploading or choosing an older version | Redraw only. No control removes it |

Which picture each screen shows:

| Screen | Shows |
|---|---|
| Shot page (the large picture) | Shot preview |
| **Storyboard** mode of the Shot List | **The shot preview if the shot has one, otherwise the storyboard sketch** |
| Scene page shot cards, Scenes › Connections, timeline, Playback | Shot preview |
| Studio Library (**SHOT PREVIEWS**), **Continuity** row, `&Shot #N` mentions | Shot preview |
| Video **Start** keyframe | Shot preview |
| Editor sources | Both, as separate stills |

The consequence: the Storyboard grid shows a text-only sketch only for a shot that has no preview yet. A card that looks unlike your characters belongs to such a shot; generate its preview and the card changes to it.

A shot can also hold a third picture, your own **hand sketch** from the Studio. It shows as the orange **Sketch** chip under the preview and reopens the Studio. **Generate** and **Regenerate** do not send it; it guides the picture only inside the Studio.

**What it saves:** the shot preview is the file `latest.png` in the shot's folder (`assets/shots/shot_<number>/`), with a dated copy of every version beside it. The storyboard sketch is `storyboard_latest.png` in the same folder.

> **For agents:** `project_shot_pictures` (MCP) makes shot previews the way **Generate** does (see "Make every missing shot picture"). No tool draws a storyboard sketch. To see the pictures, call `sources_rescan` then `sources_list` (MCP, `role: "still"`): a shot's preview and its storyboard sketch are separate sources, the sketch named "… storyboard".

## Generate a shot preview

**Generate** makes a still frame of the shot from its fields and its scene, with the project's pictures of the place, the people, their costumes and props attached so the frame looks like this film.

**Where:** shot page › picture area › **Generate** when the shot has no picture; the round **Regenerate** arrow at the top right of the picture when it has one.

1. Give the scene a location first. Without one the app asks: **No location set** … **Generate anyway** / **Cancel**.
2. Press **Generate**. The picture area shows "Generating shot preview..." with the shot type, camera angle and scene name.
3. The app gathers the reference pictures (next section), builds the words (see "Read or change the prompt") and asks the image service for one 16:9 picture at the project's preview size.
4. The new picture becomes the shot's picture. Earlier versions stay in the history under the picture.

- One press makes one picture. To make the picture of every shot that has none in one run, use the bar above the Storyboard grid: see "Make every missing shot picture".
- There is no seed control. Every press is a new drawing; keep a good one with **Use as shot picture** (see "Start from, upload, download and choose a version").
- **Regenerate** always rebuilds the standard prompt from the shot's current fields. It does not reuse a prompt you edited by hand.
- An online service that cannot be reached gives "Could not connect to AI server. Please ensure the AI Proxy server is running." A refused request shows as "HTTP <code>: <text>"; code 429 means a daily, monthly or per-minute limit was reached.

**What it saves:** the picture as the shot's picture, a dated history copy, and the prompt as text beside it.

**Cost and plan:** online pictures are counted at $0.04 each in the app's usage record (read 2026-12-27). Pictures made on this Mac (**On-device** or **ComfyUI**) are free and not counted. **Generate** and **Edit Prompt** on a shot with no picture need the **Creator** plan, even when the service runs on this Mac; **Regenerate**, **Studio** and **Upload** have no lock. The online server also limits each account per day and month: Free 25 pictures a day, Creator 200, Studio 500 (read 2026-12-27).

> **For agents:** `project_shot_pictures` (MCP) generates shot previews exactly as **Generate** does: the same reference pictures, the app's own words, the same image service (the one the project's look decides, otherwise the one chosen in Settings), the same files in the shot's folder. Give `shots` (ids or shot numbers) for particular shots and `regenerate: true` for shots that already have a picture; it makes at most `limit` pictures a call (default 4, at most 12). It spends about $0.04 a picture online and nothing on this Mac, with no approval and no plan check. The full account is under "Make every missing shot picture". No tool generates from a prompt edited by hand.
>
> There is also a loose-picture route. `picture_generate` (MCP) makes a picture from a `prompt` and `references` (source ids) and saves it under the Editor's generated pictures; by itself it is not the shot's picture and does not appear on the shot page. It spends about $0.04 online and nothing with `service: "device"` or `"comfyui"`. `project_put` (MCP) with `kind: "shot"`, the shot's `id` and `value: {"preview_image": "<path>"}` points the shot at a picture file that is already inside the project folder (the path is relative to that folder); it changes the project at once and makes no picture. The two together put a picture on a shot: call `picture_generate`, take the `path` in its result (`assets/editor/generated/picture-<number>.png`) and write it to `preview_image`. This route is read from the code, not tested. It is not the same as pressing **Generate**: you write the `prompt` yourself (the app does not build the words from the shot's fields), only the `references` you list are sent, the picture is not made at the project's preview size, it is not copied into the shot's folder as `latest.png`, it has no entry in the shot's version history, and no prompt text is saved beside it.

## Which reference pictures are sent

Reference pictures are what keep the same face, clothes, place and objects from shot to shot. Words alone do not hold a face. This section gives the exact rule; the editor behind **View Prompt** shows the same pictures beside the part they belong to.

**Step 1. The app gathers pictures in this order.**

1. **Continuity shots**: the previews of the shots in this shot's **Continuity** row, in the order you added them.
2. **The place**: one picture. If the shot has a location angle with a picture, that picture; otherwise the scene's location picture. The location picture is, in order of preference: a variation whose file name contains the scene's time of day (for a scene at Night, the location's Night variation); the location's primary picture; its other pictures.
3. **The people**: for each person in the shot's cast (at most 4), the character's main picture, then the picture of the costume that character wears in this scene (the scene's assignment, else the character's active costume, else the first).
4. **Props**: at most 2 pictures. First the scene's props that exist in the Prop Shop, then props named in the description.

An element without a picture is skipped without any warning. A character with no picture is drawn from words and looks different in every shot.

**Step 2. The list is cut from the end.** The first **8** pictures are kept, whichever service draws. Because continuity shots come first and props last, props are dropped first, then the last people, then the earlier ones. A service on this Mac then chooses its own 4 from those 8 (step 3).

**Step 3. Each service treats the list differently.**

| Service | What it does with the list |
|---|---|
| Online, **Google Imagen** | Sends all of them, in order. The words begin with one line per picture ("Image 1 is the LOCATION … Image 2 is character … Image 3 is the costume … worn by …") so the model knows which is which. |
| Online, **Stability AI** | Sends **none**. Only the words are sent. |
| **On-device** (built-in model) | Takes the 8 that survived the cut, then: removes every costume picture; if the description names at least one character, removes the pictures of characters it does not name; removes every prop picture when three or more other pictures are left; re-orders to the plain picture of the place, then people, then props, then continuity shots, then a location angle's picture; uses the first **4**. |
| **ComfyUI** | The same 4 as On-device, cut again to the number of picture inputs your editing workflow has, with the place's picture (its plain picture or a camera angle's) moved to the front. Used only when **Send reference pictures (characters, places) through the editing workflow** is on and an editing workflow is set up; otherwise the picture is drawn from words alone. |

On this Mac the cut to 4 happens **after** costume pictures are removed, so a costume picture does not use up one of the four places. The order decides what is lost on a crowded shot: a location angle's picture is ranked last, so it drops out first, then continuity shots, then the last people. Props are not ranked out: they are removed beforehand whenever three or more other pictures are going. What reaches the built-in model, when the description names every person in the cast (costume pictures are never sent and are not listed as lost):

| The shot has | Sent to the built-in model | Lost |
|---|---|---|
| place, A with a costume picture, B, 2 props | place, A, B | both props |
| place, A, B, C, 2 props, nobody has a costume picture | place, A, B, C | both props |
| place, A, B, C, everyone has a costume picture | place, A, B, C | nothing |
| place, A, B, C, D | place, A, B, C | **D entirely** |
| 1 continuity shot, place, A with a costume picture, B | place, A, B, the continuity shot | nothing |
| 2 continuity shots, place, A, B | place, A, B, continuity shot 1 | continuity shot 2 |
| 1 continuity shot, place, A, B, 1 prop | place, A, B, the continuity shot | the prop |
| place, A without a costume picture, 2 props | place, A, prop 1, prop 2 | nothing |
| place, A and B in **CHARACTERS**, 2 props, the description names only A | place, A, prop 1, prop 2 | **B entirely** |
| 3 continuity shots, place, A, B, C, everyone has a costume picture | place, A, B, continuity shot 1 | **C entirely** (cut at 8 in step 2), continuity shots 2 and 3 |
| a location angle with a picture, A, B | A, B, the angle | nothing |
| a location angle with a picture, A, B, C | A, B, C, the angle | nothing |
| a location angle with a picture, A, B, 1 prop | A, B, the angle | the prop |
| a location angle with a picture, A, 1 prop | A, the prop, the angle | nothing |
| 2 continuity shots, a location angle with a picture, A, B | A, B, continuity shot 1, continuity shot 2 | **the angle: no picture of the place is sent** |

Other rules that matter on this Mac:

- A person who is in the **CHARACTERS** list but not named in the description loses their picture as soon as the description names somebody else. Name every person in the description.
- A prop whose picture is not sent is drawn from the words of the description. Name the prop there and say what it looks like.
- Each picture is named to the model in one sentence, in the order sent: "The first picture is the location <Place>: keep its architecture, layout and details."; "The second picture is <Name>: keep this person's face, hair, skin and build exactly."; "… is the prop <Name>: keep its exact design."; for a continuity shot, "… is Shot #N of the same scene: keep the same place, light, cast and wardrobe — a new angle of the same moment, not a copy."
- A location **angle** picture replaces the plain picture of the place, and it is sent after the people, the props and the continuity shots. It has no sentence of its own: the model is told only "The third picture shows angle:<Place> / <Angle>." (with the number of its position). So on this Mac an angle guides the room loosely; it does not fix the point of view. ComfyUI is given the same pictures in the same order.
- The cut to 8 in step 2 still comes before costume pictures are removed. It matters only on a crowded shot: with three continuity shots and three people who all have costume pictures, the third person is cut at 8 and never reaches the choice of 4.

**What was measured on this Mac.** The rules above were settled by side-by-side tests with the real built-in model on 28 December 2026. They are measured behaviour of that model, not theory:

| Tried | Result | Rule that follows |
|---|---|---|
| The place, two people and a prop's picture as the fourth picture | The model drew a person twice in 3 of 3 pictures. Without the prop's picture, 3 of 3 pictures had the two people and the prop, drawn from its words | A prop's picture is sent only when two or fewer other pictures are going |
| A location angle's picture sent first, as the place, with its own sentence | The people lost their likeness (in the tests, a cap was lost in 8 of 9 pictures and a person was drawn twice). Sent after the people with no sentence of its own, likeness was kept in 7 of 7 | The angle is sent after the people and only guides the room loosely |
| Three people in one shot, each with a picture | All three pictures are sent, and the model still mixes features and clothes between the three people. None of the tested ways fixed it | Where likeness matters, plan shots with at most two people |
| Full-body costume sheets sent for a shot | The model reproduces a sheet of panels | Costume sheets are never sent for a shot; the clothes reach the model through the words and the character's picture |

> **For agents:** `picture_generate` (MCP) takes `references` as source ids, most important first; character and prop pictures have role `reference`, place pictures and shot stills role `still`. The result says how many were used: at most 4 on this Mac, and a prop's picture is left out when three or more other pictures are given.

## How the image services differ

Who draws a generated picture is decided in two places.

- **For the app:** **Settings › AI Services › Image Generation**: the switch **On this Mac** / **Online**, then a service and a model. This choice belongs to this Mac, not to the project.
- **For one project:** its look, in **Project Settings › Cinematography › GENERATED PREVIEWS**. A project set to **Sketch** or **Comic** is drawn by **On-device** (the built-in model), and a project set to **Realistic** by **ComfyUI**, whatever Settings says. A project left on **Same as the app** uses the service chosen in Settings. See "Looks" below.

Set-up of each service is in `09-ai-services.md`.

| | Online: **Google Imagen** | Online: **Stability AI** | On this Mac: **On-device** | On this Mac: **ComfyUI** |
|---|---|---|---|---|
| What draws | Gemini image models (despite the name) | Stable Diffusion XL | Built-in FLUX.2 klein 4B | Your own workflows |
| Reference pictures for a shot | Up to 8 | None | Up to 4, after filtering | Up to 4, or fewer if the workflow has fewer inputs |
| Costume pictures | Sent | Not sent | **Never sent for a shot**; clothes go as words | Not sent |
| Prop pictures | Up to 2 | Not sent | Up to 2, and only when two or fewer other pictures are going; otherwise the prop is drawn from the words | As On-device |
| Continuity shots | Sent first | Not sent | Ranked after the place, the people and the props: sent only when they leave one of the 4 places free | As On-device |
| Location angle picture | Sent as the place, "from this same vantage" | Not sent | Sent in place of the plain picture of the place, after the people, props and continuity shots, and named only "angle:<Place> / <Angle>" | As On-device |
| Words it draws from | The standard prompt (see "Read or change the prompt") | The standard prompt | A plain description built from the shot, scene, location and character records | The standard prompt, plus a second list naming the pictures |
| Look | Photoreal: "Cinematic film still … photorealistic" | Photoreal | **Sketch** (black ink, no colour) or **Comic** (colour): the project's own look, or the app's when the project has none | Whatever your workflow makes of the photoreal words |
| Scene's time of day and weather | In the words (the **Atmosphere** part), and through the choice of location picture | In the words (**Atmosphere**) | In the words ("Setting: …") | In the words (**Atmosphere**) |
| Shot's **Key Mood** (key light) | In the words (**Atmosphere**) | In the words (**Atmosphere**) | Not in the words | In the words (**Atmosphere**) |
| Costume in words | The costume worn in this scene, by name | Same | The costume worn in this scene: name, top, bottom, outerwear | The costume worn in this scene, by name |
| Shape | 16:9 | Not sent: a square picture is cropped to 16:9, losing top and bottom | 16:9 | 16:9 |
| Seed | Not settable | Not settable | New random seed each time | New random seed each time |
| Cost | $0.04 a picture | Counted at $0.04 in the app | Free | Free |
| Needs | Sign-in and network | Sign-in, network, and a server that offers Stability | Apple Silicon and the model download (about 4.6 GB) | Your ComfyUI, a workflows folder, and an editing workflow for references |

On every service these are **ignored for a shot preview**: the project's film look, the shot's own look, the shot's notes, reference media, and the hand sketch. The "costume worn in this scene" is the scene's assignment, else the character's active costume, else the first; it is the same costume whose picture is sent.

**Size.** Every picture is drawn at the size the service can manage, then scaled and centre-cropped to the project's preview size (**Project Settings › GENERATED PREVIEWS**: **HD 720p**, **Full HD 1080p**, **4K UHD**).

| Service and model | Size drawn | For a Full HD project |
|---|---|---|
| Google Imagen, **Server default** or **Gemini 2.5 Flash Image** | 1344 × 768 | enlarged 1.4× |
| Google Imagen, **Gemini 3.1 Flash Image (true 2K/4K)** or **Gemini 3 Pro Image (highest quality)** | 2752 × 1536 for Full HD; a 4K class for 4K UHD | reduced: true Full HD detail |
| Stability AI | about 1024 × 1024 | cropped and enlarged |
| On-device, Mac with 30 GB memory or more | 1360 × 768 (1280 × 720 for a 720p project) | enlarged 1.4× |
| On-device, 20 to 29 GB | 1104 × 624 | enlarged 1.7× |
| On-device, under 20 GB | **848 × 480** | enlarged 2.3× (4.5× for 4K UHD) |
| ComfyUI, **New picture size** › **Full** | about 1 megapixel (1344 × 768) | enlarged 1.4× |
| ComfyUI, **Draft** | about 0.6 megapixel (1024 × 576) | enlarged 1.9× |

Choosing 4K UHD never makes the built-in model or the default online model draw more detail; it only enlarges more.

**Looks.** There are three: two drawn looks and photographs. **Sketch** is pencil and ink on white paper with no colour, so costume colours, skin tones and time-of-day light cannot show. **Comic** is bold ink with flat printed colour. Only the built-in model draws these two. **Realistic** is photographs, drawn by your own ComfyUI. The look is set in two places:

- For the app, in Settings › AI Services (**Look**: **Sketch** | **Comic**). It applies to the built-in model only.
- For one project, in **Project Settings › Cinematography › GENERATED PREVIEWS**: **Same as the app**, **Sketch**, **Comic** or **Realistic**, then **Save Changes** (see `01-getting-started.md`, "Set the look of pictures drawn on this Mac").

A project's own look also decides who draws its pictures, whatever is chosen in Settings › AI Services: **Sketch** and **Comic** go to the built-in model, **Realistic** to your ComfyUI, with the workflow chosen in the ComfyUI settings. **Realistic** can be chosen only when ComfyUI is set up; it is free, and takes minutes a picture. A project left on **Same as the app** uses the service chosen in Settings and, for the built-in model, the app's look at the moment you generate. Such a project gets mixed pictures if the app's service or look is changed mid-project; give the project its own look to prevent that. A picture already made keeps the look it was made in.

> **For agents:** no tool changes the app's image service, the model or the app's look. The project's own look is its `picture_look` key: `project_put` (MCP) with `kind: "project"` and `value: {"picture_look": "comic"}` (or `"sketch"` or `"realistic"`; `null` follows the app again) sets it at once and spends nothing. It also sets who draws the open project's pictures: `sketch` and `comic` the built-in model, `realistic` the person's ComfyUI, which is on this Mac and free but takes minutes a picture. The preview size is the project's `preview_resolution` (`720p`, `1080p` or `4k`), which `project_put` (MCP) with `kind: "project"` sets at once. `picture_generate` (MCP) accepts `service`: `default`, `comfyui`, `device` or `online`, for that one picture; `default` is the service the project's look decides, otherwise the one chosen in Settings.

## Read or change the prompt

The prompt is the text that describes the shot to the image service. You can read it, switch parts off, reword it and generate from your version.

**Where:** shot page › **Edit Prompt** (no picture yet) or **View Prompt** under the picture (after the first generation). The sheet is titled **Shot preview prompt**.

1. Each part has a switch to include or drop it and can be reworded. Parts marked as app defaults start read-only.
2. **What will be sent** at the bottom shows the joined text and how many parts are included.
3. Press **Generate with this prompt**, or **Rebuild from the shot** to throw your edits away.

The parts of the standard prompt, in order:

| Part | Comes from | Text |
|---|---|---|
| Style | fixed | "Cinematic film still, professional cinematography" |
| Framing | camera chips | "<shot type> shot", "<camera angle> angle" (a new shot's placeholders, shot type "Standard" and camera angle "Medium", are left out); a lens of 24 mm or less adds wide-angle words, 85 mm or more telephoto words; a wide aperture adds shallow focus, f/8 and smaller deep focus; any movement but Static adds "sense of … movement" |
| Camera in your own words | CAMERA card | "camera: …" |
| Description | the shot | the description |
| Location | the location in Story Design | name, type, the first 200 characters of its description, and the angle's name and description if the shot has one. "set in <scene location>" when no location in Story Design has that name |
| Scene | the scene | first 200 characters of the scene description. **Off** unless you switch it on |
| Characters & wardrobe | the shot's cast | each person's name, up to 150 characters of description, and "wearing <costume>": the costume that person wears in this scene (the scene's assignment, else the active costume, else the first) |
| Atmosphere | the scene's time of day and weather, the shot's **Key Mood** | "Atmosphere: night light, rain, low-key lighting": the time of day followed by "light", the weather, and the key mood followed by "lighting", in lower case. Left out when all three are empty |
| Look | fixed | "Dramatic lighting, film grain, cinematic color grading, 35mm film aesthetic, photorealistic" |
| Format | fixed | "Widescreen 16:9 landscape composition, full frame edge-to-edge, no black bars or letterboxing" |

**On this Mac the built-in model never receives this text.** It draws badly from film jargon: lens names become objects, quoted speech becomes lettering, and the word "storyboard" produces a grid of panels. It gets instead:

1. The description, cleaned (a slug line such as "INT. HOUSE - DAY" becomes "inside the House, day").
2. "Setting:" with the scene name, location, time of day and weather; "The place:" with the first 200 characters of the location description.
3. A counted cast line, "One person in the frame: …" (or Two, Three), each person described from their record: age, gender, build, hair, eyes, skin, distinguishing features, the scene's costume with its top, bottom and outerwear, and occupation.
4. If that text is 60 characters or longer, the **Text Generation** service rewrites the description into what the camera sees, in at most 70 words, keeping only the named people. If that service fails, the original text is used without notice.
5. One sentence per reference picture ("The first picture is the location …: keep its architecture, layout and details."; a chosen angle's picture is named only "… shows angle:<Place> / <Angle>."), a framing line, and the opening and closing lines of the Sketch or Comic look.

**The framing line.** It begins "Framing:" and joins, with commas: the shot type in words (table below); the camera angle ("from a … angle", or "at eye level"); "wide-angle perspective with deep space" for a lens of 24 mm or less, or "compressed telephoto perspective" for 85 mm or more; "a sense of … movement" for any movement but Static; and the camera words you wrote, as they are. The placeholders "Standard" and "Medium" are left out. A shot with none of these gets "Eye-level view with the subject clearly staged in the frame." The storyboard sketch is given the same framing line.

The shot type is said in words, not as the chip's letters. The chips are a crew's abbreviations; sent as letters ("ecu shot", "2s shot") they told the built-in model nothing, and every shot of a scene came out as the same medium-wide view of the room, close-ups included (seen on 28 Dec 2026).

| **Shot Type** chip | Words in the framing line |
|---|---|
| ECU | extreme close-up, one feature fills the frame |
| CU | close-up, the face fills the frame |
| MCU | medium close-up, framed from the chest up |
| MS | medium shot, framed from the waist up |
| MWS | medium wide shot, framed from the knees up |
| WS | wide shot, the whole figure with the place around it |
| EWS | extreme wide shot, the place fills the frame and any figure is small |
| OTS | over-the-shoulder shot, seen from behind one person's shoulder |
| 2S | two-shot, two people in the frame |
| 3S | three-shot, three people in the frame |
| Group | group shot |
| Insert | insert, a close view of the detail, which fills the frame |
| Cutaway | cutaway shot |
| POV | point-of-view shot, seen through the person's own eyes |
| Reaction | reaction shot, close on the face |

A shot type that is not a chip (screenplay import writes words such as "Extreme Close-up") goes in as it is, in lower case, followed by "shot" unless it already ends with that word. The standard prompt, which the online services draw from, still carries the chip's letters ("ECU shot"). ComfyUI is sent the standard prompt with the framing in words added in front of it and said once more at the end.

**The words move the frame a little, not all the way.** Measured on 28 Dec 2026, on six shots of one scene in the Comic look: when the place's picture is among the reference pictures, close shot types still tend to come out as medium views of the room. Without the place's picture the frame was closer, but the room was drawn differently. So for a close shot, say in the description itself what fills the frame, and expect to regenerate some.

The shot's **Key Mood** and the project's film look are not in this text. The built-in model reads at most 512 tokens of text, and the description part is cut at 1,200 characters. The framing line and the look's closing line come last, so a very long description can push them past the cut.

If you generate from a prompt you edited, the built-in model draws from your text after cleaning, and the setting, place and counted cast lines are left out.

**See exactly what is sent.** **View Prompt** always shows the standard prompt, even for a picture drawn on this Mac from the different text above. To see the real request, turn on **Settings › AI Services › Review each picture prompt before it is sent**. Every generation then opens **Review prompt** with the model, size, reference pictures and editable text, and **Cancel** / **Send to AI**. For the built-in model the sheet also shows the framing line ("Framing: …") under the text; the Sketch or Comic look and the sentences about the reference pictures are added after that text.

> **For agents:** no tool reads or edits a shot's prompt. When prompt review is on, `picture_generate` (MCP) waits until a person confirms in the app. A shot's `shot_type` reaches the built-in model in the words of the table above only when it is one of the chip values (`ECU`, `CU`, `MCU` and so on; capitals do not matter); any other text goes in as written. The words do not hold a close frame against the place's reference picture, so for a close shot write into the `description` what fills the frame.

## Keep continuity with other shots

The **Continuity** row attaches finished shots' previews to this shot, so the new frame keeps the same place, light, cast and wardrobe.

**Where:** shot page › the row **Continuity** under the picture.

1. Press **Use another shot as reference** (it reads **Add** once there is one). The button works only when some other shot has a preview.
2. In **Keep continuity with**, click a shot. This scene's shots are listed first; others are marked "· other scene".
3. The shot appears as a chip **Shot #N**. Its × stops using it. Its small picture button copies that shot's preview in as this shot's picture, to change in the Studio.

At generation these previews are gathered first. Online they are sent first and come out of a budget of 8 pictures. On this Mac they are ranked after the place, the people and the props among the 4 pictures the model takes: a continuity shot is sent only when those leave a place free, and it never pushes out a person. It does push out a location angle's picture, which is ranked after it (see the table in "Which reference pictures are sent").

**What it saves:** the list of reference shots on the shot. A reference shot whose preview file is missing is skipped without notice.

> **For agents:** `project_put` (MCP) with `kind: "shot"` and the shot's `id` sets `reference_shot_ids`, the Continuity row, to the `uuid`s of other shots (not their numbers; read them with `project_list`, `kind: "shot"`). The list is replaced whole. It changes the project at once and spends nothing. No tool copies another shot's preview in as this shot's picture.

## Start from, upload, download and choose a version

These controls bring in a picture you already have, save a picture out, and choose which version is the shot's picture.

**Where:** shot page › picture area. With no picture: the buttons **Start from**, **Studio**, **Upload**. With a picture: round buttons at the top right; hover to read **View full size**, **Download**, **Upload a picture**, **Start from a picture**, **Studio — sketch, note, edit, generate**, **Regenerate**.

| Control | What it does |
|---|---|
| **Start from** | Copies an existing picture in as this shot's picture: **Location picture — <name>** or **Shot #N preview — kept for continuity**. Shown only when the scene's location has a picture or the shot has continuity shots. Use it to then mark changes in the Studio. |
| **Upload** | Choose an image file; it is converted to PNG and becomes the shot's picture. Free on every plan. |
| **Download** | Saves the picture as PNG or JPEG. |
| **View full size** | A larger view with the pixel size. |
| History pager **‹ n / N ›** | Steps through every version made for this shot. The newest is marked **Latest**. |
| **Use as shot picture** | On any version, makes it the picture the shot shows and sends as its reference. The current one is marked **Shot picture**. |

After a shot has been filmed (status Review or later, with a recorded take), the last entry in the pager is marked **Take**: a side-by-side picture, **AI PREVIEW** on the left and a frame of the take on the right. The app makes it by itself.

**What it saves:** the chosen or uploaded picture as the shot's picture. Nothing is ever deleted; there is no control to remove a version.

> **For agents:** no tool uploads a picture, downloads one or chooses among the versions the way these controls do; a person must do it in the app. For pointing a shot at a picture file with `project_put` (MCP), and what that does not do, see the block under "Generate a shot preview".

## Read the film in the Storyboard grid

The Storyboard grid is a wall of cards, one per shot, for reading the film as pictures. It also has a one-click ink sketch per shot, drawn on this Mac.

**Where:** Shot List toolbar › **Storyboard**.

1. Each card shows a picture (the shot preview, or the storyboard sketch while the shot has no preview), the shot number, a video icon if the shot has a clip, the status and two lines of description. Click to select; double-click to open the edit sheet.
2. The grid shows the shots that pass the search and status filter of the shot list.
3. The small pencil button on a card draws a **storyboard sketch** (**Draw a storyboard sketch on this Mac (free)**; once one exists the button is an arrow, **Redraw the storyboard sketch**). You can start several; they are drawn one at a time.

The sketch is drawn from words only, with **no reference pictures**, always by the built-in model in the Sketch or Comic look, whatever image service you chose and whatever the project's look decides (in a project set to **Realistic** the sketch is drawn in the app's look). Faces, costumes and places will not match your story design or each other. A card shows the sketch only while its shot has no shot preview: as soon as the shot has a preview, the card shows the preview. On a shot that already has a preview the button still draws a sketch, but the card goes on showing the preview. Nothing in the app removes a sketch. For a storyboard that matches your film, generate shot previews.

**What it saves:** the sketch in the shot's folder, and its path on the shot.

**Cost and plan:** free, on this Mac, no plan lock. It needs the built-in picture model (Settings › AI Services); without it the button is grey.

> **For agents:** no tool draws a storyboard sketch. The sketch's path is the shot's `storyboard_image` key (see `12-project-file.md`): `project_put` (MCP) with `kind: "shot"`, the shot's `id` and `value: {"storyboard_image": null}` clears it at once and leaves the file on disk. Clearing it is not needed to see a shot preview in the grid: a shot that has a preview shows the preview.

## Make every missing shot picture

A bar above the Storyboard grid says how many shots have a shot preview and makes the missing ones in one run, one after another. Each is made exactly as **Generate** on the shot's own page makes it.

**Where:** Shot List toolbar › **Storyboard**, the bar above the cards.

1. Read the count: "N of M shots have a picture". It counts the shots the grid is showing, so the shot list's search and status filter change it. When nothing is missing it reads "Every shot here has a picture" and there is no button.
2. Press **Make the N missing pictures**. Nothing asks you to confirm, and the first picture starts at once.
3. The bar shows a progress bar, "Making picture X of Y" and **Stop**. Each card changes to its new picture as it is made.
4. To end the run early, press **Stop**. It stops after the picture being made now. Pictures already made are kept.

How the run works:

- A shot counts as missing when it has no shot preview, or when its preview's file is gone from the project folder. A storyboard sketch does not count as a picture.
- The shots are done in the order of the grid, one at a time. A picture made earlier in the run is already there when a later shot uses it in its **Continuity** row.
- Each picture uses the project's image service (the one its look decides, otherwise the one chosen in **Settings › AI Services**), the project's pictures of the place, the people and the props (see "Which reference pictures are sent"), and the app's own words for the shot. A prompt you edited by hand is not used.
- The question **No location set** is not asked. A shot whose scene has no location is drawn without a picture of the place.
- A picture that fails is counted and the run goes on. At the end the bar says, for example, "2 of 9 could not be made." followed by the last failure's message.
- Shots that already have a picture are never made again here. To redo one, use **Regenerate** on its page.

**What it saves:** for each shot, the same as **Generate**: the picture as the shot's picture (`latest.png` in the shot's folder), a dated history copy and the prompt as text beside it.

**Cost and plan:** the button needs the **Creator** plan ("AI shot images"), even when the pictures are drawn free on this Mac. Online, each picture is counted at $0.04 (read 2026-12-27), so a run of 40 pictures is counted at $1.60, and the app does not show the total before it starts. On this Mac the pictures are free and take about a minute each with the built-in model; your ComfyUI, which draws a project set to **Realistic**, takes minutes a picture.

> **For agents:** `project_shot_pictures` (MCP) does the same and more. With no parameter it takes every shot of the project that has no picture; `scene` (id or name) keeps it to one scene; `shots` (a list of ids or shot numbers) names the shots and overrides `scene`; `regenerate: true` also makes the picture again for shots that have one; `limit` is how many pictures this call makes at most (default 4, from 1 to 12). It answers with `made` (each with `shot`, `id` and `picture`, the path in the project folder), `failed` (each with `problem`), `remaining` (how many are still to make: call again until it is 0), `service`, `onThisMac` and `estimatedCost`. It spends about $0.04 a picture online and nothing on this Mac, where a picture takes about a minute with the built-in model, so a call of 12 can take many minutes. In a project whose `picture_look` is `realistic` the pictures are drawn through the person's ComfyUI (`service` reads `comfyui`): free, but minutes a picture, so keep `limit` small. Nothing asks the person first and the plan is not checked. Each picture stored on a shot is one "Agent Change" undo step; undoing it clears the shot's picture and leaves the files on disk. Make the character and location pictures first and run `project_check`, or the shots have nothing to match.

## Compose or change a picture in the Studio

The Studio is one full-window workspace for making or changing a single picture. You rough out the composition with a pen, pin numbered notes to exact spots, drag characters, costumes, places, props and other shots onto your drawing to say "this shape is that thing", write one line of direction, generate, compare, and keep the result.

**Where:** on a shot: **Studio** in the picture area (no picture yet), the round button **Studio — sketch, note, edit, generate** (with a picture), or the orange **Sketch** chip. The same Studio opens from other pictures:

| Opened from | Keep button | Picture size |
|---|---|---|
| Shot preview | **Keep as shot preview** | project preview size |
| Scene preview (scene page) | **Keep as scene preview** | project preview size |
| Poster (Overview › **Studio**) | **Keep as poster** | 1024 × 1365 |
| Character picture, costume picture, prop picture (Story Design) | **Keep as character picture** / **costume picture** / **prop picture** | 1024 × 1024 |
| Location picture or variation | **Keep as location picture** | project preview size |
| Location angle (**Compose** / **Studio**) | **Keep as angle picture** | project preview size |
| Floor plan (**Design in Studio** / **Edit in Studio**) | **Keep as floor plan** | 1024 × 1024 |
| Video keyframe (**Edit with annotations**) | **Keep as keyframe** | project preview size, or 1080 × 1920 for a 9:16 video |
| Vision Board picture (**Annotate**) | **Keep as picture** | the picture's own size |

Characters, costumes and props offer the Studio only once they have a picture. Shots, scenes, the poster, angles and floor plans can start from a blank sheet.

1. **Choose the mode** at the top right: **New picture** (a blank sheet) or **Edit picture** (change an existing picture and keep everything you do not mark). The Studio opens in **Edit picture** on the current picture when there is one.
2. **Draw** with the tools on the left rail (first table below). **Undo the last stroke** (⌘Z) and **Clear ink** act on strokes only. With a picture underneath, tick **Dim picture while drawing** to see your lines.
3. **Bring in story elements** from the **Library** tab on the right (second table below). Its sections, in order: **CHARACTERS**, **COSTUMES**, **LOCATIONS**, one **<LOCATION> · ANGLES** section per location that has angles, **PROPS**, **SHOT PREVIEWS**, and **SCENE PREVIEWS** (in the angle and floor-plan Studios only). Only elements that have a picture are listed, and the shot you are working on is left out.
4. **Write the direction** in the field under the canvas ("What is this shot?" for a new picture, "What should change?" for an edit). Mentions work as in a description: `@ character · # location · # location / angle · $ prop · & shot preview`. For a new shot picture the field starts with the shot's description and camera words; for an edit it starts empty.
5. **Check the words** in the **Prompt** tab, which shows the full text that will be sent and updates as you work. Switch on **Customize before sending** to rewrite it by hand; the same pictures are still attached.
6. Press **Generate** (⌘↩). The button reads **Update** when a picture already exists.
7. **Compare.** Hold Shift, or hold **Before ⇧**, to look at what you started from; ⌘B pins it.
8. Choose **Keep as shot preview**, **Refine this** (make this result the base and mark the next round of changes on it) or **Discard** (drop the result; your marks are still there). **Close** (Esc) leaves the Studio.

| Tool | Use |
|---|---|
| **Pen — outlines and shapes** | Black lines: a stick figure is a person, a box is a van, a line is the horizon. |
| **Marker — shade or highlight a whole area** | Wide translucent strokes over a region. |
| **Note — click a spot and say what happens there** | A numbered orange badge with text ("she holds the lantern here"). The **Notes** tab lists them. |
| **Eraser** | Rubs out on a blank sheet. Over a picture it paints white, so use Undo there. |
| **Brush size** | A slider and four presets. |

| Action on a Library row | Result |
|---|---|
| Drag onto the canvas | A numbered red tag: "this shape is that element". Drag the tag to move it; × removes it. |
| Drag into the words | Inserts a mention; the picture is attached. A costume is written as "@Alex wearing Costume 1". |
| **＋** | Attaches the picture as a plain reference, with no position. |
| Hover | A large preview. |
| Right-click | **Use as base picture — draw and annotate on it**, **Attach as plain reference**, **Open in Story Design**. |

To work on a different base picture: right-click a Library row › **Use as base picture**, or paste a picture from the clipboard (⌘V; the project must be saved first).

Things to know while working:

- Note badges continue the numbering after the placed tags. Delete empty notes before generating: an empty note is not sent, and the badges after it then show a number one higher than the tag that is sent.
- With a result on screen, typing new words and pressing **Update** may send the change without your words. Press **Refine this** first, then type and press **Update**.
- Switching the mode, choosing a new base, keeping or refining all switch **Customize before sending** off and discard the custom text.
- **Open in Story Design** and a double-click on a Library row close the Studio; only the Studio opened from a shot then opens the element's page.
- The Studio opened from a video keyframe lists no props and no shots; opened from a Vision Board picture its Library is empty.

**What it saves:** **Keep** makes the result the picture of what you opened the Studio from. On a shot it becomes the shot preview, with a dated copy in the history. Character and costume keeps overwrite the picture file with no history copy. The Studio also saves your drawing, tags, notes and words per picture, so reopening shows your plan. On a shot, each **Generate** saves your marked sketch, which is what the **Sketch** chip shows.

**Cost and plan:** each **Generate** or **Update** is one picture from the project's image service (the one its look decides, otherwise the one chosen in Settings): $0.04 online, free on this Mac. The shot's **Studio** button has no plan lock. The buttons that open the Studio on character pictures, the location picture, angles and floor plans need the **Creator** plan.

> **For agents:** no tool opens the Studio, sketches, places elements or edits an existing picture; a person must do it in the app.

## What the Studio sends to each image service

The Studio's method (a sketch as a map, numbered tags, notes, "change only what is marked") was built and tested for the online Google service. The other services receive much less of it.

| Service | What it receives | What that means |
|---|---|---|
| Online, **Google Imagen** | The full text and every picture, in order: the clean sketch (or the untouched picture, for an edit), a copy with your marks and red numbered tags, each placed element, then each plain reference. The first tag is number 3, because pictures 1 and 2 are the sketch and its tagged copy. No limit on the number of pictures. | The model is told that the sketch is only a map, that a tag's number is the number of the picture showing the real thing, that an untagged line leaves no object behind, that one light and one colour grade bind the whole frame, and that the result must contain no pencil lines, circles or numbers. For an edit: keep composition, people, place and light, and change only what the marks call for. |
| Online, **Stability AI** | The text only. | No sketch, no elements. Do not use the Studio with it. |
| **On-device** (built-in model) | Your direction line only (or "the sketched composition" when it is empty) and at most 4 pictures. Tag numbers, note text and the "no ink" rule never reach the model. | **New picture:** pictures are re-ordered place, people, props, then the rest, so the two sketch pictures come last and drop out once four story pictures are attached; costume pictures are removed; a prop's picture is removed when three or more other pictures are attached, the two sketch pictures counted (read from the code, not tested); if your line names a character, only the named characters' pictures stay. **Edit:** the whole picture is made again from your one line plus "Keep everything not mentioned exactly as it is in the picture."; nothing limits the change to the spots you marked, and the model is shown the copy with your pencil marks and badges on it. |
| **ComfyUI** | The full text without its opening list of pictures, with the framing in words, the people and what they wear, and a list of the pictures really sent. At most 4 pictures, and no more than your workflow has picture inputs. | A costume's picture is never sent for a shot: the clothes go in words. An edit needs an editing workflow: "No ComfyUI workflow that edits a picture is set up…". |

Use the Studio with **Google Imagen** when you need a sketch followed or a spot repaired. On this Mac, treat a Studio edit as a new roll of the whole picture, not a repair.

What a placed tag asks for, online:

| Element | Instruction |
|---|---|
| Character | The same face, features and hair as the picture, lit and graded for this shot: the picture says who they are, never how they are lit here. |
| Costume | The same garments (cut, materials, patterns), in this scene's light and weather. |
| Prop | The same design, shape and materials, lit like its surroundings. |
| Location | Those exact surroundings at that spot. |
| Location angle | The place, from that same vantage. |
| Shot preview | Keep that spot consistent with the finished frame. |

An element attached without a tag gets a "wherever it appears, match it" sentence; a plain location means "the whole shot takes place in this exact environment"; a plain shot preview means "keep continuity with it … without copying its framing". A plain location angle gets only "match it faithfully", without the vantage instruction. That is what a shot's starting words produce when the shot has an angle chosen; drag the angle onto the canvas to get the stronger instruction.

> **For agents:** no tool does this; a person must do it in the app.

## Name camera angles for a location

A location angle is a named way the camera sees a place ("Wide from the gate", "Reverse toward the bar"), with its own picture. Shots that use the angle frame the place the same way.

**Where:** **Story Design** › a location's page › card **ANGLES**.

1. Press **Add angle**. Type a name in **Angle name** and describe it in the box "What the camera sees from here — composition, lens feel, what is in frame."
2. Make its picture with **Compose** (it reads **Studio** once the angle has a picture), which opens the Studio, or with **Camera** (next section).
3. On a shot, choose the angle in the menu beside the location in **SHOT CONTEXT** (**Any angle** or a named angle), or write `#Place / Angle` in the description.

What the angle does for a shot: its picture takes the place of the location picture as the shot's place reference, and the prompt gains `Framed from the location's angle "<name>"` with up to 200 characters of the angle's description. Online the picture is sent as "the LOCATION seen from its camera angle"; on this Mac the built-in model gets it first, as "the location <Place> seen from its <Angle> angle" (see "Which reference pictures are sent").

- The one spelling everywhere is `Place / Angle`, with a space each side of the slash.
- Renaming an angle breaks descriptions that mention it by the old name.
- If the scene's location is renamed or replaced, a shot's angle choice stops applying without notice.
- The bin removes the angle; its picture files stay in the project.

**What it saves:** the angle (name, description, picture, camera placement) on the location; the chosen angle on the shot.

**Cost and plan:** **Compose** / **Studio** on an angle needs the **Creator** plan.

> **For agents:** `project_put` (MCP) with `kind: "location"` and the location's `id` writes its `angles` list: entries with `id`, `name`, `description` and `image` (a path). The list is replaced whole, so read the location with `project_get` and send every angle, old and new. `project_put` with `kind: "shot"` sets the shot's `location_angle_id` to an angle's `id`. Both change the project at once, with no approval and no plan check, and spend nothing. `project_reference_pictures` (MCP) with `kinds: ["angle"]` makes a picture for each named angle that has none, from the angle's name and description and the location's primary picture; it spends about $0.04 a picture online. That picture is a new drawing of the place, not a Studio composition: **Compose**, **Studio** and **Camera** need a person, and how well the drawn view follows the description is not yet measured.

## Place the camera to make an angle picture

On a photo or floor plan of a place you put the camera down, aim it, and the app paints what that camera would see. The result becomes the angle's picture.

**Where:** location page › **ANGLES** › the angle's **Camera** button. It is available once the location has a picture or a floor plan.

1. Under **Camera on**, choose the picture to stand on: **Photo**, another location picture, or a floor plan.
2. Press where the camera stands and drag towards what it looks at. A red **C** marks the camera, a ring with a **T** marks the target. Drag either to adjust; **Clear** removes them.
3. Press **Generate view** (⌘↩). It reads **Try again** once there is a result.
4. Press **Keep as the angle's picture**.

How it works: first the **Text Generation** service is shown the marked picture and writes an 80 to 140 word description of what a camera at C facing T sees. Then the image service paints that description, with **no picture attached**. The new view is therefore an invention that agrees with the description, not a re-projection of your photograph: fine detail of the real place will differ. If the text step fails, the app falls back to sending the marked picture and up to four other pictures of the place with position words; the status then reads "Rendering the view (the picture could not be read — using positions)…". That route is weaker.

- Position and aim only: no height, lens or tilt.
- The result is always 16:9 at the project preview size.
- Changing **Camera on** clears a placement made on a different picture.

**What it saves:** the picture as the angle's picture, and the camera's position and target on the angle.

**Cost and plan:** one text request and one picture. **Generate view** needs the **Creator** plan.

> **For agents:** no tool does this; a person must do it in the app.

## Make a floor plan

A floor plan is a clean top-down drawing of a location: walls, doors and fixed furniture. You can then place the camera on it.

**Where:** location page › card **FLOOR PLAN**.

1. Press **Design in Studio**. Draw the walls, add notes to label fixtures, keep the starting words (they mention the location, which attaches its photo), press **Generate**, then **Keep as floor plan**.
2. Or press **Import…** and choose a picture of the real plan.
3. To use it, open **Camera** on an angle and choose the floor plan under **Camera on**.

The plan is drawn by an image model. It is not measured, and the labels are whatever the model letters.

**What it saves:** the plan picture on the location. The bin removes the plan from the location; the file stays in the project.

**Cost and plan:** **Design in Studio** needs the **Creator** plan and makes one picture per **Generate**. **Import…** is free.

> **For agents:** no tool does this; a person must do it in the app.

## Getting consistent pictures

Pictures match from shot to shot only when the same reference pictures travel with every shot. This section gives the order of work, the settings for an online service and for this Mac, and the weaknesses you should plan around.

**How consistency works**

- **Reference pictures carry identity.** A character, costume, location or prop without a picture is skipped without warning and drawn from words, differently each time.
- **A continuity shot carries the moment**: the same place, light, cast and wardrobe as a finished frame.
- **The scene supplies the facts**: location, time of day, weather, each character's costume, props.
- **The shot's cast decides who is in the frame**: the **CHARACTERS** list and the names in the description, never the scene's speakers.
- **Only the shot preview does this.** The pencil sketch in the Storyboard grid uses no reference pictures at all.

**Order of work, for any service**

1. **Choose the service, the look and the size before the first picture, and keep them for the whole project.** To draw on this Mac, give the project a look of its own in **Project Settings › Cinematography › GENERATED PREVIEWS**: **Sketch** or **Comic** for the built-in model, **Realistic** for your ComfyUI. The look is kept in the project and decides who draws, so a change in Settings cannot change this project. A project left on **Same as the app** uses the service chosen in Settings, which is a setting of this Mac, not of the project; to draw online, leave it there. Nothing records which service drew which picture. The size is kept in the project. While tuning, turn on **Review each picture prompt before it is sent**.
2. **Characters: words first, then one picture each.** Fill age, gender, build, hair colour, hair style, eye colour, skin tone, distinguishing features and occupation. Write hair colour and skin tone as words: a value stored only as a colour swatch is left out of the description on this Mac. Then make or upload each character's main picture, with the same service and look you will use for shots.
3. **Costumes.** Fill top, bottom and outerwear, and give the costume a front picture. Put the costume a character wears most first in their list.
4. **Locations.** One location per place, named exactly as the scenes name it. Write the first 200 characters of the description as plain facts about the place; that is all that is used. Give it a primary picture with no people in it. If scenes happen at different times of day, add the matching variation pictures (Day, Night, Golden Hour, Overcast).
5. **Props.** Give a picture to the few that matter. At most two travel with a shot.
6. **Scenes.** Set the location, time of day and weather, and assign each character's costume for the scene (**WARDROBE (THIS SCENE)** on any shot of the scene).
7. **Shots.** Write two or three short sentences saying who is where doing what. Use each character's name exactly as in Story Design, and name every person in the frame. No dialogue in quotes, no slug lines, no lens talk: the camera fields carry that. Choose **Camera Angle** and **Shot Type** from the chips on every shot. Add or remove one person in **CHARACTERS** so the cast is exactly what you see. After **Detect from Script**, check that the scene's location still reads exactly like the location's name.
8. **Generate the widest shot of each scene first.** Regenerate until it is right, then choose it with **Use as shot picture**.
9. **Attach that shot in the Continuity row of the scene's other shots**, within the limits below.
10. **Generate the other shots**, one at a time on their pages, or all the missing ones in one run with **Make the N missing pictures** above the Storyboard grid. Keep the best version of each with **Use as shot picture**.
11. **Do not choose a video clip with Use This Take** without choosing the still again afterwards: it replaces the shot's picture with a small frame of the clip. The pencil button in the Storyboard grid does not replace a preview (the grid shows the preview when a shot has one), but its sketch uses no reference pictures: do not judge the film by it.

**Settings and limits for an online service**

| Setting | Use |
|---|---|
| Settings › AI Services › **Image Generation** | **Online** › **Google Imagen**. Not **Stability AI**: it receives no reference pictures. |
| Project Settings › **GENERATED PREVIEWS**, the look | **Same as the app**. A project set to **Sketch** or **Comic** is drawn by the built-in model, and one set to **Realistic** by your ComfyUI, whatever the row above says. |
| Model | **Gemini 3.1 Flash Image (true 2K/4K)** or **Gemini 3 Pro Image (highest quality)**. The default model draws 1344 × 768 and is enlarged. |
| Project Settings › **GENERATED PREVIEWS** | **Full HD 1080p** |
| Reference budget | 8 pictures: for example 1 continuity shot, the place, 2 people with their costumes, 2 props. Three people with costumes plus a continuity shot fill it, and props are dropped. |
| Continuity | Add the scene's widest shot to every other shot of the scene. |
| Repairs | A frame that is nearly right: open the Studio in **Edit picture**, mark the change with a note, press **Update**. The model changes only what is marked. |

Known weaknesses online:

- The words do not carry the project's film look or a shot's own look. Time of day, weather and **Key Mood** are stated only as a few words in the **Atmosphere** part ("night light, rain, low-key lighting"). A continuity shot and a location variation picture for the scene's time of day are still the strongest anchors for the light.
- More than about three people with costumes do not fit in 8 pictures.
- Every picture costs $0.04. **Make the N missing pictures** starts a run of them without showing the total first.

**Settings and limits on this Mac (built-in model)**

| Setting | Use |
|---|---|
| Settings › AI Services › **Image Generation** | **On this Mac** › **On-device**, with the model downloaded. A project whose own look is **Sketch** or **Comic** is drawn by the built-in model whatever this row says. |
| **Look** | **Comic** if costume colour, skin tone or light matter. **Sketch** only for black-and-white boards: it has no colour at all. Choose once, and fix it for the project in **Project Settings › Cinematography › GENERATED PREVIEWS**; that fixes the service too. |
| **Text Generation** | Must work (online, or the on-device text model downloaded). The built-in model depends on it to turn your description into what the camera sees. |
| Project Settings › **GENERATED PREVIEWS** | **HD 720p** on a Mac with less than 30 GB of memory: the least enlargement. |
| People per shot | **At most two where likeness matters.** Three people's pictures are all sent (the place and three people make the four), but the model then mixes features and clothes between the three; none of the ways tested on 28 December 2026 fixed it. A fourth person's picture is not sent, and beside three people no prop, continuity shot or angle picture is sent. The counted cast line covers one to three people, not four. |
| Props | Beside the place and two people, a prop's picture is not sent: the prop is drawn from the words. Name the prop in the description and say what it looks like. With the place and one person, up to two prop pictures are sent. |
| Location angle | Its picture replaces the plain picture of the place and is sent last, with no instruction to keep the point of view. Expect the room to be about right and the camera position not to repeat exactly. |
| Costumes | Fill **top, bottom and outerwear**. They are the only wardrobe information the model gets for a shot; a costume named "Look 2" with empty garment fields gives it nothing. Name each garment's colour in words ("teal-grey scrub top"): the palette swatches and the fabric never reach the model, and the same garment lines dress the character's own reference picture. |
| Continuity | A continuity shot is sent only when one of the four places is left after the place, the people and the props: for example one continuity shot beside the place and two people, or two beside the place and one person. It never pushes out a person. On a shot with a location angle, two people and two continuity shots, the angle's picture is the one left out, and the model then has no picture of the place. |
| Description | Say what to draw, never what not to draw: "no people" is ignored. Avoid the words "storyboard", "camera" and "lens", and quoted speech. |
| Close shots | Choose the **Shot Type** chip, and also say in the description what fills the frame. The chip is sent in words (CU as "close-up, the face fills the frame"), but with the place's picture among the references a close shot still tends to come out as a medium view of the room. Expect to regenerate some. |
| Repairs | Regenerate. A Studio edit on this Mac makes the whole picture again. |

Known weaknesses on this Mac:

- **Four reference pictures at most**: the place, then people, then props, then continuity shots, then a location angle's picture. A fourth person is not sent. A prop's picture is sent only when two or fewer other pictures are going. Continuity shots and the angle's picture are sent only in the places the people leave free (see the table in "Which reference pictures are sent").
- **Three people in one shot are mixed up.** With three people's pictures the model swaps features and clothes between them. Plan shots with at most two people where likeness matters.
- **A location angle guides the room only loosely.** Its picture is sent without the instruction to keep the point of view, because that instruction cost the people their likeness in the tests of 28 December 2026.
- **Costume pictures are never used for a shot.** Clothes come from words only.
- **Story words can be drawn as lettering.** A character's **About** line travels with the request for their reference picture. Now and then the model writes it across the picture (seen once in nine characters on 28 December 2026). Look at each reference picture before making shots from it, and regenerate one that has lettering.
- **The Sketch look has no colour**, so costume colours and light cannot be consistent in it.
- **The drawing is small**: 848 × 480 on a Mac with under 20 GB of memory, enlarged to the project size. The picture is soft by construction.
- **It follows the prompt loosely.** It draws in 4 steps with no guidance setting. The app's own code notes that it tends to add people to empty places, to copy reference sheets as panels, to letter prose onto the page, and to draw every character whose picture it is given.
- **Close shot types come out wider than asked.** The shot type is sent in words (see "Read or change the prompt"), and the words move the frame a little, not all the way. Measured on 28 Dec 2026, on six shots of one scene in the Comic look: with the place's picture among the references, close shot types still tended to come out as medium views of the room. Without the place's picture the frame was closer, but the room was drawn differently. Say in the description what fills the frame, and expect to regenerate some.
- **Long descriptions lose their ending.** The framing and look lines are last and can be cut.
- **Key Mood is not in the text** the built-in model draws from. Time of day and weather are.
- For four or more recognisable people in one frame, exact costumes from pictures, or photographic light, use an online service.

**ComfyUI** uses the same four-picture rules as the built-in model but draws from the photoreal online words, not from the Sketch or Comic look. Results depend on your workflow. It is what draws a project whose look is **Realistic**, and it takes from under a minute to several minutes a picture, depending on the model in your workflow.

For a shot, the app changes the online words in four ways before they go to ComfyUI, because a local model sees fewer pictures and reads the words more literally:

| What goes | Why |
|---|---|
| The framing in words, first and again at the end ("Close-up, the face fills the frame, at eye level") | "CU shot" told a small model nothing, and with the place's picture attached every shot came out as that picture's wide view |
| The people in the frame, each with what they wear in this scene ("One person in the frame: Iris Rao: … wearing Bureau Grays (charcoal-grey knit pullover, …)") | The costume's picture is not sent, so the clothes must be said |
| One sentence per picture really sent, the place first ("The second picture is Iris Rao: keep this person's face, hair, skin and build exactly. Dress Iris Rao as the text says, not as in this picture.") | Without it every person is dressed as in their portrait, whatever the scene's costume |
| The online list ("Image 3 is the costume …") is taken out | It numbered pictures that are not sent |

A camera angle's picture is named as the place seen from that angle, and the model is told to frame the new picture from the same viewpoint.

**Writing for a local photographic model.** A whole film of 124 shots and 74 reference pictures was drawn with FLUX.2 klein 4B in ComfyUI on 28 and 29 December 2026 (36 GB M3 Max, models unloaded after each picture: about 1 minute a reference picture, about 3 minutes a shot, 6 hours 10 minutes for the shots). Nothing failed, and 13 of the 124 shots had to be drawn again. What went wrong, and what put it right:

| What you see | Why | What to do |
|---|---|---|
| A thing in the words is drawn as an object: "looks up at the camera" put a camera in his hands, "the crown of teal glass" became a crown on her head, a "man-sized doorway" had a man in it | The model draws the nouns it reads | Write what is seen: "looks straight up at us", "the rig of glass vanes that hangs from the ceiling", "a tall doorway" |
| A person meant to be small and far (a figure up behind a gallery window) stands large in the middle of the room | Every person whose portrait is sent is drawn large and facing us | Leave that person out of the shot's **CHARACTERS** while you generate, describe them in the words ("a small dark figure with grey hair, behind the glass"), then list them again |
| An over-the-shoulder shot shows a third person, or the near person twice | The same: the near person's portrait asks for a face | Say what is seen of them ("the back of her dark bob and one grey shoulder, out of focus"). If a third person still appears, leave the near person out of the cast while you generate |
| The same person twice in one frame | A second figure is implied by the words ("leaning a little closer") | Say "alone in the frame" and remove the word that implies someone else |
| A place looks like the wrong country | The location's description never said where it is | Put the region in the location's description ("in the old canal quarter of a South Indian port city") |
| Lettering on labels, documents and signs is nonsense, and a number on a prop is wrong | Small models cannot spell | Keep readable text out of what the picture must show; add it as a title in the Editor |
| A camera angle's picture is almost the place's main picture | An editing workflow keeps the picture it starts from | Rely on each shot's framing, which goes in words; use angles to hold the set, not to move the camera far |

Look at the reference pictures before the shots are drawn: a fault in a place's or a person's picture is copied into every shot that uses it.

**Weaknesses on every service**

- No seed: each press is a new drawing. **Make the N missing pictures** makes only the pictures that are missing. After you fix the story design, shots that already have a picture are regenerated one at a time on their pages (an outside agent can regenerate a list of shots with `project_shot_pictures`).
- A scene whose location does not have exactly the name of a location in Story Design gets no location description and usually no location picture. "Harbour Office - Back Room" does not match "Harbour Office".
- A character whose first name is an ordinary word ("May", "Will") joins the cast of any shot whose description contains that word, unless you set the cast by hand. A prop is matched by the last word of its name: "Storm Lantern" matches any "lantern".
- The project's film look and a shot's own look never reach a shot preview. **Key Mood** reaches the standard prompt but not the text the built-in model draws from.
- A new shot's "Medium" angle and "Standard" shot type are placeholders and are left out of the words. Until you choose chips, the prompt of such a shot has no shot type and no camera angle.

**If the pictures of an existing project do not match**

1. Open **Storyboard** mode. A card whose shot has no shot preview shows a text-only storyboard sketch, which matches nothing: open that shot's page and generate its preview, or press **Make the N missing pictures** above the grid. See "Read the film in the Storyboard grid" and "Make every missing shot picture".
2. Check who draws. First the project's look in **Project Settings › Cinematography › GENERATED PREVIEWS**: **Sketch** or **Comic** means the built-in model, **Realistic** your ComfyUI. With **Same as the app**, check **Settings › AI Services › Image Generation**. With **Stability AI** no reference pictures were sent. With **On-device**, at most four were, and never a costume.
3. Turn on **Review each picture prompt before it is sent**, regenerate one shot, and count the reference pictures in the review sheet against the shot's cast, place and props.
4. For each one missing, check in Story Design that the character has a main picture, the costume a front picture, the prop a picture, and the location a primary picture.
5. On a shot of each scene, check that the **LOCATION** chip shows the location's exact name and not a slug line.
6. Check that each shot has a chip chosen for angle and shot type, and that its **CHARACTERS** list is who you expect.
7. Regenerate the widest shot of each scene, then the others with it in their **Continuity** row.

> **For agents:** an outside agent can repair a storyboard in three steps: write the facts, make the reference pictures, make the shot pictures. Over MCP, `project_check` lists what would spoil the pictures: a scene whose `location` matches no location, characters and locations with no picture, shots with no cast, no description or no picture. `project_put` then writes the facts, at once, with no approval, free: a character's appearance keys and wardrobe (`kind: "character"`; the `costumes` list is replaced whole), a scene's `location`, `time_of_day`, `weather`, `props` and `costume_assignments` (`kind: "scene"`), and a shot's `description`, `characters` with `cast_is_explicit`, camera keys and `reference_shot_ids` (`kind: "shot"`). `project_reference_pictures` (MCP) makes the reference pictures that are missing, in the order they depend on each other: characters' base pictures, locations' primary and time-of-day pictures, costumes' front pictures, props' concept pictures and named angles' pictures (about $0.04 a picture online, at once, with no approval and no plan check; `list: true` shows what is wanted first; call again while `remaining` is above 0). The Assistant's `generate_character_images` makes a character's angle views; an outside agent runs it with `assistant_run` (MCP). `project_shot_pictures` (MCP) then makes the shot previews: the missing ones by default, or the `shots` you name with `regenerate: true` (see "Make every missing shot picture"). Both picture tools use the service the project's `picture_look` decides (`sketch`, `comic`: the built-in model; `realistic`: the person's ComfyUI, minutes a picture), otherwise the one chosen in Settings, and name it in their result as `service`. Plan shots with at most two people when the pictures are drawn by the built-in model and likeness matters, and for a close shot write into the `description` what fills the frame: the shot type alone does not hold a close frame there.

## Make a video of a shot

The **VIDEO GENERATION** card turns a planned shot into a short moving clip with Google Veo, using the shot's picture, description, camera settings, cast, place and look.

**Where:** shot page › last card, **VIDEO GENERATION**. Inside, top to bottom: **KEYFRAMES**, **REFERENCES**, **VIDEO SETTINGS**, a cost line, **VIDEO TAKES** (once there are two clips), then the buttons **Generate Video** and **Edit Prompt**, or the progress box, or the player.

| Way | Set-up | Result |
|---|---|---|
| Picture to video (the usual way) | The shot has a picture. The **Start** keyframe shows it by itself. Leave **End** empty. | The clip starts exactly on the shot's picture. You choose 4, 6 or 8 seconds. |
| Words to video | The shot has no picture and no Start frame. | The clip is made from the prompt and the references. |
| Start to end | Both **Start** and **End** have pictures. | Veo invents the motion between them. Length is set by Veo, about 8 seconds. |

1. Give the shot a picture (see "Generate a shot preview"). The Start frame follows the shot's picture until you generate a separate Start frame.
2. Check **REFERENCES** and **VIDEO SETTINGS** (next sections).
3. Optionally press **Edit Prompt**. The sheet **Video Prompt** shows the **Auto-Generated** prompt read-only; press **Custom** to write your own.
4. Read the cost line, then press **Generate Video**.
5. When the clip arrives it plays in **VIDEO PREVIEW**.

The auto prompt contains: shot type and angle; lens and aperture; the description; **every character named in the scene's dialogue or actions**, not only the shot's own cast; their costumes for this scene; the location and the shot's location angle; the scene description; props; up to three linked dialogue lines and two linked actions; sound notes; time of day, weather and key mood; camera motion and duration; and the look. The shot's camera words, notes and cast list are not in it.

**What it saves:** each clip as a file in the shot's folder, and on the shot which clip is selected, the last prompt, duration, resolution and quality.

**Cost and plan:** video is Google Veo only, online only; nothing runs on this Mac. $0.40 per second: 4 s is $1.60, 6 s $2.40, 8 s $3.20; a start-to-end clip is always costed as 8 s (read 2026-12-27). **Generate Video** and **Edit Prompt** need the **Creator** plan. The online server also limits videos per day: Free 2, Creator 10, Studio 30. The project must be saved on disk.

> **For agents:** `generate_shot_video` (Assistant) renders a clip: `shot` (number), `duration` 4, 6 or 8 (default 4), optional `camera_motion` and `custom_prompt`. It spends $0.40 per second, needs approval and the Creator plan. It is always words to video: no start frame, no reference pictures, no look, 16:9, so the clip will not match the shot's picture or character designs the way a clip made from the card does. An outside agent runs it with `assistant_run` (MCP): the clip is then ordered at once, with no approval card and no plan check, and the money is spent. No other MCP tool makes video.

## Set video keyframes

Keyframes are the pictures that pin the clip: where it starts and where it ends.

**Where:** **VIDEO GENERATION** › **KEYFRAMES**.

1. A shot starts with two keyframes: **Start**, showing the shot's picture, and **End**, empty.
2. To make a frame, press **Generate** under its card, review the prompt in the sheet, and press **Generate Keyframe**. **Prompt** opens the same sheet; **Reset to Auto** returns to the built prompt.
3. Hover a frame that has a picture for **View full size**, **Download image**, **Edit with annotations** (this opens the Studio) and **Regenerate**.
4. **Add Keyframe** inserts an in-between frame. An in-between frame is not a frame of the clip: it can only be chosen as the optional third reference.

As soon as **End** has a picture, the Duration control is replaced by **Start → end frame bridging**: Veo sets the length (about 8 s) and the clip is costed at $3.20. There is no control to remove an End picture again.

Keyframe pictures are made by the project's image service (the one its look decides, otherwise the one chosen in Settings), so they can be drawn online, by the built-in model or by ComfyUI. A keyframe's prompt names every character in the **scene's** dialogue and actions, not the shot's own cast. Like a shot preview's standard prompt it carries the time of day, weather and key mood; unlike a shot preview it also carries the look. Its reference pictures are the location, up to three of the scene's most prominent characters with their costumes, and the scene's props.

**What it saves:** the keyframes and any edited prompt on the shot; a new picture file for every generation. Adding or removing a keyframe is saved only the next time you save a prompt, generate a keyframe, keep a Studio result or generate the video.

**Cost and plan:** $0.04 per keyframe online, free on this Mac. The keyframe buttons have no plan lock.

> **For agents:** no tool generates a keyframe picture or opens its prompt; a person must do it in the app. The keyframes are the shot's `video_keyframes` list, which `project_put` (MCP, `kind: "shot"`) can write: each entry needs `id` and `position` (0.0 start to 1.0 end) and may carry `imagePath`, `label` and `custom_prompt`. The list is replaced whole. Writing `imagePath` points a keyframe at a picture file already in the project folder; it makes no picture.

## Choose video references and settings

References are up to three pictures sent with the video so people, wardrobe and place look like your designs. The settings choose length, size and the hints written into the prompt.

**Where:** **VIDEO GENERATION** › **REFERENCES** and **VIDEO SETTINGS**.

The **REFERENCES** tray fills by itself: a **characters collage** (every character named in the scene who has a picture, each with their costume for this scene), a **location collage** (the shot's location angle or the scene's location picture, plus props that have pictures), each in-between keyframe, and each picture in **REFERENCE MEDIA**. The two collages are selected to begin with. Click a thumbnail to add or remove it; the numbered badge is the send order; at most 3.

| Setting | Values | What it does |
|---|---|---|
| **Provider** | Veo 3, Sora 2, Kling | Only **Veo 3** works. |
| **Duration** | 4s, 6s, 8s | Clip length. Hidden while an End frame exists. |
| **Sync timeline** | on / off | When on, changing the duration also sets the shot's planned duration. |
| **Resolution** | 720p, 1080p | Sent to Veo. Same price. |
| **Look & Lighting** › look | **Project default**, or one of the project's film looks | This shot's look; written into the prompt as "Style: …". |
| **Time of Day** | Day, Night, Golden Hour, Blue Hour, Dawn, Dusk, Overcast | Changes the **scene**, for all its shots. |
| **Weather / Atmosphere** | Clear, Rain, Fog, Snow, Storm, Haze | Changes the **scene**. |
| **Key Mood** | Soft key, Hard key, Low-key, High-key, Backlit rim, Silhouette, Practical sources, Candlelight, Neon glow | This shot's key light; written into the prompt. |
| **Camera Motion** | the 21 movements of the CAMERA card, with a speed (Slow, Normal, Fast, Whip) | Written into the prompt. Starts from the shot's movement. |
| **Advanced** › **Aspect Ratio** | 16:9, 9:16 | Shape of the clip and of generated keyframes. |
| **Advanced** › **Quality**, **Subject Motion**, **Negative Prompt** | — | No effect on Veo today. |

**What it saves:** the look and key mood on the shot; time of day and weather on the scene; duration, resolution and quality when you generate. **Not saved:** the aspect ratio, camera motion and speed, subject motion, negative prompt, the reference selection and a custom prompt. They return to their defaults when you select another shot or restart the app, so a 9:16 shot must be set to 9:16 each time.

> **For agents:** `project_put` (MCP) sets the ones that are saved, at once and with no approval: on the shot (`kind: "shot"`) `style_override` (the `id` of a look) and `lighting_style` (one of the **Key Mood** words above); on the scene (`kind: "scene"`) `time_of_day` and `weather`. The settings that are not saved (aspect ratio, camera motion and speed, the reference selection, a custom prompt) have no key and no tool. `update_scene_fields` (Assistant) sets a scene's `time_of_day` and `weather`.

## Follow, cancel and resume a video job

A render takes minutes. The app keeps it alive while you work elsewhere.

**Where:** **VIDEO GENERATION** › the **GENERATING** box, with a status line and **Cancel**.

1. After **Generate Video** the status goes from "Submitting…" through "Processing…" to "Downloading video…" and "Complete!". The bar is not a real measure: the server reports 50 % until the clip is done.
2. You can switch shots or sections. The clip is still downloaded, saved and selected on the shot.
3. If you quit the app, open the same shot again after relaunch: the status reads "Resuming…" and the job continues. Jobs resume only when their shot is opened.
4. **Cancel** stops the job. The online server does not refund a cancelled job.

After about a minute of failed status checks the card shows "Lost connection to the video service. It may still be processing — reopen this shot to retry." Reopening the shot retries only after the app has been restarted.

**What it saves:** the running job on the shot until the clip is saved or the job is cancelled.

> **For agents:** after `generate_shot_video` is approved, the Assistant chat posts progress lines for up to 20 minutes. It refuses a shot that is already rendering.

## Choose, play and export video takes

Every generated version of a shot's clip is kept. You choose which one is the shot's clip, play it and copy it out.

**Where:** **VIDEO GENERATION** › **VIDEO TAKES** (shown when the shot has two or more clips) and **VIDEO PREVIEW**.

1. In **VIDEO TAKES**, click a tile, or right-click › **Use This Take**, to make it the shot's clip. Right-click also offers **Rename**, **Show in Finder** and **Delete Take** (not for the selected take).
2. In **VIDEO PREVIEW**, click the picture or the play button; the space bar plays and pauses when no text field has focus.
3. Under the player: **Show Prompt**, **Full Screen**, **Show in Finder**, **Export** and **Regenerate**.

**Use This Take replaces the shot's picture** with a frame of the clip, at most 640 × 360. That small frame then shows everywhere as the shot preview, is sent as a continuity reference, and becomes the Start frame of the next video. To get the real picture back, step through the history under the shot preview and press **Use as shot picture**.

"Video takes" are generated versions. They are unrelated to the shooting takes of the **TAKES** card.

**What it saves:** the selected clip on the shot. **Delete Take** removes the file for good, not to the Trash. **Export** copies the clip to a place you choose.

**Cost and plan:** playing and choosing are free. **Regenerate** under the player starts a new paid job and has no plan lock.

> **For agents:** no tool renames, deletes or exports a clip, and none does what **Use This Take** does. The shot's clip is its `video_path` key: `project_put` (MCP, `kind: "shot"`) can set it to the path of another clip file in the project folder, which changes the clip and leaves the shot's picture alone. `sources_list` (MCP, `role: "generated"`) lists generated clips for the Editor.

## Log and record takes

The **TAKES** card is where you log every attempt at filming a shot: record it through the Mac, or log its times and match the camera file later.

**Where:** shot page › **TAKES**. The card appears when the shot's status is **Shooting** or the shot already has takes.

| Way | How | Result |
|---|---|---|
| Log by hand | **+ Take** in the card header, or **Add First Take** | An empty take with the next number. The next recording or timestamp log fills it. |
| Record from a camera or HDMI capture card | Choose the device in the header menu or in **Video Source** › **Choose Device**, then **Start Monitoring** | A movie file in the project and a take with start, end and duration. |
| Log times only | **Timestamp Only** › **Use Timestamps** › **Start Logging** … **Stop Logging** | A take with start and end times, to match with the camera's own file later. Offered only when no default video device is set. |
| Remote clicker | Toolbar device chip › **HARDWARE** › **Enable Remote**, then **Learn** a button for start and stop | First press arms, second press records; the stop button stops. Works while the shot's TAKES card is on screen and the app is in front. |
| Dailies | See "Ingest dailies from a watch folder" | Clips copied in and filed as takes. |

To record:

1. Set the shot's status to **Shooting**.
2. Choose the device and press **Start Monitoring**. macOS asks for camera and microphone access the first time.
3. Optionally choose a **LUT** (None, Rec.709, S-Log3, S-Log2, LogC). It changes the monitor picture only; the recorded file is the untouched signal.
4. Press the round red button to record and the red square to stop. The expand arrow opens a full-screen monitor.
5. **Sync** plays three short chirps through the Mac's speakers as an audible slate for every recording device in the room.

Sound is recorded from the Mac's default audio input, which is not necessarily the capture card.

**What it saves:** the take on the shot, and the movie under the project's `footage` folder. A 720p proxy is made for clips taller than 720 lines.

**Cost and plan:** free; everything runs on this Mac.

> **For agents:** no tool records a take or copies footage into the project; a person must do it in the app. A shot's logged takes are its `takes` list, which `project_put` (MCP, `kind: "shot"`) can write (see "Rate and review takes on a shot"). `sources_list` (MCP, `role: "footage"`) lists take clips with their rating and notes after `sources_rescan`.

## Rate and review takes on a shot

Ratings mark the keeper, the backup and the duds, and drive the shot's status.

**Where:** shot page › **TAKES**, once the shot has takes: the player and details on top, the **TAKES** strip below.

1. Click a take in the strip. Filter the strip with **All**, **Circle**, **Alt**, **NG**. **Renumber** renumbers the takes 1…N.
2. Rate it with **Circle** (the best, the print take), **Alt** (a backup) or **NG** (no good). Click the selected rating again to clear it.
3. Type **NOTES**, add **TAGS** (Return adds a tag), and under **CAMERA FILE** press **Map file...** to record the name of the matching camera file.
4. Play the take in the player; the space bar plays and pauses. Right-click a take in the strip › **Delete Take**.

The shot's status follows the ratings (see "Set a shot's status"). When a shot is past shooting, the app builds a side-by-side picture of the shot preview and a frame of the Circle take; it appears as the last entry, marked **Take**, in the shot preview's history.

**What it saves:** rating, notes, tags and the camera file's name on the take. Only the file's name is stored, not the file or its folder.

> **For agents:** `project_put` (MCP) with `kind: "shot"` and the shot's `id` writes the shot's `takes` list, in which each take has an `id`, a `take_number`, a `rating` (exactly `None`, `Circle`, `Alt` or `NG`), `notes`, `tags` and `camera_source_file_name`. The list is replaced whole: read the shot with `project_get`, change the take and send every take back. It changes the project at once and spends nothing. It does not apply the status rule, so set the shot's `status` yourself, and it does not build the side-by-side picture.

## Review footage in Curation

Curation is the footage desk: walk every scene, shot and take, watch, rate, compare two takes and read what the app can detect in a clip.

**Where:** sidebar **Curation**, or **Curate** in a shot's **TAKES** header. Two tabs: **Curation** and **Mapping**.

1. In the left panel **FOOTAGE**, find a take: type in "Search takes, notes, tags...", filter with **All** / **Circle** / **Alt** / **NG**, and open scene › shot › take. Double-click a shot to open it in the Shot List. Right-click a take to rate or delete it.
2. Select a take. The right side shows the video, then the cards **AUDIO CUES**, **RATING**, **METADATA**, **NOTES**, **CAMERA FOOTAGE METADATA**, **CAMERA SOURCE**, **EXTERNAL AUDIO** and **TAGS**.
3. To compare two takes, turn on **Compare**. The selected take becomes side A; right-click another take › **Choose as Take B**. **Synced** makes the toolbar's play and restart act on both players; it does not lock them frame to frame.

Selecting a take that has a clip starts three detections by themselves when their results are missing. All run on this Mac.

| Detection | Button | What you get | Limits |
|---|---|---|---|
| Camera overlay text | **CAMERA FOOTAGE METADATA** › **Extract from Video** | Clip name, resolution, frame rate, ISO, aperture, white balance, timecode, LUT, focus mode, read from the on-screen data of a clip recorded off the camera's HDMI output. Click a cell to copy it. | Reads one frame, half a second in. The patterns fit Sony-style overlays. |
| Spoken "Action" and "Cut" | **AUDIO CUES** › **Detect Cues** | Green ACTION and red CUT markers and a **Useful** length between them. | English only. "Action" is looked for in the first 40 % of the clip, "Cut" in the last 40 %. The markers are for reading only; nothing trims by them. |
| Sync chirps | **AUDIO CUES** › **Detect Sync** | Purple SYNC markers and, when the camera file is mapped and reachable, an offset such as "+0.123s". | The offset is shown, not applied. |

At the bottom of the left panel: **Generate Best Takes** builds a folder of links to every Circle take; **Curated Symlinks** builds scene and shot folders of links to the mapped camera files; **Open Footage Folder** opens the project's footage in Finder.

**What it saves:** ratings, notes, tags and the detection results on each take. Any change to a take here, including the automatic detections, re-applies the status rule to its shot.

**Cost and plan:** no online service. Curation is listed as a **Creator** section.

> **For agents:** `navigate` (Assistant) opens it with `view: "curation"`. No tool compares takes, runs the detections or builds the link folders. Ratings, notes and tags are keys of each take, written over MCP as described in "Rate and review takes on a shot".

## Match takes to camera and sound files

Mapping links each logged take to the camera original and the separately recorded sound.

**Where:** **Curation** › tab **Mapping**.

1. Under **MEDIA SOURCES**, press **Add camera folder** and **Add audio folder** and choose the card or recorder folders. They are scanned with their subfolders.
2. Press **Auto-Match by Timestamp**: each take with a start time gets the camera file whose creation time is closest, within 30 seconds. **Match by Clip Name** uses the clip name read from the camera overlay. **Remap All** rescans and matches again.
3. In the table, the link icon maps one take; the × clears its mapping; the ⋯ menu switches between **Use Audio from Video** and **Use External Audio**. **STATUS** reads **Ready** when picture and sound are both set, else **Partial** or **Pending**.
4. On a single take you can also use the **CAMERA SOURCE** and **EXTERNAL AUDIO** cards of the take review (**Auto-Match**, **Clip Name**, **Browse**, then click a file).

- Matching relies on the Mac's clock and the camera's clock agreeing to within 30 seconds, and on the camera stamping files when recording starts.
- Nothing stops one camera file being matched to several takes.

**What it saves:** the camera file's name, the sound file's name and the audio choice on the take. The list of source folders is **not** saved: it is empty again after you leave Curation or restart the app.

> **For agents:** no tool scans a folder or matches files; a person must do it in the app. What a match stores is three keys on the take, `camera_source_file_name`, `external_audio_file_name` and `use_audio_from_video`, which `project_put` (MCP) can write through the shot's `takes` list (see "Rate and review takes on a shot").

## Ingest dailies from a watch folder

Point the app at the folder where the day's footage lands, and each new clip becomes a take on the right shot.

**Where:** **Curation** › tab **Curation** › bottom of the left panel › **DAILIES** › **Watch a Folder…**.

1. Choose the folder and press **Watch**. The block then reads "Watching <folder> · N ingested" with **Stop**.
2. Name clips by slate. Understood forms, in any case, with space, underscore, dash or dot between parts: `S22_T03`, `S22A-T3`, `SC22_SH04_T03`, `Scene 22 Shot 4 Take 3`, `scene22_take3`.
3. A clip files itself when the scene number is a scene's locked number, or the scene is named exactly "Scene <number>", and either the name carries a shot number that exists in that scene or the scene has only one shot.
4. Any other clip is listed in **DAILIES** with a **File…** menu: choose the scene and shot it belongs to.

- Watched file types: mov, mp4, m4v, mxf, avi, mkv. Only the top level of the folder is watched.
- Files already in the folder when watching starts are ingested too.
- A clip is skipped if a take already has a camera file of the same name, so two cards that both hold `C0001.MP4` collide.
- The watcher keeps running in other sections, and the folder is remembered per project.

**What it saves:** a copy of the clip under the project's `footage` folder and a new take that points at it, with its sound taken from the video. The take has no times or duration, and the shot's status is not changed.

> **For agents:** no tool starts or stops the watcher. An agent that can write files can drop slate-named clips into a folder a person has set as the watch folder.

## Export the shot list

The planned cut can go to an editing program as an EDL or a Final Cut Pro XML file.

**Where:** menu **Export** › **Export Shot List EDL...** or **Export Final Cut Pro XML...**.

Each shot becomes one event in story order, named with its scene, shot number and shot type, with the description and notes as comments. A shot's length is its duration; without one, the length of its video clip, then of a Circle take, then of any take, then 4 seconds.

**Cost and plan:** both need the **Creator** plan.

> **For agents:** no tool exports the shot list. `export_movie` (MCP) exports the Editor's timeline, which is a different thing (see `07-editor.md`).

## Known limits

### Limits of the Shot List

- **Overhead View** is a placeholder: "Coming soon - visualize camera positions and movements".
- No button breaks a scene into shots. Inside the app, AI makes shots only in a whole-screenplay import or one at a time through the Assistant. An outside agent can write a scene's shots with `project_put` (MCP).
- **+** and **Duplicate** put the new shot at the end of the first scene of the first sequence, not in the scene you are looking at. A duplicate shares the original's picture files until it gets its own picture.
- Rows in the Shot List sidebar can be dragged, but the dragged order is not kept. Reorder with **Move Up** / **Move Down** in the Outline.
- The edit sheet is titled **Edit Shot #N** even for a new shot. Its placeholder offers `#` and `$` mentions, but the sheet lists only characters, and mentions typed there are not added to the cast or the scene.
- A new shot's camera angle "Medium" and shot type "Standard", and the words written by screenplay import, are not chip values; the chips show nothing selected. "Medium" and "Standard" are left out of picture prompts; the words written by screenplay import go in as they are.
- For the built-in model a **Shot Type** chip is sent in words, and the words do not hold a close frame: with the place's picture among the references, close shots still tend to come out as medium views of the room (measured 28 Dec 2026). The online services and ComfyUI are sent the chip's letters. See "Read or change the prompt".
- **Detect from Script** replaces the scene's location with a slug line and can unlink the scene from its location in Story Design.
- Reference media point at files outside the project and do not travel with it.
- Deleting a shot leaves its folder on disk. A deleted angle or floor plan leaves its files too.
- There is no shot-list PDF or CSV and no storyboard PDF.
- **Settings › Cinematography › SHOT DEFAULTS** are stored but never used when a shot is created; **Project Settings › NEW SHOT DEFAULTS** is a display, not a setting.
- A camera preset cannot be applied to an existing shot, and you cannot make your own presets.
- The Assistant's built-in help text is out of date about pictures and video.

### Limits of shot pictures

- The storyboard sketch uses no reference pictures, and no control removes it. The Storyboard grid shows it only while the shot has no shot preview.
- The **Sketch** chip's × reads "Stop using the sketch as this shot's composition guide", but **Generate** and **Regenerate** never send the sketch.
- On this Mac a shot gets four reference pictures at most, ranked place, people, props, continuity shots, location angle: a fourth person is never sent, and the angle's picture is the first to drop out, then continuity shots.
- On this Mac a prop's picture is not sent when three or more other pictures are going (the place and two people, for example). The prop is then drawn from the words.
- On this Mac, three people in one shot have their features and clothes mixed between them. None of the ways tested on 28 December 2026 fixed it.
- The cut to 8 pictures comes before costume pictures are discarded on this Mac, so on a crowded shot (three continuity shots and three people with costume pictures) a person can be cut for a costume picture that is then thrown away.
- For the built-in model a location angle's picture is named only as "angle:<Place> / <Angle>", without an instruction to keep the place or the point of view (ComfyUI is told it is the place seen from that angle). With two people and two continuity shots it is not sent at all, and nothing says so.
- A ComfyUI prompt for a shot that has a composition sketch attached keeps the online list of pictures as well as its own, and the two can disagree on the numbering.
- In ComfyUI with a small model, a person whose portrait is sent is drawn large and facing the camera, so a far figure or the near shoulder of an over-the-shoulder shot comes out wrong, and lettering is not readable. See "Writing for a local photographic model" under "Getting consistent pictures".
- The project's film look and the shot's look are not in the shot preview's words. **Key Mood** is in the standard prompt but not in the text the built-in model draws from. The controls for all three sit in the video card.
- **View Prompt** shows the standard prompt even for a picture drawn on this Mac from different text.
- **Regenerate** discards a prompt you edited.
- The plan lock is uneven: **Generate** and **Edit Prompt** on an empty shot and **Make the N missing pictures** need Creator, even for a free service on this Mac, while **Regenerate**, **Studio** and the Storyboard sketch do not. `project_shot_pictures` (MCP) checks no plan.
- **Make the N missing pictures** makes only missing shot previews. No control regenerates every shot, and there is no seed control. Online, the run starts without showing what it will cost.
- The service called **Google Imagen** uses Gemini image models.
- **Stability AI** receives the words only, with no reference pictures and no 16:9 shape, and is offered beside Google with no warning.
- A refused online picture shows a raw message such as "HTTP 429: …".
- **4K UHD** adds no detail on this Mac or with the default online model.
- No control deletes a version from a shot's history; the folder only grows.
- The image service and the look are settings of this Mac unless the project has been given a look of its own in Project Settings. That look is kept in the project and decides the service: the built-in model for Sketch and Comic, your ComfyUI for Realistic. Nothing records which service or look drew which picture. A project with no look of its own, opened on another Mac, uses that Mac's service; so does a Realistic project on a Mac where no ComfyUI workflows folder is chosen, and nothing says so.
- **Settings › AI Services** and the **AI** tab of Project Settings show the app's choice for Image Generation even when the project's look sends its pictures to another service.
- The older editor that repainted only inside numbered circles, including masked repainting on this Mac, is still in the app's code but cannot be opened from any screen.

### Limits of the Studio and location tools

- On this Mac the Studio's composed text is not used: the built-in model draws from the one direction line and at most four pictures, and an edit re-makes the whole picture.
- With a result on screen, **Update** may send the request without the words you typed. Use **Refine this** first.
- The eraser paints white. Over a picture it damages the marked copy that is sent.
- An empty note before a filled one makes the badge numbers on screen differ from the tag numbers sent.
- The list that opens for `#` has no angles; type `#Place / Angle` in full or drag the angle from the Library.
- **Open in Story Design** and double-click close the Studio and lead nowhere except from a shot; scene previews lead nowhere even there.
- The camera placement sheet says "Other pictures of this location ride along so the model knows what the camera cannot see in this one." That is true only in the weaker fallback; normally no picture is attached.
- Removing a floor plan can leave an older generated plan showing on the card.
- Keeping a character or costume picture overwrites the file with no history. Keeping a scene preview stores a prompt that did not make the picture.
- The Studio's saved plan for a shot lives in the shot's folder; for every other picture it lives under `assets/studio/`.

### Limits of video

- **Sora 2** and **Kling** are shown but do not work: the server has no such service and answers "video provider 'openai' is not available".
- There is no control to remove an End keyframe's picture, although the card tells you to do that to choose the duration again.
- **Quality**, **Subject Motion** and **Negative Prompt** have no effect on Veo, and the price does not change with quality or resolution.
- The video prompt, the keyframe prompts and the characters collage use everyone named in the scene, not the shot's own cast. A shot with a hand-set cast can get extra people in its video.
- The custom video prompt is not kept: reopening the shot shows the auto prompt again.
- **Use This Take** replaces the shot's picture with a small video frame.
- The Creator lock covers only **Generate Video** and **Edit Prompt**; **Regenerate** and all keyframe generation are open.
- A job that failed on the server keeps its id on the shot and is checked again each time the shot is opened after a launch. Jobs are not resumed when the app starts, only when their shot is opened.
- If shots are renumbered while a job runs, the clip is saved under the old shot number.
- **Settings › Cinematography › VIDEO GENERATION** defaults are not used by the card.
- The screen says "Veo 3"; the server runs Veo 3.1. The Assistant's messages call the Shot List "Cinematography".
- A keyframe's orange pin badge and "Applying annotation edits…" are leftovers of the older editor.

### Limits of takes and Curation

- Set frames (a still from set attached to a take) cannot be seen or made in the desktop app.
- **Sync** only plays the sound; the time it was played is not stored. The sync status of a take never turns green or red from a check.
- Footage folders are named `Scene_<shot number>`, not after the scene, and are not renamed when shots are renumbered. A later recording can land in, and overwrite a take in, an older shot's folder.
- Recording replaces an existing file of the same take number without asking.
- **Generate Best Takes** builds its links from the scene's name, which does not match the footage folders; expect the links to clips recorded or ingested by the app to be broken. **Curated Symlinks** and the sync offset look for the camera file only at the top level of the first camera folder. None of the three shows a success or failure message.
- The match confidence (High, Medium, Low) is computed and never shown.
- The dailies watcher ignores mts and m2ts files, which Mapping accepts. A slate take number that already exists makes a second take with the same number. Clips that could not be filed are listed again after a relaunch.
- In Curation a tag is added when you type a space after the word; in the Shot List, when you press Return.
- Selecting a take in Curation can change its shot's status, because the automatic detections write to the take.
- Playback's **TAKES** card shows the generated video's provider and quality under the takes heading, and does not play takes.
- Curation is declared a Creator section; whether a Free account is locked out today is not confirmed.

## See also

- `04-story-design.md`: characters, costumes, locations and props, whose pictures every shot preview depends on.
- `09-ai-services.md`: choosing and setting up the image, text and video services, the built-in model, ComfyUI, costs and plans.
- `02-writing.md`: the script, scenes and screenplay import.
- `03-timing.md`: shot labels on the timeline.
- `07-editor.md`: cutting takes, generated clips and stills into an edit.
- `08-production.md`: scheduling the scenes you have planned.
- `10-assistant.md` and `11-agents-and-mcp.md`: the full tool reference for the Assistant and for outside agents.
- `12-project-file.md`: where shots, pictures, clips and takes live in the project folder.
- `13-making-a-film.md`: the whole route from script to finished film.
