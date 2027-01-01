---
id: assistant
title: "The Assistant: asking the app to do the work"
summary: Open the in-app chat, ask it to read or change the project, check each proposed change and its cost, approve or undo it, and look up every tool it has.
order: 100
---

# The Assistant: asking the app to do the work

The Assistant is a chat panel inside DirectorsChair. You ask in plain words, and it reads the open project, answers, moves you around the app, and proposes changes: new scenes and lines, characters, shots, schedule and budget entries, pictures, voices and video. It never changes the project or spends money by itself: every change is shown on a card first and is applied only when you agree. Use it at any stage, from setting up a project from a screenplay to filling in the shooting schedule.

The Assistant's tools belong to this chat. An outside agent connected to the app has its own, different tools, described in [Agents and MCP](11-agents-and-mcp.md). Two of those, `assistant_tools` and `assistant_run`, let an outside agent list the Assistant's tools and run one. A tool run that way acts at once: no card is shown, no plan is checked, and there is no **Undo assistant changes** button for it. The person takes such a change back with **Edit › Undo Agent Change**.

## At a glance

| You want to | Section |
|---|---|
| Open and close the chat | [Open the Assistant](#open-the-assistant) |
| Ask about the project or ask for a change | [Ask a question or ask for a change](#ask-a-question-or-ask-for-a-change) |
| Check a proposed change and its cost, then apply or decline it | [Approve a proposed change](#approve-a-proposed-change) |
| Take back what the Assistant changed | [Undo the Assistant's changes](#undo-the-assistants-changes) |
| Speak instead of typing, and hear the replies | [Talk to the Assistant](#talk-to-the-assistant) |
| Return to an earlier conversation | [Reopen an earlier conversation](#reopen-an-earlier-conversation) |
| Be warned about schedule and plan problems | [Get a heads-up when you open the chat](#get-a-heads-up-when-you-open-the-chat) |
| Choose which service answers | [Choose who answers](#choose-who-answers) |
| Use it with no network | [Use the Assistant with no network](#use-the-assistant-with-no-network) |
| Know which tools your plan includes | [What your plan includes](#what-your-plan-includes) |
| Know what it can and cannot do | [What the Assistant can and cannot do](#what-the-assistant-can-and-cannot-do) |
| Look up a tool | [Tool reference](#tool-reference) |

## Open the Assistant

**Where:** any of the first three ways below opens it, and closes it again.

| Way | Detail |
|---|---|
| Double-tap **Shift** | Press Shift twice quickly |
| **⌘⇧Space** | The menu item **AI Chat Assistant** |
| The toolbar button with a sparkle and **⇧⇧** | In the main toolbar |
| The command palette (**⌘K**) | Choosing one of the Assistant's actions there opens the chat with that phrase already typed |
| **Escape**, or the close button | Closes the chat |

The panel is titled **AI ASSISTANT**. Its header holds, from the left: a bell (see [Get a heads-up when you open the chat](#get-a-heads-up-when-you-open-the-chat)), a clock button for **Chat History**, the title, a chip that names who will answer, and the close button.

Under the header a small label shows what the Assistant takes you to be working on: "Character: <name>", "Scene: <name>", "Shot #<number>: <description>", "Location: <name>", "Production > <tab>", or the name of the screen.

An empty chat shows "Ask me about your project", five example questions you can click, a **KEYBOARD SHORTCUTS** list, and the checkbox **Don't show on app launch**. Clear that checkbox if you want the chat to open each time the app starts. The first time a project loads on this Mac, the chat opens once by itself.

> **For agents:** an outside agent cannot open or type into this chat; a person must do it.

## Ask a question or ask for a change

**Where:** the field at the bottom of the chat, which reads **Ask about your project… (⌘ to speak)**.

1. Type what you want and press Return, or click the arrow button.
2. Watch the reply arrive as it is written. When the Assistant reads something from the project, a line such as "Running get_scene…" appears, then a short note of what it read.
3. If the Assistant proposes changes, a card appears at the bottom of the conversation. Nothing has happened yet: see [Approve a proposed change](#approve-a-proposed-change).

What the Assistant knows when you ask:

- **The open project, as an index.** With each message it is given the names and counts of what exists. To answer about the content of a scene, the schedule, the budget, the plan, the people or the equipment, it reads that part first with one of its reading tools.
- **What you have selected.** If the selected shot, scene, character or location has a picture, a small copy of it is sent with your message, so you can ask "what is wrong with this frame?". The order of preference is shot, scene, character, location.
- **The conversation so far.**
- **How the app works**, from a short built-in guide it can read. Parts of that guide are out of date: see [Known limits](#known-limits).

How to ask so that it works the first time:

- **Use exact names.** The tools find a scene, character, sequence or location by its name, letter for letter. A name that does not match is refused.
- **Let it count the lines.** Each line of dialogue in a scene has a number in square brackets, starting at [0], which the Assistant sees when it reads the scene and uses to rewrite, insert or move a line. You can quote the line instead of counting.
- **Say "yes" plainly.** The Assistant is told not to ask your permission in words. When you agree to something it offered, it calls the tool and the card appears.
- **Ask for several things at once.** One reply can propose many changes; they arrive on one card.

Limits on one message:

- The Assistant may consult the model eight times while answering one message, counting each round of reading. If it runs out, the reply ends with "(Stopped: this request reached the per-turn tool budget.)". Ask it to carry on.
- A reply is at most 4,000 tokens long.
- If the service returns nothing, the app tries twice more, then says "The model returned an empty response … please try again."
- Other failures appear as "Error: <reason>". The reasons you are most likely to meet: "Sign in to use the assistant.", "AI quota reached for now." when your plan's allowance is used up, and "Slow down a moment — rate limit reached."

Each reply carries a small badge: the name of the service that answered (for example **Gemini**), **On-device** for the model on this Mac, or **App** for a line the app wrote itself with no AI involved. When a reply names characters, locations or scenes that have pictures, up to four of those pictures are shown with it.

**What it saves:** the conversation, on this Mac (see [Reopen an earlier conversation](#reopen-an-earlier-conversation)). Asking and reading change nothing in the project.

**Cost and plan:** every message to an online service uses your plan's allowance for text. The app counts it at $0.30 per million tokens in and $2.50 per million tokens out (read on 2026-12-27). With the Assistant set to the model on this Mac, messages are free. Reading tools and moving around the app have no price of their own, but everything the Assistant reads is sent to the service and adds to the tokens counted.

> **For agents:** if you are the in-app Assistant: read before you answer (`list_scenes`, `get_scene`, `get_schedule`, `get_gantt`, `get_budget_summary`, `get_people`, `get_equipment`), never invent project data, call a tool instead of asking permission in words, and after proposing changes summarise them and stop. If you are an outside agent: these tools are reachable through `assistant_run` (MCP), but the project tools read more. Read the project with `project_overview`, `project_list` and `project_get` (MCP) instead; see [Agents and MCP](11-agents-and-mcp.md#tools-the-project).

## Approve a proposed change

Any tool that changes the project or spends money only proposes. The app collects the proposals from one reply on a card, and nothing is changed or spent until you apply it.

**Where:** the card titled **PROPOSED CHANGES**, at the bottom of the conversation.

1. Read each item. It has a tick box, one line saying what will happen, and under it the old value struck through and the new value.
2. Read any warning in orange under an item, for example a new schedule conflict or a budget overrun. A warning does not block the change; it is there for you to decide.
3. Clear the tick box of anything you do not want. The header shows "N of M selected" and, when the ticked items cost money, their total, for example "≈ $0.12".
4. Click **Apply all** (or **Apply selected** when you have cleared some). When there is a cost the button repeats it, for example "Apply all (~$0.12)". Or click **Decline** to drop every item.

What the card tells you about cost:

| On the card | Meaning |
|---|---|
| "≈ $0.12" in the header | The estimated total of the ticked items |
| "(~$0.04)" beside an item | That item's estimate. A batch lists each character and location in it |
| "This batch is ≈ $N — above the $5 guideline. Deselect items to trim it, or apply if intended." | The ticked items add up to more than $5. It is advice; **Apply** still works |

The estimates are fixed online prices (read on 2026-12-27): about $0.04 a picture, about $0.30 per 1,000 characters of dialogue, $0.40 per second of video, about $0.05 for a screenplay import, about $0.01 for a biography and about $0.02 for a trait analysis. They do not look at your AI settings, so a picture that will be drawn free on this Mac is still listed at $0.04.

After you choose:

| You see | Meaning |
|---|---|
| "Applied N changes — Undo available" | The ticked items were carried out |
| "Couldn't apply “<item>”: <reason>" | That item failed; the others were still applied |
| "Declined N proposed changes" | Nothing was changed |
| "🎬 Shot #N: <stage>", then "Shot #N video is ready — open Cinematography to play it" | A video you approved is being made. The chat reports its stages for up to 20 minutes |

Two things to know before you apply:

- **Save the project first if it has never been saved.** Pictures, voices and video are written into the project's folder; without one the item fails with "the project has not been saved yet".
- **Applying does not save by itself.** The project is marked as changed, and the app's autosave writes the file about half a second later, as after any change (see [Getting started](01-getting-started.md#save-a-project)). The Assistant has no tool that saves.

**What it saves:** the applied changes go into the project, exactly as if you had made them by hand. Generated pictures, voice takes and video are written into the project's folder.

**Cost and plan:** applying a spending item spends from your plan's allowance, unless that kind of work is set to this Mac. If **Review each picture prompt before it is sent** is on in Settings, each picture also waits for you to approve its prompt.

> **For agents:** if you are the in-app Assistant, a tool that changes or spends returns "queued for user approval": the change has not happened, so do not report it as done. Warnings found while checking are returned to you as well as shown to the person. There is no way to apply a card for the person.

## Undo the Assistant's changes

One button takes back everything the last applied card did.

**Where:** **Undo assistant changes**, shown in the conversation after you apply a card.

1. Click **Undo assistant changes**.
2. The chat confirms with "Assistant changes reverted".

How it works, and what follows from that:

- Before a card is applied, the app keeps a copy of the whole project. Undo puts that copy back. **Anything you changed by hand after applying is taken back too.**
- Only the most recent applied card can be undone. Applying another card replaces the copy.
- The copy is dropped when you start a new conversation, open an earlier one, or quit the app.
- Files are neither deleted nor restored. Generated pictures, voice takes and video stay in the project's folder, and a file that was replaced (a scene's overview picture, a line voiced again) stays replaced.
- Money already spent is not returned.
- The project is marked as changed after an undo; save it.

**What it saves:** the project as it was before the card.

> **For agents:** no tool undoes; a person must click the button. The Assistant cannot delete what it added (see [What the Assistant can and cannot do](#what-the-assistant-can-and-cannot-do)), so tell the person to use Undo when a change was wrong.

## Talk to the Assistant

You can dictate a message, or hold a spoken conversation in which the Assistant answers aloud.

**Where:** the two buttons to the right of the message field: a microphone and a waveform.

To dictate one message:

1. Click the microphone, or tap **⌘** by itself while the chat is open. The field reads "Listening… (⌘ to stop)".
2. Speak. Your words appear in the field, after anything you had already typed.
3. Tap **⌘** again or click the microphone to stop, then press Return to send. You can edit the text first.

To hold a spoken conversation:

1. Click the waveform button (**Voice conversation — talk back and forth**).
2. Speak. When no new words have arrived for 1.6 seconds, the app sends what you said.
3. Listen to the reply. Click the status pill while it speaks to interrupt it.
4. Speak again; the app is listening as soon as the reply ends.
5. Click the waveform button again (**End voice conversation**) to stop.

Who speaks the replies is set by the **Voice Replies** task in Settings: **Gemini (~1¢/reply)** or **On-device (free)**, the macOS voice. The macOS voice also takes over when you are offline or the online voice fails. A long reply is spoken only up to the end of a sentence after about 1,000 characters, and ends with "The rest is in the chat." A failed reply is spoken as "Sorry — that didn't go through."

When only the compact macOS voice is installed, the chat offers **Get a natural voice — free download**, which opens macOS System Settings at Spoken Content.

A change proposed during a spoken conversation still arrives as a card that you approve by clicking.

**Cost and plan:** dictation happens on this Mac and is free. A spoken reply from Gemini costs about 1 cent; the macOS voice is free. See [AI services](09-ai-services.md).

> **For agents:** no tool does this; a person must do it in the app.

## Reopen an earlier conversation

The app keeps every conversation on this Mac and brings back the most recent one when you open the chat.

**Where:** the clock button (**Chat History**) in the chat's header.

1. Click the clock button. A list of conversations opens, each titled with the first 50 characters of its first message.
2. Click a conversation to reopen it, **New Chat** to start an empty one, or the delete button on a row to remove it.

Starting a new conversation or opening another one drops any card that is waiting and the copy kept for Undo.

**What it saves:** one file per conversation in `~/Library/Application Support/DirectorsChair/chat_history/`. Conversations belong to this Mac, not to a project: they are not inside the project's folder and do not travel with it.

> **For agents:** no tool reads the chat history.

## Get a heads-up when you open the chat

With the bell on, opening the chat runs two checks on the project and posts one line if something needs attention.

**Where:** the bell at the left of the chat's header. It is off until you click it.

1. Click the bell. Its hover text changes to "Proactive checks on — conflicts are flagged when you open the assistant".
2. Open the chat on a project. If there is a problem you see, for example, "⚠ Heads up: 2 schedule conflicts and 1 plan dependency problem — ask me for details or fixes."

The two checks are the schedule's conflict check (cast, location and equipment booked twice) and the production plan's dependency check. They run once each time the chat is opened, use no AI, cost nothing and work offline.

**What it saves:** whether the bell is on, in the app's preferences on this Mac.

> **For agents:** the in-app Assistant can run the same checks on request with `get_schedule_conflicts` and `get_gantt` (Assistant tools; they read only and are free).

## Choose who answers

The Assistant can be answered by one of three online services or by the text model on this Mac.

**Where:** **Settings › AI Services › TASKS › AI Assistant (chat)**. The chip in the chat's header shows the current choice.

| Choice | What the Assistant can do | Chip in the header |
|---|---|---|
| **Google Gemini** (the default), **Anthropic Claude**, **DeepSeek** | Everything in this chapter | The service's name with a cloud; hover text "Replies will come from <service> via the server, with project actions" |
| **On-device (chat only)** | Talk only. No tool is offered to it | **On-device** in green; hover text "Replies will come from the local model on this Mac — conversation only, no project actions" |

The model each online service uses, and the **Temperature (creativity)** slider that only the Assistant reads, are on the same Settings page: see [AI services](09-ai-services.md).

**What it saves:** the choice, in the app's preferences on this Mac, for every project.

> **For agents:** no tool changes who answers; a person must do it in the app.

## Use the Assistant with no network

What works depends on who answers.

| Situation | What works |
|---|---|
| The Assistant is set to **On-device (chat only)** and the built-in text model is downloaded | It converses, privately and free, knowing the project's index and the conversation. It cannot read a scene, move you around the app or propose a change, because it has no tools. It is told to say so and to tell you where in the app to do the thing yourself. It reads only the last 12,000 characters of the conversation |
| The Assistant is set to **On-device (chat only)** and the model is not downloaded | "The on-device model isn't ready — download it from Settings → AI Services or any project's Overview." |
| The Assistant is set to an online service and there is no network | The message fails with an error. Nothing else is lost |
| Always | Dictation, the macOS voice for replies, the heads-up checks and reading earlier conversations |

The button **Use this Mac where it can** in Settings leaves the Assistant online on purpose. To work fully offline, choose **On-device (chat only)** by hand.

> **For agents:** if you are the in-app Assistant running on this Mac, you have no tools: say that you cannot make changes in this mode and tell the person where in the app to do it. Never say that a change was made.

## What your plan includes

The Assistant offers only the tools your plan includes. A tool outside the plan is not given to the model at all; if the model tries to call one anyway, the app refuses and tells it the tool is "not included in this account's plan".

| Plan | Tools | What that covers |
|---|---|---|
| Free (also what the app assumes when it cannot read your plan) | 32 | All reading and moving around; writing and editing story, script, characters, locations, props, costumes and shots; a vision-board picture; importing a screenplay |
| Creator and Studio | All 54 | Adds the schedule, the production plan, the budget, cast, crew and equipment; pictures of characters, locations and scenes; voicing dialogue; video; the biography, trait and timeline passes; opening the Storyteller |

The plan column in [Tool reference](#tool-reference) gives the lowest plan for each tool. Two tools on the Free plan spend money: `generate_vision_board_image` and `import_screenplay`.

The app's plan check decides what is offered; the server enforces what can be spent. When your allowance is used up, a message fails with "AI quota reached for now." and a generation fails with "Usage quota exceeded". An online service also needs you to be signed in: without it a message fails with "Sign in to use the assistant."

> **For agents:** if you are the in-app Assistant, you can call only the tools you were given. If the person asks for something whose tool you do not have, say that their plan does not include it.

## What the Assistant can and cannot do

The Assistant can do what one of its 54 tools does, and nothing else. The left column is complete; the right column lists what people most often expect and will not get.

| It can | It cannot |
|---|---|
| Read the scene list, one scene in full, the schedule and its conflicts, the production plan, the budget, the people and the equipment | Read contact or pay details of cast and crew (they are never given to it) |
| Search the web and open any screen of the app, selecting a scene, character, sequence, location or shot | Create, open, close, save, rename, export or sync a project |
| Set the project's genre, status, tagline, logline and description | Rename the project |
| Add sequences and scenes; replace a scene's description; set a scene's time of day, weather, location, status and notes | Rename, move or delete a scene or a sequence |
| Add, rewrite and move dialogue lines; add action lines and narration | Delete a line; change or move an action line or narration once added |
| Add characters; edit their biography fields and traits; add relationships | Set a character's appearance, age or gender, or cast a voice. These are what the picture and voice models draw from |
| Add locations, props and costumes | Change or delete a location, prop or costume; add a location's camera angles |
| Add a shot; change its description, shot type, camera angle and status | Set a shot's lens, movement, duration, lighting or who is in it; delete a shot |
| Add, change and remove schedule entries and production-plan tasks | Delete anything else: no Assistant tool removes an expense, a budget category, a person or an equipment item |
| Add budget categories, change an allocation, record an expense; add cast, crew and equipment | Read a receipt: the chat has no way to attach a file |
| Generate a character's reference pictures, a location's pictures, a scene's overview picture and a vision-board picture | Generate a shot preview, a keyframe, a costume picture, a prop picture or a poster; open the Studio, sketch, place references or edit an existing picture |
| Voice a scene's dialogue | Choose or change voices, write a line's emotion by hand, keep takes, or work with music and sound notes |
| Generate a video clip for a shot | Use a start or end frame for the clip, or any length other than 4, 6 or 8 seconds |
| Import a screenplay PDF; write a biography; analyse traits; analyse the timeline | Edit the timeline in the Editor, add effects or titles, or export a film |
| Open Playback in Storyteller mode | Change AI settings or download a model |

Many of the things in the right column can be done by an outside agent over the app's MCP server, with its own tools:

- The `sound_*` tools and the editing tools cover voices, line emotions, takes, music, sound notes, the Editor's timeline and the movie export.
- `project_save` saves the open project.
- `project_put` changes the project's `name` (`kind: "project"`; the project's folder keeps its name) and any stored field of a sequence, scene, line, action, narration, character, location, prop or shot. Examples: a character's `gender`, `age` and appearance, a location's `angles`, and a shot's `lens_mm`, `movement`, `duration`, `lighting_style` and `characters`.
- `project_move` moves a scene or a sequence, and `project_delete` deletes a sequence, a scene, a line, a shot, a location, a prop, a cast or crew member or an equipment item. The order of lines, actions and narration inside a scene is their `chronology_number`, set with `project_put`.
- `project_get` returns an item with every stored field, a cast or crew member's contact and pay details included.

- `project_reference_pictures` makes the reference pictures that are missing: characters' base pictures, locations' primary and time-of-day pictures, costumes' front pictures, props' concept pictures and named angles' pictures. `project_shot_pictures` makes the shot previews that are missing. Both use the project's image service (the one its look decides, otherwise the one chosen in Settings) and spend about $0.04 a picture when that service is online.
- `sound_voice_candidates`, `sound_voice_choose` and `sound_voice_release` give a character a chosen voice for dialogue voiced on this Mac.

The project tools take effect at once, with no approval card and no plan check. They spend nothing, except `project_reference_pictures` and `project_shot_pictures` with an online image service.

Others have no tool anywhere and need a person: creating, opening, closing or syncing a project; exporting its documents (script, shot list, schedule, accounts); generating a keyframe, a poster or a floor plan; the Studio; a start or end frame for a video clip; reading a receipt; and the AI settings other than the dialogue voice service and its models on this Mac. See [Agents and MCP](11-agents-and-mcp.md#tools-the-project).

> **For agents:** if you are the in-app Assistant and are asked for something in the right column, say that you cannot do it and name the screen where the person can. Do not approximate it with a different tool without saying so.

## Tool reference

The Assistant has 54 tools: 12 that run at once, and 42 that only propose and wait for approval, of which 12 are marked as spending. The tables group them by purpose.

> **For agents:** every tool in this section is an **Assistant tool**. The model inside the in-app chat calls it directly. The Assistant cannot call any MCP tool, and the two sets have no tool in common. An outside agent reaches these tools through two MCP tools: `assistant_tools` lists every tool here with its arguments, what it does (`reads`, `changes` or `spends`) and its plan, and `assistant_run` runs one (`tool`, `arguments`). Through `assistant_run` the columns "Runs" and "Plan" in the tables do not apply: every tool runs at once, with no approval card and no cost shown, no plan is checked, and there is no **Undo assistant changes** button for the change. What the tool changes in the project is recorded for the person as an undo step named "Agent Change" (**Edit › Undo Agent Change**), also while the Script section is in front. If you are an outside agent, prefer the project tools for data: what the story, character, shot and production tools here change, `project_put`, `project_move` and `project_delete` (MCP) change with the project file's keys, and `project_list` and `project_get` read it. Use `assistant_run` for what has no other MCP tool: generating a picture onto a character, a location, a scene or the vision board, generating video, importing a screenplay, and the AI passes. Ask the person before running a tool that spends or replaces their work.

How to read the tables:

- **Give it:** the details the tool takes. Those in bold are required; the rest are optional. Names of scenes, characters, sequences and locations must match exactly unless the table says otherwise.
- **Changes the project:** "No" means it only reads. "After approval" means it appears on a card first.
- **Spends money:** the estimate shown on the card (online prices read on 2026-12-27), and which AI setting decides the real cost. For pictures, "follows **Image Generation**" means the project's image service: the one the project's own look decides (Sketch and Comic: the built-in picture model; Realistic: your ComfyUI; both free), otherwise the one chosen for Image Generation in Settings.
- **Plan:** the lowest plan that includes the tool.

Every tool needs a project to be open, except `web_search` and `get_app_help`.

### Tools that read the project

All of these run at once, change nothing and cost nothing of their own.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `list_scenes` | Lists every sequence and scene with its status and how much it holds | Nothing | No | No | Free |
| `get_scene` | Reads one scene in full: description, notes, status, time of day, weather, location, the dialogue lines with their [n] numbers, action lines and shots | **`scene`** | No | No | Free |
| `get_schedule` | Reads the shooting schedule | `status`; `date` (YYYY-MM-DD) | No | No | Free |
| `get_schedule_conflicts` | Runs the schedule's conflict check: cast, location and equipment booked twice | Nothing | No | No | Free |
| `get_gantt` | Reads the production plan: tasks, dates, dependencies, completion, and any dependency problems | Nothing | No | No | Free |
| `get_budget_summary` | Reads the budget: totals, and allocated against spent for each category, with account codes | Nothing | No | No | Free |
| `get_people` | Reads the cast (actor, character, role type, union status, number of shoot days), the crew (name, role, department) and teams. Contact and pay details are never included | Nothing | No | No | Free |
| `get_equipment` | Reads the equipment library: quantities, condition, rental status and allocations | Nothing | No | No | Free |
| `get_app_help` | Reads the app's short built-in feature guide. Parts of it are out of date: see [Known limits](#known-limits) | Nothing | No | No | Free |
| `web_search` | Searches the web and returns up to five results. The search goes straight from the app to DuckDuckGo, not through the DirectorsChair server | **`query`** | No | No | Free |

### Tools that move around the app

These run at once, without a card, although they change what is on your screen.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `navigate` | Opens a screen and, if asked, selects something on it | **`view`**: one of `overview`, `script`, `bubble`, `scenes`, `assets`, `visionBoard`, `shotList`, `production`, `storyDesign`, `stage`, `sound`, `editor`, `curation`, `playback`, `settings`, `projects`. Also `scene`, `character`, `sequence`, `location` (names), `shot` (number), `production_tab` (`Schedule`, `Gantt`, `Cast & Crew`, `Accounting` or `Equipment`) | No; the screen only | No | Free |
| `start_storyteller` | Opens Playback in Storyteller mode: the screenplay performed as spoken narration over the scenes' pictures. It spends nothing itself; the app asks you to confirm the narration's cost before anything is generated | Nothing | No; the screen only | No | Creator |

### Tools for story and script

All of these appear on a card and are applied after approval. None spends money.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `update_project_metadata` | Sets the project's genre, status, tagline, logline or description | **`field`**: `genre`, `status`, `tagline`, `logline` or `description`; **`value`**; `reason` | After approval | No | Free |
| `add_sequence` | Adds a sequence (an act or chapter) | **`name`** (must be new); `description` | After approval | No | Free |
| `add_scene` | Adds a scene to a sequence | **`name`** (must be new); **`sequence`**; `description`; `after` (a scene in the same sequence to place it after); `time_of_day`; `weather`; `location` | After approval | No | Free |
| `update_scene_description` | Replaces a scene's description | **`scene`**; **`text`**; `reason` | After approval | No | Free |
| `update_scene_fields` | Sets a scene's time of day, weather, location, status or notes | **`scene`**; `time_of_day`; `weather`; `location`; `status`: `Planning`, `Scheduled`, `Ready`, `Shooting`, `Shot` or `Complete`; `notes` | After approval | No | Free |
| `add_dialogue` | Adds a dialogue line to a scene, at the end unless a position is given | **`scene`**; **`character`**; **`text`**; `at_index` (the [n] to insert at) | After approval | No | Free |
| `update_dialogue` | Rewrites one dialogue line | **`scene`**; **`index`** (the line's [n] from `get_scene`); **`text`**; `reason` | After approval | No | Free |
| `move_dialogue` | Moves a dialogue line within its scene | **`scene`**; **`from_index`**; **`to_index`** | After approval | No | Free |
| `add_scene_action` | Adds an action line to a scene | **`scene`**; **`text`** | After approval | No | Free |
| `add_narration` | Adds a narration (voice-over) line to a scene | **`scene`**; **`text`** | After approval | No | Free |

### Tools for characters, places, things and shots

All of these appear on a card and are applied after approval. None spends money.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `add_character` | Adds a character | **`name`** (must be new); `about`; `occupation`; `goal`; `fear`; `backstory` | After approval | No | Free |
| `update_character_bio` | Edits one biography field of a character | **`character`**; **`field`**: `occupation`, `goal`, `fear`, `backstory` or `about`; **`value`**; `reason` | After approval | No | Free |
| `update_character_trait` | Sets one personality trait of a character | **`character`**; **`trait`**: one of the 25 traits (Creativity, Curiosity, Imagination, Open-mindedness, Artistic Interest, Organization, Diligence, Reliability, Self-discipline, Ambition, Sociability, Energy, Assertiveness, Enthusiasm, Talkativeness, Empathy, Cooperation, Trust, Kindness, Politeness, Anxiety, Moodiness, Sensitivity, Irritability, Self-consciousness); **`value`**: 0 to 100; `reason` | After approval | No | Free |
| `add_relationship` | Adds or updates a relationship between two characters | **`character`**; **`target`** (the other character); **`relationship`** (in words); `reason` | After approval | No | Free |
| `add_location` | Adds a location | **`name`** (must be new); `description` | After approval | No | Free |
| `add_prop` | Adds a prop | **`name`** (must be new); `description`; `category` (for example Weapon, Furniture, Document) | After approval | No | Free |
| `add_costume` | Adds a costume, for a character if one is named | **`name`** (must be new); `character`; `notes` | After approval | No | Free |
| `add_shot` | Adds a shot to a scene's shot list. The shot's number is given automatically | **`scene`**; **`description`**; `shot_type`; `camera_angle` | After approval | No | Free |
| `update_shot` | Edits a shot, found by its number | **`shot`** (number); `new_status`: `Planning`, `Ready`, `Shooting`, `Review` or `Approved`; `new_description`; `new_shot_type`; `new_camera_angle` | After approval | No | Free |

### Tools for the schedule and the production plan

All of these appear on a card and are applied after approval. None spends money. All need the Creator plan.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `schedule_scene` | Adds a scene to the shooting schedule. The conflict check runs on the result and any new conflict is shown as a warning | **`scene`**; **`date`** (YYYY-MM-DD); **`time_slot`**: `Morning`, `Afternoon`, `Full Day` or `Night`; `location`; `cast` (names); `call_time`; `wrap_time` | After approval | No | Creator |
| `update_schedule_item` | Moves or edits a scheduled scene. New conflicts are shown as warnings | **`scene`**; `date` (needed only when the scene is scheduled more than once); `new_date`; `new_time_slot`; `new_status` (any text is accepted); `new_location`; `new_cast`; `new_call_time`; `new_wrap_time` | After approval | No | Creator |
| `remove_schedule_item` | Removes a scene from the schedule. The scene itself is untouched | **`scene`**; `date` (needed only when the scene is scheduled more than once) | After approval | No | Creator |
| `add_gantt_task` | Adds a task or milestone to the production plan. A dependency that would form a loop is refused | **`name`** (must be new); **`category`**: Shooting, Pre-Production, Post-Production, Props, Wardrobe, Locations, Cast/Talent, Crew, Equipment, VFX, Sound or Custom; **`start_date`** (YYYY-MM-DD); `end_date` (not before the start); `milestone` (true or false); `depends_on` (task names or ids) | After approval | No | Creator |
| `update_gantt_task` | Edits a plan task: name, dates, status, completion, dependencies | **`task`** (name or id; when two tasks share a name, the id from `get_gantt`); `new_name`; `new_start_date`; `new_end_date`; `new_status` (any text is accepted); `new_completion` (0 to 100); `new_depends_on` (replaces the list) | After approval | No | Creator |
| `remove_gantt_task` | Removes a task from the plan. Tasks that depended on it lose that dependency | **`task`** (name or id) | After approval | No | Creator |

### Tools for the budget, people and equipment

All of these appear on a card and are applied after approval. All need the Creator plan.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `add_budget_category` | Adds a budget category | **`name`** (must be new); **`allocated`** (not negative); `account_code`; `group`: `ATL`, `BTL`, `Post` or `Other` | After approval | No | Creator |
| `update_budget_category` | Changes a category's allocated amount | **`category`** (name or account code); **`new_allocated`** (not negative) | After approval | No | Creator |
| `add_expense` | Records an expense against a budget category. An overrun is shown as a warning | **`description`**; **`amount`** (above zero); **`category`** (name or account code); `date` (YYYY-MM-DD); `vendor`; `payment_method` | After approval | No AI cost. It is marked as spending because it records money in your budget; the card shows $0 | Creator |
| `add_cast_member` | Adds an actor to the cast | **`actor`**; **`character`**; `role_type`: `Principal`, `Supporting`, `Background`, `Extra` or `Stunt Double`; `union_status` | After approval | No | Creator |
| `add_crew_member` | Adds a crew member | **`name`**; **`role`** (for example Gaffer); `department` | After approval | No | Creator |
| `add_equipment_item` | Adds an item to the equipment library | **`name`** (must be new); **`category`**; `quantity` (1 or more); `rental` (true or false) | After approval | No | Creator |

Pay and contact details of cast and crew cannot be set by any Assistant tool; a person enters them in Production. Over MCP, `project_put` with `kind: "cast_member"` or `"crew_member"` sets them (for example `daily_rate`, `email`, `phone`), with no approval and no plan check.

### Tools that generate pictures, voices and video

All of these appear on a card with a cost and run after approval. The project must have been saved, because the results are files in its folder.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `generate_character_images` | Generates a character's reference pictures from their appearance in Story Design: the base portrait and views from other angles. Pictures that already exist are skipped unless asked | **`character`**; `angles`: any of `base`, `three_quarter_left`, `three_quarter_right`, `profile_left`, `profile_right`, `back` (the first three if not given); `regenerate` (true to redo existing pictures) | After approval: stores the pictures on the character | About $0.04 a picture on the card. Real cost follows **Image Generation**: free on this Mac | Creator |
| `generate_location_images` | Generates a location's pictures: the main establishing view, and named variations such as night or rain, which use the main picture as a reference | **`location`** (capital letters do not matter); `variations`: short names such as `primary`, `night`, `rain`, `golden_hour` (letters, digits and underscores, up to 40 characters; `primary` if not given) | After approval: stores the pictures on the location | About $0.04 a picture on the card. Real cost follows **Image Generation** | Creator |
| `generate_missing_images` | Generates pictures for every character and every location that has none: the reference set for each character, the main view for each location. The card lists each one and the total | `limit` (at most this many characters and locations; 1 or more) | After approval: stores the pictures on their owners | About $0.04 a picture on the card. Real cost follows **Image Generation** | Creator |
| `generate_scene_image` | Generates a scene's overview picture, 16:9, from the scene's script or from a prompt you give. It replaces the scene's existing overview picture | **`scene`**; `custom_prompt` | After approval: replaces the scene's overview picture | About $0.04 on the card. Real cost follows **Image Generation** | Creator |
| `generate_vision_board_image` | Generates a mood picture from a description and adds it to the vision board as a new card | **`prompt`** | After approval: adds a card to the vision board | About $0.04 on the card. Real cost follows **Image Generation** | Free |
| `generate_dialogue_audio` | Voices a scene's dialogue, each line in its character's voice. Lines that already have a voice are skipped unless asked. Characters with no voice are given one first. A line with no emotion has one written from the scene first | **`scene`**; `index` (one line's [n] only); `regenerate` (true to voice again) | After approval: adds a voice take to each line, gives voices to characters who had none, and writes missing line emotions | About $0.30 per 1,000 characters on the card (never less than $0.01). Voicing follows **Dialogue Voices**: free on this Mac. Writing the emotions is an online text request that the card does not count | Creator |
| `generate_shot_video` | Generates a video clip for a shot with Google Veo, from text only, 16:9 at 24 frames a second. It is made in the background and arrives as a new take; the chat reports progress | **`shot`** (number); `duration`: 4, 6 or 8 seconds (4 if not given); `camera_motion` (Static if not given); `custom_prompt` | After approval: adds a take to the shot | $0.40 a second: $1.60, $2.40 or $3.20. Always online | Creator |

### Tools that run an AI pass over the project

All of these appear on a card with a cost and run after approval. Each uses one fixed online service, whatever your AI settings say.

| Tool | What it does | Give it | Changes the project | Spends money | Plan |
|---|---|---|---|---|---|
| `import_screenplay` | Sets up the open project from a screenplay PDF in five passes: project details, characters, production elements, the scene list, the scenes' contents. It takes a minute or two and **replaces** the project's sequences, scenes, dialogue, characters, locations and props | **`path`**: the PDF's location on this Mac. PDF only | After approval: replaces the story structure | About $0.05 on the card. Always online (Google Gemini) | Free |
| `write_character_biography` | Writes a character's backstory from their name, age, occupation, strongest traits and the story. It replaces the existing backstory. The same writer as the biography button in Story Design | **`character`** | After approval: replaces the backstory | About $0.01 on the card. Always online (DeepSeek) | Creator |
| `calibrate_character_traits` | Scores a character's personality traits from their lines and actions across the script, with a confidence and a reason for each. It replaces the current trait values. The same analysis as in Story Design | **`character`** | After approval: replaces the trait values | About $0.02 on the card. Always online (Google Gemini) | Creator |
| `analyze_timeline` | Runs the four-pass timeline analysis over every scene, or one scene, and applies its result to the timeline. The same job as the Timeline's **Analyze** | `scene` (one scene only; every scene if not given) | After approval: changes the order of script items, which lines each shot covers, and shot lengths | The app's own estimate, shown on the card. Always online (Google Gemini) | Creator |

## Known limits

Reach:

- **An outside agent runs the Assistant's tools without the Assistant's safeguards**, and the Assistant cannot call the tools an outside agent has. `assistant_run` (MCP) runs any tool in this chapter at once: no approval card, no cost estimate, no plan check, and no **Undo assistant changes** button. The person can still undo the change, with **Edit › Undo Agent Change**. An outside agent creates and changes scenes, shots, characters and the rest of the project with its own tool, `project_put` (MCP). The Assistant cannot touch the Editor's timeline, music or voice casting, cannot make a shot preview, and cannot choose a character's voice.
- **The model on this Mac has no tools at all.** As the Assistant it can only talk, and it reads only the last 12,000 characters of the conversation.
- **Things are found by name, not by an id.** A name must match exactly, and the tools that add something do not return an id for it.

Approval and cost:

- **The card's prices ignore your AI settings.** A picture is listed at about $0.04 and voicing at about $0.30 per 1,000 characters even when that work is set to this Mac and will be free.
- **`generate_dialogue_audio` spends more than its card says.** It first writes an emotion for each line that has none, with an online text request. That request is not in the estimate, it is made even when dialogue is voiced on this Mac, and it is made even when **Direct each line from its scene before voicing** is switched off in Sound.
- **The $5 guideline is advice.** Nothing stops a larger batch except your plan's allowance on the server.
- **`add_expense` is marked as spending** although it spends nothing on AI; it shows on the card with no cost.
- **`navigate` and `start_storyteller` run without a card,** although they change the screen you are looking at.
- **The Assistant's own usage is counted at one rate** ($0.30 and $2.50 per million tokens) whichever service answered, so the usage figures are wrong for Claude and DeepSeek.

Undo:

- **Undo puts the whole project back**, including anything you changed by hand since applying.
- **Only the last applied card can be undone**, and not after you start or open another conversation or quit the app.
- **Undo does not delete or restore files, and does not return money.** A scene's overview picture that was replaced stays replaced.

Tools:

- **The Assistant can add much more than it can remove.** Only schedule entries and plan tasks can be removed. A wrong scene, line, character, location, prop, costume, shot, expense or person has to be undone at once or deleted by hand.
- **Two status fields are not checked.** `update_schedule_item` and `update_gantt_task` store whatever text is given as the new status, where scene and shot statuses must come from a list.
- **`add_expense` describes reading a receipt photo that you attach, but the chat has no way to attach a file.** The only picture the Assistant receives is that of the selected shot, scene, character or location. To read a receipt, use **Analyze** on the expense in Production.
- **`generate_shot_video` sends no start or end frame.** The clip is made from text alone, so it will not match the shot's preview picture. It refuses a shot that is already being rendered, and needs the project's window to be open ("the video engine isn't ready yet — open the project window first").
- **`import_screenplay` takes a PDF only** and replaces the whole story structure of the open project.
- **The built-in feature guide (`get_app_help`) is out of date.** It says video can be made with "Veo 3, Sora 2, or Kling", though Google Veo is the only video service. It lists nine screens and leaves out Sound, the Editor, Curation and Playback, which `navigate` can open. It says pictures are made with Google Imagen only. Answers the Assistant gives about how the app works can repeat these mistakes.

Limits on a message:

- **Eight rounds per message.** A request that needs more reading or more steps stops with "(Stopped: this request reached the per-turn tool budget.)".
- **Replies are at most 4,000 tokens.** The **Longest assistant reply** slider in Settings does nothing.
- **The Assistant has no tool that saves the project.** An applied change is saved by the app's autosave, like any other. Over MCP, `project_save` saves the open project at once.
- **Conversations stay on this Mac** and are not part of the project.

## See also

- [AI services](09-ai-services.md): who answers the Assistant, models, engines on this Mac, prices and what still goes online.
- [Agents and MCP](11-agents-and-mcp.md): the separate tools an outside agent can call.
- [Writing](02-writing.md): the script the story tools change.
- [Timing](03-timing.md): timeline Analyze.
- [Story design](04-story-design.md): characters, locations, props and costumes.
- [Shots and storyboard](05-shots-and-storyboard.md): shots, shot previews, the Studio and video takes.
- [Sound](06-sound.md): voices, line emotions and takes.
- [Production](08-production.md): schedule, production plan, budget, cast, crew and equipment.
- [Making a film](13-making-a-film.md): where the Assistant fits in preparing a film from start to finish.
