---
id: writing
title: "Writing: Script, Bubble and Scenes"
summary: Write the screenplay on the Script page or line by line in the Bubble view, organise scenes and sequences, and link script lines to shots.
order: 20
---

# Writing: Script, Bubble and Scenes

This chapter covers the three places where the film is written and organised. The **Script** section shows the whole film as one screenplay page. The **Bubble** view shows one scene as a conversation, line by line. The **Scenes** section shows each scene as a card and a page, and holds the canvas where script lines are linked to shots. All three are views of the same project: a line typed in one appears in the others.

This work comes first, before shots, sound and scheduling, and you return to it whenever the script changes. How long each line and scene lasts is a separate subject: see [Timing](03-timing.md).

Every section in this chapter is on the Free plan unless a section says otherwise. The locks are real: a signed-out session, a session after **Continue Offline** and a plan the app does not recognise all count as Free, so the Creator items in this chapter are locked for them (see [Getting started](01-getting-started.md#what-each-plan-locks)).

## At a glance

| You want to | Section |
|---|---|
| Open the screenplay page | [Open the Script section](#open-the-script-section) |
| Understand what the page shows | [Read the script page](#read-the-script-page) |
| Type in screenplay format with the keyboard | [Type in screenplay format](#type-in-screenplay-format) |
| Know which script edits are kept | [Know what the Script section saves](#know-what-the-script-section-saves) |
| Insert character, location and prop names | [Insert names with shortcut characters](#insert-names-with-shortcut-characters) |
| Add or split a scene while writing | [Add a scene from the script](#add-a-scene-from-the-script) |
| Remove a scene while writing | [Delete a scene from the script](#delete-a-scene-from-the-script) |
| Jump between scenes and to other sections | [Move around the script](#move-around-the-script) |
| Search the script | [Find and replace in the script](#find-and-replace-in-the-script) |
| Step back | [Undo in the script](#undo-in-the-script) |
| Scene numbers, pages, spelling, zoom | [Set up the script page](#set-up-the-script-page) |
| Page count and who speaks how much | [Check script length and statistics](#check-script-length-and-statistics) |
| Type Malayalam with an English keyboard | [Type Malayalam dialogue](#type-malayalam-dialogue) |
| Fountain, Final Draft or PDF file | [Export the script](#export-the-script) |
| Freeze scene numbers, coloured revisions | [Lock scene numbers and track revisions](#lock-scene-numbers-and-track-revisions) |
| Turn a screenplay PDF into a project | [Import a screenplay PDF](#import-a-screenplay-pdf) |
| Have the Assistant write or change the script | [Ask the Assistant to change the script](#ask-the-assistant-to-change-the-script) |
| See one scene as a conversation | [Open a scene in the Bubble view](#open-a-scene-in-the-bubble-view) |
| Add a spoken line | [Add a dialogue line](#add-a-dialogue-line) |
| Add what happens, a voice-over, a reminder or a sound | [Add an action, narration, note or sound note](#add-an-action-narration-note-or-sound-note) |
| Fix the words of a line | [Edit a line in place](#edit-a-line-in-place) |
| Insert exact names in an action or note | [Mention characters, locations, props and shots](#mention-characters-locations-props-and-shots) |
| Change speaker, order, colour or tags | [Change a dialogue line's details](#change-a-dialogue-lines-details) |
| Change tags, note type, sound type, volume | [Change an action, narration, note or sound note](#change-an-action-narration-note-or-sound-note) |
| Tag how a line feels | [Tag a line with Detect Emotion](#tag-a-line-with-detect-emotion) |
| See how a line will be spoken | [See a line's emotion](#see-a-lines-emotion) |
| Hear a line in the character's voice | [Voice a line from its bubble](#voice-a-line-from-its-bubble) |
| Change the order of a scene | [Reorder a scene](#reorder-a-scene) |
| Tie a gesture or sound to a line | [Attach an item to a dialogue line](#attach-an-item-to-a-dialogue-line) |
| See which shots cover a line | [See which shots cover a line](#see-which-shots-cover-a-line) |
| Lay the conversation out left and right | [Put a character's bubbles on the left or right](#put-a-characters-bubbles-on-the-left-or-right) |
| Remove a line | [Delete a line or item](#delete-a-line-or-item) |
| Add, rename and delete sequences and scenes | [Build sequences and scenes](#build-sequences-and-scenes) |
| See the whole film as cards | [Browse the scene grid](#browse-the-scene-grid) |
| Read and annotate one scene | [Work on a scene page](#work-on-a-scene-page) |
| Find where a scene field is set | [Where each scene field is set](#where-each-scene-field-is-set) |
| One establishing picture per scene | [Make a scene preview picture](#make-a-scene-preview-picture) |
| A free ink frame of the scene | [Draw a storyboard sketch of a scene](#draw-a-storyboard-sketch-of-a-scene) |
| Say which shot covers which line | [Link script lines to shots](#link-script-lines-to-shots) |
| Create characters from speaker names | [Detect characters from the script](#detect-characters-from-the-script) |
| Score a character's personality from the script | [Analyze a character from the script](#analyze-a-character-from-the-script) |
| A private second opinion on the project | [Get AI Insights on the project](#get-ai-insights-on-the-project) |

## Open the Script section

The Script section is a screenplay page (cream paper, Courier 12 pt) on which the whole film is read and typed as one continuous script. It is not a separate document: the page is rebuilt from the project's sequences and scenes every time it opens.

**Where:** the toolbar at the top of the window, the icon whose tooltip reads **Script** (second from the left). Or **View › Command Palette…** and choose **Go to Script**. A project must be open.

1. Click the **Script** icon.
2. The section has a strip of controls at the top, a **Scenes** column on the left, and the page. The page takes the keyboard at once.

The menu **View › Go to View** lists several sections but has no Script entry.

> **For agents:** `navigate` (Assistant tool) with `view: "script"` opens it and changes nothing in the project. An outside agent runs it with `assistant_run` (MCP): `tool: "navigate"`, `arguments: {"view": "script"}`.

## Read the script page

Every paragraph on the page has a type that sets its indent, capitals and weight. The type of the paragraph under the cursor is not named anywhere on screen; you tell it by the indent.

| Paragraph | How it looks | Where it comes from |
|---|---|---|
| Sequence heading | Bold grey capitals at the left margin | Each sequence that has a name |
| Scene heading | Bold capitals at the left margin | The scene's location text |
| Action | Plain text at the left margin | The scene's description (always the first paragraph under the heading), each action, and each narration |
| Character cue | Bold capitals, indented 2.2 in | The speaker of a dialogue line |
| Parenthetical | Indented 1.6 in, in round brackets | The dialogue line's tags, joined by commas |
| Dialogue | Indented 1.0 in, at most 3.5 in wide | The dialogue line's words |
| Transition | Bold capitals, right-aligned | Only what you type (not saved, see below) |
| Script note | Italic grey on yellow, written `[[…]]` | Each note in the scene |
| Sound cue | Italic dark blue, written `SFX: TYPE - description` | Each sound note in the scene |

The page is US Letter with a 1.5 in left margin and 1 in margins elsewhere. It is always cream with dark text, in light and dark mode. The font, margins and indents cannot be changed. Malayalam, Devanagari, Tamil, Telugu, Bangla, Kannada and Gujarati text is drawn in a matching system font.

How the page is put together:

- Scenes are numbered 1, 2, 3… across the whole film in story order.
- A scene heading is the scene's location in capitals. If the scene has no location, the sequence's location is used, and failing that the scene's name. A heading that starts with INT or EXT and contains " - " is shown as written. One that starts with INT or EXT but has no " - " gets " - DAY" added. Anything else becomes `INT. <TEXT> - DAY`.
- Inside a scene, dialogue, actions, narrations, notes and sound notes appear in their order numbers (the same order as the Bubble view).
- `(CONT'D)` is added to a character cue when the same character speaks two lines in a row with no action or narration between them.
- Narration looks the same as action. Nothing on the page tells them apart.
- Items attached to a dialogue line in the Bubble view (see [Attach an item to a dialogue line](#attach-an-item-to-a-dialogue-line)) are not shown on the page.
- A line's emotion (see [See a line's emotion](#see-a-lines-emotion)) is not shown on the page.

> **For agents:** `list_scenes` and `get_scene` (Assistant tools) read the same content as data; `get_scene` returns each dialogue line with the `[n]` index the editing tools need. Over MCP, `project_list` with `kind` `dialogue`, `action`, `narration`, `scene_note` or `sound_note` and a `scene` returns that scene's items with their ids and `chronology_number`, the order number the page sorts by; `project_get` with `kind: "scene"`, the scene's `id` and `full: true` returns the whole scene as it is stored, which is where a note's `title` and `content` are read. `project_overview` lists the sequences and scenes in story order. All three are read-only. `sound_lines_list` (MCP) returns dialogue lines only (id, scene, speaker, text, tags, emotion, take), and `sound_overview` lists the scenes.

## Type in screenplay format

The page follows the Final Draft way of moving between paragraph types, so you can write without the mouse.

**Where:** in the page. The **Shortcuts** button in the strip of controls lists the keys.

**Return** at the end of a paragraph starts the next one:

| After a | Return starts a |
|---|---|
| Scene heading | Action |
| Action | Action |
| Character cue | Dialogue |
| Parenthetical | Dialogue |
| Dialogue | Action |
| Transition | Scene heading |

Return in the middle of a paragraph splits it at the cursor.

**Tab** on an empty paragraph changes its type in place. On a paragraph with text it starts a new paragraph of the target type below.

| On a | Tab gives a |
|---|---|
| Scene heading | Action |
| Action | Character cue |
| Character cue | Transition |
| Parenthetical | Dialogue |
| Dialogue | Parenthetical |
| Transition | Scene heading |

**⌃1 to ⌃6** set the type of the current paragraph: 1 Scene heading, 2 Action, 3 Character cue, 4 Parenthetical, 5 Dialogue, 6 Transition. Changing to a scene heading or a transition puts the text in capitals. (The keys are Control, not Command as in Final Draft.)

**Backspace** at the start of a paragraph joins it to the one above, or removes a blank line above it. At the start of a scene heading it deletes the scene: see [Delete a scene from the script](#delete-a-scene-from-the-script).

**Paste** of several lines is handled as one edit; the extra lines arrive as action paragraphs. A selection or paste that would swallow a scene heading is refused, and nothing happens.

Before you rely on any of these, read the next section: several paragraph types can be typed but are not kept.

> **For agents:** no tool types into the page. The Assistant writes script content through the tools in [Ask the Assistant to change the script](#ask-the-assistant-to-change-the-script); an outside agent writes it with `project_put` (MCP), described in the same section.

## Know what the Script section saves

The page is rebuilt from the project whenever you open the section or another part of the app changes the project. Anything the project has no place for disappears at that moment. Text is written to the project half a second after you stop typing, and at once before Return, Tab and similar keys.

| You type or edit | What is kept |
|---|---|
| A scene heading | The scene's location becomes the whole heading, in capitals. The scene's name, time of day and weather do not change. |
| The first action paragraph under a heading | The scene's description |
| An existing action | That action's text |
| An existing narration | That narration's text |
| The character cue of an existing line | The line's speaker. A name that matches a character in any letter case is stored with that character's exact spelling. |
| The words of an existing line | The line's words |
| A new character cue | A new dialogue line for that speaker, with no words yet |
| A new dialogue paragraph | Fills the newest line that has a speaker and no words; otherwise makes a line with no speaker |
| A script note `[[…]]` | A note in the scene; the brackets and a leading "Note:" are removed. It appears in the Bubble view. |
| **A new action paragraph** (Return after an action, or pasted lines) | **Replaces the scene's description. No action is created.** |
| A parenthetical, new or edited | Nothing. Parentheticals are drawn from the line's tags. |
| A transition | Nothing. The project has no transitions. |
| A sound cue line | Nothing |
| A sequence heading | Nothing |
| A change of paragraph type with ⌃1–6 or Tab on an existing paragraph | The text is kept in the original item; the new type is not |

What this means when you write:

- Write new action in the Bubble view (or have the Assistant add it). Each new action paragraph typed on the script page overwrites the scene's description, so only the last one survives.
- Transitions, parentheticals and sound cues typed on the page are gone the next time the page is rebuilt, for example after you switch to another section and back. They are also absent from exports.
- A new dialogue line is numbered after the scene's last dialogue line, ignoring actions and narration, so after a rebuild it may not sit where you typed it. Check the order in the Bubble view.
- Nothing typed here changes a line's voice take, and a voiced line keeps the length of its take. A line with no take, and an action whose length was not set by hand, are timed from their words, so changing those words changes how long they last (see [Timing](03-timing.md)).

**What it saves:** the scene's location and description, and the speaker and words of dialogue lines, the text of existing actions and narrations, and notes. The project is marked as changed and saved by autosave.

> **For agents:** no tool types on the page. To write script content use the Assistant tools `add_dialogue`, `add_scene_action` and `add_narration`, which create real lines, or, over MCP, `project_put` with `kind` `dialogue`, `action` or `narration` and the `scene`. `project_put` writes the project itself, so an action it adds is a real action and does not replace the scene's description.

## Insert names with shortcut characters

One keystroke opens a list of the project's own names, so cues and headings stay consistent.

**Where:** type the character anywhere in the page.

1. Type the shortcut character. It is not inserted.
2. Keep typing to narrow the list. Names that start with what you typed come first.
3. Press ↑ or ↓ to move, **Return** to accept, **Esc** to cancel, or click a row.

| Character | List | What accepting does |
|---|---|---|
| `@` | The project's characters | Turns the paragraph into a character cue and starts a dialogue paragraph below it |
| `%` | The project's locations, plus every location already used in a heading | Inserts the name at the cursor |
| `$` | DAY, NIGHT, DAWN, DUSK, MORNING, AFTERNOON, EVENING, CONTINUOUS, LATER, MOMENTS LATER | Inserts the word at the cursor |
| `#` | CUT TO:, HARD CUT TO:, SMASH CUT TO:, FADE IN:, FADE OUT., DISSOLVE TO:, MATCH CUT TO:, JUMP CUT TO:, IRIS IN:, IRIS OUT: | Turns the paragraph into a transition with that text |
| `~` | phone ring, music plays, door slam, ambient noise, silence, gunshot, car engine, footsteps | Inserts the words at the cursor |
| `^` | The project's props, plus props already assigned to scenes | Inserts the name at the cursor |
| `/` | (no list) | Adds a script note paragraph `[[Note: ]]` below the current one |

**What it saves:** `@` and `/` create a dialogue line and a note once you type into them. `%`, `$` and `^` change only the text of the paragraph they are typed in. `#` makes a transition, which is not kept. `~` only inserts words; it does not create a sound note.

If the project has no characters, locations or props, `@`, `%` and `^` type themselves as ordinary characters. A literal `/` cannot be typed on the page.

> **For agents:** no tool does this; a person must do it in the app.

## Add a scene from the script

Adds a scene at the cursor and walks you through its heading. Because everything after the cursor moves into the new scene, this is also how you split a scene in two.

**Where:** in the page, **⌘⇧N**.

1. Put the cursor where the new scene starts and press ⌘⇧N. A heading reading `INT. ` and a grey placeholder **Scene description...** appear.
2. A location list opens. Pick a location, or type your own and press Return or Tab. Type `EXT` or `I/E` first to use that opening instead of `INT.`. The heading becomes `INT. LOCATION - `.
3. A time-of-day list opens. Pick one, type your own, or press Return with nothing typed to leave the time out.
4. The cursor moves to the placeholder. What you type there becomes the scene's description.

Esc on the location step with nothing typed removes the new scene and puts any moved lines back. Esc after typing keeps the scene.

**What it saves:** a new scene in the same sequence, right after the scene the cursor was in, named "Scene N" with the first unused number. Its location is the full heading, for example `INT. KITCHEN - NIGHT`. Lines after the cursor, and anything attached to them, move into it. If the project has no sequence, one named "Act 1" is created first.

The time you choose lives only inside the location text; the scene's separate time-of-day field is not set. The scene's name stays "Scene N": the heading is its location, not its name.

> **For agents:** `add_scene` (Assistant tool) adds a scene; give `name` and `sequence`, and optionally `after`, `description`, `location`, `time_of_day`, `weather`. It changes the project after approval and is free. It cannot split a scene. Over MCP, `project_put` with `kind: "scene"`, `sequence` (not needed when the project has one sequence), an `index` for its place among the sequence's scenes (0 is first; left out, it goes last) and `value` holding at least `name`, and `location` for the heading, creates a scene at once, with no approval, and spends nothing. To split a scene, create the new one and move each later item into it with `project_move` (MCP; `kind`, `id`, `scene`); attached items do not follow their line, so move those too.

## Delete a scene from the script

**Where:** three ways, which behave differently.

| How | Asks first | Can be undone |
|---|---|---|
| Right-click a row in the **Scenes** column › **Delete Scene** | Yes: "Delete Scene N?" | No |
| Right-click a scene heading in the page › **Delete Scene** | Yes: "Delete Scene?" | No |
| Backspace at the start of a scene heading, or forward-delete at the end of the paragraph before it | **No** | Yes, with ⌘Z |

Deleting a scene removes its dialogue, actions, narration, notes, sound notes and shots.

> **For agents:** `project_delete` (MCP) with `kind: "scene"` and the scene's `id` removes the scene and everything in it, at once and without a question; it spends nothing and leaves files on disk alone. No tool undoes it (the person can, with **Edit › Undo Agent Change**, also while the Script section is in front), so read the scene first with `project_get` (`full: true`). The Assistant cannot delete a scene.

## Move around the script

**Where:** the **Scenes** column on the left of the page, and the page itself.

- **Scenes column:** click a row (number and heading) to scroll to that scene; the heading flashes. The column cannot add, rename or reorder scenes.
- **Hold ⌘:** character cues and scene headings light up, with character pictures as badges.
- **⌘-click a character cue, a dialogue or a parenthetical:** opens that character.
- **⌘-click a scene heading:** opens the location, if the heading contains the name of one of the project's locations. Otherwise it opens the scene in the Bubble view.
- **⌘-click the scene description:** opens the scene in the Bubble view.
- **Double-click a scene heading:** opens the scene in the Scenes section.
- **⌘[ and ⌘]:** go back and forward through the sections you visited. The script returns to where you were.

Other sections can open the script at a given line: Option-click a scene card or a shot card in Scenes, or a block on the Timeline. The line is scrolled into view and flashes.

Action lines, notes, sound cues and transitions cannot be ⌘-clicked.

> **For agents:** `navigate` (Assistant tool) opens a view and can select a `scene`, `character` or `location` by exact name. It cannot scroll the script to a line.

## Find and replace in the script

**Where:** in the page, **⌘F** for Find and **⌥⌘F** for Find & Replace. Or open the command palette, type a word, and choose **Find "word" in the script**, which opens the Script section with the word already in the find bar.

This is the standard macOS find bar. It searches the text as displayed, so character cues and headings match in capitals.

Use **Replace All** with care: the app writes back the paragraph under the cursor after each change, and it is not confirmed that replacements in other paragraphs are all kept. Check the result after switching sections.

> **For agents:** no tool searches the script. `update_dialogue` (Assistant tool) rewrites one line by its `[n]` index. Over MCP, read the lines with `project_list` (`kind: "dialogue"`, optional `scene`; a listed text is cut at 400 characters), search them yourself, and rewrite one with `project_put` (`kind: "dialogue"`, the line's `id`, `value: {"text": "…"}`), which changes the project at once and spends nothing.

## Undo in the script

**Where:** in the page, **⌘Z** and **⇧⌘Z**.

The script has its own undo, separate from the rest of the app. It takes a snapshot before each structural edit: Return, a Backspace that joins paragraphs, Tab, ⌃1–6, paste, deleting across paragraphs, accepting a suggestion, a new scene, an inserted note. It keeps up to 50 snapshots.

What makes it fiddly:

- Plain typing inside a paragraph takes no snapshot. ⌘Z does not undo letter by letter: it returns to the state before the last structural edit and discards the typing since.
- A snapshot holds every sequence and scene, so an undo also reverts any other change made to scenes in the meantime.
- Deleting a scene through **Delete Scene** takes no snapshot and cannot be undone here.

> **For agents:** no tool does this; a person must do it in the app.

## Set up the script page

**Where:** the strip of controls above the page.

| Control | Starts | What it does |
|---|---|---|
| **Scene #** | On | Draws the scene number in both margins beside each heading |
| **Navigator** | On | Shows the **Scenes** column |
| **Pages** | Off | Shows the script as separate US Letter pages, 55 lines each, with a title page first. Off, the script is one continuous page with dashed page-break lines. |
| **Spelling** | Off | macOS spelling and grammar checking as you type |
| **Typewriter** | Off | Keeps the line you are typing in the middle of the window |
| **മലയാളം** | Off | See [Type Malayalam dialogue](#type-malayalam-dialogue) |
| Percentage, save and restore buttons | 200% | Pinch on the trackpad to zoom between 50% and 300%. The save button remembers the current zoom on this Mac; the restore button returns to it. |

The title page shows the project's name (or "Untitled Screenplay"), "written by" and the project's director, then the production company and genre.

None of these controls is stored in the project. All of them, and the zoom, go back to their starting values each time the section is rebuilt; the saved zoom is applied only when you press the restore button.

> **For agents:** no tool does this; a person must do it in the app.

## Check script length and statistics

**Where:** the left of the strip of controls: **~N pages**, **N words**, and a bar-chart button with the tooltip **Script statistics**.

Click the button for **Script Statistics**:

- **OVERVIEW:** Pages, Words, Scenes, Characters.
- **CONTENT BREAKDOWN:** dialogue words and action words, each with a percentage.
- **CHARACTER DIALOGUE:** the ten characters with the most lines, with lines and words for each.

How the numbers are worked out:

- Pages is the estimated number of lines divided by 55, rounded up. A scene heading counts 2 lines, a character cue 1, a parenthetical 1, a transition 2, action one line per 60 characters, dialogue one line per 35 characters.
- The word count beside the page count includes headings and cues. **Words** inside the popover leaves them out.
- **Characters** counts the different character cues in the script, not the characters defined in the project. A parenthetical counts as an extra line for its speaker.
- The counters update a little under a second after you stop typing.

The page count is not a running time. No minutes figure is shown, and the Timeline does not use it. For running time see [Timing](03-timing.md).

**What it saves:** nothing.

> **For agents:** no tool returns these statistics. `list_scenes` (Assistant tool) returns per-scene counts of lines, actions and shots; `project_overview` (MCP, read-only) returns the same counts for each scene and for the project, with each scene's length in seconds.

## Type Malayalam dialogue

Lets you type Malayalam with an English keyboard: each word you type in Latin letters is offered in Malayalam script.

**Where:** the **മലയാളം** check box in the strip of controls.

1. Tick the box.
2. Type a word in Latin letters. A list of up to five candidates appears.
3. Press **Space** or a punctuation mark (. ! ? , ; :) to accept the highlighted candidate. Press **1** to **5** to pick a candidate by number, ↑ and ↓ to move, **Return** to accept and start the next paragraph, **Esc** to keep the Latin letters.

**What it saves:** the Malayalam word replaces the typed word and is saved like any other text.

**Cost and plan:** free on every plan. It needs the internet and cannot run on this Mac: every word typed while the box is ticked is sent to the public Varnam service (api.varnamproject.com), which is not one of the app's AI services. Nothing on screen says so. Malayalam is the only language offered.

While the list is open the digits 1 to 5 choose a candidate and cannot be typed as text. If the network fails, the list does not appear and the Latin letters stay.

> **For agents:** no tool does this; a person must do it in the app.

## Export the script

**Where:** the right of the strip of controls: **Export Script**, then **Fountain (.fountain)**, **Final Draft (.fdx)** or **PDF (.pdf)**.

1. Choose a format.
2. Choose where to save. The file name starts as the project's name.

The file is built from the project, not from the text on screen. Anything the page did not keep (transitions, typed parentheticals, sound cue lines) is not in it. When the script is locked, exports carry the locked scene numbers and revision marks, which the page does not show.

**What it saves:** one file where you choose. Nothing in the project changes. If the file cannot be written, no message appears.

**Cost and plan:** Fountain and PDF are on every plan. Final Draft needs Creator; below that the row shows a lock.

> **For agents:** no tool exports a script; a person must do it in the app.

## Lock scene numbers and track revisions

Once a script goes to the crew, scene numbers must not change. Locking freezes them. After that, changes are tracked in coloured rounds and new scenes get letter numbers such as 22A.

**Where:** **File › Script Revisions › Lock Scene Numbers** and **Start Next Colored Revision**. The command palette has **Lock Scene Numbers** before locking and **Start Blue Revision** (or the next colour) afterwards. There is no revision control in the Script section itself.

1. Choose **Lock Scene Numbers**. Every scene gets its number in story order, and the draft becomes White.
2. Keep writing. A scene whose content has changed shows a small coloured dot beside its number in the Navigator's **Outline** tab (tooltip **Changed in a revision round**).
3. Choose **Start Next Colored Revision**. Changed and new scenes are stamped with the next colour, new scenes get their numbers (between 22 and 23: 22A, 22B; before scene 1: A1, B1), and a new round opens.

Colours after White: Blue, Pink, Yellow, Green, Goldenrod, Buff, Salmon, Cherry, then 2nd Blue, 2nd Pink and so on.

A scene counts as changed when its name, location, description, any dialogue line's speaker or words, any action's text or any narration's text differs. Shots, notes, sound notes, tags, durations and voice takes do not count.

In exports, Fountain headings carry the number as `#22A#`. PDF and Final Draft headings start with the number and end with ` *` when the scene changed in the current round.

**What it saves:** the current revision colour, the history of rounds and each scene's locked number and colour, in the project.

**Cost and plan:** Creator. Below that the commands stay visible and open the upgrade prompt.

> **For agents:** no tool does this; a person must do it in the app.

## Import a screenplay PDF

Turns a finished screenplay PDF into a populated project: characters, locations, props, and scenes with dialogue, actions, shots and sound notes.

**Where:** the Projects screen: **Import Screenplay** when there are no projects, or **Import** in the header.

1. Click the button and choose one PDF. No other file type is accepted.
2. **Importing Screenplay** shows five passes: metadata, characters, production elements, scene breakdown, then scene content with one AI request per scene.
3. **Screenplay Imported** lists what was created and the new project opens on Overview. A failure shows **Import Error**.

The project is named after the PDF, with trailing words such as "- Screenplay", "Script" or "- Draft" removed.

**What it saves:** a new project folder. All scenes go into one sequence named "Main Sequence"; acts are not detected. Each scene gets a name ("Scene N - …"), description, location, lines in order, actions, shots linked to their lines, sound notes, a summary and an emotional tone. Characters get traits, colours, costumes and relationships.

**Cost and plan:** Free plan. It uses the app's online text service and always Google Gemini, whatever text service you chose in Settings. It cannot run on this Mac. You must be signed in; usage is metered by the server. The Assistant quotes about $0.05 for the same import (read 2026-12-27).

Things to know before importing:

- A scanned PDF with no text layer fails with "No text could be extracted from the PDF. It may be an image-only PDF." A password-protected PDF cannot be opened.
- If one scene's content request fails, that scene arrives with no dialogue, actions or shots, and the import still reports success.
- The import sets no durations. Every length in an imported project is the Timeline's estimate: see [Timing](03-timing.md).
- The director field is filled with whatever name the title page gives, which is often the writer.

> **For agents:** `import_screenplay` (Assistant tool) takes `path`, the PDF's file path on this Mac. Unlike the button, it **replaces the open project's** sequences, scenes, characters, locations and props instead of making a new project. It needs approval, spends about $0.05, and takes one to two minutes. Over MCP, `assistant_run` with `tool: "import_screenplay"` runs it at once, with no approval card: ask the person before you replace their project.

## Ask the Assistant to change the script

The Script section has no rewrite, continue or generate button. Script changes by AI go through the in-app Assistant, which proposes each change on a card for you to approve.

**Where:** the Assistant chat: double-tap **Shift**, or **⌘⇧Space**.

| Tool | What it does |
|---|---|
| `add_sequence` | Adds a sequence (an act or chapter) |
| `add_scene` | Adds a scene to a named sequence, optionally after a named scene |
| `update_scene_description` | Replaces a scene's description |
| `update_scene_fields` | Sets a scene's time of day, weather, location, status or notes |
| `add_dialogue` | Adds a line to a scene, at an index or at the end |
| `update_dialogue` | Rewrites one line |
| `move_dialogue` | Moves a line within its scene |
| `add_scene_action` | Adds an action |
| `add_narration` | Adds a narration |

A whole scene is drafted as one `add_scene` and a batch of the add tools on one card.

**What it saves:** sequences, scenes, lines, actions and narrations in the project, after you apply the card. **Undo assistant changes** puts back the project as it was before the most recent card.

**Cost and plan:** these tools are on the Free plan and cost nothing beyond the chat itself. They need an online chat service: with the Assistant set to the model on this Mac it can talk about the script but cannot change it.

Check the order after the Assistant adds lines. Lines it adds carry no order number, so on the script page, in the Bubble view and on the Timeline they sort to the top of the scene, dialogue first, then actions, then narration. `move_dialogue` does not change order numbers either. Drag the lines into place in the Bubble view.

The Assistant cannot delete a line, a scene or a sequence, rename a scene or a sequence, or change an action or narration once added.

`add_scene` and `update_scene_fields` store `time_of_day` in the scene's time-of-day field, which the script heading does not show. For a heading that reads "INT. KITCHEN - NIGHT", put the whole heading in `location` as well.

> **For agents:** all nine are Assistant tools; they find scenes and characters by exact name, change the project after approval and are free. None is reachable over MCP. An outside agent writes the script with `project_put` (MCP) instead: give `kind` (`sequence`, `scene`, `dialogue`, `action`, `narration`, `scene_note` or `sound_note`), the `sequence` for a new scene or the `scene` for a new item inside one, and `value` with the project file's keys, such as `character` and `text` for a line; with `id` it changes an existing item. Several changes go in `items` and are kept all or none. It changes the project at once, with no approval card, and spends nothing. A new line, action, narration or note gets the next `chronology_number` of its scene, so it lands at the end and keeps its place. `project_move` and `project_delete` (MCP) move and remove items; `sound_line_direct` (MCP) remains the tool for a line's emotion. Parameters are in [Agents and MCP](11-agents-and-mcp.md#tools-the-project) and the keys in [Project file](12-project-file.md#dialogue-actions-and-narration).

## Open a scene in the Bubble view

The Bubble view shows one scene like a chat: each spoken line is a coloured bubble with the character's picture, and actions, narration, notes and sound notes are small pills between the lines. It is the quickest place to write and reorder a scene line by line, and the place to add action.

**Where:** the toolbar at the top of the window, the icon whose tooltip reads **Bubble**; or **View › Go to View › Bubble View**. The bar at the top of the view reads **Bubble View** with the scene's name under it.

The Bubble view follows the Timeline's playhead: while the film plays, or when you click the Timeline's ruler, it opens the scene and lights the line, action or narration the playhead is over, and selecting a dialogue line moves the playhead to it. The Script scrolls to the same item. See "See what the playhead is over in every view" in `03-timing.md`.

The Bubble view has no scene list of its own. It shows the scene selected in the Navigator's **Outline** tab on the left:

1. Click a scene in the **Outline** tab. (⌘-double-click a scene there to select it and open the Bubble view in one step.)
2. With no scene selected, the view opens the first scene of the first sequence that has scenes.

Other ways in: **Open in Bubble View** on a scene page; a double-click on a block on the Timeline or on a script item in Scene Connections, or a jump from a line in Sound, each of which also lights the matching bubble for a moment.

What a scene is made of:

| Item | Looks like | What it is for |
|---|---|---|
| Dialogue | A bubble in the character's colour | A spoken line: speaker, words, tags, emotion, voice take |
| Action | An orange pill | What happens |
| Narration | A purple pill | A voice-over |
| Note | An amber pill | A reminder for the production: text, an image, a link or a YouTube address |
| Sound note | A teal pill | A sound idea: ambience, music, an effect, a treatment of a voice |

Dialogue, free-standing actions and narration take screen time; notes and sound notes do not (see [Timing](03-timing.md)).

The top bar, left to right:

- **Dialogue**, **Actions**, **Narration**, **Notes**, **Sound**: click to hide or show that kind of item. All start on. A hidden kind keeps its place in the order.
- A picture button (tooltip **Show location background**): see Known limits.
- **Shortcuts**: the keyboard shortcuts of this view.
- A plus-bubble button (tooltip **Add Dialogue**).

From a bubble you can also reach other sections: double-click the character's picture to open that character in Story Design. Clicking a dialogue line tells the Assistant which line you mean when you next talk to it.

**What it saves:** looking changes nothing. Every edit described below goes straight into the scene and is saved by autosave. The filter buttons are not remembered. Scene fields (name, location, time of day) cannot be edited here.

> **For agents:** `navigate` (Assistant tool) with `view: "bubble"` and `scene` (exact name) opens it. `get_scene` (Assistant tool) reads the scene's lines, actions and shots as data. Over MCP, `project_get` with `kind: "scene"`, the scene's `id` and `full: true` reads everything in the scene, read-only; `assistant_run` (MCP) with `navigate` opens the view.

## Add a dialogue line

**Where:** three ways, all of which open the **Choose Character** picker: the plus-bubble button in the top bar; **⌘D**; or right-click empty space in the list › **Add Dialogue**.

1. Open the picker. Each character shows a picture, a name and a number (1 to 9, then 0 for the tenth; none after that).
2. Click a character, press its number, or move with ← → and press **Return**. **Esc** closes the picker.
3. For someone who is not in the list, click **New**, type in the **Name** field and press Return.
4. The new bubble appears at the end of the scene, ready for typing. Type the line and press Return.

**What it saves:** a new dialogue line at the end of the scene. **New** also adds a character to the project, with the next colour from a fixed list of 15; a name that already exists in any letter case is reused.

New lines always go to the end of the scene. Move them afterwards: see [Reorder a scene](#reorder-a-scene).

> **For agents:** `add_dialogue` (Assistant tool) adds a line; give `scene`, `character`, `text` and optionally `at_index`. It changes the project after approval and is free. It warns when the character is not in Story Design; `add_character` (Assistant tool) adds one. Over MCP, `project_put` with `kind: "dialogue"`, `scene` and `value` holding `character` (the speaker's name, spelled as on the character) and `text` adds a line at the end of the scene, or elsewhere when you give `chronology_number`. It changes the project at once, with no approval, and spends nothing. It does not check the name: `project_check` (MCP) reports speakers who are not characters, and `project_put` with `kind: "character"` and a `name` creates one.

## Add an action, narration, note or sound note

**Where:** right-click empty space in the list, or use the shortcut.

| Item | Menu | Shortcut | Starts as |
|---|---|---|---|
| Action | **Add Action** | ⌘⇧A | Empty; placeholder "Action description..." |
| Narration | **Add Narration** | ⌘⇧N | Empty; placeholder "Narration text..." |
| Note | **Add Note** | ⌘⇧O | A text note; placeholder "Note content..." |
| Sound note | **Add Sound Note** | ⌘⇧S | An ambient sound at volume 100; placeholder "Sound description..." |

1. Choose the item. A pill appears at the end of the scene, ready for typing.
2. Type and press Return.

**What it saves:** a new action, narration, note or sound note at the end of the scene.

> **For agents:** `add_scene_action` and `add_narration` (Assistant tools) take `scene` and `text`, change the project after approval and are free. `sound_note_add` (MCP) adds a sound note; give `scene` and `description`, optionally `kind`, `level`, `loop`, `fadeIn`, `fadeOut`, `file`. It changes the project at once and is free. `project_put` (MCP) with a `scene` adds any of the four: `kind: "action"` with `description`, `kind: "narration"` with `text`, `kind: "scene_note"` with `note_type`, `title` and `content`, or `kind: "sound_note"` with `description` and `sound_type`. It changes the project at once, with no approval, and spends nothing. The Assistant has no tool that adds a note.

## Edit a line in place

**Where:** on the bubble or pill itself.

- **Dialogue:** click the bubble once and type. Return, or a click elsewhere, saves.
- **Action, narration, note, sound note:** double-click the text and type. Return, or a click elsewhere, saves.
- A note that has a title edits the title in place; a note without one edits its content.

**What it saves:** the words of the line, the action's or narration's text, the note's title or content, or the sound note's description.

Changing a line's words does not clear or re-make its voice take. The old take keeps playing until you regenerate it.

A dialogue line whose stored text carries HTML formatting is shown and edited as plain text; saving an edit stores plain text.

> **For agents:** `update_dialogue` (Assistant tool) rewrites one line; give `scene`, `index` (the `[n]` from `get_scene`) and `text`. It changes the project after approval and is free. The Assistant cannot change an action, a narration or a note once added. Over MCP, `project_put` with the item's `kind` and `id` changes the words: `text` on a `dialogue` or a `narration`, `description` on an `action`, `title` or `content` on a `scene_note`. It changes the project at once, with no approval, and spends nothing; like an edit in the app, it leaves a line's voice take as it was. `sound_note_update` (MCP) changes a sound note's description.

## Mention characters, locations, props and shots

While typing an action, narration, note or sound note, one character opens a list of the project's names.

**Where:** the text field of those four pills while editing in place.

| Type | List |
|---|---|
| `@` | **Characters** |
| `#` | **Locations** |
| `$` | **Props** |
| `&` | **Continuity shots**: the current scene's shots, as "Shot #N" |

Keep typing to narrow the list (up to five matches), ↑ ↓ to move, Return or a click to insert, Esc to close. The symbol, the name and a space are inserted.

**What it saves:** only the text. A mention does not link the item to the character, location, prop or shot.

Dialogue bubbles do not offer mentions. Location angles are not in the list, only location names.

> **For agents:** no tool does this; a mention is plain text, so a tool that writes the text can include `@Name` itself.

## Change a dialogue line's details

**Where:** hover a dialogue bubble and click the pencil, or right-click › **Edit Dialogue**. The window is titled **Edit Dialogue**.

| Field | What it sets |
|---|---|
| **CHARACTER** | Click a character's picture to give the line to that character |
| **ORDER** | The line's order number, with − and +, minimum 1. Saving a changed number reorders the scene. |
| **BUBBLE COLOR** | The character's colour |
| **DIALOGUE** | The words |
| **TAGS** | Tags, each with an × to remove, and a field **Add tags (comma separated)...** |
| **AUDIO** | Shown only when the line has a voice take or a hand-set length. Read-only: the length in seconds and the take's file name. |

Press **Save** (Return) or **Cancel** (Esc).

**What it saves:** the line's speaker, words, tags and order number. **BUBBLE COLOR** changes the character's colour everywhere in the project, at the moment you pick the colour, and **Cancel** does not put it back.

This window has no field for the line's emotion and none for its length. The emotion is edited in Sound; the length is set on the Timeline.

> **For agents:** `update_dialogue` (Assistant tool) changes only the words. Over MCP, `project_put` with `kind: "dialogue"` and the line's `id` sets `character` (the speaker), `text`, `tags` (the whole list) and `chronology_number` (the order number); it changes the project at once, with no approval, and spends nothing. Setting `chronology_number` moves only that line: the other items are not shifted as they are by **ORDER**. The colour belongs to the character: `project_put` with `kind: "character"` and `color` (a hex code).

## Change an action, narration, note or sound note

**Where:** hover the pill and click the pencil, or right-click › **Edit** (action, narration), **Edit Note** or **Edit Sound Note**.

| Window | Fields |
|---|---|
| **Edit Action** | **Description**; **Tags** (comma separated); **Characters** (comma separated) |
| **Edit Narration** | **Text**; **Tags** |
| **Edit Note** | **Title**; **Content**; **Type**: Text, Image, Link or YouTube |
| **Edit Sound Note** | **Description**; **Sound Type**: Ambient, Music, Effects or Dialogue SFX; **Volume** 0 to 100%; **Tags** |

A link or YouTube note also has **Open Link** in its right-click menu, which opens the note's content as a web address. A sound note with a reference address has **Open Reference**.

**What it saves:** the fields in the table.

A sound note's loop, fades, start and end, and sound file cannot be set here; set them in Sound or with the MCP tools. Narration cannot be voiced from the Bubble view.

> **For agents:** `sound_note_update` (MCP) changes a sound note's `description`, `kind`, `level`, `loop`, `fadeIn`, `fadeOut` or `file`; `sound_note_remove` (MCP) deletes one; `sound_notes_list` (MCP) lists them with their ids. All are free and change the project at once. `project_put` (MCP) with the item's `kind` and `id` sets the fields of the other three windows: `description`, `tags` and `characters` on an `action`; `text` and `tags` on a `narration`; `title`, `content` and `note_type` (`text`, `image`, `link` or `youtube`) on a `scene_note`. A list is replaced whole. It is free and changes the project at once. The Assistant cannot edit an action, a narration or a note.

## Tag a line with Detect Emotion

Tags are one to three short words under a line that say how it feels: angry, tender, pleading. You type them by hand in **Edit Dialogue**, or let AI guess them. The script page shows them as the line's parenthetical, and they are what the voice is told when the line has no emotion written (next section).

**Where:** hover a dialogue bubble › **Detect** (or **Re-detect** when the line has tags); or right-click › **Detect Emotion** / **Re-detect Emotion**.

1. Click **Detect**. A small spinner shows.
2. The tags are replaced when the answer arrives.

The AI sees only the line's words and the speaker's name, not the scene.

**What it saves:** the line's tags, replaced by one to three lower-case words. Tags you typed by hand, including screenplay marks such as O.S. or V.O., are wiped.

**Cost and plan:** one small text request. No plan check. It goes to the service chosen for **Dialogue Voices**, not the one chosen for text. With Google Gemini (the default voice service) that is an online request and you must be signed in. What happens when the voice service is **On this Mac** or ElevenLabs is not confirmed.

Despite the button's name, this writes tags, not the line's emotion. If the request fails, nothing is shown and the tags do not change.

> **For agents:** no tool runs **Detect Emotion**. To write tags yourself, use `project_put` (MCP) with `kind: "dialogue"`, the line's `id` and `value: {"tags": ["…"]}`: the list replaces the line's tags, changes the project at once and spends nothing. `sound_lines_list` and `project_list` with `kind: "dialogue"` (both MCP) return each line's tags; `get_scene` (Assistant tool) returns a line's speaker and words only.

## See a line's emotion

A line's emotion is a short direction for the voice, for example "low and shaken, slows on the last words". The bubble shows it in italics, in round brackets, under the character's name. When the line is voiced, the emotion is what the voice is told; a line with no emotion is voiced from its tags.

**Where:** on the dialogue bubble. It cannot be typed in the Bubble view. You write or rewrite it in Sound (see [Sound](06-sound.md)), or it is written for you the first time the line is voiced:

1. Voice a line that has no emotion (next section).
2. The app first asks the text service to read the whole scene and write the emotion, then voices the line with it.

The text service is given the film's name, genre and logline, the previous scene's summary, this scene's place, time, weather, description and notes, each speaker's voice and character notes, and every line, action and narration in order. It returns 6 to 20 words in English, about the voice only.

**What it saves:** the line's emotion. An emotion that is already there is kept.

**Cost and plan:** one text request per scene. It always goes to an online text service, even when text is set to run on this Mac, so it needs the network and a signed-in session. No plan check. The switch that controls it is **Direct each line from its scene before voicing** in Sound's settings and **Direct each line from its scene first** in Playback's voice-all popover; it is on unless you turn it off. With it off, or if the request fails, the line is voiced from its tags.

Tags that are screenplay marks and not sounds (O.S., V.O., cont'd, beat, pause, into phone) are never sent to the voice.

> **For agents:** `sound_line_direct` (MCP) sets one line's emotion; give `line` (the id from `sound_lines_list`) and `direction`; an empty `direction` clears it. Free; changes the project at once. `sound_lines_direct` (MCP) has the text service write emotions from the scenes; give `scene` or `lines`; it spends one text request per scene. `sound_lines_list` with `show: "undirected"` (MCP) finds lines with none. The tools call the emotion a "direction".

## Voice a line from its bubble

Hear a line in the character's voice and keep that recording as the line's take.

**Where:** on a dialogue bubble: the buttons that appear in its header when you hover, and its right-click menu.

1. With no take yet: hover › **Generate** (tooltip **Generate voice audio**), or right-click › **Generate Voice**, or ⌘-click the bubble.
2. The header shows a spinner and **Generating...**. The take plays as soon as it arrives; a stop button shows while it plays.
3. With a take: a green play button (tooltip **Play saved audio**) and, on hover, a circular-arrow button (tooltip **Regenerate voice**); or right-click › **Play Voice** / **Regenerate Voice**.

A failure shows the alert **Voice Generation Error** with the service's message.

Which voice speaks: the character's cast voice. For a character with none, the voice the project's casting would give them, and failing that Kore for a female character and Charon for anyone else. The voice is also told the character's voice style, tone, personality, pace, accent, age and gender, and the line's emotion.

**What it saves:** a sound file in the project folder under `assets/audio/dialogues/`, named after the line, and the line's take. If the line had no emotion and one was written, that too. Regenerating overwrites the same file. Voicing changes how long the line lasts: a voiced line lasts as long as its take plus 0.15 seconds, unless its length was set by hand on the Timeline (see [Timing](03-timing.md)).

**Cost and plan:** Creator ("AI dialogue voice"). It uses the service chosen for **Dialogue Voices** in Settings:

| Service | Runs | Cost |
|---|---|---|
| **Google Gemini** (default) | Online; you must be signed in | $0.30 per 1,000 characters of dialogue (read 2026-12-27) |
| **ElevenLabs** | Online; you must be signed in | The same estimate |
| **On this Mac** | A downloaded voice model on this Mac; nothing is sent | Free |

Writing a missing emotion first costs one more text request, online (previous section).

What makes it fiddly:

- The project must be saved to a folder. In a project with no folder the line is spoken once and nothing is kept.
- A take made here is not added to the list of takes that Sound keeps for the line, and regenerating here replaces the file without keeping the old take. To compare takes, voice the line in Sound.
- For a character with no cast voice, the voice chosen here is not stored on the character. Cast voices in Sound first so every take of a character uses the same voice.
- If the saved file is missing from disk, the play button makes a new take.

> **For agents:** `sound_lines_voice` (MCP) voices lines; give `scene`, `character` or `lines` (ids), at most 60 lines per call; `regenerate` re-makes existing takes and `direct` (on by default) writes missing emotions first. It changes the project and spends about $0.30 per 1,000 characters unless dialogue is voiced on this Mac; MCP calls run at once, with no approval step. `sound_line_voice_plan` (MCP) shows, without spending, which service will speak a line and what it will be told. The Assistant's equivalent is `generate_dialogue_audio` (`scene`, optional `index`, `regenerate`): Creator, needs approval.

## Reorder a scene

The order of items in the Bubble view is the order of the scene everywhere: on the script page, on the Timeline and in Playback.

**Where:** three ways.

- **Drag** a bubble or pill into the thin gap between two rows. A blue line shows where it will land. The gap after the last row moves it to the end.
- **Type a number:** click the **#N** badge on a dialogue (double-click it on a pill), type a number and press Return.
- **Edit Dialogue › ORDER:** press − or +, then **Save**.

The moved item takes the new number, and every item between the old and the new position shifts by one.

**What it saves:** the order numbers of the scene's items. The Timeline rebuilds.

Dragging is the dependable way. The badge shows a running count across the whole film, but the box you type into holds the item's stored order number, and new items are numbered after the highest number in the whole project. In a later scene the stored numbers can be far from 1, 2, 3, so typing a small number sends the item to the top.

In the app an item cannot be moved to another scene. An outside agent can move one: see the block below.

> **For agents:** `move_dialogue` (Assistant tool) moves a line from `from_index` to `to_index` within `scene`; it needs approval and is free. It reorders the stored list but does not change the order numbers the views sort by, so the visible order may not change. Over MCP, the order number is `chronology_number`, one run shared by a scene's lines, actions, narrations, notes and sound notes: set it with `project_put` (the item's `kind` and `id`, `value: {"chronology_number": 4}`). Only that item changes, so renumber every item that has to shift, in one `items` call. `project_move` (MCP) with `scene` moves a line, action, narration or note into another scene; its `index` changes the stored list position only, not the visible order. Both change the project at once, with no approval, and spend nothing.

## Attach an item to a dialogue line

Ties an action, narration, note or sound note to the spoken line it belongs with: a gesture during the line, a sound under it. An attached item hangs under the bubble on a thin connector and travels with the line.

**Where:**

- Drag a pill onto a dialogue bubble. A green outline shows it will attach.
- Or right-click a dialogue › **Add Connected** › **Action**, **Narration**, **Note** or **Sound Note**.
- Or right-click the attached group › **Add Action**, **Add Narration**, **Add Note** or **Add Sound Note**.

To detach: right-click the attached item › **Disconnect from Dialogue**, or drag it into a gap between rows.

**What it saves:** which line the item belongs to.

What attaching changes elsewhere:

- An attached action or narration takes no screen time of its own (see [Timing](03-timing.md)).
- Attached items are not shown on the script page.
- Linking the line to a shot in Scene Connections links its attached actions and narrations too.

A dialogue cannot be attached to another dialogue. An attached item's order number cannot be edited.

> **For agents:** `project_put` (MCP) with `kind` `action`, `narration`, `scene_note` or `sound_note`, the item's `id` and `value: {"parent_dialogue_id": "<the line's uuid>"}` attaches it to a line of the same scene; `"parent_dialogue_id": null` detaches it. It changes the project at once, with no approval, and spends nothing. The Assistant cannot attach a chosen item: `analyze_timeline` (Assistant tool, Creator, spends, needs approval) lets the AI regroup actions and narrations under lines as one of its passes; see [Timing](03-timing.md).

## See which shots cover a line

**Where:** the small chip at the top-right corner of every dialogue, action and narration. Notes and sound notes have none.

- **Link shot** (grey): no shot covers this item.
- **SH 3, 5**: the numbers of the shots that cover it.

Click the chip to open **Scenes › Connections** with this item lit. **⌘[** brings you back.

**What it saves:** nothing. Links are made in [Link script lines to shots](#link-script-lines-to-shots).

Shot numbers on the chip are sorted as text, so 10 comes before 2.

> **For agents:** `get_scene` (Assistant tool) returns the scene's shots, without their links. Over MCP, `project_list` with `kind: "shot"` and `scene` returns each shot's `linked_dialogue_ids` and `linked_action_ids` (the `uuid`s of the lines and actions it covers), and `project_get` with `kind: "shot"` adds `linked_narration_ids`; find the line's `uuid` in those lists. Both are read-only. No tool answers the question for one line directly.

## Put a character's bubbles on the left or right

**Where:** right-click a dialogue › **Move … to Left** or **Move … to Right**; the menu item carries the character's name, for example **Move Anna to Left**.

The scene's primary character sits on the left and everyone else on the right. The menu item flips the side for the named character.

**What it saves:** nothing in the project. The choice is kept in the app's own settings on this Mac, by character name, for all projects. It does not travel with the project to another Mac or to the iPad.

Nothing in the app sets a scene's primary character; only a screenplay import does. In a scene written by hand, every bubble starts on the right.

> **For agents:** no tool flips a character's side: that choice is kept on this Mac, outside the project. `project_put` (MCP) with `kind: "scene"`, the scene's `id` and `value: {"primary_character": "<the character's exact name>"}` sets the scene's primary character, whose bubbles start on the left; it changes the project at once and spends nothing.

## Delete a line or item

**Where:** right-click any bubble or pill › **Delete**.

There is no confirmation. **Edit › Undo** (⌘Z) puts the item back.

**What it saves:** the item is removed from the scene.

Deleting a dialogue line does not delete its sound file. It also does not detach or delete the items attached to it: they stay in the project but are no longer shown anywhere in the Bubble view. Detach them first if you want to keep them.

> **For agents:** `project_delete` (MCP) with `kind` `dialogue`, `action`, `narration` or `scene_note` and the item's `id` removes it at once, with no approval; it spends nothing. As in the app, the items attached to a deleted line stay in the project and the sound file stays on disk. No tool undoes it; the person can, with **Edit › Undo Agent Change**. The Assistant cannot delete any of these. `sound_note_remove` (MCP) deletes a sound note; `sound_line_clear_take` (MCP) forgets a line's take and keeps the line.

## Build sequences and scenes

A sequence is a named group of scenes: an act or a chapter. A scene holds everything that happens in one place and time: its lines, actions, narration, notes, sound notes and shots. You build this structure in the Navigator panel, not in the Scenes section.

**Where:** the Navigator panel on the left of the window, **Outline** tab.

To add a sequence:

1. Click **New Sequence** at the bottom of the outline. (In an empty project, click **Create Sequence**, which adds one named "Act 1".)
2. Type into **Sequence name** and press Return. Esc, or an empty name, cancels.

To add a scene:

1. Expand a sequence and click **New Scene**.
2. Type into **Scene name** and press Return. The scene is named "Scene N" if you leave the field empty, otherwise "Scene N - what you typed". N is the number of scenes in the whole project plus one.

The new scene goes to the end of its sequence with the status Planning.

| Right-click | Items |
|---|---|
| A sequence | **Move Playhead Here**, **Analyze Timeline...**, **Delete Sequence** |
| A scene | **Rename Scene**, **Move Playhead Here**, **Analyze Timeline...**, **Delete Scene** |

**Delete Sequence** asks first and deletes every scene inside it. **Delete Scene** asks first. Both alerts say the deletion cannot be undone. **Move Playhead Here** and **Analyze Timeline...** belong to the Timeline: see [Timing](03-timing.md).

In the outline, a click selects a scene, a double-click opens it in the Scenes section, and a ⌘-double-click opens it in the Bubble view. Each scene row shows the scene number (the locked number once the script is locked), the place and time read from its location, and its number of shots. Drag a scene row onto an element of the Vision Board to pin the two together.

**What it saves:** the project's sequences and scenes.

What you cannot do here or anywhere else in the app: rename a sequence, edit a sequence's description, reorder sequences, reorder scenes, or move a scene to another sequence. To place a scene somewhere other than the end, add it from the script at the cursor ([Add a scene from the script](#add-a-scene-from-the-script)) or have the Assistant add it after a named scene. An outside agent connected over MCP can do each of these: see the block below.

Keep scene names unique. Several parts of the app find a scene by its name, and the scene's picture folder is named after it. After you delete a scene, the next new scene can get a number that is already in use.

> **For agents:** `add_sequence` (`name`, optional `description`) and `add_scene` (`name`, `sequence`, optional `after`, `description`, `location`, `time_of_day`, `weather`) are Assistant tools; names must not already exist; they change the project after approval and are free. The Assistant cannot rename, reorder or delete a sequence or a scene. Over MCP, `project_overview` lists every sequence and scene in story order with their ids. `project_put` with `kind: "sequence"` (`name`, `description`) or `kind: "scene"` (`sequence`, and `name` in `value`) creates one, and with `id` renames it or sets its description. `project_move` gives a sequence or a scene a new place with `index` (0 is first) and moves a scene into another `sequence`. `project_delete` removes a sequence with all its scenes, or a scene with everything in it. All three change the project at once, with no approval, and spend nothing; nothing checks that a name is unique, and a scene's picture folder does not follow a rename.

## Browse the scene grid

A wall of cards, one per scene: picture, heading, status, who is in it and how much material it holds.

**Where:** the toolbar icon whose tooltip reads **Scenes**, then the **Scenes** tab (the other tab is **Connections**).

- **Search scenes...** filters on scene name, description and notes.
- The sequence menu (**All Sequences** to start) shows one sequence.
- Click a card to open the scene page. **Option-click** a card to jump to that scene in the script.
- The card of the scene the Timeline's playhead is in has a coloured ring and is scrolled into view; opening a scene's page moves the playhead to that scene. See "See what the playhead is over in every view" in `03-timing.md`.

Each card shows the scene preview picture, the scene number, the heading split into INT or EXT, place and time, a status pill, a two-line summary (the About text, or the description), up to four character pictures, counts of dialogues, actions, narrations, shots and notes, and the scene's strongest emotion when it has one. Hover the picture for the picture buttons: see [Make a scene preview picture](#make-a-scene-preview-picture).

The heading on a card is read from the scene's one location text: a leading INT. or EXT. becomes the prefix, and the text after " - " becomes the time. "INT. KITCHEN - DAY" shows as INT, Kitchen, Day.

**What it saves:** nothing by browsing. Scenes cannot be created, deleted, renamed or reordered from the grid.

> **For agents:** `list_scenes` (Assistant tool) returns every sequence and scene with status and counts. Over MCP, `project_overview` returns every sequence and scene with ids, counts and seconds, and `project_list` with `kind: "scene"` adds each scene's `location`, `time_of_day`, `weather` and `production_status`; both are read-only. `navigate` (Assistant tool) with `view: "scenes"` and `scene` (exact name) opens the Scenes section with that scene selected.

## Work on a scene page

One page per scene: the picture, the facts, the start of its script, its shots, who is in it, its emotional tone, props and notes.

**Where:** **Scenes** › click a card; or double-click a scene in the Navigator's Outline. **‹ Scenes** at the top goes back to the grid.

What you can edit on the page:

| Card | Field | What it is |
|---|---|---|
| **About** | "Write about this scene..." | A summary of the scene. Shown on the scene's card and used in picture prompts. |
| **About** | **Description** | The scene description: the first paragraph under the heading on the script page |
| **Notes** | "Add a note — anything you want to remember about this scene." | Your own note |
| Stats bar | **Paste reference** | Files a location, prop or costume you copied elsewhere in the app with **Copy reference** |

About and Description accept the mentions `@`, `#`, `$` and `&`.

**Paste reference** reads "Paste" and the name of what you copied when a reference is waiting:

- A location becomes the scene's location. If the scene already has a different one, the app asks **Replace the location?** with **Replace** and **Keep** followed by the current location. The location's plain name replaces the whole heading, so an "INT. … - NIGHT" heading is lost.
- A prop is added to the scene's props.
- A costume is assigned to its owner for this scene.
- A character does nothing: a scene's cast comes from who speaks in it.

What you can read on the page:

- The picture, and over it the heading (INT or EXT, place, time), the status, the scene number and the scene's length such as "~1m 12.0s". It is worked out by the same rule as the Timeline and Playback, from the scene's lines, actions and narrations, and never reads less than "~5.0s": see [Timing](03-timing.md).
- Counts of **Dialogues**, **Actions**, **Narrations**, **Shots** and **Characters**.
- **Script:** the first four lines of dialogue and the first two actions, and **Open in Bubble View**.
- **Shots (N):** a small card per shot. Click one to open it in the Shot List; Option-click to jump to the script. **Open Shot List** opens the list.
- **Characters:** each speaker with their number of lines in the scene.
- **Emotional Tone** and **Props:** shown only when the scene has them.
- Under **Notes:** the scene's notes and sound notes from the Bubble view, read-only.

**What it saves:** the scene's About text, description and note; and, through **Paste reference**, its location, props and costume choices.

Type first, paste later with care: pasting a reference writes back the scene as it was when the page opened, which can undo text typed on the page in the same visit (read from the code, not tested). Leave the page and come back before pasting. The counts and cards do not refresh while the page is open.

> **For agents:** `update_scene_description` (`scene`, `text`) and `update_scene_fields` (`scene`, plus any of `location`, `time_of_day`, `weather`, `status`, `notes`) are Assistant tools; they change the project after approval and are free; the Assistant has no tool for the About text, the props or a costume choice. Over MCP, `project_put` with `kind: "scene"` and the scene's `id` sets every field of the page: `scene_overview_summary` (the About text), `description`, `notes`, `location`, `props` (the whole list of prop names) and `costume_assignments` (an object of character name to that character's `costume_id`, merged entry by entry). It changes the project at once, with no approval, and spends nothing. `get_scene` (Assistant tool) and `project_get` (MCP; `kind: "scene"`) read the scene.

## Where each scene field is set

The scene page shows more than it lets you change. This table says where each field is written. In the last column, `project_put` is the MCP tool with `kind: "scene"` and the scene's `id`; the key named goes in `value`.

| Field | Where a person sets it | Tool |
|---|---|---|
| Name | Navigator › Outline › right-click › **Rename Scene** | `project_put` (MCP): `name`. The Assistant has none. |
| Location (the heading) | The scene heading on the script page; **Paste reference** on the scene page | `update_scene_fields` (Assistant); `project_put` (MCP): `location` |
| Description | The first paragraph under the heading on the script page; **Description** on the scene page | `update_scene_description` (Assistant); `project_put` (MCP): `description` |
| About | The scene page | `project_put` (MCP): `scene_overview_summary`. The Assistant has none. |
| Your note | **Notes** on the scene page | `update_scene_fields` (Assistant); `project_put` (MCP): `notes` |
| Time of day, weather | A shot's video panel › **Look & Lighting** › **Time of Day** and **Weather / Atmosphere**. They apply to the whole scene. | `update_scene_fields` (Assistant); `project_put` (MCP): `time_of_day`, `weather` |
| Status | The Production schedule | `update_scene_fields` (Assistant): Planning, Scheduled, Ready, Shooting, Shot or Complete; `project_put` (MCP): `production_status`, the same values |
| Props | **Paste reference** on the scene page | `project_put` (MCP): `props`, the whole list of prop names. The Assistant has none. |
| Emotional tone | Nowhere. Only a screenplay import fills it. | `project_put` (MCP): `scene_emotional_analysis`, an object of emotion name to weight. The Assistant has none. |
| Primary character | Nowhere. Only a screenplay import fills it. | `project_put` (MCP): `primary_character`, a character's exact name. The Assistant has none. |
| Characters in the scene | Not stored: whoever has a dialogue line in the scene | — |
| Length | Not stored: worked out from the lines each time. `project_timing` (MCP) returns it. | — |

A scene's INT or EXT and its time of day in the heading are part of the location text. The separate time-of-day field is a different thing. The script page, the scene cards, the scene page and the outline read the heading. The storyboard sketch, the video settings of the scene's shots and the writing of a line's emotion read the field. Keep the two in step by hand.

> **For agents:** `update_scene_fields` and `update_scene_description` are Assistant tools, need approval and are free. Over MCP, `project_put` with `kind: "scene"`, the scene's `id` and the keys in the table writes any scene field at once, with no approval, and spends nothing; a key you leave out is untouched. It checks no names: a `location` that matches no location is accepted, and `project_check` (MCP) reports it afterwards. `project_get` (MCP) reads the fields back.

## Make a scene preview picture

One establishing picture per scene, shown on its card, on its page and on the Overview.

**Where:** hover the picture on a scene card or at the top of a scene page.

1. With no picture: click **Generate Preview** (card) or **Generate Scene Preview** (page).
2. With a picture, hover it for these buttons:

| Button (tooltip) | What it does |
|---|---|
| **View full size** | Opens the picture with its pixel size, **Download** and **Done** |
| **Studio — sketch, note, edit, generate** | Scene page only. Opens the Studio on this picture: see [Shots and storyboard](05-shots-and-storyboard.md) |
| **Edit prompt** | Opens **Scene Preview Prompt**: edit the text, then **Generate with Prompt** |
| **Download image** | Saves a copy as `<scene>_preview.png` |
| **Upload custom image** | Uses a picture of your own |
| **Regenerate** | Makes a new picture from the standard prompt |

The standard prompt is built from the scene's location, the first 200 characters of its About text (or its description), its strongest emotion, and fixed words asking for a cinematic 16:9 establishing shot.

On the scene page, when a scene has more than one picture, a pill such as **‹ 2 / 5 ›** steps through the earlier ones; the newest is marked **Latest**.

**What it saves:** the picture and its prompt in the project folder under `assets/scenes/<scene name>/`, each version kept with its date and time, and the scene's current picture and prompt in the project.

**Cost and plan:** it uses the project's image service. That is the one the project's own look decides (**Sketch** or **Comic**: **On-device**; **Realistic**: **ComfyUI**; see `01-getting-started.md`, "Set the look of pictures drawn on this Mac"), otherwise the service chosen for **Image Generation** in Settings: **Google Imagen** (default) or **Stability AI**, online; or **On-device** or **ComfyUI**, on this Mac and free. The button has no plan check. The Assistant quotes about $0.04 for an online picture (read 2026-12-27).

What makes it fiddly:

- The card and the page do not send the same references. The page sends the scene's location, character and prop pictures; the card sends one character picture. Generate from the page for a picture that matches the story's look.
- **Regenerate** uses the standard prompt again, not the prompt you last edited.
- A failure shows no message; the spinner stops.
- The folder is named after the scene. After a rename, new pictures go to a new folder and the earlier versions drop out of the history pill, though the current picture still shows.
- Stepping back through the history changes only what you see. It does not make the older picture the scene's picture.

> **For agents:** `generate_scene_image` (Assistant tool) makes the picture; give `scene` and optionally `custom_prompt`. Creator; needs approval; spends about $0.04; replaces the scene's current picture. Over MCP, `assistant_run` with `tool: "generate_scene_image"` makes the same picture at once, with no approval card and no plan check; it spends the same. `picture_generate` (MCP) makes a loose picture for the Editor and does not attach it to a scene. `project_put` (MCP; `kind: "scene"`) can store the path of a picture file that is already inside the project folder in `scene_overview_image`; it makes no picture. `generate_scene_image` sends what the card sends: one character's picture and no picture of the place, so with a model on this Mac the other people and the room are invented (seen on 29 December 2026 with FLUX.2 klein). For overviews that match the storyboard, store a key shot's picture instead: `scene_overview_image: "assets/shots/shot_<n>/latest.png"`.

## Draw a storyboard sketch of a scene

A quick ink-sketch frame of the scene, drawn on this Mac.

**Where:** **Scenes** › a scene page › the **Storyboard sketch** strip under the stats bar.

1. Click **Sketch** (or **Redraw** once a sketch exists).
2. If the button is disabled, the strip reads "Download the local image model in Settings → AI Services". Download the model there first.

The sketch is drawn from the scene's name, location, time of day and weather, and its About text (or description).

**What it saves:** the sketch in the project folder under `assets/scenes/<scene name>/` and the scene's storyboard picture in the project.

**Cost and plan:** free on every plan. It runs entirely on this Mac and works offline, after a one-time download of the picture model of about 4.6 GB.

Errors appear in orange under the strip.

> **For agents:** no tool does this; a person must do it in the app.

## Link script lines to shots

Scene Connections is where you say which shot covers which line. The script items of one scene are on the left, its shots on the right, and curved lines join them. These links tell the Timeline and Playback which picture goes with which line.

**Where:** **Scenes** › **Connections** tab. It works on the scene selected in the Navigator's Outline; with none selected it takes the first scene. You also arrive here, with the item lit, from the chip on a bubble in the Bubble view and from the **Connections** button in a shot's panel; **⌘[** goes back.

The bar at the top: **Scene Connections**; **Dialogues**, **Actions**, **Narrations** to hide or show a kind on the left; the number of connections; **Preview** to show shot pictures in place of descriptions (holding ⌘ flips it while held); and a **?** button that lists the gestures below.

- **Script Items** (left): cards in story order, each with its order number and the number of shots linked to it. Actions and narrations attached to a line are grouped under it.
- **Shots** (right): a card per shot with three dots: Dialogue (blue), Action (amber), Narration (teal).

To link and unlink:

1. Drag from a dot onto a shot card; anywhere on the card works. Or right-click a script item › **Connect to Shot**, or right-click a shot › **Connect Script Item**. A tick marks links that exist.
2. Click a script item to light up the shots that cover it.
3. To remove a link: hover the line and click its ×; or click the line and press ⌫; or right-click a line, a dot or a card › **Remove Connection**.
4. **⌘Z** undoes any link change.

Double-click a script item to open it in the Bubble view. Double-click a shot to open it in the Shot List.

**What it saves:** the links, stored on the shots. Nothing is stored on the lines.

Rules:

- One line can be linked to several shots, and one shot to several lines.
- Linking a dialogue line also links the actions and narrations attached to it; unlinking the line removes them too.
- Links stay within one scene.
- Notes and sound notes cannot be linked.
- Removing a link asks nothing; rely on ⌘Z.
- The scene needs shots first. With none, the right column reads "Add shots in Shot List mode first": see [Shots and storyboard](05-shots-and-storyboard.md).

> **For agents:** `project_put` (MCP) with `kind: "shot"` and the shot's `id` (or its number) sets `linked_dialogue_ids`, `linked_action_ids` and `linked_narration_ids`: lists of the `uuid`s of lines, actions and narrations of the same scene. A list is replaced whole, so read the shot with `project_get` and send the full list to add or remove one link. Only the ids you give are linked: an action attached to a line is not added for you. It changes the project at once, with no approval, and spends nothing; `project_check` (MCP) reports shots linked to nothing, and `project_timing` (MCP) with `scene` shows when each shot is then on screen. The Assistant cannot link a chosen line to a chosen shot: `add_shot` (Assistant tool) creates a shot with no links. `analyze_timeline` (Assistant tool, Creator, spends, needs approval; optional `scene`) lets the AI choose the links for a scene and applies them together with its other changes: see [Timing](03-timing.md).

## Detect characters from the script

After writing or importing dialogue, this creates a character for every speaker name that has none yet.

**Where:** **Story Design** › the character list on the left › **Detect Characters**.

1. Click the button. There are no options and no message afterwards.

**What it saves:** a new character with the role Supporting for each speaker name in the project that does not match an existing character's name exactly.

It is a plain scan with no AI: it works offline and at once, on every plan.

- Matching is by exact name, including letter case: JOHN and John become two characters.
- Only speakers of dialogue are found. Someone who appears only in action or narration is not.

> **For agents:** no tool runs this scan. `add_character` (Assistant tool; `name`, optional `about`, `occupation`, `goal`, `fear`, `backstory`) adds one character after approval and is free. Over MCP, `project_check` (read-only) lists every line whose speaker is not a character, and `project_put` with `kind: "character"` and `value` holding `name` (spelled exactly as the lines' `character`) and `role` creates one at once, with no approval, and spends nothing.

## Analyze a character from the script

Reads everything a character says, and everything that happens in the scenes where they speak, and scores their personality on 25 traits from 0 to 100, with a confidence score. It also fills a few physical and biography fields.

**Where:** **Story Design** › a character › the **Personality** tab › **Analyze from Script**. Or the character's header › **Auto-Generate All**, which asks **Generate All Attributes** first and then runs this analysis and the biography writer together.

1. Click **Analyze from Script**. The button reads **Analyzing...** while it works.
2. The **AI CONFIDENCE** card then shows the **Analysis Score**, marked high (70 or more), moderate (40 or more) or low, and the date.

The 25 traits are five groups of five: Openness (Creativity, Curiosity, Imagination, Open-mindedness, Artistic Interest), Conscientiousness (Organization, Diligence, Reliability, Self-discipline, Ambition), Extraversion (Sociability, Energy, Assertiveness, Enthusiasm, Talkativeness), Agreeableness (Empathy, Cooperation, Trust, Kindness, Politeness) and Neuroticism (Anxiety, Moodiness, Sensitivity, Irritability, Self-consciousness). A trait the AI leaves out is set to 50.

**What it saves:** on the character: the 25 scores, the confidence score, the AI's overall reasoning and the date; and, when the AI gives them, build, hair colour, eye colour, occupation, primary goal and primary fear. Existing scores and those six fields are overwritten without a question.

**Cost and plan:** one online text request to Google Gemini, whatever text service you chose in Settings. It cannot run on this Mac, and you must be signed in with the server reachable. The button has no plan check. The Assistant's version is Creator and quotes about $0.02 (read 2026-12-27).

- A character with no dialogue cannot be analysed, even if they appear in action: "No dialogue or actions found for … in the script."
- At most 150 lines and actions are sent; a longer part is sampled evenly.
- Hair and eye colour are written as words ("Dark brown"). A screenplay import stores colour codes in the same fields, so check the swatches of an imported character afterwards.
- A character that came from a screenplay import starts with every trait at 50 until you run this.

> **For agents:** `calibrate_character_traits` (Assistant tool) runs the same analysis; give `character`. Creator; needs approval; spends about $0.02; replaces the trait scores. It writes fewer of the extra fields than the button (build and hair colour only). `update_character_trait` (Assistant tool, free) sets one trait by hand. Over MCP, `assistant_run` with `tool: "calibrate_character_traits"` runs the analysis at once, with no approval card and no plan check; it spends the same. To set scores by hand over MCP, use `project_put` with `kind: "character"`, the character's `id` or name, and `value: {"traits": {"Curiosity": 80}}`: each named trait is set (0 to 100, the name spelled as in the list above) and the others are left as they are; it changes the project at once and spends nothing.

## Get AI Insights on the project

A private second opinion on the project, written by a small AI model running on this Mac: notes on story and structure, on production planning, or a short status briefing.

**Where:** **Overview** › the **AI Insights** panel ("on-device · free on every plan").

1. The first time, click **Download model** and wait for "Downloading the on-device model…" to finish.
2. Choose a tab: **Script & story**, **Production** or **Project digest**.
3. Click **Run … insights**. The panel reads "Reading the project…", then shows the text, which you can select and copy. **Run again** asks again.

| Tab | What it is asked for | What it reads |
|---|---|---|
| **Script & story** | Three to five observations on story structure, pacing and character presence | Project name, genre and description; character names; for each scene its name, the start of its description, who speaks, and counts of lines, actions and shots |
| **Production** | Schedule load, shot coverage and budget health | Project status; totals; scenes without shots; the schedule and hours per shoot day; the budget by category; scenes per status |
| **Project digest** | One paragraph and two or three points on where the project stands and the next step | Both of the above, at half length each |

**What it saves:** nothing. The text stays in the panel while Overview is open and is gone when you leave.

**Cost and plan:** free on every plan; nothing leaves this Mac and it works offline. It needs an Apple Silicon Mac and a one-time model download. The model is the one chosen for the local text model in Settings:

| Model | Download | Note |
|---|---|---|
| Qwen 2.5 3B (balanced), the default | About 1.9 GB | Comfortable on an 8 GB Mac |
| Qwen 2.5 1.5B (fast) | About 1.0 GB | |
| Qwen 2.5 7B (best quality) | About 4.4 GB | Needs a Mac with 16 GB or more |

What it cannot tell you:

- **Pacing.** The model never sees a duration, a running time, a word count or the dialogue itself. What it says about pacing is inferred from how many lines, actions and shots each scene has.
- It does not read narration, notes, sound notes, time of day, weather or emotional tone.
- In a long project the data is cut from the end at about 12,000 characters, so late scenes may be missing from what it read.
- Insights are text only. No button applies a suggestion.

> **For agents:** no tool runs insights or returns their text; a person must do it in the app.

## Known limits

Script section:

- **New action typed on the script page is lost.** Each new action paragraph replaces the scene's description; no action is created. Add action in the Bubble view.
- **Transitions, parentheticals, sound cue lines and sequence headings typed or edited on the page are not kept.** They vanish at the next rebuild and are not exported. The `#` and `~` shortcuts and Tab-to-Transition offer things that do not last.
- A change of paragraph type with ⌃1–6 or Tab on an existing paragraph is not kept.
- Backspace at the start of a scene heading deletes the whole scene with no question, while the right-click routes ask first.
- Undo in the script works per structural edit, not per keystroke, and can discard typing and unrelated scene changes. **Delete Scene** cannot be undone there.
- The heading ignores the scene's time-of-day field and falls back to "- DAY". A location that starts with "I/E." is shown on the page as `INT. I/E. …`, although exports handle it.
- The scene numbers in the page margins are always 1, 2, 3. They do not show locked numbers or revision marks, so a locked script with an inserted scene shows different numbers on screen and on paper.
- Script revisions: there is no unlock; no coloured pages, per-line marks or locked pages; a deleted scene leaves no OMITTED line; after 2nd Cherry the colours go back to 2nd Blue.
- The title page prints the project's director after "written by". The project has no writer field.
- The page controls and the zoom are not remembered; the page always opens at 200%.
- A new dialogue line typed on the page is numbered after the scene's last dialogue line, so it can move after a rebuild.
- Lines with the same order number sort as all dialogue, then all actions, then all narration. Lines added by the Assistant have no order number and land this way at the top of the scene.
- **Replace All** in Find & Replace may not save every replacement (not confirmed).
- Import reads PDF only. There is no Fountain or Final Draft import, although both can be exported. Everything lands in one sequence, a scene whose request failed arrives empty with no warning, and if the result cannot be read the import produces an empty project with the right name.
- Malayalam typing sends each typed word to a public third-party service with no notice on screen.
- **View › Go to View** has no Script entry.
- Return after dialogue always starts an action. A setting that would make it start a character cue exists in the app but has no control. There is no suggestion list for parentheticals and no dual dialogue.
- The Navigator's **Versions** and **Comments** tabs are empty and their buttons (**Create Snapshot**, **Add Comment**) do nothing. Real restore points are under **File › Project Snapshots…**.
- Export errors are not reported.

Bubble view:

- A line's emotion and its length cannot be set in the Bubble view, although the tooltip on the emotion points to "the line's editor (Delivery)". Edit the emotion in Sound and the length on the Timeline.
- **Detect Emotion** writes tags, replaces the tags you typed, sends its request to the voice service and not the text service, and fails silently.
- The plan check for voicing is uneven: the right-click items check for Creator, while the hover buttons and ⌘-click do not.
- A take made in the Bubble view is not added to Sound's list of takes, and a voice chosen for an uncast character is not stored on the character.
- Editing a line's words leaves its old take in place.
- A text edit made to a line while its voice is being generated may be overwritten when the take arrives (read from the code, not tested).
- The **#N** badge shows a film-wide count but edits the stored order number. Drag to reorder.
- **Show location background** only tints the list grey; no picture is loaded.
- Right-click › **Add to Vision Board** does nothing.
- A sound note's play button and **Play Audio** do nothing.
- **BUBBLE COLOR** recolours the character across the project at once and **Cancel** does not undo it.
- Left and right sides are kept per Mac by character name, not in the project. No control sets a scene's primary character.
- Deleting a dialogue line leaves its attached items in the project but hidden, and leaves its sound file on disk.
- **⌘⇧S** is both Add Sound Note here and **File › Save As...**. Which one runs while the Bubble view is in front is not confirmed.
- The action, narration, note and sound note pills are always drawn in their fixed colours.
- With no scene the view says "Choose a scene from the sidebar": it means the Navigator's Outline tab.

Scenes, Scene Connections, characters and insights:

- **The length on the scene page never reads less than "~5.0s".** It follows the same rule as the Timeline (hand-set lengths, voice takes, then the words), but a scene whose items add up to less than 5 seconds still shows "~5.0s", although on the Timeline it takes only what its items add up to. Shot durations do not change the figure.
- No sequence or scene shows a length in the outline, on the cards or in Scene Connections.
- In the app, sequences cannot be renamed, described or reordered, and scenes cannot be reordered or moved between sequences. An outside agent can do all of these over MCP with `project_put` and `project_move` (see [Build sequences and scenes](#build-sequences-and-scenes)).
- New scene names can repeat a number after a deletion; nothing renumbers them. Scenes with the same name confuse the lookups that go by name and share one picture folder.
- The scene page cannot edit status, time of day, weather, props (except by pasting), emotional tone or primary character. Emotional tone and primary character are filled only by a screenplay import, so a scene written by hand never shows an **Emotional Tone** card.
- **Paste reference** on the scene page may undo text typed there in the same visit (read from the code, not tested).
- A **Location Details** list on the About card appears only when the project file already carries location facts for the scene. Nothing in the app writes them.
- Scene preview pictures: the card and the page send different references; **Regenerate** ignores the edited prompt; failures are silent; a rename hides the earlier versions.
- **Detect Characters** matches names exactly, gives no count, and misses anyone who never speaks.
- **Analyze from Script** always uses Google Gemini online, overwrites without asking, and discards the archetype, key moments and per-trait explanations the AI returns.
- AI Insights are not saved, cannot be applied, and know nothing about durations.

## See also

- [Getting started](01-getting-started.md): the window, the Navigator panel and the command palette.
- [Timing](03-timing.md): how long lines, actions and scenes last, the Timeline, **Analyze** and Playback.
- [Story design](04-story-design.md): characters, locations, props and costumes that the script names.
- [Shots and storyboard](05-shots-and-storyboard.md): the Shot List, shot previews and the Studio.
- [Sound](06-sound.md): voice casting, a line's emotion, takes, music and sound notes.
- [Production](08-production.md): the schedule that sets a scene's status.
- [AI services](09-ai-services.md): which service does which job, what runs on this Mac, and prices.
- [Assistant](10-assistant.md): the chat, approval cards and the full list of Assistant tools.
- [Agents and MCP](11-agents-and-mcp.md): what an outside agent can reach.
- [Project file](12-project-file.md): how scenes, lines and links are stored.
- [Making a film](13-making-a-film.md): the order to do all of this in.
