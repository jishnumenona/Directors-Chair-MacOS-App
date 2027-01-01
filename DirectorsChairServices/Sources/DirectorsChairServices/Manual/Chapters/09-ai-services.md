---
id: ai-services
title: AI services and models on this Mac
summary: Choose an online service or an engine on this Mac for each AI task, download the engines, and know what each task costs and what still goes online.
order: 90
---

# AI services and models on this Mac

Every button in DirectorsChair that writes text, draws a picture, makes a video clip or speaks a line hands the work to an AI service. For each kind of work you choose whether it runs online, through the DirectorsChair server and your plan's allowance, or **On this Mac**, on a model you download once and then use free and offline. Set this up before you start generating pictures and voices, and come back to it when you want to work offline or stop spending.

The choices in this chapter belong to the app on this Mac, with one exception: a project can keep a look of its own for its pictures, and that look also decides who draws them (see [Per-project AI settings](#per-project-ai-settings)). Nothing else here is saved in a project, so a project opened on another Mac uses that Mac's choices.

## At a glance

| You want to | Section |
|---|---|
| See every AI task, who can do it and what it costs | [Every AI task, its services and its price](#every-ai-task-its-services-and-its-price) |
| Pick the service for one task | [Choose a service for a task](#choose-a-service-for-a-task) |
| Move everything to this Mac, or everything online, in one click | [Set every task at once](#set-every-task-at-once) |
| Pick the model an online service uses | [Choose a model for an online service](#choose-a-model-for-an-online-service) |
| Know which engine voices the dialogue, and switch on Gemini 3.8 | [Which engine voices a line](#which-engine-voices-a-line) |
| See what this Mac can run and start a download | [See what this Mac can run](#see-what-this-mac-can-run) |
| Write text on this Mac | [Built-in text model](#built-in-text-model) |
| Draw pictures on this Mac | [Built-in picture model](#built-in-picture-model) |
| Draw pictures with your own ComfyUI | [Your ComfyUI](#your-comfyui) |
| Voice dialogue on this Mac | [Dialogue voices on this Mac](#dialogue-voices-on-this-mac) |
| Change takes into the voice of a recording, on this Mac | [Voice changer (Seed-VC)](#voice-changer-seed-vc) |
| Have the Assistant speak with the macOS voice | [System voice](#system-voice) |
| Check which online services the server offers | [Check which online services are available](#check-which-online-services-are-available) |
| See each picture prompt before it is sent; set the Assistant's temperature | [Review picture prompts and set the temperature](#review-picture-prompts-and-set-the-temperature) |
| Know what still uses the network after you move to this Mac | [Which jobs still go online when everything is set to this Mac](#which-jobs-still-go-online-when-everything-is-set-to-this-mac) |
| See what you have spent | [See what AI has cost](#see-what-ai-has-cost) |
| Look at a project's AI page, and give a project its own picture look, which decides who draws its pictures | [Per-project AI settings](#per-project-ai-settings) |

## Every AI task, its services and its price

The app has six AI tasks. Each one is set separately. The first online service in each row is the one the app uses until you choose another.

Prices are the app's own figures, read on 2026-12-27. The server keeps the authoritative count; the app's figures are estimates.

| Task (name on screen) | What uses it | Online services | On this Mac | Price as the app shows it |
|---|---|---|---|---|
| **AI Assistant (chat)** | The Assistant: answers questions and carries out project actions | **Google Gemini**, **Anthropic Claude**, **DeepSeek** | **On-device (chat only)**: the built-in text model. It can talk but cannot carry out project actions | Online: counted at $0.30 per million tokens in and $2.50 per million tokens out, whichever service answers. On this Mac: free |
| **Text Generation** | Scene descriptions, script help, insights and other written text | **Google Gemini**, **DeepSeek**, **OpenAI**, **Anthropic Claude** | **On-device (local model)**: the built-in text model | Online: $0.30 per million tokens in, $2.50 per million tokens out. On this Mac: free |
| **Image Generation** | Shot previews and scene previews, characters, costumes, locations, props | **Google Imagen**, **Stability AI** | **On-device**: the built-in picture model. **ComfyUI**: your own ComfyUI | Online: $0.04 a picture. On this Mac: free |
| **Video Generation** | Moving clips generated from a shot | **Google Veo** only | Not possible. The **On this Mac** side is switched off; its hover text reads "No model on this Mac can do this yet" | $0.40 a second: $1.60 for 4 seconds, $2.40 for 6, $3.20 for 8 |
| **Dialogue Voices** | Spoken dialogue for table reads and animatics | **Google Gemini**, **ElevenLabs** | **On this Mac**: a downloaded voice model | Online: $0.30 per 1,000 characters, shown on the voicing screens as a total such as "about $0.06" (never less than $0.01). With a Gemini 3.8 voice model chosen: by the second of sound, about $0.002 for 10 seconds through 31 Dec 2026. On this Mac: "free on this Mac" |
| **Voice Replies** | The Assistant reading its replies aloud | **Gemini (~1¢/reply)** | **On-device (free)**: the macOS system voice | Online: about 1 cent a reply. On this Mac: free |

Anything made on this Mac costs nothing, is not counted in the usage figures, and needs no plan. Three of these prices are contradicted elsewhere in the app: see [Known limits](#known-limits).

Some jobs ignore these choices and always use one fixed online service. They are listed in [Which jobs still go online when everything is set to this Mac](#which-jobs-still-go-online-when-everything-is-set-to-this-mac).

> **For agents:** no tool reads or changes the app's service for the Assistant, text, pictures, video or voice replies; a person must do it in the app. For the open project's pictures alone, `project_put` (MCP) can set the project's `picture_look`, and the look decides who draws them (see [Per-project AI settings](#per-project-ai-settings)). Dialogue Voices is the other exception: `sound_voice_engine` (MCP) reads which service voices dialogue and which of Google's voice models is chosen, and `sound_voice_engine_set` (MCP) changes them with `service` = `google`, `elevenlabs` or `device` and `model` = `default`, `gemini-3.8-flash-tts` or `gemini-3.8-flash-lite-tts`. That changes the app-wide settings, not only the open project, and spends nothing. There is no Assistant tool for any AI setting.

## Choose a service for a task

Use this to decide, task by task, where the work is done.

**Where:** **Settings › AI Services** (the app's Settings window, ⌘,), card **TASKS**. A project's settings page also has a link, **Change services in Settings → AI Services…**, that opens the same place.

1. Find the task's row.
2. Click **On this Mac** or **Online**. The app picks the first service on that side that can be used now; if none can, it picks the first one and warns you.
3. If that side has more than one service, click the one you want. A green dot beside a service means it can be used now; a grey dot means it cannot.
4. Under the services, choose the model if a **Model** picker is shown. Otherwise the row states in words what will run.

What a row can show:

| Part | Meaning |
|---|---|
| **On this Mac** / **Online** | Hover text: "Free, runs on this Mac" and "Uses your plan's online allowance". A side with nothing to offer stays visible and is switched off, with the reason |
| Service names with dots | Shown only when the chosen side has more than one service |
| **Model** | A picker where there is a choice; see [Choose a model for an online service](#choose-a-model-for-an-online-service) |
| **Look** | On the Image Generation row when the built-in picture model is chosen: **Sketch** or **Comic** |
| **New pictures** / **Edits** | On the Image Generation row when ComfyUI is chosen: which of your workflows draws new pictures and which makes edits |
| Warning with **Set Up** | "<service> cannot be used yet: <reason>. Requests will fail until then." **Set Up** opens the engine's details |

The reasons a service cannot be used are: "your ComfyUI and workflows folders are not chosen yet", "the built-in picture model is not downloaded yet", "the built-in text model is not downloaded yet", "no voice model is downloaded yet", and "it is not enabled on the server right now".

**What it saves:** the choice for that task, in the app's preferences on this Mac. It applies to every project at once, with one exception: a project that has a look of its own has its pictures drawn by the service the look decides, whatever the Image Generation row says (see [Per-project AI settings](#per-project-ai-settings)). If a saved choice is no longer offered (after an update, for example), the app quietly uses the task's first online service.

**Cost and plan:** choosing costs nothing. An online service spends from your plan's allowance each time it is used; an engine on this Mac is free on every plan.

> **For agents:** no tool does this, except for Dialogue Voices (`sound_voice_engine_set`, MCP). A person must do the rest in the app.

## Set every task at once

Two buttons move all the tasks together.

**Where:** **Settings › AI Services › TASKS**, under **Set all at once**.

| Button | What it sets |
|---|---|
| **Use this Mac where it can** | Voice Replies goes to the system voice, always. Text Generation goes to the built-in text model, only if it is downloaded. Dialogue Voices goes to this Mac, only if a voice model is downloaded. Image Generation goes to your ComfyUI if it is set up, otherwise to the built-in picture model if it is downloaded. The Assistant and Video Generation are left as they are |
| **Use online services** | Every task goes to its first online service: Google Gemini for the Assistant, text and dialogue voices; Google Imagen for pictures; Google Veo for video; Gemini for voice replies |

**Use this Mac where it can** does not download anything. A task whose engine is not ready stays where it was, so download the engines first. It leaves the Assistant online on purpose: the model on this Mac can talk but cannot carry out project actions. To take the Assistant offline as well, choose **On-device (chat only)** on its row by hand.

**What it saves:** the same per-task choices as above.

> **For agents:** no tool does this; a person must do it in the app.

## Choose a model for an online service

An online service can offer more than one model. A picker is shown for the Assistant, text, pictures, and dialogue voices spoken by Google Gemini. Video, dialogue voices on ElevenLabs and voice replies have no model choice.

**Where:** **Settings › AI Services › TASKS**, the **Model** line under a task's services.

| Service | Used for | Models offered |
|---|---|---|
| Google Gemini | Assistant, text | **Server default**; Gemini 2.5 Flash (server default); Gemini 2.5 Pro |
| DeepSeek | Assistant, text | **Server default**; DeepSeek Chat (server default); DeepSeek Reasoner |
| OpenAI | Text | **Server default**; GPT-4o (server default); GPT-4o mini |
| Anthropic Claude | Assistant, text | **Server default**; Claude Sonnet 5 (server default); Claude Opus 5; Claude Haiku 4.5 |
| Google Imagen | Pictures | **Server default**; Gemini 2.5 Flash Image (server default); Gemini 3.1 Flash Image (true 2K/4K); Gemini 3 Pro Image (highest quality) |
| Stability AI | Pictures | Server default only; no picker is shown |
| Google Gemini | Dialogue voices | **Server default**; Gemini 3.8 Flash TTS; Gemini 3.8 Flash-Lite TTS |
| Google Veo, ElevenLabs, Gemini voice replies | Video, dialogue voices, voice replies | No choice |

- **Server default** leaves the model out of the request, and the server uses its own. The entry marked "(server default)" names the model the server is expected to use.
- **Custom…** opens a text field. Whatever you type is sent to the server as the model's name, unchecked. A name the service does not know makes requests fail.
- The model is remembered separately for each task and each service, so the Assistant on Claude and text on Claude can use different models.

The app's prices do not change with the model you pick, except for dialogue voices (below). A larger model may cost more on the server than the app's estimate shows.

**The model for Dialogue Voices on Google Gemini.** No entry is marked "(server default)" here, because the server's own voice model can change:

| Model | What it means | Price as the app estimates it |
|---|---|---|
| **Server default** | No model is named, and the server speaks with its own. Today that is Gemini 2.5 Flash TTS, which is sent the line inside one instruction sentence | $0.30 per 1,000 characters |
| **Gemini 3.8 Flash TTS** | Google's newest voice model. It speaks over 130 languages, Malayalam among them, takes each line's direction beside its words, and reads sounds marked inside the words (a sigh, a laugh, a pause) | By the second of sound: about $0.002 for 10 seconds through 31 Dec 2026, about $0.0045 from 1 Jan 2027 |
| **Gemini 3.8 Flash-Lite TTS** | The same way of working, cheaper | About a third less than Flash |

- Sounds marked in a line are read only by the two Gemini 3.8 models. Every other voice, the server's own model included, is given the line's plain words. Marking is described in "Google's Gemini 3.8 voices" in [Sound](06-sound.md#googles-gemini-3-8-voices).
- A Gemini 3.8 model can be used only on a server that offers it. The DirectorsChair server has offered both since 30 December 2026. On a server that does not, a line sent to it is refused: "AI request failed: The server cannot speak with Gemini 3.8 Flash TTS yet. Choose Server default as the model for Dialogue Voices in Settings › AI Services, or try again once the server has been updated." The picker shows both models whether or not the server has them.
- A line for a Gemini 3.8 model is estimated at ten characters a second and never shown as less than "about $0.01".
- **Custom…** is offered here as on the other rows. Only the two names above are known to work.

**What it saves:** the model for that task and service, in the app's preferences on this Mac.

> **For agents:** no tool does this, except for Dialogue Voices on Google: `sound_voice_engine_set` (MCP) with `model` = `default`, `gemini-3.8-flash-tts` or `gemini-3.8-flash-lite-tts`, and `sound_voice_engine` reports the choice as `googleModel`. A person must do the rest in the app.

## Which engine voices a line

Dialogue is voiced by one service at a time, the one chosen for the task **Dialogue Voices**. The choice is an app setting, for every project.

**Where it is chosen:** **Settings › AI Services › TASKS**, the task **Dialogue Voices**: Google Gemini, ElevenLabs or On this Mac. With Google Gemini, the **Model** line under it chooses which of Google's voice models speaks: **Server default**, **Gemini 3.8 Flash TTS** or **Gemini 3.8 Flash-Lite TTS**. The same two choices are in the **Change** menu of the Sound section.

**To switch on Gemini 3.8:** choose **Google Gemini** for **Dialogue Voices**, then **Model › Gemini 3.8 Flash TTS**. Or, in Sound, **Change › Dialogue voices › Google Gemini**, then **Change › Google's voice model › Gemini 3.8 Flash TTS**.

**Where it is shown:** in the Sound section, in three places. A line under the tabs, starting "Dialogue voices:", names the engine in use for the film. A line's side panel says who made the take it plays and, apart from that, who would make a new one. Each voiced line on the Score carries a short mark such as "Gemini 3.8", "svara" or "File". A take made before the app kept this reads "Not recorded": the app never works out a take's maker from these settings. The details are in [Sound](06-sound.md#which-engine-voices-a-line).

**What it saves:** the two choices are app settings on this Mac. Who made each take is kept in the project folder, beside the take.

## See what this Mac can run

The **ON THIS MAC** card lists the six engines that work without the server, whether each is ready, and which tasks use it.

**Where:** **Settings › AI Services › ON THIS MAC**.

The card starts with a line about this Mac, for example "Apple M3 Max · 36 GB memory · 179 GB free", and "Everything here is free and stays on this Mac". On an Intel Mac it adds "The built-in models need a Mac with Apple silicon."

| Engine | What it does | Download | Serves |
|---|---|---|---|
| **Built-in text model** | Writes text and answers questions | 1.0, 1.9 or 4.4 GB, by size chosen | Text Generation, the Assistant's chat on this Mac, the Overview's insights |
| **Built-in picture model** | Draws sketch and comic frames, edits pictures and uses references | 4.62 GB | Image Generation set to **On-device**, and any project whose own look is **Sketch** or **Comic** |
| **Your ComfyUI** | Makes pictures with the models and workflows you installed yourself | None; the app downloads nothing | Image Generation set to **ComfyUI**, and any project whose own look is **Realistic** |
| **Dialogue voices** | Speaks dialogue in each character's voice, with the line's emotion | 3.08 GB, 3.10 GB and 3.61 GB, one per model | Dialogue Voices set to **On this Mac** |
| **Voice changer** | Changes a take that is already voiced into the voice of a recording, keeping its words and timing | 2.82 GB, which takes 3.71 GB on disk; or none, if you choose a Seed-VC you installed yourself | **Sound › Cast**, under **Takes in this voice**, and agents. No task in the list above is set to it |
| **System voice** | Reads the Assistant's replies aloud | None; it is part of macOS | Voice Replies set to **On-device (free)** |

Each engine's row shows:

- A state: **Ready**, **Not downloaded · <size>**, **Downloading NN%**, **Not available on this Mac** or **Checking…**. Your ComfyUI shows **Not set up**, **Running**, **Ready · starts when needed** or **Not running**. The voice changer shows **Not downloaded · 2.82 GB**, **Downloading NN%**, **Download stopped**, **Download failed**, **Not set up**, **Folder incomplete**, **Ready · starts when needed**, **Running** or **Changing a take**.
- **Used for:** and the tasks now set to this engine, or **Not used by any task**. The voice changer's row reads "Used from Sound › Cast, and by agents".
- A button that opens its details: **Set Up**, **Settings**, **Details** or **Why**. **Hide** closes them. The system voice has no button.
- A progress bar while a download runs.

Rules that apply to every download:

- A download never starts on its own. You click a button that reads **Download <size> — runs on this Mac, free**.
- When free space is less than the download plus one fifth, the card warns "This Mac has <free> free, which may not be enough."
- The picture model and the voice models refuse to start downloading unless the download's size plus 2 GB is free.
- An engine counts as ready only when its download has finished completely. A request made before that is refused with a message that names this Settings page.

> **For agents:** `sound_voice_engine` (MCP) reports the dialogue voice models, whether each is downloaded, its size and which is preferred. It reads nothing from the project and is not refused for lack of one, but the app's MCP server runs only while a saved project is open, so an outside agent can call it only then. No tool reports or downloads the text model or the picture model.

## Built-in text model

A downloaded language model that writes text and answers questions with no server. It is Qwen 2.5, run with Apple's MLX, in one of three sizes. One model serves Text Generation, the Assistant's chat on this Mac and the insights on a project's Overview.

**Where:** **Settings › AI Services › ON THIS MAC › Built-in text model › Set Up** (or **Settings** once it is ready). The same **Model** picker appears on the Text Generation row and the Assistant row when they are set to this Mac.

| Size (name on screen) | Download | Note on screen |
|---|---|---|
| **Qwen 2.5 3B (balanced)** (the default) | 1.9 GB | "The default — good quality, comfortable on 8GB Macs" |
| **Qwen 2.5 1.5B (fast)** | 1.0 GB | "Snappiest, lighter answers" |
| **Qwen 2.5 7B (best quality)** | 4.4 GB | "Needs a 16GB+ Mac" |

To download it:

1. Open the engine's details.
2. Choose a size. A green dot marks a size that is already on this Mac.
3. Click **Download <size> — runs on this Mac, free**. The button downloads the size that is selected.
4. When the state reads **Ready**, set Text Generation to **On this Mac** in the **TASKS** card.

A project's Overview also offers the download, beside its insights.

| Good at | Weak at |
|---|---|
| Short written text, insights and conversation, free, private and offline | Carrying out project actions: as the Assistant's chat it can only talk (see [The Assistant](10-assistant.md)) |
| Running on a Mac with 8 GB of memory (the two smaller sizes) | Writing line emotions from a scene: it gives every line the same sentence, so the app never uses it for that job |
| Coming back fast: it leaves memory when idle and reloads in a second or two | Reading pictures: a picture sent with a text request is dropped, so it cannot read a receipt or a reference picture |
| | Long conversations: as the Assistant's chat it reads only the last 12,000 characters |

Larger sizes write better and need more memory. The model needs a Mac with Apple silicon.

**To remove it:** Settings has no remove button for the text model. Quit DirectorsChair and delete the folder `~/Library/Application Support/DirectorsChair/InsightModels` in Finder; the engine then shows **Not downloaded**. A size you downloaded earlier stays on disk when you choose another size, so this folder can hold all three.

**What it saves:** the chosen size, in the app's preferences on this Mac. The model's files are in the folder above.

**Cost and plan:** free on every plan. Text written on this Mac is not counted in the usage figures.

> **For agents:** no tool downloads, chooses or removes the text model; a person must do it in the app.

## Built-in picture model

A downloaded picture model that draws on this Mac in a storyboard look. It is FLUX.2 klein 4B, run with MLX: "4B open image model (Apache-2.0) — draws, edits and composes from references on this Mac". There is one model and no size to choose.

**Where:** **Settings › AI Services › ON THIS MAC › Built-in picture model › Set Up**.

To download it:

1. Open the engine's details.
2. Click **Download 4.62 GB — runs on this Mac, free**. The download is refused unless about 6.6 GB is free (the download plus 2 GB).
3. When the state reads **Ready**, set Image Generation to **On this Mac** and choose **On-device** in the **TASKS** card.
4. Choose the **Look**, in the engine's details or on the Image Generation row.

| Look | What it draws |
|---|---|
| **Sketch** (the default) | "Pencil & ink linework on white paper — the classic storyboard look" |
| **Comic** | "Bold inks, flat printed colour and halftone — costume and character ideas in colour" |

The look chosen here is the app's: it applies to every picture this model draws, in every project that has not been given a look of its own. A project can keep its own look in **Project Settings › Cinematography › GENERATED PREVIEWS**: **Same as the app**, **Sketch**, **Comic** or **Realistic** (see "Set the look of pictures drawn on this Mac" in [Getting started](01-getting-started.md#set-the-look-of-pictures-drawn-on-this-mac)). While that project is open, its look is the one drawn, and the look also decides who draws: a project set to **Sketch** or **Comic** is drawn by this model even when Image Generation is set to an online service or to ComfyUI, and a project set to **Realistic** is drawn by your ComfyUI even when Image Generation is set to **On-device**. A picture already made keeps the look it was made in.

| Good at | Weak at |
|---|---|
| Storyboard frames, free and offline | Any look other than Sketch or Comic. For those, use an online service or your ComfyUI; a project asks for ComfyUI by taking the **Realistic** look |
| Editing a picture you already have, the whole of it or a marked part | Large pictures. It draws small and resamples to the size asked for (see below) |
| Keeping people and places consistent: it takes up to four reference pictures | More than four references. The rest are left out |
| Empty places and props: a location or prop drawing in which a figure is found is redrawn, up to three attempts | Batches: it draws one picture at a time |

How it uses reference pictures: at most four per request, in the order location, characters, props, costumes, then anything else (a continuity shot, a location's named angle). For a shot whose description names characters, only those characters' pictures are sent. Costume sheets are left out when a shot or a scene is drawn. A prop's picture is left out when three or more other pictures are going. The full rule, and what was measured with the real model, is in [Shots and storyboard](05-shots-and-storyboard.md#which-reference-pictures-are-sent).

Picture sizes when no exact size is asked for:

| Shape | Size drawn |
|---|---|
| 16:9 | 768×432 |
| 9:16 | 432×768 |
| 1:1 | 640×640 |
| 4:3 | 704×528 |
| 3:4 | 528×704 |

When a screen asks for an exact size, the model draws the same shape at an area this Mac's memory allows and resamples the result: up to the area of 1024×1024 on a Mac with 30 GB of memory or more, 832×832 with 20 GB or more, otherwise 640×640.

Messages you may see: "The local image model isn't downloaded yet — get it in Settings → AI Services (<size>, runs on this Mac, free)." and "Not enough disk space: needs <n> free, this Mac has <m>."

**To remove it:** Settings has no remove button for the picture model. Quit DirectorsChair and delete the folder `~/Library/Application Support/DirectorsChair/ImageModels` in Finder.

**What it saves:** the app's look, in the app's preferences on this Mac. A project's own look is saved in the project. The model's files are in the folder above.

**Cost and plan:** free on every plan and not counted in the usage figures.

> **For agents:** no tool downloads or removes the picture model or sets the app's look; a person must do it in the app. A project's own look is its `picture_look` key: `project_put` (MCP) with `kind: "project"` and `value: {"picture_look": "comic"}` (or `"sketch"`, `"realistic"`, or `null` to follow the app) sets it at once and spends nothing. `sketch` and `comic` also make this engine the picture service of the open project, whatever Settings says; `realistic` makes it the person's ComfyUI. `picture_generate` (MCP) can ask for this engine by name with `service` = `device`; it makes a loose picture in the edit's sources and does not attach it to a shot, character or location. See [Agents and MCP](11-agents-and-mcp.md).

## Your ComfyUI

If you already run ComfyUI on this Mac, DirectorsChair can send its picture requests to it and use the models and workflows you installed. "Pictures are made on this Mac, free, and nothing is sent anywhere." The app downloads nothing and does not install ComfyUI for you.

**Where:** **Settings › AI Services › ON THIS MAC › Your ComfyUI › Set Up**.

1. Beside **ComfyUI folder**, click **Choose…** and pick the folder that holds ComfyUI (the one with `main.py` and `models`).
2. Beside **Workflows folder**, click **Choose…** and pick the folder that holds your workflows, saved from ComfyUI with Export (API).
3. Under **New pictures**, pick the workflow that draws a picture from text. Under **Edits and reference pictures**, pick the workflow that changes an existing picture.
4. Click **Check** to see whether ComfyUI is running, or **Start** to start it from here.
5. In the **TASKS** card, set Image Generation to **On this Mac** and choose **ComfyUI**.

**One project can ask for it by its look.** Step 5 sends to ComfyUI the pictures of every project that has no look of its own. To send only one project's, leave the **TASKS** card as it is and give that project the **Realistic** look in **Project Settings › Cinematography › GENERATED PREVIEWS**. Its pictures are then drawn by your ComfyUI, with the workflows chosen here, whatever the Image Generation row says. Photographs take minutes a picture. The **Realistic** button can be chosen only when a workflows folder is chosen and one of its workflows can draw a new picture. With no workflow picked under **New pictures**, the app takes a FLUX 2 workflow first, then a FLUX 3 one, then the rest. See "Set the look of pictures drawn on this Mac" in [Getting started](01-getting-started.md#set-the-look-of-pictures-drawn-on-this-mac).

The engine becomes usable once both folders are chosen and at least one usable workflow is found. This step is fiddly because the workflows must be in ComfyUI's API format, and every model file a workflow names must be present in the ComfyUI folder.

| Setting | Values |
|---|---|
| **ComfyUI folder** | The folder to start ComfyUI from |
| **Workflows folder** | The folder of API-format workflow files |
| **New pictures** | One of your text-to-picture workflows, shown as "<workflow title> · <model name>" |
| **Edits and reference pictures** | One of your editing workflows |
| **New picture size** | **Draft** (about 0.6 megapixels, faster) or **Full** (about 1 megapixel) |
| **Send reference pictures (characters, places) through the editing workflow** | On or off |
| **Start ComfyUI when a picture is asked for and it is not running** | On or off |
| **Unload the models after each picture (frees memory; the next picture starts slower)** | On or off |
| **Address** | Where ComfyUI listens; `http://127.0.0.1:8188` unless you change it |
| **Start options** | Extra words for the start command, for example `--reserve-vram 8`. On a Mac with less than 64 GB of memory the app suggests that value |

Buttons: **Start**, **Stop**, **Open in Browser**, **Check**. **Workflows not used (N)** lists the workflow files that were found and are not used, with a note on each.

| Good at | Weak at |
|---|---|
| Any look your own models can make, free and on this Mac | Set-up: you install, update and repair ComfyUI yourself |
| Using models you already have, without a second download | Workflows that are not in API format, are larger than 5 MB, or name a model file that is missing: these are skipped |
| | Reference pictures: it uses only as many as your editing workflow has places for |

**What the app writes into your workflow.** Each run fills in the prompt, a new seed, the size and the pictures, and leaves every other setting as you saved it.

- **A workflow that joins a fixed line to the prompt** (a second text box wired into the same text as the prompt, as editing workflows often have) is treated two ways. When the app **edits a picture**, the fixed line is sent as you wrote it. When the app **makes a new picture** through that workflow, only the sentences of the line that describe the look are sent; the sentences that tell the model what to keep ("Keep the person's identity, face, pose, composition and everything not mentioned exactly the same") are left out, because a new picture has nothing to keep. Sent with a new picture, such a sentence makes the model draw a person where none was asked for.
- **A place and a prop are asked for with nobody in them.** The app adds "there are no people anywhere in the picture" to a location's picture, its times of day and its camera angles, and "no people and no hands" to a prop's. For these, words about skin and faces in your fixed line are left out too.
- **A person's turned views are asked for by what the camera sees.** For a three-quarter view, a profile or a back view of a character, the app puts the view first and again last, in plain words: "Side view of the head and shoulders, in profile: the head is turned a full 90 degrees to face the left edge of the frame, so the camera sees one ear, one eye, and the outline of the forehead, nose and chin", and at the end "not a front view". Left and right mean the edges of the picture. Asked only for "the same person, exact left profile" with the front portrait attached, FLUX.2 klein drew the front portrait again (seen 29 Dec 2026).
- A shot is drawn with people unless the pictures sent with it are only of a place and props.

**What it saves:** the folders, workflows and switches, in the app's preferences on this Mac.

**Cost and plan:** free on every plan.

> **For agents:** no tool sets up ComfyUI; a person must do it in the app. `picture_generate` (MCP) can ask for it with `service` = `comfyui`. `project_put` (MCP) with `kind: "project"` and `value: {"picture_look": "realistic"}` makes it the picture service of the open project: `project_shot_pictures`, `project_reference_pictures` and `picture_generate` with `service` = `default` then draw through ComfyUI, on this Mac and free, but minutes a picture. Where no ComfyUI workflows folder is chosen the look is stored and the project goes on using the service chosen in Settings.

## Dialogue voices on this Mac

Downloaded voice models that speak dialogue with no server and no cost per line. There are three downloads. Two of them speak any line. The third, Qwen3-TTS Voice Copy, speaks only the lines of a character who has a chosen voice.

**Where:** **Settings › AI Services › ON THIS MAC › Dialogue voices › Set Up**.

| Model | Download | What it does | Speaks |
|---|---|---|---|
| **Qwen3-TTS Voice Design** | 3.08 GB | "Builds each character's voice from their description and speaks the line with its emotion, given in plain words." | English, Chinese, Japanese, Korean, German, French, Russian, Portuguese, Spanish, Italian |
| **Qwen3-TTS Voice Copy** | 3.10 GB | "Keeps each character's chosen voice the same on every line, by copying a take you have approved." It is used only for a character whose voice you have chosen or whose voice is a recording of an actor: see "Choose a voice for a character" and "Use a recording of an actor as the voice" in [Story Design](04-story-design.md#choose-a-voice-for-a-character) | The same ten languages |
| **svara-TTS** | 3.61 GB (3.53 GB plus a 0.08 GB sound decoder) | "Indian languages, with a man's and a woman's voice in each. Emotion is one of happy, sad, angry or afraid." | Malayalam, Hindi, Tamil, Telugu, Kannada, Bengali, Marathi, Gujarati, Punjabi and ten more, with Indian English |

To download and use a voice model:

1. Open the engine's details.
2. On the model's row, click **Download**. A progress bar and **Stop** appear. **Stop** keeps what has arrived, so starting again carries on from there. The download is refused unless its size plus 2 GB is free.
3. If you download both speaking models, click **Prefer** on the one that should speak lines either could. Its button then reads **Preferred**. Qwen3-TTS Voice Copy cannot be preferred.
4. In the **TASKS** card, set Dialogue Voices to **On this Mac**.

**To remove one:** click **Remove** on its row. "Delete this model's files from this Mac. It can be downloaded again." Takes already made with it are kept.

Which model speaks a line:

1. A line written mostly in an Indian script always goes to svara-TTS, also when its character has a chosen voice. Devanagari is read as Hindi. If svara-TTS is not downloaded the line is refused: "This line is in <language>. Download svara-TTS in Settings › AI Services to voice it on this Mac."
2. Any other line of a character who has a chosen voice goes to Qwen3-TTS Voice Copy, when that model is downloaded, whichever model is preferred. It copies the chosen take and is told the line's emotion.
3. Any other line goes to the preferred model if it is downloaded, otherwise to whichever speaking model is.
4. With no speaking model downloaded: "No voice model is downloaded yet. Download one in Settings › AI Services, under On this Mac."

Without a chosen voice, Qwen3-TTS Voice Design builds a character's voice afresh from the description on every line, so one character can sound like different people from line to line. Choosing a voice stops that: three voices are made from the description, you pick one, and every later line copies it. Qwen3-TTS Voice Design makes the three voices, so both Qwen3-TTS downloads are needed.

| | Qwen3-TTS Voice Design | svara-TTS |
|---|---|---|
| Good at | Giving each character a voice of their own, built from the character: age in years, man or woman, and the Voice page's tone, personality, pace, accent and style notes | Lines in Indian languages and Indian English |
| | Following the line's emotion in plain words | |
| | Making the voices you choose a character's voice from | |
| Weak at | Lines in an Indian script: it never speaks them. Keeping one character the same person from line to line: each line starts from the same seed, and the voice still differs. Choose a voice for the character and download Qwen3-TTS Voice Copy | Variety: one man's voice and one woman's voice per language, so two men speaking the same language sound alike |
| | | Emotion: at most one of happy, sad, angry or afraid, picked from the words of the line's emotion |
| | | The Voice page: age, tone, personality, pace, accent and style cannot reach it |

Things to know before voicing on this Mac:

- **Set each character's gender.** The models need "male" or "female". When it is neither, a warning says a man's or woman's voice was "guessed from the online voice", or that "the model chooses the voice itself (svara-TTS uses the woman's). Set it on the character's Voice page."
- **Quiet takes are lifted.** A take quieter than −26 dB on average is raised to that level and no further, so a whispered line stays the quiet one but can be heard.
- **Silent ends are cut.** The silence the models put before the first word and after the last is cut off before the take is saved, leaving 50 ms at each end, so a line lasts as long as its speech. The words and the pauses between them are not touched. See `03-timing.md`, "A voice take sets a line's length".
- **One line at a time.** Lines are voiced one after another, and only one voice model is kept in memory at a time.
- **Some buttons still ask for a plan.** Voicing on this Mac is free, but the batch voicing buttons need the Creator plan all the same: see [Sound](06-sound.md).

**What it saves:** the preferred model and the Dialogue Voices choice, in the app's preferences on this Mac. The models' files are in `~/Library/Application Support/DirectorsChair/VoiceModels`.

**Cost and plan:** free and not counted in the usage figures; nothing is sent to a server. Writing a line's emotion from its scene is a separate, online text request: see [Which jobs still go online when everything is set to this Mac](#which-jobs-still-go-online-when-everything-is-set-to-this-mac).

> **For agents:** four MCP tools manage this engine, all app-wide and none spending money. They read nothing from the project, but an outside agent can reach them only while a saved project is open in the app, because the MCP server runs only then. `sound_voice_engine` reads the service and the models. `sound_voice_engine_set` takes `service` (`google`, `elevenlabs`, `device`), `preferred` (`qwen`, `svara`) and `model` (Google's online voice model; it has nothing to do with the models on this Mac). `sound_voice_model_download` takes `model` (`qwen`, `svara`, `copy`), returns when the download has finished (minutes) and needs the size plus 2 GB free. `sound_voice_model_remove` takes the same `model`. `sound_voice_set` (MCP) sets the character's `gender` and `years` that these models build the voice from. `sound_voice_candidates`, `sound_voice_choose` and `sound_voice_release` (MCP) make, choose and let go of a character's chosen voice; they change the project, and the copying needs `copy` downloaded. The in-app Assistant has no tool for any of this.

## Voice changer (Seed-VC)

A voice changer does not read text. It takes a take that is already voiced, by any model or service, and gives it back in the voice of a recording: the same words and timing, in any language. The app uses Seed-VC for this, a separate program. The app can download it for you, or run a copy you installed yourself.

**Where:** **Settings › AI Services › ON THIS MAC › Voice changer › Set Up**. You use it in **Sound › Cast** for all of a character's takes, or in a line's side panel in Sound, under **VOICE CHANGER**, for one take: see "Change takes into a recorded voice" in [Sound](06-sound.md#change-takes-into-a-recorded-voice).

### Download Seed-VC

Before you start: a Mac with Apple silicon, a network connection, and 4.75 GB of free disk space.

1. Open the row's details with **Set Up**.
2. Read what it costs: "2.82 GB comes over the network and it takes 3.71 GB on this Mac (4.75 GB free while it works)."
3. Press **Download Seed-VC · 2.82 GB**.
4. Wait. The details show "Step N of 5", what is being done and how far it is. The row's state reads **Downloading NN%**. You can close Settings and go on working: the download runs in the app.
5. When it has finished, the app's own folder stands beside **Seed-VC folder**, the row's state reads **Ready · starts when needed**, and the details read "Downloaded by Directors Chair: 3.71 GB on this Mac."

The download does five things, in this order. The times are from one real download on 30 December 2026, on an M3 Max with a connection of about 45 MB a second (about 400 megabits):

| Step | What it does | Where the files come from | Size fetched | Time |
|---|---|---|---|---|
| 1 | Fetches the installer, a single program named `uv`, version 0.13.13 | `github.com`, the releases of `astral-sh/uv` | 14.8 MB | 1 s |
| 2 | Fetches Seed-VC's program at one fixed version (commit `51383ef`), checks every one of its 112 files and that there is no other, and applies two corrections for Apple silicon | `github.com`, the repository `Plachtaa/seed-vc` | 49 MB | 4 s |
| 3 | Sets up a Python of Seed-VC's own (3.10.22) and installs 100 packages at fixed versions, PyTorch 2.6.0 among them | `releases.astral.sh` for the Python; `pypi.org` and `files.pythonhosted.org` for the packages | about 270 MB | 46 s |
| 4 | Downloads the weights of Seed-VC's 44.1 kHz model, nine files from five repositories, and checks each | `huggingface.co` and its file servers: `Plachta/Seed-VC`, `lj1995/VoiceConversionWebUI`, `funasr/campplus`, `nvidia/bigvgan_v2_44khz_128band_512x`, `openai/whisper-small` | 2.49 GB | 55 s |
| 5 | Starts the program once and changes a two-second test take, spoken by this Mac's own voice, into the voice of a second sentence. Then makes the folder the one the voice changer runs from | Nothing is fetched | — | 61 s |

The whole download took 2 minutes 52 seconds. Steps 1 to 4 depend on your connection; step 5 does not. On a slower connection expect the 2.82 GB to take longer in step with its size: by arithmetic, not by measurement, about 8 minutes of fetching at 50 megabits a second and about 40 minutes at 10.

What is checked before it is used:

- The installer, every file of Seed-VC's program, each of the two corrected files and each of the nine weight files are compared with SHA-256 checksums that ship with the app. A file that differs is not used, and the download stops with a message that names it.
- Each of the 100 packages is installed only if it matches a checksum in the list that ships with the app.
- The Python is fetched by the installer, which checks it against its own list. The app has no checksum of its own for it.
- A correction that does not fit stops the download. Seed-VC is never left where it could run without its corrections.

Controls while and after it runs:

| Button | When it is shown | What it does |
|---|---|---|
| **Download Seed-VC · 2.82 GB** | Nothing is downloaded yet | Starts the download |
| **Stop** | While it runs | Stops it. What is finished is kept |
| **Carry On** | After **Stop**, or after the app was quit during a download | Carries on from the step it had reached. Finished steps and finished weight files are not fetched again |
| **Try Again** | After a failure | The same as **Carry On** |
| **Use It** | The download is finished but another folder is in use | Makes the downloaded copy the folder the voice changer runs from |
| **Remove** | Once anything of it is on this Mac | Asks first, then deletes what the download put on this Mac. A folder you chose yourself is never touched, and takes that were already changed are kept |

| The details say | Meaning and what to do |
|---|---|
| "Directors Chair can download Seed-VC and set it up for you. 2.82 GB comes over the network and it takes 3.71 GB on this Mac (4.75 GB free while it works). …" | Nothing is downloaded yet. With a folder of your own already chosen, the sentence starts "Directors Chair can also download its own copy of Seed-VC, which then becomes the folder in use." |
| "Step 4 of 5 · Downloading its weights · 1.02 GB of 2.49 GB" | It is running |
| "The download was stopped at NN%. What has arrived is kept, and carrying on starts from there." | You pressed **Stop**, or the app was quit. Press **Carry On** |
| "There is not enough free space for the voice changer: it needs <size> free and this Mac has <size>. Nothing was downloaded." | Free the space; the details notice within about ten seconds. The app asks for what is still to arrive plus 1 GB |
| "The voice changer needs a Mac with Apple silicon. Seed-VC's packages are not made for Intel Macs." | It cannot be downloaded on this Mac |
| "<folder> holds a Seed-VC that Directors Chair did not download, so nothing is downloaded over it and it is never removed. It can be used as the Seed-VC folder; move it away to download a new copy." | A Seed-VC that you set up yourself is in the place the download would go. The app neither writes over it nor removes it. Use it with **Choose…**, or move it somewhere else and download |
| "The download stopped at NN%. Fetching … did not finish: <reason> Check the connection and download again; what is finished is kept." | The network failed in step 1 or 2. Press **Try Again** |
| "… The installer that arrived is not the one this version of Directors Chair expects (its checksum differs), so it was not used. …" | The file at its source is not the one the app was made for. Press **Try Again**; if it repeats, the source has changed and this version of the app cannot download it |
| "… The Seed-VC program that arrived is not the version this copy of Directors Chair was made for (<files> differ), so nothing of it was installed. …" | The same, for Seed-VC's program |
| "… The Seed-VC program that arrived holds files that are not part of the version this copy of Directors Chair was made for (<files>), so nothing of it was installed. …" | The same: the program is used only when it holds its 112 files and nothing else |
| "… Seed-VC's program could not be made ready for this Mac: A correction for this Mac no longer fits <file>. Nothing was installed." | A correction did not fit. Nothing was installed; report it |
| "… Seed-VC's own Python could not be set up. It said: …" or "… Seed-VC's packages could not be installed. It said: …" | Step 3 failed; the installer's own last lines follow. Usually the network. Press **Try Again** |
| "… The weights did not finish downloading. <reason> Check the connection and download again; what has arrived is kept." | The network failed in step 4. Press **Try Again** |
| "… <file> is not the file this copy of Directors Chair was made for (its checksum differs), so the voice changer was not set up with it. …" | A weight file has changed at its source, or arrived damaged. Press **Remove**, then download again |
| "… Seed-VC is downloaded, but its test take failed: <reason> Download again to repeat the test." | Everything arrived but the program could not change the test take. Press **Try Again**: only the test is repeated |
| "Downloaded by Directors Chair: 3.71 GB on this Mac. Removing it gives that back; it can be downloaded again." | It is finished and in use |
| "Directors Chair's own copy of Seed-VC is downloaded (3.71 GB), but another folder is in use." | Press **Use It** to switch to it, or leave it |

**What it saves:** everything goes into `~/Library/Application Support/DirectorsChair/VoiceChanger` on this Mac, 3.71 GB in all: `seed-vc` (Seed-VC's program, its Python environment `.venv` with 1.03 GB of packages, and `checkpoints` with 2.52 GB of weights), `python` (73 MB), `tools` (the installer, 29 MB) and `download.log`, which lists each step with the time it took and, for a step that failed, why. Nothing is written into a project.

**The licence.** Seed-VC is free software under the GNU General Public License, version 3. The app does not contain it: the download fetches it from its authors' public repository onto your Mac, and the app then starts it as a separate program. The two corrections are small patch files that ship with the app under the same licence; Seed-VC's `LICENSE` file and the corrected files are in the downloaded `seed-vc` folder for you to read. The weights belong to their publishers and come under each repository's own terms: read them at the five repositories named above before you use the results commercially.

### Use a Seed-VC you installed yourself

Before you start: Seed-VC must already work in a folder on this Mac. The folder holds Seed-VC's program (`inference.py`), its own Python environment (`.venv`) and its weights (`checkpoints`). Seed-VC fetches its weights the first time its own `inference.py` is run with the 44.1 kHz settings.

1. Open the row's details with **Set Up**.
2. Beside **Seed-VC folder**, press **Choose…** and choose the folder.
3. Read the line under it. A working folder reads "Ready. Its program starts with the first take, which takes about 15 seconds longer." and the row's state becomes **Ready · starts when needed**.

| The details say | Meaning |
|---|---|
| "Download Seed-VC below, or choose a folder where it already works: its program (inference.py), its own Python environment (.venv) and its weights (checkpoints)." | No folder is chosen |
| "<folder> is not a working Seed-VC folder. It lacks …" | Something the program needs is not in the folder. The message names each missing part |
| "The voice changer's folder is gone: there is no folder at <path>. Choose it again in Settings › AI Services." | The folder was moved or deleted |
| "Ready. Its program is started and holds its models in memory; it stops by itself after a few idle minutes." | A take was changed in the last five minutes |
| "Changing a take now." | A take is being changed |
| "The last attempt failed: …" | The program's own message follows |

Other controls: **Change…** names another folder. **Forget** makes the app forget the folder; nothing in the folder is removed. **Stop Its Program**, shown while the program is started, frees 4 to 7 GB of memory; the program starts again with the next take.

### How it runs

- The app starts the folder's own Python as a separate program and passes it one take at a time. Seed-VC is under the GPL-3.0 licence; the app starts it and does not contain it.
- The program starts with the first take and stops by itself five minutes after the last one. It also stops when you quit the app.
- A copy the app downloaded is run with the network switched off for it: it is complete, so it fetches nothing and sends nothing. A folder you chose yourself is run as Seed-VC runs by itself, which can fetch a missing weight file.
- A dialogue voice model that is in memory is let go before the program starts, and the program is stopped before a dialogue voice model loads, unless it is changing a take at that moment. The two do not hold memory together.
- Speed: about 4 times a take's length plus about 6 seconds for each take on an M3 Max with 36 GB of memory (a 3-second line takes about 20 seconds), and about 15 seconds more when the program starts.
- Memory: the program holds 4 to 7 GB while it is started.

**What it saves:** the folder's path, in the app's preferences on this Mac. It applies to every project.

**Cost and plan:** free on every plan and not counted in the usage figures. The download uses the network; after it, nothing leaves this Mac.

Use a voice only when you have the right to: your own, or one whose owner has agreed.

Known limits of the download:

- **Apple silicon only.** PyTorch 2.6.0 has no build for Intel Macs.
- **The files come from their public sources, not from the DirectorsChair server.** GitHub, the Python package index and Hugging Face must all be reachable. If a source removes a file, the download fails at that step and says so; if a source changes one, the checksum stops it.
- **Quitting the app stops the download.** It does not carry on by itself at the next launch: press **Carry On**.
- **A weight file that was part-way through when the download stopped may be fetched again from its start.** Finished files are kept.
- **Two of the 100 packages are built on this Mac** (`argbind` and `randomname`, both small and written in Python only). The tools that build them are fetched at their current versions and have no checksum in the app.
- **It has been run on one Mac and one connection:** an M3 Max with macOS 15.0, twice on 30 December 2026. It has not been tried behind a proxy, on a metered connection or on another Mac.
- **It does not update.** This version of the app always fetches the same versions of everything.
- **The test take proves the program runs, not how it sounds.** Nobody listens to it; it is deleted when the download ends.

> **For agents:** `sound_voice_changer` (MCP) reads the state, the folder, what the folder lacks (`lacks`), the download (`download`: its `state`, `percent`, `step`, `detail`, `error`) and, with a project open, each character's takes. `sound_voice_changer_download` starts the download and answers at once; read `sound_voice_changer` until `download.state` is `done`. Its `action` also takes `cancel` and `remove`. `sound_voice_changer_set` with `folder` names a folder that is already on this Mac (it is refused, with what is lacking, when the folder cannot run), and with `stop: true` stops the program. All three are app-wide, and an outside agent can reach them only while a saved project is open in the app.

## System voice

The voice built into macOS can read the Assistant's replies aloud. It needs no download from DirectorsChair and no network.

**Where:** **Settings › AI Services › TASKS › Voice Replies**: choose **On this Mac**.

- The voice used is the best one installed for your language: Premium, then Enhanced, then the standard one.
- When only the compact voice is installed, the Assistant's chat offers **Get a natural voice — free download**, which opens macOS System Settings at Spoken Content. Download a Premium voice there and start voice mode again.
- With Voice Replies set to **Gemini (~1¢/reply)**, the system voice still takes over when you are offline or the online request fails.
- A spoken reply stops at the end of a sentence after about 1,000 characters and ends with "The rest is in the chat."

**Cost and plan:** free.

> **For agents:** no tool does this; a person must do it in the app.

## Check which online services are available

The **ONLINE** card shows whether the DirectorsChair server can be reached and which services it offers right now.

**Where:** **Settings › AI Services › ONLINE**.

1. Open the page. The app asks the server once, and the card reads "Checking which services the server offers…".
2. Read the result: "Server reached at <time>", or "The server could not be reached. Tasks set to this Mac still work; your choices are saved."
3. Look at the seven services: Google, Anthropic, DeepSeek, OpenAI, Stability AI, ElevenLabs, Google Veo. A green dot means "<name> is offered by the server"; a grey dot means "<name> is not enabled on the server".
4. Click **Refresh** to ask again.

What a green dot means elsewhere on the page: for an online service, the server reported it as enabled; for an engine on this Mac, the engine is ready. Before the server's first answer, online services are treated as usable.

| Setting on this card | Values | Does it work |
|---|---|---|
| **Server address** | Text | No: see [Known limits](#known-limits) |
| **Connection timeout** | 30 to 300 seconds | No: see [Known limits](#known-limits) |
| **Show cost estimates before online requests** | On (the default) or off | Yes, for two jobs only: timeline **Analyze** and the Storyteller's narration. When the estimate is above $0.05 the app asks before it starts. The first Storyteller narration in a project always asks |
| **Monthly budget alert** | $0 (Off) to $100 | No: see [Known limits](#known-limits) |

Online requests go to `https://directorschair.app/ai` and carry your signed-in account. You must be signed in to use an online service.

The card does not say which voice models the server offers. The app learns that from the same answer and uses it when a line is sent to a Gemini 3.8 model: see [Known limits](#known-limits).

> **For agents:** no tool reports the server's services; a person must look at this card.

## Review picture prompts and set the temperature

The **PICTURES AND TEXT** card holds one switch for pictures and one slider for the Assistant.

**Where:** **Settings › AI Services › PICTURES AND TEXT**.

| Setting | What it does | Values |
|---|---|---|
| **Review each picture prompt before it is sent** | "Shows exactly what will be sent for every generated picture, local or online, and lets you change or cancel it." It applies to every picture request in the app, including one started by the Assistant or by an outside agent: the request waits until you answer | Off (the default) or on |
| **Temperature (creativity)** | How freely the Assistant words its replies. Only the Assistant reads it; other AI jobs use their own fixed values | 0.00 to 1.00; 0.70 unless you change it |
| **Longest assistant reply** | Nothing: see [Known limits](#known-limits) | 500 to 8,000 tokens |
| **Longest script import reply** | Nothing: see [Known limits](#known-limits) | 1,000 to 65,000 tokens |

Turn the review on when you want to see what the built-in picture model is really given: the prompt stored beside a picture is the online wording even when the picture was drawn on this Mac from different words.

**What it saves:** both values, in the app's preferences on this Mac.

> **For agents:** no tool changes these. If **Review each picture prompt before it is sent** is on, a picture tool (`picture_generate` over MCP, or any of the Assistant's picture tools) does not finish until a person approves or cancels the prompt on screen.

## Which jobs still go online when everything is set to this Mac

**Use this Mac where it can** moves four tasks. The jobs below use the network regardless, because they are fixed to one online service, have no engine on this Mac, or are left alone by that button. Each one needs you to be signed in and spends from your plan's allowance unless the table says otherwise.

| Job | Where you start it | What it uses | Why it stays online |
|---|---|---|---|
| Writing line emotions from a scene | **Direct from the scene**, **Direct this scene**, and the switch **Direct each line from its scene before voicing** in Sound (in Playback: **Direct each line from its scene first**) | A text request to the Text Generation service; when that is set to this Mac, Google Gemini is used instead | The model on this Mac gives every line the same sentence, so the app does not use it here. One paid text request per scene, even when both Text Generation and Dialogue Voices are set to this Mac |
| Timeline **Analyze** | The Timeline; the Assistant's `analyze_timeline` | Google Gemini, always | Fixed to Gemini; it does not follow the Text Generation choice |
| Character trait analysis | Story Design, a character's traits; the Assistant's `calibrate_character_traits` | Google Gemini, always | Fixed to Gemini |
| Character biography | Story Design, a character's biography button; the Assistant's `write_character_biography` | DeepSeek, always | Fixed to DeepSeek; it does not follow the Text Generation choice |
| Screenplay import | Importing a screenplay PDF; the Assistant's `import_screenplay` | Google Gemini, always, in five passes | Fixed to Gemini because the passes need very long replies |
| Video clips | A shot's video; the Assistant's `generate_shot_video` | Google Veo | No model on this Mac can make video |
| The Assistant | The chat | The service chosen for **AI Assistant (chat)** | **Use this Mac where it can** leaves it online. Set to **On-device (chat only)** it stays offline but can only talk |
| The Assistant's web search | The chat, when it looks something up | A web search sent straight from the app | It is a web search. It does not use the server or your allowance |
| Receipt **Analyze** | Production › Accounting, on an expense with a receipt attached | A connection check with the server, then the Text Generation service | With Text Generation on this Mac the receipt's picture is not passed to the model, so whatever comes back was not read from the receipt. It works only with an online text service |
| Reading a character's reference picture | Story Design, when you add a picture to a character's Physical page | The Text Generation service, with the picture | The same: on this Mac the picture is not passed, so whatever is filled in was not read from the picture |
| Describing a camera position on a location | Story Design, placing a camera on a location | The Text Generation service, with the marked picture | The same: on this Mac the picture is not passed, so the description was not read from it. When no usable description comes back, the app works from the positions alone |
| Voice replies | The Assistant's voice conversation | Gemini, if Voice Replies is set to it | **Use this Mac where it can** moves this to the system voice; listed here because it is online until you do |
| Downloading an engine | The **ON THIS MAC** card | The model's download. The voice changer's comes from GitHub, the Python package index and Hugging Face | One download per model; nothing after that |

Signing in, syncing a project and the check on the **ONLINE** card also use the network. They are not AI jobs and spend nothing.

To work with no network at all: download the engines, click **Use this Mac where it can**, set the Assistant to **On-device (chat only)**, switch off **Direct each line from its scene before voicing** in Sound, and do not start the jobs in this table.

> **For agents:** the tools that start these jobs spend money whatever the settings say. Over MCP, `sound_lines_direct` writes line emotions from the scenes with an online text request, and `sound_lines_voice` does the same first for lines that have none unless told not to; see [Agents and MCP](11-agents-and-mcp.md). In the Assistant, `calibrate_character_traits`, `write_character_biography`, `import_screenplay`, `analyze_timeline` and `generate_shot_video` are online however the tasks are set; `generate_dialogue_audio` voices with the Dialogue Voices choice but first writes missing line emotions online, and it does this even when the switch in Sound is off.

## See what AI has cost

The app keeps its own running estimate for each project, and the server keeps the count your plan is measured against.

**Where:**

- The main toolbar: a sparkles icon with the project's total AI cost, beside a drive icon with the project's size on disk. Click it.
- Your account menu › **AI Usage**: what the server has counted today and your plan's allowance.
- **Project Settings** (⌘9) › **AI** › **USAGE & COSTS**: this session's figures.
- Production › Accounting also has an AI usage view.

The toolbar popover shows **PROJECT TOTAL**, this session's figures, **PROJECT STORAGE**, and two buttons:

| Button | What it does |
|---|---|
| **Reset Session** | Sets this session's figures to zero. They also reset whenever the app restarts |
| **Reset Project Usage** | Sets the project's total to zero |

The **AI Usage** sheet shows today's use, an estimated cost, and under **QUOTA** how many text requests, pictures and videos you have used out of your plan's limit.

**What it saves:** the project's total is kept on this Mac, under the project's name, in `~/Library/Application Support/DirectorsChair/ai_usage/`. It is not inside the project, so it does not travel with the project, and two projects with the same name share one total.

**Cost and plan:** the plans are Free, Creator and Studio. The app reads your plan when you sign in; when you are not signed in, or the plan cannot be read, it counts as Free. The app's plan checks decide what is offered on screen; the server enforces what you can spend. When your allowance is used up, an online request fails with "Usage quota exceeded". This manual does not list each plan's allowance: the **AI Usage** sheet shows yours. Engines on this Mac are free on every plan.

> **For agents:** no tool reads usage, cost or plan. The Assistant's approval card shows an estimate before each spend (see [The Assistant](10-assistant.md)); MCP tools that spend do not ask first.

## Per-project AI settings

A project has one AI setting of its own: the look of its pictures (**Project Settings › Cinematography › GENERATED PREVIEWS**; see [Getting started](01-getting-started.md#set-the-look-of-pictures-drawn-on-this-mac)). The look also decides who draws the project's pictures while it is open, whatever the Image Generation row in **Settings › AI Services** says:

| The project's look | Who draws its pictures |
|---|---|
| **Same as the app** (nothing stored) | The service chosen in **Settings › AI Services**; the built-in picture model draws in the app's **Look** |
| **Sketch** or **Comic** | The built-in picture model (**On-device**), in that look. It must be downloaded |
| **Realistic** | Your own ComfyUI, with the workflows chosen in its settings. It must be set up: a workflows folder chosen, and a workflow that can draw a new picture. On a Mac where no workflows folder is chosen, the project follows the service chosen in Settings instead |

Only pictures follow the look. For text, the Assistant, voices and video, which service does the work is never a project setting. The look does not change the app's own choice: the Image Generation row keeps what you chose there, and another project uses it. Why the look decides the service (owner, 28 Dec 2026): the built-in model draws only the two drawn looks, and a film that should look like photographs needs the model in your ComfyUI.

**Project Settings** also has an **AI** tab, and everything on it is for information.

**Where:** **Project Settings** (⌘9) › **AI**.

| Card | Shows |
|---|---|
| **AI SERVER** | The server's address, a status of Checking, Connected or Offline, and **Test Connection** |
| **PROVIDERS** | The service now chosen for Text Generation, Image Generation, Video Generation, AI Chat and Dialogue Voices, and two fixed lines: "Character Analysis — Google Gemini (pinned)" and "Screenplay Import — Google Gemini (pinned)". After a successful test it lists the services the server offers. **Change services in Settings → AI Services…** opens the app-wide page. The Image Generation line names the app's choice even when the project's look sends its pictures to another service |
| **USAGE & COSTS** | This session's text calls, pictures, videos, cost, tokens in and out, video seconds, and a **Pricing Reference** |

**What it saves:** the AI tab saves nothing. The AI data kept for a project is its picture look, each character's chosen voice (see [Story Design](04-story-design.md#choose-a-voice-for-a-character)), its usage total (above) and the Editor's conversation with an outside agent (see [Agents and MCP](11-agents-and-mcp.md)).

> **For agents:** no tool reads the AI tab. `project_get` (MCP) with `kind: "project"` returns `picture_look` when the project has a look of its own: `sketch`, `comic` or `realistic`. `project_put` (MCP) with `kind: "project"` and `value: {"picture_look": "realistic"}` (or `"sketch"`, `"comic"`, or `null` to follow the app) sets it at once and spends nothing, and with it the service that draws the open project's pictures. The picture tools then use that service: with `realistic` they draw through the person's ComfyUI, on this Mac and free, but minutes a picture. To learn which service will draw before anything is made, call `project_reference_pictures` (MCP) with `list: true`: it reports `service` and `onThisMac` and makes nothing.

## Known limits

Prices that disagree:

- **Dialogue voices have two prices.** Every voicing screen and tool says about $0.30 per 1,000 characters. The usage figures add speech at $0.015 per 1,000 characters. The cost you are shown before voicing is twenty times the cost added to the project's total afterwards. The server's count is the one that matters; the app does not show which figure matches it.
- **Project Settings gives the wrong video price.** Its **Pricing Reference** says "Video — $0.02 / second". Everything else in the app uses $0.40 a second.
- **The Assistant is always costed at one rate.** Its token use is added to the usage figures at $0.30 and $2.50 per million tokens whichever service answered, so the figure is wrong when the Assistant runs on Claude or DeepSeek.
- **The Assistant's approval cards show online prices for work that will be free.** A picture is listed at about $0.04 and voicing at about $0.30 per 1,000 characters even when the task is set to this Mac.
- **Prices do not follow the model, except for dialogue voices.** Choosing a larger online model does not change any estimate in the app. Choosing a Gemini 3.8 voice model does: its lines are estimated by the second of sound.
- **Nothing on this page says whether the server offers the Gemini 3.8 voice models.** The Model picker for Dialogue Voices lists them always. If the server does not have the one you chose, voicing is refused with "AI request failed: The server cannot speak with Gemini 3.8 Flash TTS yet. …" and nothing is spent; **Server default** keeps working. The DirectorsChair server has offered both since 30 December 2026.
- **Google lists its older voice models for shutdown as early as 30 Jan 2027.** Gemini 2.5 Flash TTS, the server's own voice model today, is one of them.

Settings that do nothing:

- **Server address** is saved and never used. Requests, the availability check and the Assistant all go to the built-in address.
- **Connection timeout** is saved and never used. Requests use a fixed timeout of 120 seconds.
- **Monthly budget alert** is saved and never used. No alert is ever shown.
- **Longest assistant reply** is saved and never used. The Assistant's reply limit is fixed at 4,000 tokens. Project Settings shows your saved number beside "AI Chat" as if it applied.
- **Longest script import reply** is saved and never used.
- **Show cost estimates before online requests** affects only timeline **Analyze** and the Storyteller's narration. No other online request asks first.

On this Mac:

- **The text and picture models cannot be removed from Settings.** Only voice models have **Remove**. Delete the folders by hand, as described in their sections.
- **Text-model sizes pile up.** Choosing another size keeps the earlier download on disk.
- **Qwen3-TTS Voice Copy does nothing until a character has a chosen voice.** It speaks only the lines of a character whose voice was chosen on the character's Voice page or with `sound_voice_choose` (MCP). Download it (3.10 GB) when you choose voices.
- **A project's own look is used only while that project is open.** With **Sketch** or **Comic**, the Storyboard sketch and every other picture of the project are drawn by the built-in picture model in that look. With **Realistic**, the project's pictures are drawn by your ComfyUI; the Storyboard sketch is still drawn by the built-in model, in the app's Look.
- **Nothing on screen says that a look has changed the service.** **Settings › AI Services** and the **AI** tab of Project Settings show the app's choice for Image Generation. The project's look is shown only in **Project Settings › Cinematography › GENERATED PREVIEWS**.
- **A Realistic project falls back without a message.** On a Mac where no ComfyUI workflows folder is chosen, its pictures are drawn by the service chosen in Settings.
- **Writing line emotions spends online even when Text Generation is set to this Mac.** The AI Services page does not say so. The switch in Sound and in Playback does: "The text model on this Mac is not used for this."
- **Two text jobs follow the Dialogue Voices choice, not Text Generation:** the emotion tags suggested for a line in the Bubble view, and **Auto-Detect from Script** on a character's Voice page. With Dialogue Voices on Google Gemini they go to Gemini. With **On this Mac** they go to the built-in text model, which must be downloaded. With ElevenLabs the text request is addressed to ElevenLabs, which the app does not offer as a text service.
- **Receipt Analyze, reading a character's reference picture and describing a camera position cannot work with the built-in text model.** The picture is dropped without a message, and anything the model answers was not read from it. Receipt Analyze also checks the server first, so it fails offline with "Could not reach the AI server."
- **Batch voicing still asks for the Creator plan when it is free on this Mac.**
- **The prompt stored with a picture is the online wording** even when the built-in picture model drew it from different words.
- **Installing ComfyUI for you is not in the app.**

Project Settings:

- "All AI operations (text, image, video generation) are routed through this proxy server" is no longer true for anything made on this Mac.
- The Image Generation and Video Generation lines always say "server default model", even when pictures are set to this Mac.
- The page shows a fixed server address and a fixed price list, not live values.

Other:

- **Choices do not travel, except a project's own picture look.** Services, models, the app's look and downloads belong to this Mac. A project synced to another Mac uses that Mac's settings. Its own look, if it has one, is saved in the project and decides who draws its pictures there too; the built-in picture model, or ComfyUI, must be ready on that Mac.
- **The usage total is kept by project name**, on this Mac only.
- **Each plan's allowance is not shown anywhere except the AI Usage sheet**, and only for the plan you are on.

## See also

- [Getting started](01-getting-started.md): signing in and plans.
- [Sound](06-sound.md): casting voices, line emotions, voicing and takes.
- [Shots and storyboard](05-shots-and-storyboard.md): shot previews, the Studio and video clips.
- [Story design](04-story-design.md): character pictures, traits, biographies and the Voice page.
- [Timing](03-timing.md): timeline Analyze.
- [Production](08-production.md): receipts and expenses.
- [The Assistant](10-assistant.md): the in-app chat and its tools.
- [Agents and MCP](11-agents-and-mcp.md): the tools an outside agent can call.
- [The project file](12-project-file.md): what is and is not saved inside a project.
