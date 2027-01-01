---
id: timing
title: "Timing: the Timeline and Playback"
summary: Know how long every line, action, scene and shot lasts, how a voice take sets its line's length, and how to set timing by hand.
order: 30
---

# Timing: the Timeline and Playback

A project stores no running time. Every length you see (a block on the Timeline, the **Duration:** readout, the clock in Playback, the figure on a scene's page) is worked out each time from the script and the voice takes, by one rule that every screen shares. Use this chapter when the film's pacing looks or sounds wrong, and again after you voice the dialogue, because voicing a line sets how long it lasts. It gives the rule, says what each screen still does differently, and lists the hand controls that change timing today.

## At a glance

| You want to | Section |
|---|---|
| Know how long a line, an action, a scene, a shot or the film lasts | How long everything lasts |
| See the rules applied to one line, with numbers | Worked example: one line, its estimate, its take, what plays |
| Know what voicing does to a line's length, and why a take can still be cut off | A voice take sets a line's length |
| Know what each screen adds to the shared rule | Which screen uses which rule |
| Know which timing settings are kept, where, and which do nothing | What is saved and what is not |
| Open the Timeline, read it and move around it | Open and read the Timeline |
| Give a line, an action or a narration an exact length | Set a length by hand |
| Put a line back to a plain reading length | Reset a line to its spoken length |
| Make a trimmed line follow its take again, or change the take's length | Match a voiced line to its take |
| Give an action the screen time it needs | Set how long actions last |
| Change the reading speed | Change the reading speed (WPM) |
| Pin a block to a moment of the film | Move a block to a fixed time |
| Make the pictures follow the script | Link shots to the lines they cover |
| Decide how much time a shot linked to nothing gets | Set the length of an unlinked shot |
| Decide whether to press Analyze | What Analyze does and does not do |
| Voice one line without leaving the Timeline | Voice a line from the Timeline |
| Lay a music file under the film | Add music to the Timeline |
| Put a sound effect or a background score at a moment of the film | Add a sound effect or a score at a moment |
| Put named flags on the ruler | Mark moments with flags |
| Place lighting and effects cues against the clock, and know why a support cue cannot be added | Add lighting, effects and support cues |
| Watch the film shot by shot with voices and music | Watch the film in Playback |
| See the shot, the line or the scene the playhead is over, in whichever section is open | See what the playhead is over in every view |
| Give every line a take in one run | Voice all dialogue from Playback |
| Hear the screenplay told by a narrator | Hear the film told in Storyteller mode |
| Work through a project whose pacing is wrong | Fix a project whose pacing feels wrong |

## How long everything lasts

These rules decide every length on the Timeline, in Playback, in the Sound score and on a scene's page in **Scenes**. It is one rule, applied the same way on each of those screens. Where a number below is marked "setting", you can change it for this Mac in **Settings › Timeline** (see "What is saved and what is not").

**Order.** Inside a scene, every dialogue line, every action that stands on its own and every narration that stands on its own go into one list, sorted by their order number (the number shown on each item in **Bubble**). They play back to back with no gap. A scene starts where the scene before it ended.

**Length of each item**

| Item | How long it lasts |
|---|---|
| Dialogue line | The first of these that the line has: 1. its hand-set length; 2. the length of its voice take plus 0.15 s; 3. the estimate in the next table. |
| Action standing on its own | Its hand-set length, if it has one. Otherwise as long as its description takes to read at 240 words a minute (words ÷ 240 × 60), never less than the shortest action (1.5 s; setting) and never more than 8 s. A 4-word action lasts 1.5 s, a 30-word action 7.5 s, a 90-word action 8.0 s. Six words or fewer give 1.5 s; 32 words or more give 8 s. |
| Narration standing on its own | Its hand-set length, if it has one. Otherwise the same estimate as a dialogue line, but never less than the shortest action (1.5 s; setting). |
| Action or narration attached to a dialogue line | No time of its own. It is drawn over its line and lasts as long as the line. |
| Note | No time. On the Timeline it is a marker at its line's start, or at the end of the scene if it belongs to no line. |
| Sound note | Adds no time. Its block sits where the sound is heard: see "Where a sound note sits" below. |
| Scene with no dialogue, action or narration | 5.0 s. Notes and sound notes do not count. |
| Scene | The sum of its lines and its free-standing actions and narrations. |
| Film | The sum of its scenes. On the Timeline the film is longer if a music track or a lighting, effects or support cue ends later: one 3-minute music file makes the film at least 3:00. |

Four things to know about these rules:

- A take counts when its sound file is in the project folder and can be read. Its length is measured from the file each time. If the file is missing or cannot be read, the line falls back to its estimate.
- The 0.15 s after a take is the gap before the next item. It is fixed. A take made on this Mac is saved without its silent ends (see "A voice take sets a line's length"), so the 0.15 s is nearly all of the wait between one person's last word and the next person's first. That is about what people leave each other in conversation.
- An action is read at 240 words a minute, about a page of action a minute, whatever the project's reading speed is, and punctuation adds nothing to it. The estimate measures how long the description takes to read, not how long the event takes on screen.
- An action with no hand-set length never lasts more than 8 s. With nothing said, a longer hold on one picture looks as if the film has stopped. For a longer hold, set the action's length by hand.

**The estimate for a line with no take and no hand-set length**

| Part of the line | Seconds |
|---|---|
| Words | words ÷ WPM × 60. WPM (words per minute) is the project's reading speed: 180 unless you change it (see "Change the reading speed (WPM)"). A word is a run of letters, digits or apostrophes: "well-known" is two words, "1,000" is two words. |
| Each `,` or `;` | + 0.15 (setting) |
| Each `.`, `!` or `?` (every single character) | + 0.20 (setting) |
| Each `...`, `—` or `--` | + 0.35 (setting) |
| Anything in `( )`, `[ ]` or `{ }` | + 0.40, once per line. The bracketed words are still counted as words. |
| Shortest possible line | 0.6 s. An empty line is 0.6 s. |

Punctuation adds up. At the pauses the app starts with, an ellipsis typed as three dots costs 0.95 s: three full stops at 0.2 s each, plus 0.35 s for the ellipsis. At 180 words a minute, `I told you, Sam. We leave at dawn... or we don't leave at all.` is 14 words (14 ÷ 180 × 60 = 4.67 s) plus one comma (0.15 s), five full-stop characters (1.0 s) and one ellipsis (0.35 s): 6.17 s.

**Why these numbers.** They were measured, not chosen. On 28 Dec 2026 the 87 voiced lines of one project, Echoes of Tomorrow, were set against what the numbers of the time said they would take (150 words a minute, 0.25 s a comma, 0.5 s a sentence end, 0.6 s an ellipsis or dash). The takes ran 312 s of speech; the estimate for the same lines said 461 s, which is 48 % too long. With the numbers above the same lines come to 340 s. The takes also carried silence of their own, on average 0.27 s before the first word and 0.15 s after the last (up to 0.9 s), and with the 0.3 s then added after every take the wait from one line's last word to the next line's first averaged 0.71 s. So takes made on this Mac are now saved without their silent ends, and the gap after a take is 0.15 s. A setting you had already changed in **Settings › Timeline** keeps your value: only the values the app starts with moved.

**Shots**

A shot's place comes from what it is linked to (see "Link shots to the lines they cover").

| The shot is | It starts | It lasts |
|---|---|---|
| Linked to one or more dialogue lines, free-standing actions or free-standing narrations | When the earliest of them starts | Until the latest of them ends. The shot's own duration is ignored. |
| Linked to nothing | Unlinked shots that follow one another in the scene's shot order share one stretch of time: from the end of the shots placed before them (or the scene's start) to the start of the next placed shot (or the scene's end). They play one after another, in shot order. | Its share of that stretch: in proportion to the shots' own durations, or equal shares when none of them has a duration. |
| Linked to nothing, and dragged on the Timeline | At the second you dragged it to | Its own duration |
| Linked, and dragged on the Timeline | At the second you dragged it to | The span of what it is linked to |

A shot that is linked and was also dragged starts where you dragged it on every screen that places shots by these rules, and in `project_timing`: the Timeline and Playback agree. It lasts as long as what it is linked to.

The scene counts as at least 5 s for this. A shot you dragged counts as a placed shot for the unlinked shots either side of it. The result is that every shot has a place and unlinked shots do not play out of order; the cases where an unlinked shot still gets no time are in "Set the length of an unlinked shot".

In Playback the picture on screen is always the last shot whose start has passed, so a shot stays up until the next shot starts.

> **For agents:** `project_timing` (MCP, reads only) returns the film's length in seconds (`filmSeconds`), the reading speed in use, and each scene's start and length by these rules. With `scene` (an id or a name) it returns every line, free-standing action and free-standing narration of that scene with its `start`, its `seconds` and, for a line or an action, what decided the length (`by`: `hand`, `take` or `estimate` for a line; `hand` or `words` for an action), and every shot with its `start`, `seconds`, `plannedSeconds` and whether it is `linked`. `project_overview` (MCP, reads only) gives the film's length and each scene's seconds in one call. `sound_file_info` (MCP, reads only) with `line` returns a take's real length as `seconds`. None of them spends money. The reference is in `11-agents-and-mcp.md`, "Tools: the project".

## Worked example: one line, its estimate, its take, what plays

One line spoken by Mira, with no hand-set length, in a project at 180 words a minute, the speed the app starts with:

`I told you, Sam. We leave at dawn.`

Before it is voiced, the line lasts its estimate:

| Step | Sum | Seconds |
|---|---|---|
| Words | 8 ÷ 180 × 60 | 2.67 |
| One comma | 1 × 0.15 | 0.15 |
| Two full stops | 2 × 0.20 | 0.40 |
| **The line's length** | | **3.22** |

You voice the line. The take is a slow, heavy read that lasts 5.9 s. The line now follows its take:

| Step | Sum | Seconds |
|---|---|---|
| The take | measured from its sound file | 5.90 |
| The gap after it | fixed | 0.15 |
| **The line's length** | | **6.05** |

| Where you look | What you get |
|---|---|
| Timeline | The block is 6.05 s long. The next block starts 6.05 s after this one, which is 2.83 s later than before the line was voiced. The film is 2.83 s longer. |
| Playback, and Play in **Sound › Score** | The whole take is heard, then 0.15 s, then the next item. The subtitle stays up for 6.05 s. |
| **Scenes**, the scene page | The line adds 6.05 s to the scene's "~" figure. |
| **WPM:** changed to 150 | Nothing changes for this line: it is voiced. Before voicing it would have been 8 ÷ 150 × 60 + 0.55 = 3.75 s, on every screen. |
| You voice it again and get a quick 3.1 s take | The line is 3.25 s. Everything after it moves 2.8 s earlier. |
| You trim the block to 5.0 s | The hand-set 5.0 s wins over the 5.9 s take. Playback stops the take when the 5.0 s are up: the last 0.9 s ("…at dawn") is not heard. |
| You right-click the trimmed block | **Follow the voice take (6.1 s)** removes the hand-set length, and the line is 6.05 s again; the menu shows the figure to one decimal place. **Reset to spoken length (3.3 s)** would store 3.3 s as a new hand-set length (2.67 s of words plus 0.3 s for each of the two sentences is 3.27 s, rounded to 0.1 s), and the take would be cut off after 3.3 s. |

An action before the line, with no hand-set length: `Mira crosses to the window and pulls the curtain back.` is 10 words, so 10 ÷ 240 × 60 = 2.5 s. `She nods.` is 2 words (0.5 s), so it lasts the shortest action length, 1.5 s.

## A voice take sets a line's length

A voiced line lasts as long as its recording, plus 0.15 s, unless you have set its length by hand.

- Voicing a line writes the sound file and records it as the line's take. From then on the line follows the take on every screen. This is true of every way of voicing: the Timeline, Bubble, Sound, **Voice all dialogue** in Playback, and the agent tools.
- The length is measured from the sound file, not stored. Anything that changes the file changes the line: a new take, a recording you bring in, another take chosen from the kept ones, or an edit in the waveform editor that makes the sound shorter or longer.
- When a line's length changes, everything after it moves: the later lines, the shots linked to them, the scene's and the film's length. Music tracks, flags and cues stay at their fixed seconds.
- A hand-set length wins over the take. A line you trimmed or reset, before or after voicing it, keeps that length. This is the one way a take is still cut off or followed by silence.

Takes made on this Mac are saved without their silent ends. The voice models put silence before the first word and leave more after the last. The app cuts it off both ends before it saves the take and leaves 50 ms at each end. The words, and the pauses between them, are not touched. Such a take is as long as its speech, so its line is too, and the 0.15 s after it is nearly all of the wait before the next line. A take from an online service is saved as the service returned it.

A take made on this Mac before 28 Dec 2026 keeps its silence, and its line the extra length, until you voice the line again or trim the take: in the waveform editor, **Clean up › Trim a voice take to its words** (see "Match a voiced line to its take"). It applies the same rule to a take that is already saved.

What you hear in Playback, and when you press Play in **Sound › Score** (the Score plays through Playback's engine):

| The line has | You hear |
|---|---|
| A take and no hand-set length | The whole take, then 0.15 s before the next item. |
| A take and a hand-set length shorter than the take | The take is stopped when the line's time is up, usually in the middle of a word. The next item starts on time. |
| A take and a hand-set length longer than the take | The take, then silence for the rest of the line. The subtitle stays up. |
| No take | Nothing. The subtitle shows for the line's length. |

A take is started at the right moment and then left to play. It is not re-synchronised while it plays.

A take plays in full, whatever the line's length, in these places: **Play Voice** on the Timeline, a read-aloud in **Sound › Table Read** (takes are read one after another), the waveform editor in Sound, and the Editor (where a voice clip is as long as its sound file).

A character's **Pace** (Story Design, Voice page, or **Sound › Cast**) is part of what the voice is told when a line is spoken, so it can make takes longer or shorter, and the lines with them. It does not change any estimate. The only place the app uses it as a number is **Reset to spoken length**.

To put a trimmed line back on its take, see "Match a voiced line to its take".

> **For agents:** `sound_lines_voice` (MCP) and `generate_dialogue_audio` (Assistant) make a line's take, `sound_take_use` (MCP) puts another kept take in use, and `sound_file_edit` (MCP) changes the take's sound. Each of these can change the length of a line that has no hand-set length, and so move everything after it. After voicing, `sound_file_info` (MCP) gives each take's `seconds`; the line lasts that plus 0.15 s. A take made on this Mac is already saved without its silent ends. To cut them off an older take, call `sound_file_edit` (MCP) with `line` (the line's id) and `edits: [{"op": "trim_speech"}]`: it cuts the take down to its words by the same rule (everything before the first and after the last hundredth of a second louder than −42 dB, leaving 50 ms at each end), keeps the first version of the file (`sound_file_restore` puts it back) and spends nothing. One call trims one take. To find takes that will be cut off, call `project_check` (MCP, reads only): it lists every voiced line whose hand-set length is shorter than its take. `project_put` (MCP) with `kind: "dialogue"`, the line's `id` and `value: {"manual_duration": null}` removes the hand-set length, so the line follows its take again; it changes the project at once, with no approval, and spends nothing.

## Which screen uses which rule

The Timeline, Playback, the Sound score and the scene page all use the rules in "How long everything lasts", with the same reading speed, the same take lengths and the same hand-set lengths. The same film has the same length on each. What still differs is listed here.

| Screen | What it shows | What it adds to the shared rule, or leaves out |
|---|---|---|
| Timeline panel: blocks, the Shots lane and **Duration:** | The whole film | Shows hand-placed starts. Stretches the total to the end of the longest music track or cue. Lengths are worked out when the Timeline redraws from the project. While it is on screen it also looks at the voice take files once a second and redraws when a take was made, removed or rewritten. |
| Playback: clock, subtitles, voice takes, pictures | The whole film | Ignores the hand-placed starts of lines, actions and narrations. Takes each shot's place from its card on the Timeline, so a shot you dragged there is honoured. Counts no shot as shorter than 1.0 s. The total is the later of the script's end and the last shot's end. Everything is worked out when Playback opens. |
| **Sound › Score** | The whole film | Ignores hand-placed starts. Looks at the take files again about once a second, so a take that is made again shows its new length there without anything else changing. |
| **Scenes**, a scene's page: the figure such as "~1m 12.0s" | One scene | The sum of the scene's lines and free-standing actions and narrations by the shared rule. It never reads less than "~5.0s", although on the Timeline only a scene with nothing in it is given 5 s. Shot durations do not change it. |
| Playback in Storyteller mode | The film as narrated | Its own clock: each scene lasts exactly as long as its narration sound. |
| **Script** toolbar: "~N pages" | A page count | Not a time, and not used by the Timeline. |
| **Editor** | Its own cut | A separate timeline with real clip lengths. It does not read or change the lengths in this chapter. |
| **Export** menu: the planned cut (EDL, Final Cut Pro XML) and the stripboard | One event per shot | Built from each shot's own duration, not from this clock. See `01-getting-started.md` and `08-production.md`. |

Where a block sits can still differ between screens even though its length does not: a block you dragged sideways on the Timeline plays in its back-to-back place in Playback and in the Sound score.

## What is saved and what is not

| Setting | Where you set it | Kept? | What uses it |
|---|---|---|---|
| Hand-set length of a line, action, narration or sound note | Trim on the Timeline; **Reset to spoken length** (lines only). Removed by **Follow the voice take** (voiced lines only) | In the project, saved at once | Every screen: Timeline, Playback, Sound score, the scene page |
| Hand-placed start of a block | Drag a block sideways, or trim its left edge | In the project, saved at once | The Timeline only. Playback and the Sound score ignore it. |
| The reading speed: **WPM:** on the Timeline | Timeline, second row | In the project, saved at once. Nothing is stored while it equals this Mac's **Words Per Minute** setting. | Every screen's estimates for lines and narrations with no take and no hand-set length; **Reset to spoken length** |
| A shot's duration | Shot card on the Timeline; the Shot List | In the project | Shots linked to nothing: the size of the shot's share, or its length when it was dragged. Ignored for a linked shot. Also read by the planned-cut and stripboard exports. |
| A shot's hand-placed position | Drag the shot card on the Timeline | In the project | Timeline, and Playback's pictures |
| Shot links to lines, actions and narrations | **Scenes › Connections**; **Analyze** | In the project | Timeline, Playback |
| Order numbers | **Bubble**; **Analyze** | In the project | Everything |
| **Settings › Timeline**, the **PLAYBACK ESTIMATION** card: **Words Per Minute** (80 to 260; starts at 180), **Comma Pause** (0.05 to 0.5 s; starts at 0.15), **Sentence Pause** (0.1 to 1.0 s; starts at 0.20), **Ellipsis Pause** (0.3 to 1.0 s; starts at 0.35), **Shortest Action** (0.5 to 5 s; starts at 1.5), **Sound Note Duration** (1 to 10 s; starts at 3.0) | **Settings › Timeline** | On this Mac, for every project. Not in the project. A value you have changed stays as you set it. | Every screen's estimates. **Words Per Minute** is used only by a project that has no reading speed of its own. **Sound Note Duration** is the drawn length of a sound note with no line and no times. |
| **Settings › Timeline**: **Default Zoom (pixels/sec)**, **Row Height**, **Row Gap**, the **DEFAULT VISIBILITY** switches and **ELEMENT COLORS** | The **LAYOUT**, **DEFAULT VISIBILITY** and **ELEMENT COLORS** cards | Kept on this Mac | **Nothing.** The Timeline opens at zoom 60 with the Action lane off whatever they say. |
| **Zoom:**, **Tracks:** toggles, **Thumbs**, **Shots**, **Audio**, the link and flag checkboxes | Timeline, second row | Not kept. The height of the Shots lane is remembered on this Mac. | The Timeline's display |
| A character's **Pace** | Story Design, Voice page; **Sound › Cast** | In the project | What the voice is told, and so the length of new takes; **Reset to spoken length**. No estimate. |
| Flags on the ruler | Timeline ruler | In a file named `markers.json` beside the project file, not inside it | The Timeline |
| Playback speed, volume, muted characters | Playback transport | Not kept | Playback |
| The length of a take | Nowhere: it is measured from the take's sound file each time | Not stored | Every screen, for a line with no hand-set length |

The **PLAYBACK ESTIMATION** card carries a caption that says the same: its sliders time a line that has no voice take and no length set by hand, and a project's own reading speed is used in place of **Words Per Minute**. A slider you move changes no screen by itself; each screen uses the new value the next time it works the film out (the Timeline at its next redraw, Playback when it is next opened).

## Open and read the Timeline

The Timeline is a to-scale view of the whole film: one lane per character with their lines as coloured blocks, plus lanes for actions, narration, sound, shots, imported music and stage cues. It is where lengths are seen and changed.

**Where:** the panel at the bottom of the window, under every section except Projects. Show or hide it with the toolbar button whose tooltip reads **Timeline (⌘⌥2)**, or **View › Show All Panels** (⌥⌘A) and **View › Hide All Panels** (⌥⌘H).

To read true lengths:

1. Turn on the Action lane: in **Tracks:**, click the second toggle (tooltip **Toggle Action track**). It is off by default, so the actions that make up much of a scene's length are hidden until you do.
2. Drag **Zoom:** to the right until dialogue blocks stop stacking on extra rows. At the default zoom a dialogue block is drawn at least as wide as its text, so its width is not its length; only its left edge is true. Action, narration and sound blocks are always to scale.
3. Read the film's total in **Duration:** (minutes and seconds, whole seconds only).

**Getting around**

| Do this | Result |
|---|---|
| Drag the bar above the panel | Resizes the panel between 10 % and 60 % of the window height (it starts at 20 %). Double-click the bar for 50 %, and again to go back. |
| Scroll sideways; pinch | Moves along the film; zooms. The scroll wheel moves the character lanes up and down. |
| Click a block | Selects it and opens its scene in Bubble. ⌘-click adds it to, or removes it from, the selection. |
| Double-click a block | Opens Bubble with that exact bubble highlighted. |
| ⌥-click a block or a shot card | Jumps to it in Script. |
| Click empty space or the ruler | Places the playhead there. |
| Click a lane's name | Collapses or expands the lane. |
| Drag the strip under a lane (a short grey bar under the lane's name; the pointer becomes an up-down arrow) | Makes that lane taller or shorter: the Shots lane from 64 to 220 points for each of its rows, any character lane, **Action**, **Narration** or **Sound** from 40 to 240. A lane of 72 points or more shows each block's text on several lines. Double-click the strip to put the lane back. |
| Drag a block's edge | Trims it (see "Set a length by hand"). |
| Drag a block's body | Pins it to a new time (see "Move a block to a fixed time"). |
| Right-click a dialogue block | Voice items, **Reset to spoken length** and, on a voiced line with a hand-set length, **Follow the voice take**. |

**Controls, first row**

| Control | What it does |
|---|---|
| ‹ scene name › | Scrolls to the previous or next scene. Shown when the film has more than one scene. |
| Fit (tooltip **Zoom to Fit (Cmd+Shift+0)**) | Picks a zoom that fits the film in about 80 % of the width. The zoom cannot go below 20 pixels per second, so a film longer than about a minute does not fit. |
| **Global** | Always on. See Known limits. |
| **Duration:** | The whole film's length. |

**Controls, second row**

| Control | Values | Default |
|---|---|---|
| **Tracks:** four toggles: dialogue, action, narration, sound | on or off | dialogue on, action off, narration on, sound on |
| **‹ Marker** and **Marker ›** | Jump to the previous or next scene start, sequence start, note or flag | |
| **WPM:** | 80 to 260 in steps of 10 | The project's reading speed: 180 unless the project, or this Mac's **Words Per Minute** setting, says otherwise |
| **Zoom:** | 20 to 240 pixels per second | 60 |
| **Thumbs** | The speaker's picture inside each dialogue block | on |
| **Shots**, with a height menu: **Compact**, **Default**, **Large**, **Extra Large** | Shows the Shots lane | on |
| **Audio**, with an import button | Shows the music lanes | on |
| Link checkbox | Draws lines from each shot to its linked dialogue blocks | off |
| Flag checkbox | Shows your flags | on |
| **Analyze** | See "What Analyze does and does not do" | |

**When the panel is short**

The ruler with its time readings is always on screen. As the panel gets shorter, the parts give way in this order: the character lanes shrink to about 100 points; the Shots lane shrinks to its smallest height; the character lanes shrink to one row; the Shots, music and cue lanes are cut from the bottom; last, the band of sequence and scene names above the ruler goes. At the starting size (20 % of the window) you see the ruler and one row of the character lanes. Drag the bar above the panel up to see more. The strip under the Shots lane is on screen only while the whole Shots lane is; the height menu beside **Shots** works at any size.

**What it saves:** looking saves nothing. Of these controls only **WPM:** is stored in the project. Lane heights are remembered on this Mac, by lane name, for every project.

> **For agents:** no tool opens or drives the Timeline panel, and none reads its zoom, lanes or checkboxes. The lengths the panel draws are returned by `project_timing` (MCP, reads only). The MCP tools named `timeline_…` act on the Editor's own timeline, which is a different thing (see `07-editor.md`).

## Set a length by hand

Trimming a block is the one direct way to say "this line, action, narration or sound lasts exactly this long". Every screen honours the result, and for a voiced line it wins over the take.

**Where:** the Timeline panel: the left or right edge of a block.

1. Zoom in with **Zoom:** first. A dialogue block cannot be made narrower than its text needs at the current zoom, so at low zoom a line cannot be trimmed short.
2. To trim an action, turn on the Action lane (**Tracks:**, second toggle).
3. Move the pointer to within 6 points of the block's right edge, until it becomes a left-right arrow.
4. Drag. A small badge shows the new length, for example "3.2 s".
5. Release.

| Rule | Value |
|---|---|
| Lengths snap to | 0.1 s |
| Shortest length | 0.5 s |
| Shortest dialogue block | Its text's width at the current zoom. At zoom 60 a 40-character line cannot go below about 5.5 s; at zoom 240 the same line can go to about 1.4 s. |
| Right edge | The start stays; the length changes. |
| Left edge | The end stays; the start and the length change, and the block becomes pinned to that second (see "Move a block to a fixed time"). Prefer the right edge. |

Before you trim a voiced line: the length you set replaces the take's length. Shorter than the take, it cuts the take off in Playback; longer, it leaves silence after the take. Trim a voiced line only to hold it longer than its take, and trim actions freely.

What makes this fiddly:

- The drag starts from the block's drawn width, not from its length. For a dialogue block drawn wider than its length, the first trim jumps the length up to the drawn width before your drag is applied. Zoom in until the block is to scale, then trim.
- The blocks after it are not moved on screen at once. They take their new places the next time the Timeline redraws from the project, for example after an edit in another section, or after you click **WPM:** up one step and back down.
- There is no number field to type a length into. To check the stored value of a line, open **Bubble**, hover the line, click the pencil (**Edit Dialogue**): the **AUDIO** card shows the hand-set length, read-only, for example "5.90s".
- Nothing on the Timeline marks which blocks have a hand-set length.
- Removing a hand-set length is possible only for a voiced line, with **Follow the voice take** (see "Match a voiced line to its take"). For a line with no take, **Reset to spoken length** replaces it with another number. For an action, narration or sound note, trim again.

**What it saves:** the hand-set length on that line, action, narration or sound note, in the project, saved at once without asking. A left-edge trim also saves a hand-placed start.

> **For agents:** `project_put` (MCP) sets a hand-set length: give `kind` (`dialogue`, `action`, `narration` or `sound_note`), the item's `id` and `value: {"manual_duration": 3.2}` (seconds, above 0). `null` in place of the number removes the hand-set length, which the app can do only for a voiced line. It changes the project at once, with no approval, and spends nothing; the person can undo it with **Edit › Undo Agent Change**. Read the stored value with `project_list` (`kind`, `scene`) or `project_get`, and what each length was decided by with `project_timing` (`scene`). No tool checks the value: a length shorter than the line's take is accepted and cuts the take off, and `project_check` reports it afterwards. The Assistant has no tool for this. The key is described in `12-project-file.md`.

## Reset a line to its spoken length

This gives a dialogue line the length it takes to say at a plain reading rate, as a hand-set length, and lets it fall back into its natural place if it had been pinned. It is meant for lines with no take.

**Where:** the Timeline panel: right-click a dialogue block › **Reset to spoken length (N.N s)**. The menu item shows the length it will set.

1. Right-click the dialogue block.
2. Choose **Reset to spoken length (N.N s)**. The Timeline redraws and everything after the line moves to match.

How the length is worked out:

| Part | Value |
|---|---|
| Words | words ÷ WPM × 60 |
| Each sentence | + 0.3 s. A run of `.`, `!`, `?` or `…` counts once, so an ellipsis is one pause. |
| Commas, dashes, brackets | Nothing |
| Shortest | 0.5 s, rounded to 0.1 s |
| WPM used | The project's reading speed (**WPM:**) multiplied by the speaker's **Pace**, kept between 80 and 260 |

| **Pace** | Multiplier |
|---|---|
| Very Slow | × 0.70 |
| Slow | × 0.85 |
| Normal, or none set | × 1.00 |
| Moderate | × 1.10 |
| Fast | × 1.25 |
| Rapid | × 1.45 |

**What it saves:** the result as the line's hand-set length, and it clears the line's hand-placed start. Saved at once.

Things to know before you use it:

- It does not look at the line's take. On a voiced line the number it stores overrides the take and usually cuts it off. If you did this by mistake, choose **Follow the voice take** on the same block.
- It is a different rule from the estimate: no pauses for commas, dashes or brackets, 0.3 s for each sentence where the estimate adds 0.2 s for each `.`, `!` or `?`, an ellipsis counted once, and the speaker's **Pace**. At the pauses the app starts with and a Normal pace, the two come out close: each sentence counts 0.1 s more than in the estimate, each comma 0.15 s less, and each ellipsis typed as three dots 0.65 s less (0.3 s in place of 0.95 s). Most lines change by a tenth or two of a second; a line full of commas, dashes or ellipses gets shorter.
- It stores a number, so the line stops following later changes to **WPM:**, and stops following its take.
- One line at a time. There is no "reset this scene" or "reset every line". Dialogue only.

> **For agents:** no tool runs this command or works out the spoken length. To get the same result, work the length out from the tables above and write it with `project_put` (MCP): `kind: "dialogue"`, the line's `id`, and `value: {"manual_duration": 3.3, "manual_start_time": null}`. It changes the project at once, with no approval, and spends nothing. Several lines can go in one call as `items`.

## Match a voiced line to its take

A voiced line follows its take by itself, so most lines need nothing here. Use this section when a voiced line has a hand-set length (it was trimmed or reset, before or after it was voiced) and its take is cut off or followed by dead air, or when you want the take itself to be shorter or longer.

**Where:** the Timeline panel for the line's length; **Sound** for the take.

To make a trimmed line follow its take again:

1. On the Timeline, right-click the line's block.
2. Choose **Follow the voice take (N.N s)**. The figure is the take's length plus 0.15 s, to one decimal place: the length the line will have.
3. The Timeline redraws and everything after the line moves to match. Leave Playback and open it again before you check the result: Playback builds its list of what to play when it opens.

The item is shown only when the line has a take and a hand-set length. If it is not in the menu, the line already follows its take, or has no take.

To hold a line longer than its take, for a pause after it: trim the block's right edge longer (see "Set a length by hand"). Silence follows the take.

To change the take's length, in the waveform editor (**Sound**, select the line in **Score** or **Table Read**, click **Edit** in the side panel or double-click the take's waveform):

1. Read the take's length at the right of the editor's transport, for example "0:05.900 long".
2. **Clean up › Trim a voice take to its words** (⌥⌘T) removes the wait before the first word and after the last, and leaves 50 ms at each end. The words and the pauses between them are not touched. A take made on this Mac is already saved this way; use this on a take made before 28 Dec 2026, or on any take that starts or ends with silence. Do not use **Trim the silent ends** for this: it cuts only what is quieter than −50 dB, and a copied voice leaves hiss about that loud around its words, so part of the wait stays.
3. **Time › Speed and pitch…** makes the whole take faster or slower (0.50× to 2.00×) without changing its pitch.
4. **Save**. The first version of the sound is kept beside the file. A line with no hand-set length follows the new length.

Or voice the line again with a different emotion (**New take** in Sound): the line follows the new take.

Limits:

- One line at a time. There is no "follow every take", and no list of the lines that have a hand-set length. To find them, right-click each voiced block and look for **Follow the voice take**.
- Changing a voiced line's words changes neither its take nor its length. Voice the line again.
- A longer line moves every later line, and every shot linked to those lines, later. Music, flags and cues stay where they are.
- After a take is made again or edited, the Timeline shows the new length within about a second: while it is on screen it looks at the take files once a second and redraws when one has changed.

**What it saves:** **Follow the voice take** removes the line's hand-set length and its hand-placed start from the project, saved at once. The waveform editor changes the sound file.

> **For agents:** `project_put` (MCP) with `kind: "dialogue"`, the line's `id` and `value: {"manual_duration": null, "manual_start_time": null}` does what **Follow the voice take** does: it removes the hand-set length and the hand-placed start, at once, with no approval, and spends nothing. `project_check` (MCP, reads only) lists the lines that need it, each as "its hand-set length … is shorter than its take"; several lines can go in one `project_put` call as `items`. `sound_file_info` (MCP, reads only) with `line` gives the take's length in `seconds`; a line with no hand-set length lasts that plus 0.15 s. `sound_file_edit` (MCP) with `line` and a list of `edits`, here `{"op": "trim_speech"}` (cut the take down to its words, 50 ms left at each end) and `{"op": "speed", "rate": 0.9}` (`rate` 0.5 to 2), changes the take, and the line with it; it rewrites the sound file in the project, keeps the first version (`sound_file_restore` puts it back) and spends nothing.

## Set how long actions last

An action that stands on its own lasts as long as its description takes to read at 240 words a minute, never less than 1.5 s and never more than 8 s. That measures the words, not the event: "She nods." and "The bridge collapses." both last 1.5 s, and a glance described in thirty words lasts 7.5 s. In a scene with many actions these add up to much of the scene's length, and the Timeline hides them by default.

**Where:** the Timeline panel for lengths; **Bubble** to attach an action to a line; **Settings › Timeline** for the shortest length.

To give an action the screen time it needs:

1. Turn on the Action lane (**Tracks:**, second toggle).
2. Trim the action's block (see "Set a length by hand"): longer for a long piece of business, down to 0.5 s for a glance. A trimmed action no longer follows its description. Trimming is the only way to hold an action for more than 8 s.

To make an action take no time, attach it to the line it happens during:

1. Open the scene in **Bubble**.
2. Drag the action's pill onto the dialogue bubble (a green outline shows), or right-click the dialogue › **Add Connected › Action** to write a new one there.
3. To undo, right-click the attached action › **Disconnect from Dialogue**. It lasts as long as its description again.

To change the shortest length for every action: **Settings › Timeline** › **Shortest Action**, 0.5 to 5 s (it starts at 1.5 s). It applies on this Mac to every project and is not saved in the project.

Rewriting an action's description changes its length, unless the action has a hand-set length.

The same steps work for narration, whose length is its estimate at the project's reading speed and never less than the shortest action.

**What it saves:** a hand-set length on the action, or the link between the action and its line. Both are in the project.

> **For agents:** `project_put` (MCP) with `kind: "action"` (or `"narration"`) and the item's `id` sets `manual_duration` (seconds; `null` removes it), and sets `parent_dialogue_id` to a line's `uuid` in the same scene to attach the item to that line, so that it takes no time (`null` detaches it). It changes the project at once, with no approval, and spends nothing. A new action, whether made with `project_put` (`scene`, and `description` in `value`) or with the Assistant's `add_scene_action` or `add_narration`, stands on its own with no hand-set length, so it adds its reading time to its scene: words ÷ 240 × 60 seconds, between 1.5 and 8. With `project_put`, give `manual_duration` when you create an action that needs a set screen time, and always for a hold longer than 8 s. The Assistant's two tools cannot set a length or attach an item. The Assistant's `analyze_timeline` may attach or detach actions as one of its four passes (see "What Analyze does and does not do").

## Change the reading speed (WPM)

**WPM:** sets the words per minute used for every line and narration that has no take and no hand-set length. It is one figure for the whole film, and it is saved with the project.

**Where:** the Timeline panel, second row: **WPM:**.

1. Click the stepper up or down: 80 to 260 in steps of 10. The Timeline redraws at once and the project is saved.

What it changes and what it does not:

- It changes lines with no take and no hand-set length, and narrations with no hand-set length. Voiced lines, and lines that were trimmed or reset, keep their lengths. Actions are always read at 240 words a minute.
- It changes every screen: the Timeline at once, the Sound score and the scene page the next time they are drawn, Playback the next time it is opened. The shots linked to the changed lines move with them.
- It stays with the project: it is the same at the next launch and on another Mac.
- A project whose **WPM:** has never been changed uses this Mac's **Settings › Timeline** › **Words Per Minute**, which is 180 unless you change it. While **WPM:** equals that setting nothing is stored in the project, and the project goes on following the setting.
- **Reset to spoken length** uses it, multiplied by the speaker's **Pace**.

**What it saves:** the project's reading speed, saved at once.

> **For agents:** `project_put` (MCP) with `kind: "project"` and `value: {"reading_speed_wpm": 160}` sets it (a whole number, 80 to 260); `null` removes it, so the project follows this Mac's setting again. It changes the project at once, with no approval, and spends nothing. `project_overview` and `project_timing` (MCP, read only) return the speed in use as `readingSpeedWPM`. `project_get` with `kind: "project"` returns the stored key, which is absent while the project follows this Mac's setting (180 unless the person changed it). The Assistant has no tool for this.

**Where a sound note sits**

One rule places every sound note, and the Timeline, the Sound score and Playback all follow it. With a sound file attached, the note is heard in Playback exactly where its block sits.

| | First that applies |
|---|---|
| Where it starts | A second of the film it was pinned at. Otherwise the line, action, narration or scene it is held against, plus or minus its offset: it moves with that when earlier lines change length. Otherwise the line it is attached to. Otherwise its own start time. Otherwise, for an ambience, the start of its scene. Otherwise the start of the first line, action or narration at or after its place in the scene, or the end of the scene when it comes after them all. |
| How long it lasts | A length set by hand (a trim). Otherwise its own start and end times. Otherwise, for an ambience, to the end of its scene; once through its file when the file is shorter and **Loops** is off. Otherwise the length of its sound file. Otherwise the length of the line it is attached to. Otherwise 3.0 s (setting). |

A sound placed from the Timeline (see "Add a sound effect or a score at a moment") or by an agent with an anchor is held against a line. A music track is not a sound note: it stays at its second of the film.

## Move a block to a fixed time

Dragging a block sideways pins it to a second of the film, for example to overlap two speakers on the Timeline.

**Where:** the Timeline panel: drag the body of a block. With several blocks ⌘-selected, they move together.

1. Drag the block and release. A block cannot go before 0.

Read this before you use it:

- The position is a second of the whole film, not of the scene. If anything earlier later gets longer or shorter (a line is voiced, for example), the pinned block stays where it was.
- Nothing else moves with it. The blocks after it are laid out as if it had not moved, so a drag leaves a hole, an overlap, or both.
- Playback and the Sound score ignore it: the line still plays in its back-to-back place.
- For a dialogue line, **Reset to spoken length** un-pins it, and so does **Follow the voice take** on a voiced line with a hand-set length. Nothing un-pins an action or a narration.

A sound block is different. It is not pinned when you drag it:

- Dropped inside its own scene, it is held against the line, action or narration playing where you dropped it (or against the scene, between lines). It then moves with that line when earlier lines change length, and Playback plays it where it sits.
- Dropped into another scene, it is pinned at that second of the film and stays there. Drag it back into its own scene to hold it against a line again.
- Dragging its left edge moves where it is held; dragging its right edge sets how long it runs.

**What it saves:** a hand-placed start on the block, in the project, saved at once. For a sound block: what it is held against and how far from it, or the second it is pinned at.

> **For agents:** no tool drags a block. The drag writes `manual_start_time` (seconds from the start of the film) on the line, action or narration, and `project_put` (MCP) accepts that key on `kind` `dialogue`, `action`, `narration` and `sound_note`. Use it to un-pin: `value: {"manual_start_time": null}` clears the hand-placed start, which the app cannot do for an action or a narration. It changes the project at once and spends nothing. `project_timing` ignores hand-placed starts, as Playback does. For a sound note use `sound_note_update` instead: `anchor` (with `edge` and `offset`) holds it against a line, action, narration, shot or scene, `at` pins it at a second, and `unplace` clears both. Its answer says where the sound now starts.

## Link shots to the lines they cover

A link says "this shot is on screen for these lines, actions or narrations". It is what makes a picture start with what it covers and last as long as that lasts, on the Timeline and in Playback.

**Where:** **Scenes › Connections**, on the scene selected in the navigator. You can also get there from the chip on a bubble in **Bubble** (**Link shot** when no shot covers the item, or the covering shots such as "SH 3, 5"), and from the **Connections** button in a shot's panel. ⌘[ goes back.

1. Select the scene. Its script items are on the left under **Script Items**, its shots on the right under **Shots**.
2. Drag from the dot on a script item onto a shot card (anywhere on the card works). Or right-click the item › **Connect to Shot** and pick the shot.
3. Repeat for each line, action and narration the shot covers. One shot can cover several items, and one item can be covered by several shots.
4. To remove a link, hover its line and click the ×, or right-click it › **Remove Connection**. ⌘Z undoes any link change.
5. Back on the Timeline, tick the link checkbox to see lines drawn from each shot to its dialogue blocks.

What a link does to timing:

- The shot starts when the earliest thing it is linked to starts, and ends when the latest ends. A duration set on the shot is kept in the project but not used.
- Links to free-standing actions and narrations count as well as links to dialogue. A shot linked only to an action is on screen exactly while that action plays.
- If the items a shot is linked to are not next to each other, the shot also stays up through everything between them.
- Linking a dialogue line also links the actions and narrations attached to it. An attached item has no time of its own, so a link to it alone does not place a shot: link its line.
- Links stay inside one scene.
- To change how long a linked shot lasts, change the lengths of what it covers, or its links.
- The shots you leave unlinked share the time the linked shots leave free (see "Set the length of an unlinked shot").

**What it saves:** the links, on the shot, in the project.

> **For agents:** `project_put` (MCP) with `kind: "shot"` and the shot's `id` (its `uuid`, or its shot number) sets `linked_dialogue_ids`, `linked_action_ids` and `linked_narration_ids` to the `uuid`s of lines, actions and narrations of the same scene. Each is a list and is replaced whole, so send every id the shot is to keep. It changes the project at once, with no approval, and spends nothing. Read the ids with `project_list` (`kind: "dialogue"` or `"action"`, and `scene`). Afterwards `project_check` (MCP, reads only) reports shots linked to nothing, shots none of whose links is in their scene and shots that are never shown, and `project_timing` with `scene` gives each shot's `start` and `seconds`. The Assistant's `add_shot` and `update_shot` cannot set links or a duration. The Assistant's `analyze_timeline` proposes and applies links as one of its four passes; it spends money, needs the person's approval and the Creator plan, and applies everything it proposes.

## Set the length of an unlinked shot

A shot linked to nothing has no anchor in the script. It shares the time that the linked shots leave free with the other unlinked shots beside it, and its duration decides how big its share is.

How the sharing works, in a 20-second scene: an action runs from 0 to 4 s, two lines from 4 to 16 s, and a last action from 16 to 20 s. Shots 1 and 2 are linked to nothing and have durations of 1 s and 3 s; shot 3 is linked to both lines; shot 4 is linked to nothing.

| Shot | Linked to | On screen |
|---|---|---|
| 1 | Nothing (duration 1 s) | 0 to 1 s: a quarter of the 4 s before shot 3 |
| 2 | Nothing (duration 3 s) | 1 to 4 s: three quarters of it |
| 3 | Both lines | 4 to 16 s |
| 4 | Nothing | 16 to 20 s: everything after shot 3 |

Had shots 1 and 2 both been linked to the first action, both would have started at 0 s, and Playback would have shown only shot 2. Leaving them unlinked, with durations, is how you put two shots over one stretch of action.

**Where:** the Timeline panel, the **Shots** lane (tick **Shots**).

1. Right-click the shot card. A small box titled with the shot ("Shot 4 • Wide") opens.
2. Type the seconds in **Duration (sec):** and click **Set**.

Or drag either edge of the card (0.5 s at least), or drag the card to move it.

What to expect:

- The duration is a weight, not a promise of seconds. Two unlinked shots with durations of 2 s and 6 s in a 4-second stretch get 1 s and 3 s. After you resize a card, it shows the length you dragged until the Timeline next redraws from the project, and then its share.
- When none of the unlinked shots in a stretch has a duration, they get equal shares.
- When some have a duration and some have none, each one with none counts as the average of the durations the others have. Give every unlinked shot in the stretch a duration when the shares matter.
- When the linked shots either side leave no time free, an unlinked shot between them keeps its own duration from that moment and overlaps the next shot on the Timeline. Playback shows the last shot whose start has passed, so such a shot may not be seen there. Link it to something, or leave an action between the lines for it.
- A shot you drag is pinned: it starts at that second of the whole film. An unlinked shot lasts its own duration; a linked shot lasts as long as what it is linked to. It does not move when the script before it changes length.
- For a linked shot, the number is stored but the card goes back to the span of what it covers the next time the Timeline redraws.
- In Playback a shot stays up until the next shot starts, and no shot is counted as shorter than 1.0 s.

Other things you can do on a shot card: click to select it and place the playhead; double-click to open the shot in the Shot List; ⌥-click to jump to Script; hold ⌘ to see text-only cards; drag the lane's bottom edge to resize it. The lane will not grow past the point where the character lanes under it would have less than about 100 points.

**What it saves:** the shot's duration, and its hand-placed position if you moved it, in the project.

> **For agents:** `project_put` (MCP) with `kind: "shot"`, the shot's `id` and `value: {"duration": 3}` sets the shot's duration in seconds; `null` removes it. It changes the project at once, with no approval, and spends nothing. No tool drags a shot card; the drag writes `timeline_position` (seconds from the start of the film) on the shot, a key `project_put` accepts, and `null` clears it. A shot with a `timeline_position` starts there, linked or not. `project_timing` (MCP, reads only) with `scene` returns each shot's `start` (the dragged place when there is one), its `seconds` on screen and its `plannedSeconds` (the stored duration). The Assistant has no tool for either.

## What Analyze does and does not do

**Analyze** asks an AI to tidy a scene's structure. It is not a pacing tool.

| It can change | It never changes |
|---|---|
| The order numbers of dialogue, actions and narrations | The hand-set length of any line, action or narration |
| Which actions and narrations are attached to which line | Hand-placed starts |
| Which lines, actions and narrations each shot is linked to | The reading speed (**WPM:**) |
| Each shot's duration | Voice takes |

Its effect on the clock is indirect: items change order; a free-standing action that becomes attached stops adding its own length (and the reverse adds it back); a shot covers different lines, actions or narrations and moves with them. The shot durations it writes are ignored for every linked shot; for the unlinked shots they set the shares.

**Where:** the Timeline panel, second row: **Analyze** (the whole film). Or in the navigator's outline: right-click a sequence, a scene or a shot › **Analyze Timeline...** (that sequence, that scene, or the shot's scene).

1. Click **Analyze**. If the estimate is above $0.05 and cost estimates are switched on, an alert titled **Timeline Analysis** shows the number of scenes, the number of AI calls and the estimated cost. Click **Analyze** to go on.
2. Wait while "Analyzing Timeline..." shows a percentage. Do not add or delete scenes while it runs.
3. Read the **Timeline Analysis** sheet. It lists the proposed changes in four groups: **Chronology Reordering**, **Shot-Script Linking**, **Parent-Child Grouping** and **Shot Durations**, plus **Failed Scenes**. If nothing would change it says "No Changes Detected".
4. Click **Apply Changes** to apply all of them, or **Cancel** to apply none. You cannot pick single changes.

Read the **Chronology Reordering** group with care, and cancel if it is long: see Known limits.

**What it saves:** on **Apply Changes**, the new order numbers, attachments, shot links and shot durations, in the project.

**Cost and plan:** it sends the script text of each scene to an online text service, always Google Gemini whatever text service you chose in Settings. It cannot run on this Mac and needs you to be signed in. It makes 2 calls for a scene without shots and 4 for a scene with shots. The button has no plan check.

> **For agents:** `analyze_timeline` (Assistant) runs the same analysis on every scene, or on one with `scene`. It spends money, needs the person's approval and the Creator plan, and on approval applies every change with no review sheet. Over MCP, `assistant_run` with `tool: "analyze_timeline"` runs it at once: no approval card, no plan check, and it spends. An outside agent that has worked out the changes itself writes the same four things with `project_put` (MCP): `chronology_number` and `parent_dialogue_id` on lines, actions and narrations, and the links and `duration` on shots. Do not use `analyze_timeline` to fix pacing: it sets no lengths.

## Voice a line from the Timeline

You can make or hear one line's take without leaving the Timeline.

**Where:** the Timeline panel: right-click a dialogue block.

1. With no take: choose **Generate Voice**. The item reads "Generating..." while it works, then the take plays.
2. With a take: **Play Voice** plays the whole take; **Regenerate Voice** replaces it; **Stop Voice** stops it.
3. To silence one character's takes on the Timeline and in Playback, right-click the lane's name › **Mute "name" TTS** (and **Unmute "name" TTS**).

Before it voices, the app gives the character a voice if they have none. If the line has no emotion, and the Sound setting that directs each line from its scene is on (it is by default), it writes one first.

**What it saves:** the take as a sound file in the project folder, and its place on the line. A line with no hand-set length then lasts as long as the take plus 0.15 s; the Timeline, while it is on screen, sees the new take within about a second and redraws. The mute choice is not kept.

**Cost and plan:** uses the service chosen for dialogue voices: an online service, which spends money, or **On this Mac**, which is free. Writing a missing emotion is an online text request. Needs the Creator plan; on a lower plan, or signed out, an upgrade prompt for "AI dialogue voice" appears. See `06-sound.md` and `09-ai-services.md`.

> **For agents:** `sound_lines_voice` (MCP) with `lines` voices chosen lines; set `regenerate` to replace existing takes. It changes the project, changes the length of each voiced line that has no hand-set length, and spends about $0.30 per 1,000 characters (read 2026-12-27) unless dialogue is voiced on this Mac. The Assistant's equivalent is `generate_dialogue_audio`.

## Add music to the Timeline

A music or sound file laid under the film shows its waveform against the dialogue and plays in Playback.

**Where:** the Timeline panel, second row: the import button beside **Audio** (tooltip **Import audio file (MP3, WAV, M4A)**).

1. Click the import button and choose one audio file.
2. Tick **Audio** to see the track's lane under the Shots lane.
3. Drag the waveform sideways to change where it starts.

A track that ends after the script ends makes the film longer on the Timeline. A track starts at a fixed second of the film: it does not move when the lines before it change length, for example when they are voiced. To mute, rename or remove a track, or to set its level and its fade in and fade out, use **Sound** (see `06-sound.md`): the Timeline has no control for that.

**What it saves:** a copy of the file in the project folder, and the track (its start, length and waveform) in the project.

> **For agents:** `sound_music_add` (MCP) with `path` (and `start`, `level`, `fadeIn`, `fadeOut`) adds a track; `sound_music_update` moves, mutes, renames or fades it; `sound_music_remove` takes it off. They change the project and spend nothing.

## Add a sound effect or a score at a moment

You can put a sound file on the film at the exact moment you point at. Playback then plays it there, with the voices.

**Where:** the Timeline panel: right-click the ruler, or an empty part of any lane, at the moment you want.

| Menu item | What it adds |
|---|---|
| **Add Sound Effect Here…** | An **Effect** sound note in the scene playing at that moment, with the file you choose attached. It is named after the file. It is held against the line, action or narration under your click (or the scene, between lines), so it stays with that moment of the story when earlier lines change length. Its block appears on the **Sound** lane with a small speaker icon, as long as its file. |
| **Add Background Score Here…** | A music track that starts at that second. Its waveform appears on an **Audio** lane. It stays at that second of the film. |

1. Save the project if it has never been saved. Otherwise the app says "Save the project first".
2. Right-click at the moment and pick one of the two items.
3. Choose one audio file and press **Add**.
4. Press Play in Playback to hear it with the dialogue.

To adjust it afterwards:

- Drag the effect's block to move it, or its right edge to cut it shorter (see "Move a block to a fixed time").
- To set an effect's level, make it loop, or fade it in and out, select it in **Sound › Score** or **Sound › Table Read** and use the side panel (see `06-sound.md`). Do the same for a score's level, fades and mute.
- ⌘Z removes an effect you just added.

For music that belongs to one scene and should move with it, add the file as a sound note of kind **Music cue** in **Sound** instead of a music track.

**What it saves:** a copy of the file in the project folder (`assets/audio/sound/` for an effect, `assets/audio/soundtracks/` for a score), and the sound note or the track in the project, saved at once.

**Cost and plan:** none. The app does not make sound effects or music: the file must already be on this Mac.

> **For agents:** place an effect with `sound_note_add` (MCP): `description`, `kind: "effects"`, `file` (an absolute path), and where it goes: `anchor` (the id of a line, action, narration, shot or scene) with `edge` (`start` or `end`) and `offset` in seconds (negative is before), or `at` (a second of the film). Place a score with `sound_music_add`: `path`, `start` or `anchor`, `level`, `fadeIn`, `fadeOut`. Each answer carries `heard`: where the sound starts and ends, and what is being said there. `sound_film_mix` (read only) lists every sound of the film on its clock. Get ids from `project_timing` with a `scene`; its item times count from the start of that scene. These tools change the project and spend nothing. See "Place sounds on the film" in `06-sound.md`.

## Mark moments with flags

Flags are named, coloured marks on the ruler ("music in", "act break") that you can jump between.

**Where:** the Timeline panel: right-click the ruler.

1. Choose **Add Marker Here**. In the **Add Marker** box, fill in **Name:**, pick an **Icon:** and a **Color:**, and click **Add**.
2. To change or remove a flag, right-click it › **Edit Marker...** or **Delete Marker**.
3. Jump between marks with **‹ Marker** and **Marker ›**. These also stop at every scene start, sequence start and note.

A flag is a fixed second. It does not move when the script before it gets longer or shorter.

**What it saves:** your flags, in a file named `markers.json` beside the project file, not inside the project file.

> **For agents:** no tool does this. The MCP tools `marker_add` and `marker_remove` act on the Editor's timeline, not on this one.

## Add lighting, effects and support cues

Cues are stage-style marks placed against the film's clock. You can add two kinds: a lighting cue (a lighting change) and an SFX cue (a special effect such as smoke, rain or pyrotechnics; not a sound effect). A third kind, the support cue (a crew action), cannot be added today.

**Where:** the Timeline panel: right-click the ruler › **Add Lighting Cue Here** or **Add SFX Cue Here**. The lanes **Lights** and **SFX** appear once a cue of that kind exists.

1. Fill in the small box: the cue's name, number, type, intensity, duration in seconds and colour.
2. Drag a cue to move it; drag its right edge to resize it (0.5 s at least).
3. To change or remove a cue, right-click it › **Edit Light Cue...** or **Delete Light Cue** (**Edit SFX Cue...** or **Delete SFX Cue**).

Cue times are fixed seconds of the film and do not follow the script. A cue that ends after the script ends makes the film longer on the Timeline. Playback lists the cues active at each moment in its sidebar; they make no sound.

What does not work:

- **Add Support Cue Here** is in the same menu and does nothing: it prepares a box that no screen shows, and no cue is made. A support cue that is already in an older project is drawn in the **SUPPORT** lane, can be dragged and resized, and is exported; it cannot be edited or deleted.
- Double-clicking a cue does not open the cue. It opens Story Design on whatever mode was open there last, with nothing selected: Story Design has no lighting mode. See the Known limits of `04-story-design.md`.
- The small box is the only editor. A cue's other fields stay at their defaults.

**What it saves:** the lighting and SFX cues, in the project.

> **For agents:** no tool adds, reads, changes or deletes a cue, in the MCP server or in the Assistant: `light_cues`, `sfx_cues` and `support_cues` are not a `kind` that `project_put`, `project_list` or `project_get` accepts. A person adds lighting and SFX cues in the app; nobody can add a support cue.

## Watch the film in Playback

Playback is a rough "watch the film" preview. It steps through every shot of every scene in order, shows each shot's video or shot preview, plays the voice takes and the music, and shows each line as a subtitle. It makes no file and is not the Editor's cut.

**Where:** toolbar › **Playback**. The picture is on the left with the transport under it; a sidebar on the right lists what is on screen now. The bottom Timeline shows the playhead moving as the film plays.

1. Open **Playback**. The list of what to play is built at this moment. It opens where the Timeline's playhead stands, and at the start when there is no playhead or it was left at the film's end.
2. Press Space, or the round button, to play and pause.
3. Use the transport, or click or drag the thin bar above it (white ticks mark scene starts). You can also click or drag the Timeline's ruler; Playback follows.
4. After you change a line, a length, a take or a shot in another section, open Playback again to see the change. It is taken in when Playback comes back on screen, at the same moment of the film.
5. Open another section while the film plays and it keeps playing: see "See what the playhead is over in every view".

| Control | What it does |
|---|---|
| Go to start, go to end | Jump to the first or last moment |
| Previous scene, next scene (⌘←, ⌘→) | More than 1 s into a scene, previous goes to its start |
| Previous shot, next shot (←, →) | More than 1 s into a shot, previous goes to its start |
| Play / pause (Space) | Playback stops by itself at the end. Play at the end starts the film again. |
| Stop | Pauses and returns to 0. This is also what ends the film when it is paused part-way: until then Space resumes it from any section. |
| Speed menu | **0.5x**, **1x**, **1.5x**, **2x** |
| Speaker button and slider | Mute, and volume. The volume starts at a quarter. |
| **DIALOGUE TRACKS** (the button appears once a line has a take) | Mute one character's takes and subtitles; **Unmute All** |
| Voice all dialogue; Storyteller | See the next two sections |

**What plays**

| | What you get |
|---|---|
| Picture | For each shot: its video if it has one, otherwise its shot preview, otherwise a placeholder with the shot number and description. A scene with no shots changes no picture: the previous shot stays up. |
| Voices | Every line that has a take, for the length of the line (see "A voice take sets a line's length"). |
| Music | Every music track, from its start, at its level, coming up over its fade in and going down over its fade out, unless muted. |
| Sounds | Every sound note that has a sound file (ambience, effect, music cue, voice effect), where its block sits on the Timeline: at its level, repeating when **Loops** is on, with its fades. Each starts exactly on its moment. |
| Subtitles | The speaker's name and the line, for every line with text, voiced or not, for exactly the line's length. |
| Silent | A sound note with no file, and lighting, effects and support cues, are listed in the sidebar and make no sound. Actions and narrations take their time and show nothing. |

**How Playback times the film**

- Lines, actions and narrations follow the rules in "How long everything lasts": the project's reading speed, take lengths and hand-set lengths. These are the lengths the Timeline shows.
- Playback ignores the hand-placed starts of lines, actions and narrations.
- Shots are placed by the same rules: links first, then the unlinked shots share what is left. Then each shot's start and length are taken from its card on the Timeline (matched by shot number and scene name), which is how a shot you dragged there reaches Playback. Then the shots are sorted by their starts, no shot is counted as shorter than 1.0 s, and a shot that would run past the next shot's start is cut there.
- The total is the later of the script's end and the last shot's end. Timecode reads minutes, seconds and frames at 24 frames per second.

The sidebar shows cards for the current moment: **SCRIPT**, **LIGHTING**, **SPECIAL EFFECTS**, **SUPPORT**, **SOUND**, **PROPS**, **CHARACTERS**, **LOCATIONS**, **COSTUMES**, **CURRENT SHOT**, **SCENE** and **TAKES**. Double-click a card to pause and open the matching place in the app. For **LIGHTING**, **SPECIAL EFFECTS** and **SUPPORT** there is no matching place: Story Design opens on whatever mode was open there last, with nothing selected. The **Duration** row under **CURRENT SHOT** is the time the shot has in Playback, not the duration stored on the shot.

If the project has no shots, the picture reads "No shots to play" and Play does nothing.

**What it saves:** nothing. Speed, volume and mutes are not kept.

> **For agents:** no tool drives Playback. The Assistant's `navigate` with `view: "playback"` opens it, runs without approval and changes nothing in the project; an outside agent runs it with `assistant_run` (MCP). `project_timing` (MCP, reads only) returns the lengths of the lines, actions and narrations that Playback plays. Its shot times are the shared rule's; Playback then counts no shot as shorter than 1.0 s and cuts a shot at the next shot's start, so a shot can differ there. An outside agent that needs a timed cut it can check and export builds one with the Editor tools (see `07-editor.md` and `11-agents-and-mcp.md`).

## See what the playhead is over in every view

The Timeline has one playhead for the whole app. Whatever it is over (a scene, a shot, a line or an action) is what the view on screen shows, and choosing something in a view moves the playhead to it. The playhead moves when the film plays, and when you click or drag the Timeline's ruler.

**Where:** the Timeline at the bottom of the window, with any section open.

| View on screen | What it shows for the playhead | What moves the playhead from here |
|---|---|---|
| **Shot List**, in the list and in **Storyboard** | Selects the shot on screen at that moment and scrolls to it | Selecting another shot |
| **Sound › Score** | Selects the line being spoken, so the side panel shows it; the Score's own playhead goes to the same time | Selecting a line; the Score's ruler when the Score plays |
| **Sound › Table Read** | Opens the scene, selects the line and scrolls to it | Selecting a line |
| **Bubble** | Opens the scene, lights the line, action or narration and scrolls to it. It stays lit while the playhead is over it. | Selecting a dialogue line |
| **Script** | Scrolls to the line, action or narration | Nothing: the cursor in the script does not move the playhead |
| **Scenes**, the wall of cards | Rings the scene's card and scrolls to it. It does not open the scene's page. | Clicking a card (which opens its page) |
| **Scenes**, a scene's page | Changes to the page of the scene the playhead is in | |
| **Scenes › Connections** | Shows the scene, with the line and the shot marked | |
| **Playback** | Is the film itself | The transport and the keys |

The other sections (Overview, Story Design, Vision Board, Production, Curation, Editor) do not follow the playhead. The Editor has a playhead of its own for its cut.

**The film keeps playing when you leave Playback.** Press Play in Playback, then open the Shot List, Sound, Bubble, Script or Scenes: the film goes on, the playhead goes on moving, and each of those views keeps showing what it is over. The same is true of the Score when you press Play in Sound. Space pauses and resumes the film from any view while no text field has focus. A film paused part-way stays where it is until you press **Stop** or it reaches its end.

Rules that keep this from getting in your way:

- A view follows the playhead only while it is the view on screen.
- A view does not change what it shows while you are typing in a text field. It catches up at the next change after you stop.
- What you click stays selected. Two shots that begin at the same moment share one place on the Timeline; clicking either one selects that one, and the playhead moving on decides again.
- A shot that is on no part of the Timeline (linked to nothing, with no time of its own) can be selected, and the playhead stays where it was.
- Moving the playhead while the film is paused makes no sound. Play goes on from the new place.
- Only one thing plays at a time. Starting the Score or a table read in Sound pauses Playback's film; starting Playback's film pauses the Score and stops a table read.
- Playback opens where the playhead stands. Double-click the ruler to remove the playhead; Playback then opens at the start.

**What it saves:** nothing. The playhead's place is not kept in the project or between launches.

**Why:** a film is one line of time, and each section is a different view of the same moment. Following the playhead answers "which shot is this line under?" or "what is said over this shot?" without searching (owner's request, 28 Dec 2026).

> **For agents:** no tool moves this playhead or reads where it is. `playhead_set` (MCP) moves the Editor's playhead, which is a different one. To find what plays at a moment, read `project_timing` (MCP): it returns the start and length of every line, action, narration and shot.

## Voice all dialogue from Playback

This gives every line of the film a take in one run, each in its character's voice, so that Playback has sound. Each voiced line with no hand-set length then lasts as long as its take plus 0.15 s, so the run changes the length of the film.

**Where:** **Playback**, the transport: the waveform-with-plus button (tooltip begins **Voice all dialogue**).

1. Leave **Only lines without a voice** ticked to keep existing takes. Untick it to voice every line again, which replaces the takes.
2. Leave **Direct each line from its scene first** ticked to have an emotion written for each line that has none.
3. Read the summary: the number of lines and characters, and either "about $X.XX with" the service's name or "on this Mac".
4. Click **Voice N lines**. **Cancel** stops after the line in progress; finished takes stay.
5. Read the result ("Voiced N · failed N · not attempted N") and click **Done**. Playback rebuilds its list so the new takes play, at their new lengths.

The project must have been saved once. Three failures in a row stop the run.

Music tracks, flags and cues placed before the run stay at their fixed seconds while the lines around them move. Voice the film before you place them, or check them afterwards.

**What it saves:** one sound file per line in the project folder, and its place on the line; a voice on each character that had none; an emotion on each line that had none (with the second box ticked). No length is stored: each line follows its take.

**Cost and plan:** the voices come from the service chosen for dialogue voices: an online service at about $0.30 per 1,000 characters (read 2026-12-27), or **On this Mac**, free. Writing the emotions is one online text request per scene, even when your text service is set to this Mac. Needs the Creator plan. More in `06-sound.md`.

> **For agents:** `sound_lines_voice` (MCP) needs a `scene`, a `character` or `lines` (there is no whole-film default) and voices at most 60 lines per call; call again while `remaining` is above 0. It changes the project and the film's timing, and spends money unless dialogue is voiced on this Mac. The Assistant's `generate_dialogue_audio` voices one scene, spends, and needs approval and the Creator plan.

## Hear the film told in Storyteller mode

Instead of playing the lines, a narrator tells each scene as a story over a slideshow of the scene's pictures. Use it to pitch, or to hear the story before anything is voiced.

**Where:** **Playback**, the transport: the book button (tooltip **Storyteller — hear the screenplay told as a story**). While it is on, a strip labelled **STORYTELLER** shows one chip per scene.

1. Click the book button.
2. The first time for a project, the **Storyteller narration** sheet lists each scene as "cached" or with an estimate, and a total. Click **Generate & Play (~$X)**, or **Cancel**. Later the sheet appears only when cost estimates are switched on and the estimate is above $0.05.
3. Scenes are made one after another. Playing starts when the first is ready and waits at a scene that is not ready ("Preparing scene…").
4. Use the normal transport. Click a scene's chip to jump to it.
5. Click the book button again, or the ×, to leave. The playhead returns to the matching moment of the film.

Timing in this mode:

- The narration is the clock. Each scene lasts exactly as long as its narration sound, measured from the sound and never estimated.
- A scene's shots keep their order and their share of the scene: a shot that had 30 % of the scene has 30 % of the narration.
- Scenes with nothing to tell are skipped.
- Voice takes, music, sound notes and shot video do not play. The picture is the scene's overview picture followed by its shot previews.
- The length of the narration is not tied to the scene's length on the Timeline.

**What it saves:** nothing in the project. The narration sound is kept on this Mac, outside the project folder, so it does not travel with a copied or synced project. A scene is made again only when its script changes, or what the narrator is told changes (the narrator's voice, or the scene's mood, time of day or weather). **Clear narration cache** deletes this project's narration.

**Cost and plan:** one text request and one voice request per scene that is not cached, from the services chosen for text and for dialogue voices. Needs the Creator plan. The narrator's voice is set in **Sound**, settings, **Narrator**.

> **For agents:** `start_storyteller` (Assistant, Creator plan) opens Playback in this mode. It spends nothing itself: the person confirms any cost in the app. Over MCP, `assistant_run` with `tool: "start_storyteller"` runs it; no plan is checked there.

## Fix a project whose pacing feels wrong

Work through these in order. Each step is something the app does today.

1. **See the truth.** On the Timeline, turn on the Action lane and zoom in until dialogue blocks stop stacking, so that widths are lengths.
2. **Find the cause.** A voice cut off or followed by silence: the line has a hand-set length that does not fit its take (step 3). Replies that come late after every line: takes that carry silence at their ends, as those made on this Mac before 28 Dec 2026 do (step 3). Long dead stretches between lines: free-standing actions with long descriptions, up to 8 s each, or actions held longer by hand (step 4). A beat that passes too quickly: a short action at 1.5 s (step 4). Pictures out of step with the script: shots that are not linked, or unlinked shots with no room (step 5). One block in the wrong place with a hole beside it: a pinned block (step 6). Unvoiced lines that read too fast or too slow: the reading speed (step 7).
3. **Let voiced lines follow their takes.** On each voiced line that was trimmed or reset, choose **Follow the voice take**: see "Match a voiced line to its take". Where an older take starts or ends with silence, voice the line again or trim the take to its words (same section).
4. **Deal with the actions.** Trim each action that needs a particular screen time to that time, and attach to its line any action that happens during a line: see "Set how long actions last".
5. **Link shots to what they cover**, lines and actions alike, and give the shots you leave unlinked a duration each: see "Link shots to the lines they cover" and "Set the length of an unlinked shot".
6. **Un-pin drifted lines.** On a voiced line with a hand-set length, **Follow the voice take** un-pins it; on a line with no take, **Reset to spoken length** does, and you can trim it again afterwards. Do not drag blocks sideways unless you mean to pin them.
7. **Time the lines that are not voiced.** Set **WPM:** if the estimates read too fast or too slow for the film, and mind the punctuation: each `.`, `!` or `?` adds 0.2 s, each comma 0.15 s, each ellipsis typed as three dots 0.95 s. "Wait... no... stop." is 1.0 s of words at 180 words a minute and 2.1 s of pauses.
8. **Check in Playback.** Leave Playback and open it again after every round of changes.

What you cannot do in the app: trim, reset or un-trim many lines at once, set a reading speed per scene or per character, or type a length as a number. Do not expect **Analyze** to fix pacing: it sets no lengths.

> **For agents:** an outside agent can do steps 2 to 7 over MCP. Find the cause with `project_timing` (the film, then one `scene` at a time) and `project_check`. Then write with `project_put`, which changes the project at once, with no approval, and spends nothing: step 3, `manual_duration: null` on the line (`kind: "dialogue"`); step 4, `manual_duration` or `parent_dialogue_id` on the action (`kind: "action"`); step 5, `linked_dialogue_ids`, `linked_action_ids`, `linked_narration_ids` and `duration` on the shot (`kind: "shot"`); step 6, `manual_start_time: null` on the pinned item; step 7, `reading_speed_wpm` with `kind: "project"`. Several changes go in one call as `items` and are applied all or none. To change a take's length, use the sound tools: `sound_lines_voice` with `regenerate`, or `sound_file_edit` (`edits: [{"op": "trim_speech"}]` cuts an older take down to its words). Call `project_timing` again to confirm, and `project_save` to write the file at once. No tool plays the film or turns on a lane, so steps 1 and 8 are for a person: ask them to open Playback again and listen. The Assistant has no tool that sets a length or the reading speed.

## Known limits

**Lengths and takes**

- A hand-set length wins over a take. A line that was trimmed or reset before it was voiced keeps that length afterwards, so its take is cut off or followed by silence until you choose **Follow the voice take**. Nothing warns you, and no screen lists or marks the lines that have a hand-set length.
- **Follow the voice take** works on one dialogue line at a time. There is no "follow every take".
- No command removes a hand-set length from a line with no take, an action, a narration or a sound note. Trim again, or for a line use **Reset to spoken length**, which stores another number.
- An action's length comes from the number of words in its description, between 1.5 s and 8 s. It says nothing about how long the event takes on screen; set that by hand.
- An action's length is still an estimate from its words. In a film of still pictures, a silent action longer than a few seconds feels slow, which is why an action with no hand-set length stops at 8 s. Set long holds by hand, and only where you want them.
- The 0.15 s after a take cannot be changed.
- Only takes made on this Mac are saved without their silent ends. A take made on this Mac before 28 Dec 2026, and any take from an online service that starts or ends with silence, keeps it: its line is longer and the next line comes later. Nothing marks such takes, and nothing trims every take at once: voice the line again, or trim one take at a time (**Trim a voice take to its words** in the waveform editor, or `sound_file_edit` with the `trim_speech` edit over MCP).
- If a take's sound file is missing or cannot be read, the line is timed from its words, and nothing says so.
- After a take is made again or edited, the Timeline shows the new length within about a second while it is on screen. Playback shows it when it is next opened.
- The pauses, **Shortest Action** and **Sound Note Duration** in **Settings › Timeline** belong to this Mac, not to the project. The same project can have a different length on a Mac where they differ. Only the reading speed set with **WPM:** travels with the project, and a project that has none follows each Mac's **Words Per Minute**.
- An ellipsis typed as three dots is counted as three sentence ends and one ellipsis: 0.95 s of pause.
- How words are counted in scripts that do not use spaces and Latin letters the way English does (Malayalam and other Indic scripts, for example) is not confirmed. Check a few lines on the Timeline.
- There is no reading speed per scene or per character, no number field for a line's length, and no way to change many lines at once.
- The scene page figure in **Scenes** never reads less than "~5.0s", even for a scene whose items add up to less.
- A project made before the app timed films this way is longer when you open it now, wherever its action descriptions are long (an action used to last a flat 2 s), and its voiced lines change to the lengths of their takes. Music, flags, cues and pinned blocks placed against the old lengths stay at their old seconds. Lines that already had a hand-set length keep it.
- The numbers the app starts with changed on 28 Dec 2026 (see "Why these numbers" in "How long everything lasts"). A project opened now is shorter than it was before that day: by 0.15 s for each voiced line; in lines timed from their words, by the smaller pauses, and by the faster reading speed when the project has none of its own; and in actions with no hand-set length. A value that had been changed in **Settings › Timeline** stays as it was set on that Mac. Music, flags, cues and pinned blocks placed against the old lengths stay at their old seconds.

**Settings that do nothing or are not kept**

- **Settings › Timeline**: **Default Zoom (pixels/sec)**, **Row Height**, **Row Gap**, the **DEFAULT VISIBILITY** switches and **ELEMENT COLORS** are stored on this Mac and read by nothing. The **PLAYBACK ESTIMATION** card is the part of that pane that works.
- The Timeline's **Zoom:**, **Tracks:** toggles and checkboxes go back to their defaults at every launch.
- **Global** on the Timeline is always on and clicking it does nothing. The Timeline always shows the whole film; selecting a scene elsewhere does not narrow it.
- **Duration:** always shows the whole film, although its tooltip reads "Current scene / Total duration". There is no per-scene length on the Timeline.
- The tooltips name the shortcuts Cmd+Shift+0 (Fit), J and L (markers). Whether these keys work is not confirmed.

**Blocks on the Timeline**

- At normal zoom a dialogue block is drawn as wide as its text (up to 800 pixels), not as wide as its length, and for the same reason cannot be trimmed short without zooming in.
- A trim starts from the block's drawn width, not from its length.
- After a trim, later blocks keep their old places on screen until the Timeline next redraws.
- A hand-placed start of a line, action or narration is a second of the whole film. It does not move with the script, moves nothing else, is ignored by Playback and the Sound score, and can be cleared only for a dialogue line (by **Reset to spoken length**, or by **Follow the voice take** on a voiced line with a hand-set length). A sound block is not pinned this way: see "Move a block to a fixed time".
- A sound effect is held against one line, action or narration. If that item is deleted, the sound goes back to its place in the scene's order.
- The Timeline cannot change a sound's level, loop or fades, and cannot remove a sound note. Select the sound in **Sound** and use its side panel.
- A sound note with its own start and end times is placed at those seconds of the whole film, not of its scene.
- Dragging a scene or sequence label on the Timeline moves the label only until the next redraw. Nothing is saved.
- Scenes are matched by name when you click, move or resize on the Timeline, and a shot's hand-placed position is looked up by shot number. Two scenes with the same name, or the same shot number in two scenes, can send an edit to the wrong place.
- The Timeline cannot mute or remove an imported music track. Use Sound.
- Flags are kept in `markers.json` beside the project file. Whether that file travels with cloud sync is not confirmed.
- When voicing from the Timeline fails, no message is shown.

**Cues**

- **Add Support Cue Here** does nothing, so a support cue cannot be added. One that is already in an older project is drawn, can be dragged and resized, and is exported, and cannot be edited or deleted.
- Double-clicking a lighting, SFX or support cue on the Timeline, or its card in Playback, opens Story Design on whatever mode was open there last, with nothing selected. No screen shows a cue's full set of fields.

**Shots**

- A duration set on a linked shot is stored and not used. This includes the durations **Analyze** writes.
- An unlinked shot's duration sets its share of the free time, not a number of seconds. Among unlinked shots that share a stretch, one with no duration counts as the average of the others' durations.
- When the linked shots leave no time between them, an unlinked shot placed there overlaps the next shot on the Timeline and may not be seen in Playback.
- A link to an action or narration that is attached to a line does not place a shot. The link to the line does.
- A shot's span follows where its lines, actions and narrations fall in the back-to-back layout, not where a pinned block was dragged to.
- Two shots linked to the same items start together, and Playback shows only the one with the higher shot number.

**Analyze**

- Its reordering can interleave a scene wrongly. The AI is told to number dialogue, actions and narrations separately (each from 1), while the app sorts all three by one shared number. Review **Chronology Reordering**, or cancel.
- **Apply Changes** is all or nothing.
- It always uses Google Gemini online, whatever text service is chosen, and cannot run on this Mac.
- Long lines are cut to between 25 and 200 characters before they are sent, depending on the size of the scene.
- The Assistant's version applies its changes with no review sheet.

**Playback**

- The list of what to play is built when Playback opens. Edits made while it is open, a new take or a changed reading speed included, are not picked up until you leave and come back (adding or removing a sequence, and finishing **Voice all dialogue**, are the exceptions).
- A speed or volume change does not reach a voice take that is already playing; it applies from the next line. Music and sounds follow within a moment. A shot's video always plays from its first frame at normal speed, even after a jump into the middle of the shot.
- Music does not drop under the dialogue by itself. Set each track's and each sound's level by hand: a bed under speech stays clear at 15 to 35%.
- A sound starts exactly on its moment, but its end is checked about 15 times a second. A sound cut short by a hand-set length can run up to 0.07 s over; give it a fade out.
- A sound placed while Playback is open is heard the next time the film passes it. A changed line length is not taken in until you leave Playback and come back.
- Pressing Play at the end of the film does nothing. Go to the start first.
- There is no loop, no full screen, no export and no switch for subtitles.
- The takes filmed for a shot are counted in the sidebar and are not played.

**Storyteller**

- The narration is kept outside the project folder and is lost on another Mac.
- If one scene fails, the scenes after it wait. Press Play to try again.
- The Storyteller estimate prices speech at $0.015 per 1,000 characters, and **Voice all dialogue** at $0.30 per 1,000 characters (both read 2026-12-27). The two figures do not agree.

**Agents**

- The in-app Assistant has no tool that sets, reads or removes a hand-set length, and none that sets a hand-placed start or the reading speed. It changes a shot's links and duration only through `analyze_timeline`, which applies what an AI proposes. An outside agent sets all of these directly with `project_put` (MCP), and reads the computed lengths with `project_timing` (MCP).
- `project_put` checks nothing about timing. A hand-set length shorter than the line's take, a link to an item of another scene and a duration on a linked shot are all accepted. Afterwards `project_check` reports a hand-set length shorter than its take, and a shot none of whose links is in its scene.
- `project_timing` gives the script's clock. Its film length does not include a music track or a cue that ends after the script, which the Timeline's **Duration:** does, and it ignores the hand-placed starts of lines, actions and narrations. It does not list an action or a narration that is attached to a line, because that item takes no time.
- The order of lines, actions and narrations is `chronology_number`. `project_move` changes an item's place in its list or its scene, not that number: set `chronology_number` with `project_put` to reorder.
- An outside agent places sounds with the `sound_*` tools and reads where each is heard with `sound_film_mix` (MCP). Its times are on the same clock as `project_timing`. The Assistant has no tool for placing a sound.
- No tool, in the MCP server or the Assistant, opens or drives the Timeline panel, adds a flag, or adds, reads or changes a lighting, SFX or support cue. An outside agent opens Playback and runs **Analyze** only through the Assistant's tools (`assistant_run` with `navigate` or `analyze_timeline`).

## See also

- `02-writing.md`: writing lines, actions and narration in Script and Bubble; order numbers; attaching items to a line.
- `05-shots-and-storyboard.md`: shots, shot previews and the Shot List.
- `06-sound.md`: voices, emotions, takes, the waveform editor, music and the Sound score.
- `07-editor.md`: the Editor, where a cut is built from real clip lengths and exported.
- `09-ai-services.md`: choosing online services or **On this Mac**, costs and plans.
- `10-assistant.md` and `11-agents-and-mcp.md`: the tools named in the "For agents" blocks.
- `12-project-file.md`: the fields that hold lengths, starts, links, takes and the reading speed.
- `13-making-a-film.md`: where timing fits in making a whole film.
