---
id: stage
title: Stage: 3D models
summary: Bring 3D models of your sets, props and figures into the project, look at them at real size from any side, and let an agent read and measure them.
order: 45
---

# Stage: 3D models

**Stage** is the 3D view of the film's places, objects and people. You bring in a model you made in Blender or another 3D tool, and the app shows it at its real size, standing on a floor, with its parts named. You can turn it, look at it from above or flat from the front or the side, and read what it is made of.

This first build of Stage is a viewer. It shows models; it does not make them. You cannot yet build a model from shapes, put several models together in one place, pose a figure or place a camera for a shot. "Known limits" at the end lists what is missing.

An outside agent can do everything a person can do here, and it can look: the agent receives a picture of the model with the parts named on it. See "Work with an agent".

## At a glance

| You want to | Section |
|---|---|
| Open Stage and understand its three columns | Open Stage |
| Add a model from a file | Bring in a model |
| Add a model made in Blender | Bring in a model from Blender |
| Turn the model, move closer, see it from above | Look at a model |
| See the shape alone, its colours, its edges or its depth | Choose a look |
| Read its size, its parts and what it is made of | Read the model |
| Put right a model that is the wrong size or off the floor | Read the check and fix what it finds |
| Rename a model, change its kind, read it again from its file, remove it | Rename, update and remove |
| Know where the files go and what sync carries | Where models are kept |
| Have an agent bring in, read, measure and look at models | Work with an agent |

## Open Stage

**Where:** the **Stage** button in the toolbar (a cube), between Story Design and Sound. The command palette also opens it. A project must be open and saved, because models are kept in the project's folder.

**Cost and plan:** Stage spends nothing and uses no online service. It is planned as part of the Creator plan. Until plans are charged for, every account has it.

The screen has three columns:

| Column | What it holds |
|---|---|
| The shelf, on the left | The project's models under three tabs: **Sets**, **Props** and **Figures**. Each tab shows how many it holds. A row shows a small picture of the model, its name and its size. A yellow dot on a row means its check has something to look at |
| The 3D view, in the middle | The model you chose, on a floor grid. Above it are **Look** and **View**. A strip at the top names the model, gives its size and lets you change its kind. A small **Plan** picture in the bottom left corner shows the model from above |
| The side panel, on the right | **Model** (the facts), **Check** (the app's report), **Weight** (how heavy the model is to draw) and **Parts** (its named parts) |

A set is a place: a room, a street, a stage. A prop is an object. A figure is a person or a creature. The kind decides which tab the model is on and what size the check expects it to be. It changes nothing else.

The app remembers, on this Mac, which model you had open in each project and which look you used.

## Bring in a model

**Where:** **Stage**, then **Bring in a model** at the bottom of the shelf. You can also drop one or more files anywhere on the screen.

The model goes on the tab that is showing: open **Props** before you bring in a prop. You can change the kind afterwards.

Stage opens these files:

| File | Ending | Notes |
|---|---|---|
| glTF binary | `.glb` | The best choice. One file holds the shapes, the colours and the pictures on the surfaces |
| glTF | `.gltf` | The files it names beside it (a `.bin` file and pictures) are copied with it |
| USD | `.usdz`, `.usd`, `.usda`, `.usdc` | A file made with Z up is stood upright. The file's unit is not read; see "Known limits" |
| Wavefront OBJ | `.obj` | Its `.mtl` file and pictures are copied with it |
| STL, PLY | `.stl`, `.ply` | Shape only: one part, no colours. These files do not say which way is up; see "Known limits" |
| Alembic | `.abc` | The shape as it stands, with part names and no colours. No movement |
| Blender | `.blend` | Needs Blender on this Mac. See the next section |
| FBX | `.fbx` | Needs Blender on this Mac. See the next section |

What the app does with the file:

1. It copies the file into the project. The file you chose is not moved and not changed.
2. It reads the shapes, stands the model upright and measures it in metres.
3. It names the parts from the names in the file.
4. It shows the model and writes its check.

**What it saves:** a folder for the model under `assets/stage/` in the project's folder, and a line in `assets/stage/stage.json`. The project file itself is not changed, so there is nothing to save with ⌘S and the project is not marked as changed.

The model is kept as you made it. The app never simplifies a model, never joins its parts and never changes its file. A model that is heavy stays heavy; the check tells you.

## Bring in a model from Blender

There are two ways.

**Export from Blender (works on every Mac).** In Blender choose **File › Export › glTF 2.0 (.glb/.gltf)** and keep the format **glTF Binary (.glb)**. Bring the `.glb` file into Stage. Names of objects in Blender become the names of parts in Stage. Materials keep their colour, their roughness, whether they are metal, and the picture on the surface.

**Bring in the `.blend` file itself.** This works when Blender is installed on this Mac. The app starts Blender without showing it, asks it to write the scene as a `.glb` file, and reads that. It takes a few seconds longer. The same is done for an `.fbx` file. When Blender is not installed, the shelf says so, and a `.blend` or `.fbx` file is refused with a message that tells you to export a `.glb` instead.

Things to know when you model in Blender:

- **Work in metres.** One Blender unit is one metre unless you changed the scene's unit scale. A desk is about 1.8 wide, not 180.
- **Blender's Z is up; Stage's Y is up.** You do nothing about it. The export turns the model, and it arrives upright.
- **Apply your modifiers or leave the export's "Apply Modifiers" on.** Through the `.blend` route the app applies them for you.
- **Name your objects.** "Desk top" is easier to find than "Cube.014", for you and for an agent.
- **Keep the model on Blender's floor.** The lowest point of the model should be at height 0.

After you change the model in Blender, save it and choose **Update from File** in Stage. See "Rename, update and remove".

## Look at a model

**Where:** **Stage**, then click a model on the shelf.

| You want to | With a trackpad | With a mouse |
|---|---|---|
| Turn the view about the model | Drag, or slide two fingers | Drag with the left button |
| Slide the view | Option-drag, or Shift and two fingers | Drag with the right or the middle button |
| Move closer or away | Pinch, or Option and two fingers | Turn the wheel |
| See the whole model again | Double-click, or the round target button beside **View** | The same |
| Select a part | Click it | Click it |

**View** chooses where you look from:

| View | What you see |
|---|---|
| **Free** | The model in perspective, from wherever you turn it |
| **Plan** | From straight above, flat, with no perspective. A drag slides the view |
| **Front** | Flat from the front |
| **Side** | Flat from the right side |

In the three flat views things do not get smaller with distance, so lengths can be compared by eye. The floor grid's squares are half a metre on a side for a model up to the size of a large room. For larger models they are 1 m, 5 m or 50 m.

The small **Plan** picture in the corner always shows the model from above, whatever the main view is.

**What it saves:** nothing. How the view is turned is not kept when you choose another model.

## Choose a look

**Look**, above the 3D view, changes how the model is drawn. It changes nothing in the model.

| Look | What it shows | Use it to |
|---|---|---|
| **Clay** | Every surface in one pale colour, with light and shadow | Judge the shape without being distracted by colour |
| **Colour** | The model's own colours and the pictures on its surfaces | See it as it was made |
| **Outline** | White lines on dark: the outer edge and every sharp fold | See the construction, and check that parts line up |
| **Depth** | Near surfaces white, far surfaces black | See how far things are from the camera. It is also the picture some image services take as a guide |

## Read the model

The side panel describes the model you chose.

**Model** lists its kind and name, then its size (width × depth × height, in metres), the file it came from, the file it is kept as and that file's size, and how many parts and materials it has. If you changed its size or moved it to the floor, that is listed too.

**Parts** lists the named parts. Each row gives the part's size and what it is made of. Click a row, or click the part in the 3D view, and the part lights up in both places. To let go, click the row again, click empty space in the 3D view, or click **Whole model** on the strip above it. The list shows the first 300 parts of a model that has more.

**Weight** gives three numbers:

| Number | What it means |
|---|---|
| Triangles | How many small flat faces the model is made of. More triangles means slower drawing |
| Draw calls | How many separate pieces the Mac draws. One for each part and material |
| On disk | What the model's files take in the project |

The bar under them compares the triangles with a starting budget: 20,000 for a prop, 25,000 for a figure and 200,000 for a set. The budget is a guide. Nothing stops you going over it.

## Read the check and fix what it finds

**Check** is the app's report on the model. A tick is good. A yellow mark is something to look at.

| The check says | What it means | What to do |
|---|---|---|
| "Real size 1.8 × 0.9 × 0.75 m" | The size is believable for its kind | Nothing |
| "This prop is 180 m along its longest side. That is large for a prop. It may have been made in centimetres." | The model was made in another unit | Click **Make it 1.8 m** under the line |
| "It floats 0.2 m above the floor." or "It reaches 0.06 m below the floor." | The model's lowest point is not at height 0 | Click **Set it on the floor** |
| "48,200 triangles. The starting budget for a prop is 20,000. It is kept as you made it." | The model is heavy | Nothing in the app. Make a lighter version in your 3D tool if drawing is slow |
| "Its files take 31 MB. …" | The model is large to send | Sync sends it whole. Use smaller pictures on its surfaces if you can |

The sizes the check expects: a prop between 2 cm and 8 m along its longest side; a figure between 0.4 m and 2.6 m tall; a set between 1.5 m and 2 km. A set may reach up to 0.6 m below height 0, because a floor has thickness; the check then reads "Its floor is 0.06 m thick, under the floor line".

A fix changes how the model stands in the project. It does not change the model's file. The size is put right first; when a model is in the wrong unit the floor is judged after that.

**What it saves:** the multiplier and the move, in `assets/stage/stage.json`.

## Rename, update and remove

**Where:** right-click a model on the shelf.

| Choice | What it does |
|---|---|
| **Rename…** | Gives the model another name. The name is also changed on the strip above the 3D view |
| **Make It a Set**, **a Prop**, **a Figure** | Changes the kind. The three buttons on the strip above the 3D view do the same |
| **Update from File** | Reads the model again from the file it was brought in from. Use it after you change the model in Blender. The name, the kind and any fix you made stay |
| **Choose Its File Again…** | The same, from a file you choose. Use it when the file has moved |
| **Show in Finder** | Opens the model's folder in the project |
| **Remove…** | Takes the model out of the project and deletes its files in the project, after you confirm. The file it came from is not touched |

**Update from File** is offered only while the file it came from is still where it was.

## Where models are kept

| In the project's folder | What it is |
|---|---|
| `assets/stage/stage.json` | The list of models: name, kind, file, the file it came from, size, multiplier and move |
| `assets/stage/<id>/<file>` | The model's file as it was brought in. For a `.blend` or `.fbx` file, the `.glb` that Blender wrote |
| `assets/stage/<id>/thumb.jpg` | The small picture on the shelf |

Cloud sync carries the whole `assets/stage` folder with the project's other files. Nothing in `project.json` refers to a model. The iPad app and the web app do not show models yet.

## Work with an agent

An outside agent connected to the app (see `11-agents-and-mcp.md`) has six tools for Stage. What it changes appears on the screen at once. When no model is open on the screen, the first model an agent brings in opens by itself.

| The agent wants to | Tool |
|---|---|
| List the models, or read one: its parts, their sizes and materials | `stage_read` |
| Bring in a model file | `stage_import` |
| Rename it, change its kind, multiply its size, set it on the floor, read it again from its file | `stage_adjust` |
| See it: a picture with the parts named, and a legend in words | `stage_look` |
| Measure a part, or the gap between two parts | `stage_measure` |
| Read the check | `stage_check` |

> **For agents:** start with `stage_read` (MCP). Sizes are in metres; Y is up, the floor is height 0, a model's front is +Z and its right is +X. After `stage_import`, read the `check` in the answer: each problem names the `stage_adjust` call that puts it right (`scale` 0.01 for a model made in centimetres, `on_floor` true for one that floats). `stage_look` returns one JPEG picture and a `legend`; ask for the one view that answers your question (`plan` for layout, `front` or `side` for heights, `three_quarter` for the general shape, `sheet` for all four), and use `part` to come close on one part. Do not judge a length from a picture: `stage_measure` gives it in metres. The tools spend nothing and carry no plan check. There is no tool to build a model, to place models together or to remove one. Full parameters are in `11-agents-and-mcp.md`, section "Tools: the Stage".

## Known limits

**What is not built yet**

- **Stage does not make models.** There are no shapes to build from, no cutting and no recipe of steps. Models come from files.
- **A model stands alone.** You cannot place several models in one set, and there is no way to say that a lamp stands on a desk.
- **No figures to pose.** A figure is shown as its file made it. There are no joints and no poses.
- **No cameras.** You cannot place a shot's camera, look through it, or send a view to a shot as a reference picture.
- **Nothing is generated.** No model is made from words or from a picture.
- **No export.** A model leaves the app only as the file in its folder.
- **The iPad app and the web app do not show models.**

**Reading files**

- **Movement is not read.** An animated or rigged model is shown in its rest shape. Cameras and lights in the file are left out.
- **See-through surfaces are drawn solid.** Glass is drawn in its colour, not transparent, and a picture with cut-out areas is drawn whole.
- **Only the colour picture of a surface is used.** Pictures for bumps, shine and glow are not, and colours painted on the points of a mesh are not read.
- **A USD file's unit is not read.** A USD file made in centimetres arrives a hundred times too large. The check sees it and offers the fix.
- **An STL or PLY file cannot say which way is up.** Blender writes these with Z up unless you change **Up** to **Y** in its export panel, and such a file arrives lying on its back. There is no control in Stage to stand it up: export it again with Y up, or use `.glb`. STL and PLY files also arrive as one part with no colours.
- **An OBJ file's parts are found from its names.** An object whose own name ends in an underscore and the name of its material can be split wrongly.
- **Packed glTF files are refused.** A `.glb` written with Draco or meshopt compression is refused with a message that says to export it again without compression. Pictures in KTX2 form are left out; PNG, JPEG and WebP pictures are read.
- **A `.blend` or `.fbx` file needs Blender on this Mac.** The app looks for Blender in the Applications folders. Blender is given two minutes for one file. Blender is started with its factory settings and does not run scripts stored in the file, so a rig that is driven by a script is not evaluated.
- **FBX was tried only with files Blender wrote.** A file from Maya or 3ds Max is untested. Collada (`.dae`) and 3DS files are not opened.
- **Files outside the model's own folder are not copied.** A glTF or OBJ file that names a picture somewhere else on the disk arrives without it.

**On the screen**

- **A change cannot be undone with ⌘Z.** A fix, a rename and a change of kind are made at once. Undo a fix by reading the model again with **Update from File**, which keeps the fix, or by removing the model and bringing it in again.
- **Nobody has judged speed on a slow Mac.** A model of a quarter of a million triangles was read and drawn on an M3 Max; nothing was measured on an older machine.
- **The Plan picture in the corner cannot be hidden or made larger.**
- **The plan lock is not charged.** Stage is marked for the Creator plan, and the agent tools carry no plan check.

## See also

- `04-story-design.md`: the characters, locations and props that the models stand for. A model is not yet joined to one of them.
- `05-shots-and-storyboard.md`: shot pictures and the Studio, where a location's angles and floor plans are drawn today.
- `11-agents-and-mcp.md`: connecting an outside agent, and the full reference for the six `stage_…` tools.
- `12-project-file.md`: the project's folder, with `assets/stage` among its files.
