---
id: sound
title: "Sound: voices, dialogue, music and sound notes"
summary: Give each character a voice, write each line's emotion, voice and edit the takes, lay in music and sound notes, and export lists for the sound team.
order: 60
---

# Sound: voices, dialogue, music and sound notes

The Sound section is the one place for everything the film sounds like: who speaks in which voice, how each line is spoken, the voiced takes, the music, and the ambience and effects written into scenes. It shows what exists and what is still missing. Use it once the script has scenes, characters and dialogue, and come back to it whenever the script changes.

Three words are used the same way throughout this chapter:

- A **line** is one piece of dialogue with spoken text.
- A **take** is the sound file of a line being spoken. A line has one take in use at a time.
- A line's **emotion** is a short sentence on how that one line is spoken ("low and shaken, holding back tears, slows on the last words"). Some buttons call it a **direction** ("Direct this scene", "Lines directed"), and the tooltip on a bubble's emotion in the Bubble view calls it "Delivery". It is one thing.

## At a glance

| You want to | Section |
|---|---|
| Find your way around the section | [Open the Sound section](#open-the-sound-section) |
| See the whole film's sound and its gaps | [See the film's sound in time](#see-the-films-sound-in-time) |
| Hear a scene as a script page | [Hear a scene read aloud](#hear-a-scene-read-aloud) |
| Work on one line, scene, track or sound | [Work on the selection in the side panel](#work-on-the-selection-in-the-side-panel) |
| Set how a character sounds | [Define a character's voice](#define-a-characters-voice) |
| Give characters a voice, one by one or all at once | [Cast voices](#cast-voices) |
| Make a character sound like one person on every line voiced on this Mac | "Choose a voice for a character" in [Story Design](04-story-design.md#choose-a-voice-for-a-character) |
| Make a character sound like an actor, from a recording of them | [An actor's recording as the voice](#an-actors-recording-as-the-voice) |
| Give takes that are already voiced a recorded voice, in any language | [Change takes into a recorded voice](#change-takes-into-a-recorded-voice) |
| Choose who speaks the dialogue: Google, ElevenLabs or this Mac | [Choose the dialogue voice service](#choose-the-dialogue-voice-service) |
| Know what each service does with each voice setting | [What each voice service is told](#what-each-voice-service-is-told) |
| Voice dialogue free on this Mac | [Voice dialogue on this Mac](#voice-dialogue-on-this-mac) |
| Voice a film in Malayalam or another language online, and put a sigh, a laugh or a pause inside a line | [Google's Gemini 3.8 voices](#googles-gemini-3-8-voices) |
| See which model will speak a line before you voice it | [Check what will speak a line](#check-what-will-speak-a-line) |
| See which engine made the take a line plays, and which would make the next | [Which engine voices a line](#which-engine-voices-a-line) |
| Say how a line is spoken | [Write a line's emotion](#write-a-lines-emotion) |
| Make takes for one line, a scene or everything missing | [Voice lines](#voice-lines) |
| Use a sound file of your own as a line's take, or throw a take away | [Use a file of your own or discard a take](#use-a-file-of-your-own-or-discard-a-take) |
| Speak a line yourself into a microphone or a sound card | [Record a line yourself](#record-a-line-yourself) |
| Make a take louder, cleaner, or put a room, an echo or a telephone on it | [Shape the sound of a take](#shape-the-sound-of-a-take) |
| Cut, fade, level, speed or pitch a sound | [Edit a sound in the waveform editor](#edit-a-sound-in-the-waveform-editor) |
| Have a line, or a phrase of it, performed again three ways | [Direct a line or a phrase again](#direct-a-line-or-a-phrase-again) |
| Bring back an earlier performance | [Bring back an earlier take](#bring-back-an-earlier-take) |
| Lay music under the film | [Add and mix music tracks](#add-and-mix-music-tracks) |
| Write ambience, effects and music cues into a scene | [Add sound notes and attach sound files](#add-sound-notes-and-attach-sound-files) |
| Put an effect or a score at an exact moment, and hear it with the dialogue | [Place sounds on the film](#place-sounds-on-the-film) |
| Set the narrator and how lines are directed before voicing | [Change the Sound settings](#change-the-sound-settings) |
| Hand lists to a sound team | [Export lists for the sound team](#export-lists-for-the-sound-team) |
| Hand the voice takes themselves to someone, as plain sound files | [Write the takes out as files](#write-the-takes-out-as-files) |
| Know what it costs | [What voicing costs](#what-voicing-costs) |

## Open the Sound section

**Where:** the top toolbar, the button with the waveform icon and the tooltip **Sound**, between Story Design and Editor. A project must be open.

The section has three tabs: **Score**, **Cast** and **Table Read**. To the right of the tabs are:

- a ring with "N of M lines voiced" (or "No dialogue yet");
- an **Export** menu ([Export lists for the sound team](#export-lists-for-the-sound-team));
- a gear, **Sound settings** ([Change the Sound settings](#change-the-sound-settings));
- a side-panel button ("Hide the inspector" / "Show the inspector"). It is not shown on the Cast tab.

Under the tabs, on every tab, one line names the engine that voices this film's dialogue. It starts "Dialogue voices:" and reads, for example, "On this Mac · 42 lines: svara-TTS · 3 lines: Qwen3-TTS Voice Design" or "Google, online · Gemini 3.8 Flash TTS". Its **Change** menu sets the engine. See [Which engine voices a line](#which-engine-voices-a-line).

How the section behaves:

- The tab you were last on is remembered. Changing tab stops anything that is playing.
- **Space** plays or pauses on the Score, on the Table Read and in the open waveform editor, when no text field has focus. On the Cast tab it does nothing.
- When something works ("3 lines voiced") or fails, a small message appears above the transport. It stays until you close it with its ×.
- The section is always dark.
- A change here marks the project as unsaved, and the app's autosave writes the project file about half a second later (see `01-getting-started.md`, "Save a project"). Sound files (takes, music, attached sounds) are written into the project folder at once, which is why most actions need a project that has been saved at least once.

**Cost and plan:** the section opens on every plan. Two buttons inside it need the **Creator** plan: "Voice N missing lines" and "Perform 3 takes". On a lower plan they are dimmed with a lock, and a click opens the upgrade sheet. Signed out, the session counts as Free.

> **For agents:** `sound_overview` (MCP) returns the state of the open project's sound in one read: counts of lines voiced and directed, who has a voice, the music tracks, the sound notes, what is still missing, and the same counts for each scene. Start with it. It changes nothing and spends nothing. Every `sound_…` tool acts on the project open in the app and refuses when none is open, except the four voice-engine tools named in [Voice dialogue on this Mac](#voice-dialogue-on-this-mac) and `sound_speak` ([Google's Gemini 3.8 voices](#googles-gemini-3-8-voices)): those read nothing from the project, but an outside agent can reach them only while a saved project is open, because the app's MCP server runs only then. A change made by a tool marks the project as unsaved, as a change made on screen does; `project_save` (MCP, no parameters) saves the open project to its file at once and spends nothing. The `sound_…` tools are the first choice for sound. What they do not reach (a line's words, its length set by hand, the rest of a character, the shots) is read with `project_list` and `project_get` and changed with `project_put` (MCP); see `11-agents-and-mcp.md`.

## See the film's sound in time

The Score shows the whole film left to right: scene pictures on top, then four lanes of sound. Anything written but not yet heard is drawn as a dashed outline, so gaps are visible at a glance.

**Where:** **Sound › Score**.

| Lane | What it shows | What you can do |
|---|---|---|
| **Scenes** | One picture per scene | Click to select the scene. Double-click to open its Table Read. |
| **Voice** | One block per line, in the character's colour. A voiced line shows its waveform; an unvoiced line is a dashed outline; a line being voiced shows a spinner. The line's emotion is written in italics above the block when there is room. Under a voiced line, a few grey letters say who made its take, such as "Gemini 3.8", "svara" or "File"; a small ring means there is no record ([Which engine voices a line](#which-engine-voices-a-line)). | Click to select the line. Double-click a voiced line to open its take in the waveform editor. Right-click for the line menu. Drop a sound file on a block to use it as that line's take. Hold the pointer over the letters under a block for the whole sentence. |
| **Music** | Each music track as a block from where it starts, with its name, length and waveform. Music cues written in the script are small capsules with an amber diamond, dashed when no file is attached. | **Add** a track, or drop a music file anywhere on the lane. Click a track to select it; double-click to open it in the waveform editor. |
| **Ambience** | Each ambience from where it starts for as long as it runs: the width of its scene, unless it was placed elsewhere or its file is shorter and does not loop. | Click to select; double-click one with a file to open it; drop a file on a dashed one to attach it. |
| **Effects** | Each effect as a dot with its description at the moment it is heard. A filled amber dot has a file. | The same as Ambience. |

Under each lane name is a count ("voiced of total", "N tracks", "with a file of total").

Other controls:

- **Ruler:** click or drag on the time ruler to move the playhead.
- **Zoom:** the slider under the lanes, from 4 to 48 points per second of film.
- **Play:** the round button in the floating transport, or Space. The transport shows the scene name and "time of total". While the Score plays, the side panel follows the line being spoken, the Timeline's playhead moves with it, and the Score keeps playing when you open another section (see "See what the playhead is over in every view" in `03-timing.md`). When the film plays from Playback instead, or you click the Timeline's ruler, the line under the Timeline's playhead is selected here. The Score plays the dialogue takes and the music tracks. If the project has neither, Play reads the selected scene's takes one after another, as the Table Read does.
- **Legend:** "Heard", "Written, not yet heard", "Music cue from the script".

What the Score's clock is: each line is drawn as long as it lasts on the Timeline and in Playback. That is the length you set by hand; without one, the length of the line's take plus 0.15 seconds; and with no take, an estimate from the line's words at the project's reading speed (180 words a minute unless changed). See [Voice lines](#voice-lines) and `03-timing.md`.

What the Score plays: what Playback plays. That is every voice take, every music track at its level and with its fades, and every sound note that has a file, where it is drawn, at its level, with its loop and fades. A dashed shape has no file and is silent.

**What it saves:** looking and playing change nothing.

> **For agents:** `sound_overview`, `sound_lines_list`, `sound_music_list` and `sound_notes_list` (MCP) give the same picture as data, and `sound_film_mix` lists every sound on the film's clock with when it starts and ends. All five only read.

## Hear a scene read aloud

The Table Read shows one scene as a script page: each line under its speaker's name with its emotion in brackets, and the scene's sounds where they fall. It reads the voiced takes aloud in order.

**Where:** **Sound › Table Read**. The left rail lists scenes by sequence, each with a thin bar showing how much of it is voiced.

1. Click a scene in the rail.
2. Press Play in the transport, or Space. The read starts from the selected line, or from the top. The transport gains previous-line and next-line buttons and shows "Line N of M · CHARACTER". The page scrolls to the line being read.
3. To start from a particular line, double-click its row.

On a line row you can:

- click it to select it (the side panel shows the line, and a small **Bubble** link appears beside the name);
- click the bracketed emotion, type, and press Return to change it (Esc cancels). A line with no emotion shows its tags in brackets, or "(click to say how this is spoken)";
- press the dashed **Voice this line** button when it has no take;
- double-click the small waveform to open the take in the waveform editor;
- right-click for the line menu;
- drop a sound file on the row to use it as the take.

On a sound row (ambience, effect, music cue) you can click to select it, play it when it has a file, press **Add music…** or **Add a sound…** when it has none, or drop a file on it.

At the bottom of the page, the row "What else do we hear in this scene?" adds a sound note: see [Add sound notes and attach sound files](#add-sound-notes-and-attach-sound-files). The page header has **Direct this scene**: see [Write a line's emotion](#write-a-lines-emotion).

What you hear during a read:

- Lines without a take are skipped. If no line in the scene is voiced, the message is "None of these lines has a voice yet."
- The scene's first ambience that has a file loops underneath at 35% of its level.
- Effects and music-cue files are not played.

> **For agents:** `sound_lines_list` with `scene` (MCP) returns the scene's lines with their ids, speakers, text, tags, emotion and take; `sound_notes_list` with `scene` returns its sound notes. No tool plays sound aloud; use `sound_file_info` to measure a take.

## Work on the selection in the side panel

The side panel works on whatever is selected in the Score or the Table Read. Open or close it with the side-panel button in the Sound toolbar.

| Selected | The panel shows |
|---|---|
| **A line** | The character, with a caption such as "Voice: Kore · Firm", "No voice yet" or "Not in the cast" (on this Mac: "Voice: Qwen3-TTS Voice Design, from their description"), and a **Cast** button that opens that character on the Cast tab. "LINE N OF M · scene name" and the text. The **EMOTION** block, with the field **Sounds in the line** ([Google's Gemini 3.8 voices](#googles-gemini-3-8-voices)). The take's waveform, or a dashed box "Not yet heard". **Play take** / **Stop**, **Edit**, then **Voice this line** or **New take**, and a **…** button with the line menu. **THIS TAKE WAS MADE BY**, when the line has a take, then **A NEW TAKE WOULD BE MADE BY** (**A TAKE WOULD BE MADE BY** before the first take): see [Which engine voices a line](#which-engine-voices-a-line). The **VOICE CHANGER** block, for a line spoken by a character of the project: see [Change takes into a recorded voice](#change-takes-into-a-recorded-voice). **Use a File…** ([Use a file of your own or discard a take](#use-a-file-of-your-own-or-discard-a-take)) and **Show in Bubble**. |
| **A scene** | The scene's picture and name; three meters ("Lines voiced", "Lines directed", "Sounds with a file"); **Table read**, **Direct** (writes an emotion for lines that have none) and **Voice** (voices lines that have no take, after asking); and **HEARD IN THIS SCENE**, the scene's sound notes (click one to select it). |
| **A music track** | See [Add and mix music tracks](#add-and-mix-music-tracks). |
| **A sound note** | See [Add sound notes and attach sound files](#add-sound-notes-and-attach-sound-files). |
| **Nothing** | The project name, "length · N scenes", four meters ("Lines voiced", "Lines directed", "Characters with a voice", "Sounds with a file"), and **STILL TO DO**: up to five rows, each a shortcut to the place where the gap can be closed (characters with no voice, lines with no emotion, lines with no take, sound notes with no file, music cues in a project with no music). |

The panel's small headings are in capitals on screen; after their first mention this chapter writes them in ordinary case ("the Voice changer block").

When the section opens, the first scene with dialogue is selected, so the panel starts on a scene.

The **line menu** (right-click a line in the Score or the Table Read, or the **…** button in the panel) holds: **Play**, **Open in the editor**, **Voice this line** / **New take**, **Direct from the scene**, **Use a File…**, **Record a Take…**, **Shape the Sound…**, **Show in Bubble**, **Discard the take**. Play, Open in the editor, Shape the Sound… and Discard the take appear only when the line has a take.

**Show in Bubble** (side panel, line menu, the Table Read's Bubble link, the waveform editor's title bar) opens the line's scene in the Bubble view and highlights the line's bubble. It changes nothing.

> **For agents:** `sound_overview` (MCP) returns the same meters and the same "still to do" sentences. No tool opens the Bubble view from a line.

## Define a character's voice

A character's voice is defined once, on the character. Every line of theirs is voiced from these settings plus the line's own emotion.

**Where:** **Story Design › a character › Voice**. This page is the one place where every attribute of a voice is set. **Sound › Cast** shows the same settings in its casting panel: a change in either place is the same change. To get from one to the other, press **Character design** on the casting panel.

The Voice page has these cards, top to bottom: **Auto-Detect from Script**, **SPEAKER**, **VOICE**, **TONE & EMOTION**, **PACE & DELIVERY**, **VOICE STYLE**, **PREVIEW**.

| Attribute | On the Voice page | On the Cast panel | Allowed values |
|---|---|---|---|
| Gender | SPEAKER › **Gender** | **SPEAKER**: Man, Woman, Not stated | Male, Female, Neutral, Other. The Cast panel can set Man, Woman or Not stated (Neutral); it shows Other as Not stated. |
| Age in years | SPEAKER › **Age in years** | the **Age** field followed by "years" | 0 to 150 |
| Voice | VOICE: "Recommended", then "Other Voices" | **VOICE**: the five best, then "N more voices" | One of the 30 named voices listed in [Cast voices](#cast-voices) |
| Tone | **Tone** chips; several can be on | **SOUNDS** | Warm, Cold, Authoritative, Gentle, Intense, Playful, Serious, Mysterious, Defiant, Weary, Bright |
| Personality | **Personality** chips; one | **PERSONALITY** | Confident, Nervous, Sarcastic, Cheerful, Melancholic, Aggressive, Calm, Dramatic |
| Pace | **Pace** chips; one | **PACE** | Very Slow, Slow, Normal, Moderate, Fast, Rapid |
| Voice age | **Voice Age** chips; one | **Voice age** | Young, Middle-aged, Elderly |
| Accent | **Accent** chips, or "Custom accent (e.g. Scottish, French, Indian)" | **Accent**, free text | Chips: British, American Southern, New York, Irish, Australian, None. Or any text. |
| Style | VOICE STYLE: "Additional style notes (overrides above if conflicting)" | the box "In your own words: how do they speak?" | Free text |

Pace "Normal" and accent "None" count as nothing: no voice service is told them.

When dialogue is voiced on this Mac, the VOICE card says so: "These are the online voices. On this Mac the voice is built from the description above; the voice chosen here adds only its character word (for example “firm”), and is used again if you switch to an online service."

How one line is spoken is not a voice attribute. It is that line's emotion: see [Write a line's emotion](#write-a-lines-emotion). Which service speaks is an app setting: see [Choose the dialogue voice service](#choose-the-dialogue-voice-service).

**The SPEAKER card's "Voiced by" block** shows, with the settings as they are: the model that will speak this character, where it runs, and what it is told about the character. An orange warning appears when something will go wrong:

- with an online voice, when no voice is chosen ("No voice is chosen yet. Choose one below."), or when the chosen voice is a woman's and the character is set to Male, or the reverse;
- on this Mac, when the gender is not Male or Female, or when no voice model is downloaded;
- on this Mac, for a character with a chosen voice: when Qwen3-TTS Voice Copy is not downloaded, when the chosen take's file is missing, or when the description has changed since the voice was chosen.

**A chosen voice, on this Mac.** While dialogue is voiced on this Mac, the SPEAKER card also has a block headed "<Name>'s voice". Without it, the model builds the character's voice from the description afresh on every line, so one character can sound like different people from line to line. With it, three voices are made from the description, you pick one, and every later line of the character copies that take. The steps, the buttons and what is saved are in "Choose a voice for a character" in [Story Design](04-story-design.md#choose-a-voice-for-a-character).

**To preview the voice:** in the PREVIEW card, type or keep the text (it starts as the character's first line) and press **Preview Voice**. The text is spoken with the current settings and played. Nothing is kept. The button is off until a voice is chosen.

**To let the AI fill the page:** press **Auto-Detect from Script**. It reads the character (role, gender, age, build, background, personality traits and up to five of their lines) and sets voice, tone, personality, pace, accent, voice age and a style note. If the character's traits have not been analysed, it first warns you and offers **Go to Traits** or **Continue Anyway**. It sets one tone only, and only values from the lists above.

**What it saves:** the settings on the character, in the project. A change is heard the next time one of the character's lines is voiced. Takes that already exist are not made again.

**Cost and plan:** Preview Voice is one call to the dialogue voice service (paid online, free on this Mac). Auto-Detect is one text request.

> **For agents:** `sound_voice_set` (MCP) sets any of these on one character: `character` (name or id), `voice`, `tone`, `personality`, `pace`, `accent`, `age` (voice age), `gender`, `years` (age in years), `style`. Give only what changes; an empty string clears a field. It changes the project and spends nothing. `sound_voices_list` reads every character's settings, and `chosenVoice`, the path of the character's chosen take when there is one. `sound_voice_candidates`, `sound_voice_choose` and `sound_voice_release` (MCP) make, choose and let go of a chosen voice: see [Story Design](04-story-design.md#choose-a-voice-for-a-character). No tool runs Auto-Detect or a preview.

## Cast voices

The Cast tab is a wall of character portraits, each with the voice that speaks for them. "Cast" means the character has a named voice.

**Where:** **Sound › Cast**. Filter chips: **Everyone**, **Speaking parts**, **No voice yet (N)**. To the right: "N of M have a voice" and, when anyone has no voice, **Cast all N** or **Cast the other N**.

To cast one character:

1. Click the character's card. The casting panel opens on the right.
2. Under **VOICE**, press the play button on a voice to audition it. It speaks one of the character's own lines, with that line's emotion, in that voice; a character with no lines gets a short greeting. Nothing is kept.
3. Click the row of the voice you want. It is marked "Chosen".
4. Set the rest of the panel (Speaker, Sounds, Personality, Pace, Voice age, Accent, the style box). These are the settings described in [Define a character's voice](#define-a-characters-voice).

A card shows the character's picture from Story Design, their name, and a caption such as "Lead · 34 · 12 lines". **Speaking parts** matches characters to lines by name, ignoring capitals.

A character with no voice shows "No voice yet · suggested: <voice>" on the card, with a **Cast** chip that takes the suggestion.

To cast everyone at once, press **Cast all N** / **Cast the other N**. Each character without a voice gets one of their own; characters already cast are untouched.

Other controls on the panel: **Hear their lines** opens the Table Read on the scene of the character's first line. The play button on a cast character's card plays one of their takes that already exists.

When dialogue is voiced on this Mac, the panel's **ON THIS MAC** block starts with one line on the character's chosen voice:

| The line reads | Meaning |
|---|---|
| "No voice chosen: made from the description on every line. Choose one in Character design, or use a recording above." | The voice is built afresh for every line and can differ from line to line |
| "A voice is chosen: every line copies it." | Every line copies the chosen take |
| "Every line copies the recording above." | The voice is a recording brought in under **ACTOR'S VOICE** |
| "The recording above has no words typed, so every line is still made from the description. The voice changer can change the takes into it." | The recording under **ACTOR'S VOICE** was kept without its words: see [An actor's recording as the voice](#an-actors-recording-as-the-voice) |
| "A voice is chosen, but Qwen3-TTS Voice Copy is not downloaded, so lines are still made from the description." | Download the model in Settings › AI Services |
| "The chosen voice is missing from the project's files. Choose again in Character design." | The take's file is gone; lines are made from the description |

A voice made by the app is not chosen here. Press **Character design** and use the Voice tab: see "Choose a voice for a character" in [Story Design](04-story-design.md#choose-a-voice-for-a-character).

**The 30 named voices.** They are Google's online voices. Each has a one-word character.

| Group | Voices |
|---|---|
| Women (13) | Achernar · Soft, Aoede · Breezy, Autonoe · Bright, Callirrhoe · Easy-going, Despina · Smooth, Erinome · Clear, Kore · Firm, Laomedeia · Upbeat, Leda · Youthful, Pulcherrima · Forward, Sulafat · Warm, Vindemiatrix · Gentle, Zephyr · Bright |
| Men (15) | Achird · Friendly, Algenib · Gravelly, Algieba · Smooth, Alnilam · Firm, Charon · Informative, Enceladus · Breathy, Fenrir · Excitable, Iapetus · Clear, Orus · Firm, Puck · Upbeat, Rasalgethi · Informative, Sadaltager · Knowledgeable, Schedar · Even, Umbriel · Easy-going, Zubenelgenubi · Casual |
| Other (2) | Gacrux · Mature, Sadachbia · Lively |

**How the app chooses a voice by itself.** The same rule gives the suggestion on a card, runs for Cast all, and runs before any voicing for characters who have no voice:

- The age band comes from Voice age if it is set; otherwise from age in years: under 26 is young, 55 or over is older, the rest are middle.
- A character whose gender is Female is cast from the women's voices. Everyone else is cast from the men's voices.
- Within the band, the pick is the voice least used in the project, so no two characters share a voice while one is free.
- Gacrux and Sadachbia are never chosen automatically.

**What it saves:** the voice, and any other setting you change, on the character.

**Cost and plan:** an audition is one call to the dialogue voice service: "Each is one paid voice call" online, "spoken on this Mac, free" otherwise. Casting itself costs nothing.

> **For agents:** `sound_voices_list` (MCP) lists every character with their voice settings, their line count, the voice the app would choose for anyone without one (`wouldGet`), and every voice that can be cast. `sound_voices_cast` gives every character without a voice one of their own; `sound_voice_set` casts one. Both change the project and spend nothing. No tool auditions a voice. Casting a named voice and choosing a voice on this Mac are two different things: a named voice is one of Google's 30; a chosen voice is a take made on this Mac that later lines copy (`sound_voice_candidates`, `sound_voice_choose`).

## An actor's recording as the voice

The casting panel has a block headed **ACTOR'S VOICE**, under the SPEAKER block. It makes a recording of a person speaking, such as the actor cast in the part, the character's voice reference. Two models on this Mac can use the recording:

| Model | What it does with the recording | What it needs |
|---|---|---|
| **Qwen3-TTS Voice Copy** | Speaks every new line of the character in that voice | The words spoken in the recording, typed. Dialogue voiced on this Mac. It does not reach lines in an Indian script |
| **The voice changer (Seed-VC)** | Changes takes that are already made into that voice, in any language: see [Change takes into a recorded voice](#change-takes-into-a-recorded-voice) | The recording alone. Its words are not needed |

The block is shown whichever voice service is chosen, so a recording can be brought in before the service is changed.

1. Select the character in **Sound › Cast**.
2. Under **ACTOR'S VOICE**, press **Use a recording…** and choose a sound file: 3 to 15 seconds of the person speaking, one voice, no music behind it. WAV, AIFF, MP3 and M4A files are read.
3. The block shows the file's name and how much of it is used ("8.5 s", or "the first 13.1 s of 20.9 s"). Press the play button to hear that part.
4. Type the words spoken in that part into **The words spoken in the recording**. Leave the field empty when the recording is for the voice changer only.
5. Press **Use this voice**. With no words typed the button reads **Use without words**. The block now shows the recording with a play button and its words, or "No words typed: for the voice changer only", and the buttons **Use another recording…** and **Stop copying** (**Stop using it** for a recording without words).
6. Voice the character's lines again ([Voice lines](#voice-lines)), or change the takes they have. For a recording with words the block says: "Lines already voiced keep the voice they have. Voice them again to hear them in this one, or change the takes below."

**Stop copying** and **Stop using it** go back to a voice made from the description on every line. The recording's file stays in the project folder, and takes already changed stay as they are.

A recording kept without its words does not change how new lines are spoken. The block says: "Without its words, only the voice changer (Seed-VC) can use this recording: it changes takes already made into this voice. Type the words spoken in it and Qwen3-TTS Voice Copy can also speak new lines in it." To add the words later, press **Use another recording…**, choose the same file and type them.

Warnings the block can show, in amber, for a recording with words:

| It says | What to do |
|---|---|
| "Dialogue is voiced by an online service, which cannot copy a voice. Set Dialogue Voices to On this Mac in Settings › AI Services to use the recording." | Change the service: see [Choose the dialogue voice service](#choose-the-dialogue-voice-service). The voice changer works on takes from any service |
| "Qwen3-TTS Voice Copy is not downloaded, so lines are still made from the description. Download it in Settings › AI Services, under On this Mac." | Download the model |
| "N of <Name>'s M lines are in an Indian script. svara-TTS speaks those, and it cannot copy a voice." | Voice those lines, then change their takes: see [Change takes into a recorded voice](#change-takes-into-a-recorded-voice) |
| "These words are in <language> script, which the copying model does not speak. …" | Use a recording of the person speaking English if you can |

The rules for what is kept, the refusals and the limits are the same as on the character's Voice page: see "Use a recording of an actor as the voice" in [Story Design](04-story-design.md#use-a-recording-of-an-actor-as-the-voice). Use a person's voice only with their permission.

> **For agents:** `sound_voice_sample` (MCP) does the same with `character`, `path` (the sound file, an absolute path on this Mac) and, optionally, `words`. It answers with how much was kept (`seconds`, `fileSeconds`, `cut`), which models can use the recording (`usedBy`: `copy`, `changer`), whether lines are copied yet (`copied`) and how many of the character's lines are in an Indian script (`linesInAnIndianScript`). `sound_voices_list` says where each chosen voice came from (`chosenVoiceFrom`: `made` or `recording`). `sound_voice_release` stops copying.

## Change takes into a recorded voice

The voice changer gives takes that are already voiced the voice of the character's reference: the same words, the same timing and the same performance, in another voice. It does not read text. So it works on a take in any language, Malayalam and the other Indian languages included, and on a take from any source: Google, ElevenLabs, a model on this Mac or a recording you brought in.

**Where:** **Sound › Cast**, a character, the **ACTOR'S VOICE** block, under **Takes in this voice**. This part is shown once the character has a voice to change to: a recording, with or without its words, or a voice chosen in Character design. One take can also be changed from its line: see "One line, from its side panel" below.

Before you start:

- The voice changer is a separate program, Seed-VC. Download it once (2.82 GB, about 3 minutes on a fast connection), or name the folder of a copy you installed yourself, in **Settings › AI Services**: see "Voice changer (Seed-VC)" in [AI Services](09-ai-services.md#voice-changer-seed-vc).
- The character's lines must have takes. Voice them first: see [Voice lines](#voice-lines).

1. Give the character a recording: see [An actor's recording as the voice](#an-actors-recording-as-the-voice).
2. Read the line under **Takes in this voice**, for example: "The voice changer gives Meera's 14 takes this voice: the same words and timing, in any language. It takes about 4 minutes, and each take as it is now is kept." The count on the right, such as "0 of 14", is how many of the character's takes are in this voice already.
3. Press **Change N takes**. The takes are changed one after another. A bar fills, with "Changing take 3 of 14…". Until it ends, the buttons in Sound that make or change sound are off.
4. To end early, press **Stop**. The take in hand is finished ("Stopping after this take…") and no other is started. Takes already changed stay changed. Press **Change N takes** again later for the rest.
5. Listen to the changed takes in the Score or the Table Read.

**Put the originals back** makes every changed line of the character play the take it had before. The changed takes are not deleted. Each is still in its line's takes and can be used again: see [Bring back an earlier take](#bring-back-an-earlier-take).

How takes are treated:

- The take a line had is kept before it is changed, so every change can be put back.
- A line that is changed a second time is changed from its original take, never from changed sound.
- A line voiced again after a change counts as not changed, and **Change N takes** includes it.
- When the character's recording is replaced, the takes changed to the old one are reported ("3 are in the voice of an earlier recording.") and **Change N takes** changes them to the new one.
- A changed take is set to the loudness of the take it was made from. Where turning it up would distort it, only its loudest moments are held down.

What this part can say:

| It says | Meaning |
|---|---|
| "The voice changer gives takes that are already made this voice: the same words and timing, in any language. It is not set up on this Mac. Download Seed-VC, or choose its folder, in Settings › AI Services, under On this Mac." | Seed-VC is not downloaded and no folder is chosen, or the chosen folder cannot run |
| "None of <Name>'s lines has a take yet. Voice them first; the voice changer then gives the takes this voice." | There is nothing to change |
| "All N of <Name>'s takes are in this voice." | Nothing is left to change |
| "The last change failed: …" | The program's own message follows. Takes changed before it stay changed |

A run ends by itself when three takes in a row fail.

**One line, from its side panel.** Select a line in the Score or the Table Read. When its speaker is a character of the project, the side panel has a block headed **VOICE CHANGER**:

| It shows | Meaning | Buttons |
|---|---|---|
| "Seed-VC, to Anita audition.wav", then "Gives this take that voice, with the same words and timing, in any language. It takes about 20 seconds, and the take as it is now is kept." | The character has a voice to change to and the voice changer is set up. The name is the character's reference; the time is worked out from the take's length | **Change This Take** |
| "This take is in that voice. The take it was made from is kept." | The line plays a take changed to the character's present reference | **Put the Original Back** |
| "This take is in the voice of an earlier recording. Changing it again takes about 20 seconds." | The reference was replaced after this take was changed | **Change This Take**, **Put the Original Back** |
| "<Name> has no actor's voice yet. Add a recording in Sound › Cast, under Actor's voice, and the voice changer can give this take that voice." | The character has no voice to change to | **Open Cast**, which opens Sound › Cast on that character |
| "The voice changer is not set up on this Mac. Download Seed-VC, or choose its folder, in Settings › AI Services, under On this Mac." | Seed-VC is not downloaded and no folder is chosen | none |
| "Voice this line first. The voice changer changes a take that is already made; it does not speak text." | The line has no take | none |
| "Changing this take…" | The change is running | none |

**Change This Take** does for one line what **Change N takes** does for a character, by the same rules: the take as it was is kept first, and a take that was changed before is changed from its original. When it ends, a message reads "This take is in <Name>'s reference voice now. The take it was made from is kept." **Put the Original Back** makes the line play the take it had before, with the message "The take from before the voice change is in use again." The changed take stays in the line's takes. Nothing in Sound › Cast works differently.

**How long it takes:** on an M3 Max with 36 GB of memory, about 4 times the length of each take plus about 6 seconds for every take, and about 15 seconds once while the program loads its models. A 3-second line took 16 to 25 seconds in trials; a 20-second one took 83 seconds. Forty lines of 3 to 4 seconds need about 13 minutes. The program keeps 4 to 7 GB of memory for five minutes after its last take, then stops by itself.

**What it saves:** each changed take is a new file in the line's takes folder (`assets/audio/dialogues/takes/<line uuid>/`), listed in `takes.json` with the take it was made from, and the line's own file becomes a copy of it. A changed take is a WAV file at 44.1 kHz, mono, 16-bit. The keys are in [The project file](12-project-file.md#sound).

**Cost and plan:** free on every plan. Nothing leaves this Mac.

Use a voice only when you have the right to: your own, or one whose owner has agreed.

> **For agents:** `sound_voice_changer` (MCP) reports whether the voice changer is set up and, for each character, how many takes are changed and how many are left. `sound_voice_change` with `character` (or `lines`) changes at most 12 takes a call and answers with `remaining`: call it again until that is 0. `sound_voice_change_undo` puts the originals back. `sound_voice_change_file` changes any sound file into the voice of any reference recording, with no project involved. `sound_voice_changer_download` downloads Seed-VC (2.82 GB; it answers at once, and `sound_voice_changer` says how far it is), and `sound_voice_changer_set` names the folder of a copy that is already on this Mac. You cannot hear the result: change three takes, ask the person to listen, then go on. Parameters are in [Agents and MCP](11-agents-and-mcp.md#tools-voices-and-voice-engine).

## Choose the dialogue voice service

One app-wide setting, **Dialogue Voices**, decides what speaks every character's lines in every project.

| Service | Model named on screen | Runs | Price shown |
|---|---|---|---|
| **Google Gemini** (the default) | The Gemini 3.8 model chosen in Settings (Gemini 3.8 Flash TTS or Gemini 3.8 Flash-Lite TTS); with **Server default**, the server's own model, which is Gemini 2.5 Flash TTS today | Online, through the DirectorsChair server | "about $X.XX" |
| **ElevenLabs** | ElevenLabs | Online, through the server | "about $X.XX" |
| **On this Mac** | Qwen3-TTS Voice Design or svara-TTS; Qwen3-TTS Voice Copy for a character with a chosen voice | On this Mac (Apple silicon only); nothing is sent to a server | "free on this Mac" |

**Where:** any of these; they are the same setting:

- **Sound › gear › Dialogue voices**;
- the **Change** menu on the "Dialogue voices" line under the Sound tabs, and the same menu in a line's side panel ([Which engine voices a line](#which-engine-voices-a-line));
- **Settings › AI Services**, the task **Dialogue Voices** (see `09-ai-services.md`).

Google Gemini has a second choice, which of Google's voice models speaks. It is made in **Settings › AI Services**, or in the same **Change** menu in Sound: see [Google's Gemini 3.8 voices](#googles-gemini-3-8-voices).

Every place in the app that voices a line builds its request the same way, so the Sound section, the Bubble view, the Timeline's per-line voice button, Playback's "Voice all dialogue", the Assistant, the Voice page preview and the MCP tools all send the same thing for the same line.

**What it saves:** an app setting, not the project.

**Cost and plan:** online voicing needs you to be signed in. Prices are in [What voicing costs](#what-voicing-costs).

> **For agents:** `sound_voice_engine` (MCP) reads which service speaks dialogue and the state of the models on this Mac. `sound_voice_engine_set` sets `service` (`google`, `elevenlabs` or `device`), `preferred` (`qwen` or `svara`) and `model` (Google's voice model: `default`, `gemini-3.8-flash-tts` or `gemini-3.8-flash-lite-tts`); give at least one. It changes app-wide settings, not the project, and spends nothing. Neither reads the project or is refused for lack of one, but the app's MCP server runs only while a saved project is open, so an outside agent can call them only then.

## What each voice service is told

The services do very different things with the same character. This table says what reaches each one. A fifth speaker, Qwen3-TTS Voice Copy, is described under the table: it speaks the lines of a character with a chosen voice.

| Attribute | Google Gemini | ElevenLabs | On this Mac: Qwen3-TTS Voice Design | On this Mac: svara-TTS |
|---|---|---|---|---|
| Voice (the named voice) | **This is who you hear.** The named voice is a fixed person. | Not used as intended: see Known limits | Only its character word is used ("firm voice"). The named voice itself is not heard. | Not used, except to guess man or woman when Gender is not Male or Female |
| Gender | Told, as "man's" or "woman's". It cannot change who is heard. | Not told | Told ("man" / "woman"). It decides whose voice is built. | Chooses the man's or the woman's voice of the line's language |
| Age in years | Told ("34-year-old woman's") | Not told | Told ("A 34-year-old woman") | Not used |
| Voice age | Told ("elderly") | Not told | Told ("who sounds elderly") | Not used |
| Tone | Told ("warm tone") | Not told | Told ("warm tone") | Not used |
| Personality | Told | Not told | Told | Not used |
| Pace | Told ("slow pace") | Not told | Told ("slow pace") | Not used |
| Accent | Told ("British accent") | Not told | Told ("British accent") | Not used |
| Style | Told, as written | Not told | Told, as written | Not used |
| The line's emotion | Told, last | Not told | Told, last: "This line is spoken: …" | Reduced to one of four tags: happy, sad, anger or fear |

In more detail:

- **Google Gemini, with a Gemini 3.8 model,** is sent the same things as three separate parts and not as one sentence: the line's words, the direction beside them (the line's emotion first, then who is speaking), and any sounds marked inside the words. See [Google's Gemini 3.8 voices](#googles-gemini-3-8-voices). The rest of this list and the table above describe the server's own model.
- **Google Gemini, with the server's own model,** is sent the line, the named voice, and one instruction sentence built in this order: age and gender, voice age, tone, personality, pace, accent, the style note, the line's emotion. The server asks the voice to "Say in a <instruction> voice: <line>". The instruction shapes the performance. It cannot change who is heard, so choose a named voice that matches the character. A character with no voice is given one before voicing.
- **ElevenLabs** is passed the line's words only. None of the character's settings and none of the line's emotion reach it.
- **Qwen3-TTS Voice Design** has no fixed voices. It is given a description in plain words and builds the voice from it, for example: "A 34-year-old woman, firm voice, warm tone, calm, slow pace, British accent, goes quiet instead of loud when angry. This line is spoken: low and shaken, holding back tears."
- **Qwen3-TTS Voice Copy** speaks only for a character who has a chosen voice. It is given the chosen take, the words spoken in that take, the line, and, when the line has an emotion, that emotion as one sentence: "This line is spoken: low and shaken, holding back tears." It is told nothing else about the character: gender, age, tone, personality, pace, accent and style reached the voice once, when the chosen take was made from the description. That is why a change to the description does not change a chosen voice until you choose again.
- **svara-TTS** has one man's and one woman's voice in each language. It is given the voice ("Malayalam (Female)") and the line's words followed by at most one emotion tag. The tag is picked from key words in the line's emotion: for example "furious", "cold" or "sharp" give anger; "nervous", "urgent" or "trembling" give fear; "grief", "weary" or "pleading" give sad; "warm", "playful" or "tender" give happy. The earliest match in the sentence wins. With no match the line is read plainly. Two women in the same Malayalam scene sound the same.

When a line has no emotion, its tags stand in, except screenplay marks that say where a voice comes from or where a pause falls (O.S., V.O., CONT'D, beat, pause, into phone), which are never sent to a voice.

On this Mac, a line with no emotion and no usable tags gets no "This line is spoken: …" sentence at all. The character's style note is part of the description of who is speaking; it is not said a second time as the line's emotion.

> **For agents:** `sound_line_voice_plan` (MCP) with `line` returns, for one line and the settings as they are, the service and model that will speak it, whether it is free, and exactly what it will be told: for a model on this Mac, `told.voiceAndDelivery` and `told.language` for Qwen3-TTS, or `told.voice`, `told.emotionTag` and `told.text` for svara-TTS; for Google, `told.voice` with `told.instruction` (the server's own model) or with `told.direction`, `told.transcript` and `told.sounds` (a Gemini 3.8 model). It only reads. Read it before voicing; change the character with `sound_voice_set` and the line with `sound_line_direct`.

## Voice dialogue on this Mac

With downloaded models, dialogue is voiced free, with nothing sent to a server. It needs a Mac with Apple silicon.

**Where:** **Settings › AI Services**, the "On this Mac" side, the card **Dialogue voices** (see `09-ai-services.md`).

1. Download at least one of the two speaking models, Qwen3-TTS Voice Design or svara-TTS: press **Download** on its row. A progress bar shows with **Stop**; what has arrived is kept, so starting again carries on. A download needs its size plus 2 GB free.
2. If you downloaded both, press **Prefer** on the one that should speak lines either could speak.
3. Set Dialogue Voices to **On this Mac** ([Choose the dialogue voice service](#choose-the-dialogue-voice-service)).
4. Set each character's Gender to Male or Female ([Define a character's voice](#define-a-characters-voice)). On this Mac, gender decides whose voice is made.

| Download | What it does | Speaks | Size |
|---|---|---|---|
| **Qwen3-TTS Voice Design** | Builds each character's voice from their description and speaks the line with its emotion, given in plain words | English, Chinese, Japanese, Korean, German, French, Russian, Portuguese, Spanish, Italian | about 3.08 GB |
| **svara-TTS** | Indian languages, with a man's and a woman's voice in each. Emotion is one of happy, sad, angry or afraid. | As the screen lists it: "Malayalam, Hindi, Tamil, Telugu, Kannada, Bengali, Marathi, Gujarati, Punjabi and ten more, with Indian English" (see Known limits) | about 3.53 GB, plus an 80 MB sound decoder |
| **Qwen3-TTS Voice Copy** | Speaks the lines of a character who has a chosen voice, by copying the chosen take. It is not a speaking model of its own and cannot be preferred | The same ten languages as Voice Design | about 3.10 GB |

A downloaded model has a green dot, and **Remove** deletes its files from this Mac. Takes already made with it are kept.

**Which model speaks a line:**

1. A line written mostly in an Indian script (Devanagari, Bengali, Gurmukhi, Gujarati, Tamil, Telugu, Kannada, Malayalam) always goes to svara-TTS, also when its character has a chosen voice. If svara-TTS is not downloaded, the line is refused: "This line is in <language>. Download svara-TTS in Settings › AI Services to voice it on this Mac."
2. Any other line whose character has a chosen voice goes to Qwen3-TTS Voice Copy, when that model is downloaded. This holds whichever model is preferred.
3. Any other line goes to the preferred model if it is downloaded, otherwise to whichever one is.
4. With neither speaking model downloaded: "No voice model is downloaded yet. Download one in Settings › AI Services, under On this Mac."

So an English line is spoken by svara-TTS, as Indian English, only when svara-TTS is the preferred model or the only one downloaded, and its character has no chosen voice.

**A voice made from a description differs from line to line.** Qwen3-TTS Voice Design does not store a voice. It builds the voice again from the character's description every time a line is voiced, and each line's emotion is part of what it is given. The app starts every line of the same character from the same starting point, which keeps the lines close, but one character can still sound like different people from line to line. An online named voice does not have this problem, because it is a fixed person.

**To keep a character the same person on every line, choose a voice for them.** On the character's Voice tab the app makes three voices from the description; you pick one, and from then on every line of that character voiced on this Mac is spoken by Qwen3-TTS Voice Copy, copying the take you picked, with the line's emotion given beside it. It needs both Qwen3-TTS downloads. Takes made before you chose are not made again: voice those lines again. The task is described in "Choose a voice for a character" in [Story Design](04-story-design.md#choose-a-voice-for-a-character).

**If the gender is not Male or Female**, the app guesses man or woman from the character's named voice. A character with no named voice is given one before voicing, from the men's voices unless their gender is Female, so they are then voiced as a man. If the named voice is Gacrux or Sadachbia, which count as neither, Qwen3-TTS is told only "A speaker" and chooses for itself, and svara-TTS uses the woman's voice. The Cast panel, the Voice page and the side panel all warn about this.

**Where to read what the model is told:** the Cast panel's **ON THIS MAC** block (whether a voice is chosen, then the character's description; shown only when dialogue is voiced on this Mac), the Voice page's Voiced by block, and the side panel's "It is told:" line (with the line's emotion). For a line that copies a chosen voice, the side panel reads "Qwen3-TTS Voice Copy" and "Copies <Name>'s chosen voice."

**Qwen3-TTS Voice Copy without a chosen voice does nothing.** It speaks only the lines of characters whose voice you have chosen. Downloading it uses about 3.10 GB. It cannot be marked as preferred. If a character has a chosen voice and this model is not downloaded, the character's lines are still made from the description, and the Voice page and the Cast panel say so.

Other things to expect on this Mac:

- One line is voiced at a time, and only one model is held in memory. A scene that mixes Indian-script lines and other lines switches models back and forth, which takes time.
- The models speak sad or frightened lines very quietly. A take quieter than −26 dB on average is raised to that level, so it stays the quiet one without being lost.
- The models put silence before the first word and after the last. It is cut off both ends before the take is saved, leaving 50 ms at each end; the words and the pauses between them are not touched. A take made before 28 Dec 2026 keeps its silence until you voice the line again or use **Clean up › Trim a voice take to its words** in the waveform editor, which applies the same rule ([Edit a sound in the waveform editor](#edit-a-sound-in-the-waveform-editor)).
- Takes are 16-bit mono WAV files.

**Cost and plan:** free, and not counted against your account. The plan lock on "Voice N missing lines" and "Perform 3 takes" still applies.

> **For agents:** `sound_voice_engine` (MCP) reports each model's state. `sound_voice_model_download` and `sound_voice_model_remove` take `model` = `qwen`, `svara` or `copy`; the download returns when it is finished, which takes minutes. `sound_voice_engine_set` with `service: "device"` switches dialogue to this Mac, and `preferred` chooses `qwen` or `svara`. These four change this Mac's app-wide state, not the project. They read nothing from the project and are not refused for lack of one, but the app's MCP server runs only while a saved project is open, so an outside agent can reach them only then. Download `copy` when a character has, or is about to get, a chosen voice (`sound_voice_choose`): without it the choice is saved and the lines are still made from the description.

## Google's Gemini 3.8 voices

Google's newest voice models, **Gemini 3.8 Flash TTS** and the cheaper **Gemini 3.8 Flash-Lite TTS**, speak over 130 languages, Malayalam among them, in the same 30 named voices as before. They are online models, reached through the DirectorsChair server like every Google voice. Use them for a film in a language the models on this Mac do not speak well, when a character needs one fixed voice in an Indian language, and when a line needs a sigh, a laugh or a pause at an exact place.

**They work only once the DirectorsChair server offers them.** Until then a line sent to one of them is refused, and nothing is spent: see [Known limits](#known-limits).

**Where:** **Settings › AI Services**, the task **Dialogue Voices**, with **Online** and **Google Gemini** chosen: the **Model** picker under the services (see `09-ai-services.md`).

| Model | What speaks |
|---|---|
| **Server default** | The model the server uses when a request names none. Today that is Gemini 2.5 Flash TTS, which is sent one instruction sentence ([What each voice service is told](#what-each-voice-service-is-told)) |
| **Gemini 3.8 Flash TTS** | The newest model: over 130 languages, the direction beside the words, sounds inside the words |
| **Gemini 3.8 Flash-Lite TTS** | The same way of working, about a third cheaper |

To voice a film with one of them:

1. Choose the model in **Settings › AI Services**, as above. The choice is app-wide.
2. Give every speaker one of the 30 named voices ([Cast voices](#cast-voices)). The named voice is who is heard.
3. Write each line's emotion ([Write a line's emotion](#write-a-lines-emotion)), and mark any sounds in the line (below).
4. Check one line's "A take would be made by" block in the side panel ([Check what will speak a line](#check-what-will-speak-a-line)): it names the model and what it is told.
5. Voice two or three lines and listen before you voice the rest ([Voice lines](#voice-lines)).

**A line travels in three parts.** The server's own model is sent one sentence, "Say in a <instruction> voice: <line>". A Gemini 3.8 model is sent three things, each kept apart:

| Part | What it is | Where it comes from |
|---|---|---|
| The words | Read aloud exactly as written, in the line's own language. Nothing else is put into them | The line's text |
| The direction | How the words are spoken. It is given beside the words and is never read aloud | The line's emotion first, then the character's style note, then "Speaker:" and who is speaking: age in years and gender, voice age, tone, personality, pace, accent. For example: "sad and quiet. Speaker: a 41-year-old woman, warm tone, slow pace" |
| Sounds in the line | Momentary sounds, at the place they happen | English tags in angle brackets inside the words: "I'll come. `<sigh>` Tomorrow." |

A line with no emotion is directed from its tags, as everywhere else. The direction is written in English whatever the line's language.

**The sounds a tag can name.** A tag is one of these, in angle brackets, in English whatever the line's language. Capitals do not matter.

| Kind | Tags |
|---|---|
| Pauses | `<short pause>`, `<long pause>` |
| Breath | `<sigh>`, `<sighs>`, `<gasp>`, `<breath>`, `<heavy breath>`, `<exhales>`, `<pant>`, `<yawn>` |
| Laughter | `<laugh>`, `<laughter>`, `<chuckle>`, `<chuckles>`, `<giggle>`, `<snicker>`, `<cackle>` |
| Crying and pain | `<sob>`, `<cry>`, `<whimper>`, `<groan>`, `<moan>` |
| Effort and scorn | `<grunt>`, `<growl>`, `<grr>`, `<argh>`, `<hiss>`, `<snort>`, `<tsk>`, `<pff>`, `<phew>` |
| Loud | `<cheer>`, `<shout>`, `<scream>`, `<shriek>` |
| Whispering | `<whispers>`, `<whispering>` |
| Throat and nose | `<cough>`, `<throat-clearing>`, `<sneeze>` |

**To mark sounds in a line:**

1. Select the line in the Score or the Table Read.
2. In the side panel, under the **EMOTION** block, find **SOUNDS IN THE LINE** and click **Mark sounds**. A line that already has marks shows them with the tags in the character's colour: click the text or the pencil to edit them.
3. The field opens with the line's own words in it. Leave every word as it is written and put a tag where each sound happens: "നീ എവിടെ പോകുന്നു? `<sigh>` എനിക്ക് അറിയണം." A reminder under the field lists the common tags.
4. Press **Done** or Return. **Cancel** or Esc discards.

**Clear** (shown while editing a line that has marks) takes the marks away; the line is then spoken as written. Pressing **Done** with no tag in the field and the words unchanged does the same.

When dialogue is not voiced by a Gemini 3.8 model, a note under the block says so: "These sounds are performed by Google's Gemini 3.8 voices. Choose one under Dialogue Voices in Settings › AI Services; other voices speak the line as written." The marks are kept either way.

What is checked when you press **Done**:

| Rule | If it is broken |
|---|---|
| Every word and punctuation mark of the line is there, unchanged and in order. Spaces do not count, so a tag may sit anywhere between the words | "The words are not the line's own words. Keep every word and mark of the line as it is written, and only add sounds in angle brackets." |
| Every tag is one of the sounds above | "`<sadly>` is not a sound the voice model knows. …How the whole line is spoken belongs in its direction." |
| There is at least one tag (checked for agents and when the words were also changed; in the side panel, no tag and unchanged words simply closes the field) | "There is no sound marked in it. Write a sound in angle brackets where it happens, such as `<sigh>` or `<short pause>`." |
| Every tag has both brackets | "A tag is not closed. Write each sound as `<sigh>`, with both brackets." |

An emotion is a direction, not a tag. A tag the model does not know, such as `<sadly>` or `<angry>`, is refused because the model would read the word aloud. Put how the whole line is spoken in the line's emotion.

**The script is never changed.** The marked words are kept beside the line, and the line's text in the Script and Bubble views stays as it was written. When the line's words are edited afterwards, the marks no longer hold the line's words: from then on they are not used and the line is spoken as written, until you mark it again.

**Only a Gemini 3.8 model is given the marks.** With **Server default**, with ElevenLabs and on this Mac, a marked line is spoken from its plain words: those models would read a tag aloud.

**What the side panel shows before voicing.** With a Gemini 3.8 model chosen, the "A take would be made by" block reads "Gemini 3.8 Flash TTS" (or "Gemini 3.8 Flash-Lite TTS") · "Google, online · about $0.01", and a line starting "It is told:" gives the named voice, the direction and the sounds, for example "voice Leda · direction: sad and quiet. Speaker: a 41-year-old woman, warm tone · sounds: `<sigh>`".

**Writing the takes out as files.** The takes made this way, like any takes, can be written out one file a line or one file a scene: see [Write the takes out as files](#write-the-takes-out-as-files).

**What it saves:** the model is an app setting on this Mac, for every project. The marked words are saved on the line, in the project, beside its text.

**Cost and plan:** a Gemini 3.8 model is priced by the second of sound it makes, not by the character. Gemini 3.8 Flash TTS costs about $0.002 for 10 seconds of audio through 31 Dec 2026 and about $0.0045 from 1 Jan 2027; Flash-Lite is about a third less. Before voicing, the app estimates a line at ten characters a second and never shows less than "about $0.01". For comparison, the app prices a line spoken by the server's own model at $0.30 per 1,000 characters. Marking sounds and choosing the model cost nothing. Online voicing needs sign-in, and the plan lock on "Voice N missing lines" and "Perform 3 takes" applies as always.

> **For agents:** `sound_voice_engine_set` (MCP) with `{"service": "google", "model": "gemini-3.8-flash-tts"}` chooses the model (`"gemini-3.8-flash-lite-tts"` for the cheaper one, `"default"` for the server's own); `sound_voice_engine` reports it as `googleModel`. Both are app-wide. `sound_line_direct` (MCP) takes `marked`, the line's words with the tags in them, beside or instead of `direction`; an empty `marked` clears the marks, and a refused `marked` changes nothing, the direction included. `sound_lines_list` returns each line's `marked` (empty when there are no marks, or when the line was edited since). `sound_line_voice_plan` returns what Google will be sent: `told.voice`, `told.direction`, `told.transcript` and `told.sounds`. `sound_lines_voice` then voices the lines; give it three line ids first and ask the person to listen. `sound_speak` (MCP) speaks any text, with a `direction` and tags, into a WAV file anywhere on this Mac, for words that are not a line of the open project; it spends at the same rate. The recipes are in `11-agents-and-mcp.md`.

## Check what will speak a line

Before paying for or waiting on a take, the side panel tells you which model will speak the line, where it runs, what it costs, and on this Mac the exact words the model is given.

**Where:** the side panel with a line selected, the block headed **A TAKE WOULD BE MADE BY**, or **A NEW TAKE WOULD BE MADE BY** when the line already has a take. It is about the next take only. Who made the take the line plays now is a separate block above it: see [Which engine voices a line](#which-engine-voices-a-line).

It reads one of:

- "Gemini 3.8 Flash TTS" or "Gemini 3.8 Flash-Lite TTS" · "Google, online · about $0.01", when that model is chosen for Dialogue Voices in Settings
- "Gemini 2.5 Flash TTS" · "Google, online · about $0.02", when the model is left at **Server default**. The name shown is the server's own model: the first one the server last listed, and Gemini 2.5 Flash TTS when the server has not been asked or lists none
- "ElevenLabs" · "online · about $0.02"
- "Qwen3-TTS Voice Design" or "svara-TTS" · "on this Mac · free"
- "Qwen3-TTS Voice Copy" · "on this Mac · free", for a line that copies its character's chosen voice
- "on this Mac · not downloaded", with the reason in amber.

On this Mac, a line starting "It is told:" follows, with the description and emotion for Qwen3-TTS, or the language voice and emotion tag for svara-TTS. An amber warning appears when the character's gender is not Male or Female. With a Gemini 3.8 model the "It is told:" line gives the named voice, the direction and the sounds marked in the line ([Google's Gemini 3.8 voices](#googles-gemini-3-8-voices)). With the server's own Google model and with ElevenLabs there is no such line.

A line copies a chosen voice when its character has one, the chosen take's file is in the project, Qwen3-TTS Voice Copy is downloaded, and the line is not in an Indian script. For such a line the "It is told:" line reads "Copies <Name>'s chosen voice.", followed by "This line is spoken: <emotion>." when the line has an emotion. The description is not shown, because the model is not given it.

The **Change** menu sets **Dialogue voices** (Google Gemini, ElevenLabs, On this Mac) and, when On this Mac is chosen, **Preferred model on this Mac** (Qwen3-TTS Voice Design, svara-TTS). When Google Gemini is chosen it also sets **Google's voice model** (Server default, Gemini 3.8 Flash TTS, Gemini 3.8 Flash-Lite TTS), the same choice as in **Settings › AI Services**. If the server does not offer the chosen Gemini 3.8 model, an amber line says so: "The server cannot speak with Gemini 3.8 Flash TTS yet. Choose Server default under Change, or try again once the server has been updated." 

**What it saves:** Change sets app settings that apply to all dialogue in every project. Looking changes nothing.

> **For agents:** `sound_line_voice_plan` (MCP) gives the same answer for one line. For Google it also reports what is sent, as `told`: `voice` and `instruction` (the whole "Say in a … voice: …" sentence) for the server's own model, or `voice`, `direction`, `transcript` and `sounds` for a Gemini 3.8 model. A line with marks that the server's own model would speak carries a `warning` that the marks are left out. For ElevenLabs it reports the service, model and price note only. For a line that copies a chosen voice its `model` is "Qwen3-TTS Voice Copy" and `told` holds `language`, `copies` and `delivery` (the "This line is spoken: …" sentence, or `none`).

## Which engine voices a line

Two facts are shown apart: which engine made the take a line plays now, and which engine would make a new take. They differ whenever the setting was changed after the take was made, so the app keeps a record of who made each take and never works it out from the settings.

**Where the engine is chosen:** one app setting, Dialogue voices, for every project. Set it in **Settings › AI Services**, the task **Dialogue Voices**; in **Sound › gear › Dialogue voices**; or in a **Change** menu in Sound (below). To voice with Google's Gemini 3.8: in **Settings › AI Services**, under **Dialogue Voices**, choose **Google Gemini**, then **Model › Gemini 3.8 Flash TTS**. Or, in Sound, **Change › Dialogue voices › Google Gemini**, then **Change › Google's voice model › Gemini 3.8 Flash TTS**.

**Where it is shown:** three places in the Sound section.

**1. Under the tabs, on every tab: the engine in use for the film.** The line starts "Dialogue voices:".

| It reads | When |
|---|---|
| "Dialogue voices: On this Mac · 42 lines: svara-TTS · 3 lines: Qwen3-TTS Voice Design" | Dialogue is voiced on this Mac. The lines are counted from this film's dialogue: each line is counted under the model that would speak it now |
| "Dialogue voices: On this Mac · 1 line: svara-TTS, not downloaded · 1 line: Qwen3-TTS Voice Design", with an amber line "1 line needs svara-TTS, which is not downloaded. Download it in Settings › AI Services, under On this Mac." | A model that some lines need is not downloaded |
| "Dialogue voices: On this Mac · svara-TTS for lines in an Indian script, Qwen3-TTS Voice Design for the rest" | The film has no dialogue yet |
| "Dialogue voices: Google, online · Gemini 3.8 Flash TTS" | Google, with a Gemini 3.8 model chosen |
| "Dialogue voices: Google, online · Server default (Gemini 2.5 Flash TTS)" | Google, with the model left at Server default. The name in brackets is the server's own model as the server last listed it; before the server has been asked it reads "Server default" alone |
| "Dialogue voices: ElevenLabs, online" | ElevenLabs |

When the server does not offer the chosen Gemini 3.8 model, an amber line follows: "The server cannot speak with Gemini 3.8 Flash TTS yet. Choose Server default under Change, or try again once the server has been updated." A line too long for the window is cut with "…"; hold the pointer over it for the whole sentence. The **Change** menu on this line is the same menu as in the side panel.

**2. In a line's side panel: who made this take, and who would make a new one.** With a take, the block **THIS TAKE WAS MADE BY** reads one of:

| It reads | Meaning |
|---|---|
| "Gemini 3.8 Flash TTS", then "Google, online · voice Kore · 30 Dec 2026, 14:05" | Google made it with that model and that named voice |
| "A Google voice model" | Google made it with the model left at Server default, and the server had not said which model that is. The app does not guess |
| "ElevenLabs", then "online · 30 Dec 2026, 14:05" | ElevenLabs made it |
| "svara-TTS", then "On this Mac · voice Malayalam (Male) · 30 Dec 2026, 14:05" | svara-TTS made it on this Mac, in that language voice |
| "Qwen3-TTS Voice Design", then "On this Mac · a voice made from the character's description · 30 Dec 2026, 14:05" | Qwen3-TTS made it on this Mac from the description |
| "Qwen3-TTS Voice Copy", then "On this Mac · the character's chosen voice · 30 Dec 2026, 14:05" | Qwen3-TTS copied the character's chosen voice |
| "Your file: Anita take 3.m4a", then "Brought in 30 Dec 2026, 14:05" | A sound file of your own ([Use a file of your own or discard a take](#use-a-file-of-your-own-or-discard-a-take)) |
| "Recorded in the app", then "Studio Display Microphone · 30 Dec 2026, 14:05" | You recorded it in the app, with that microphone ([Record a line yourself](#record-a-line-yourself)) |
| "Voice changed with Seed-VC to Anita audition.wav", then "from a svara-TTS take · on this Mac · 30 Dec 2026, 14:05" | The voice changer made it, from a take by the model named. "from your file “set.wav”" when it was changed from a file; "from a take whose maker was not recorded" when that is not known |
| "Not recorded", then "Made before the app kept this." | The take was made by a version of the app that kept no record |
| "Not recorded", then "The sound file was put here without a record." | The sound at the line's path is not the sound the record describes: it was replaced outside the app, or by something that leaves no record |
| "Not recorded", then "One of this line's kept takes. Who made it was not written down." | You put back a take the line had kept, and that take was made before the app kept this. Nothing is wrong |
| "Not recorded", then "The take's sound file is not in the project." | The line names a file that is missing |

A take with a sound on it ends "· with the sound “Warm narrator” on it" ([Shape the sound of a take](#shape-the-sound-of-a-take)): who made the take stays who made it. After a **Save** in the waveform editor the line ends "· edited in the app since". After a phrase is joined in from a take made by another model it ends "· with a phrase from a svara-TTS take", naming that model.

Under it, **A NEW TAKE WOULD BE MADE BY** names the model a new take would get, with the settings as they are, and has the **Change** menu: see [Check what will speak a line](#check-what-will-speak-a-line). A line with no take shows only this block, headed **A TAKE WOULD BE MADE BY**.

**3. On the Score: a mark under every voiced line.**

| Letters | Short form | Who made the take |
|---|---|---|
| Gemini 3.8 | G3.8 | Gemini 3.8 Flash TTS |
| Gemini 3.8 Lite | G3.8L | Gemini 3.8 Flash-Lite TTS |
| Gemini 2.5 | G2.5 | Gemini 2.5 Flash TTS, the server's own model |
| Google | G | A Google model that was not named |
| ElevenLabs | EL | ElevenLabs |
| svara | sv | svara-TTS |
| Qwen | Qw | Qwen3-TTS Voice Design |
| Copy | Cp | Qwen3-TTS Voice Copy |
| File | File | A sound file of your own |
| Recorded | Rec | A take you recorded in the app |
| Seed-VC | VC | The voice changer |
| a small ring | | Not recorded |

The letters are never cut. A line too short for them carries the short form, and a line too short for that carries a dot. Hold the pointer over the mark for the whole sentence, for example "Made by Gemini 3.8 Flash TTS (Google, online), voice Kore, on 30 Dec 2026 at 14.05." or "Not recorded. Made before the app kept this." No mark is shown while a line is being voiced.

**What "Not recorded" means.** The app has no record of who made that take. It is not a fault and the take plays as before. Every take made before this record existed reads so, and stays so: the app does not fill it in from the present settings, which may have changed since. A new take of the line is recorded.

**What it saves:** each time the app writes a line's take (voicing from Sound, the Bubble view, the Timeline, Playback or the Assistant; a file of your own; the voice changer; a Save in the waveform editor; an agent's tools), it writes a small file beside the sound, `<line id>.maker.json` next to `<line id>.wav` in `assets/audio/dialogues/`: the service, the model, the voice the model was told, whether it was made online or on this Mac, and when; for a file its name; for a changed take what it was changed from and the reference's name. Kept takes carry the same in the line's `takes.json`. The record names its sound by size and checksum and is believed only while the file is that sound. Nothing is added to `project.json`. Looking saves nothing; **Change** sets app settings.

**Cost and plan:** free on every plan.

> **For agents:** `sound_lines_list` (MCP) gives, for each line with a take, `madeBy` (the sentence above) and `maker` (the same as fields: `recorded`, `service`, `model`, `modelId`, `voice`, `online`, `made`, `mark`, and where they apply `file`, `changedFrom`, `reference`, `edited`, `phraseFrom`; for a take with no record, `recorded: false` and a `reason` of `before`, `replaced` or `missing`). Every line also has `newTakeBy`, the model a new take would be made by now. `sound_takes_list` gives `madeBy` and `maker` for each kept take, and `inUseMadeBy` and `inUseMaker` for the sound the line plays. `sound_overview` gives `voiceEngine` (`service`, `where`, `says`, `models` with `model`, `lines` and any `problem`, and a `warning` when there is one) and `takesMadeBy` (how many lines play a take by each maker, "Not recorded" among them). All three only read and spend nothing. `sound_voice_engine_set` chooses the engine.

## Write a line's emotion

The emotion is the instruction the voice gets for one line at one moment. Without it, a line is voiced only from the character's standing settings and the line's tags.

**Where:** either of these; they edit the same thing:

- the side panel with a line selected: the **EMOTION** block;
- the Table Read: the bracketed text under each speaker's name.

The Bubble view shows the emotion in brackets on the bubble but cannot edit it. Its **Edit Dialogue** window has no field for the emotion, although the tooltip on the bubble's emotion says "Change it in the line's editor (Delivery), or in Sound." Only the second half is true: change it here, in Sound (see `02-writing.md`).

The Bubble view's **Detect Emotion** is a different thing: it writes the line's tags, not its emotion.

**To write it by hand** (side panel):

1. Select the line.
2. If the block says "This line has no emotion yet.", press **Write it**. If there is an emotion already, click the text or the pencil (**Edit the emotion**).
3. Type how the line is spoken: emotion, volume, pace, pauses. Press **Done** or Return. **Cancel** or Esc discards.

Clearing the text clears the emotion; the line is then voiced from its tags.

**To have it written from the scene:**

| For | Press | What it does |
|---|---|---|
| One line with no emotion | **Generate emotion** in the Emotion block | Writes this line's emotion |
| One line that has one | the sparkles button (**Rewrite from the scene**) in the Emotion block, or **Direct from the scene** in the line menu | Writes it again, replacing what is there |
| A scene | **Direct this scene** in the Table Read header, or **Direct** in the side panel with the scene selected | Writes an emotion for every line of the scene that has none. Lines that already have one are kept. |

While it works, the block shows "Reading the scene…".

The text service is shown the film (name, genre, logline, languages), what happened in the scene before, the scene's place, time and weather, what happens in it, the director's notes, each speaker with their voice settings, and the whole scene in order with its actions and narration. It is asked for one emotion per line: the voice only (no camera or movement), 6 to 20 words, in English whatever the line's language, different for every line, with most lines quiet.

**Writing emotions from the scene always uses an online text service, even when Text Generation is set to this Mac.** The text model on this Mac gives every line the same sentence, so the first online text service (Google Gemini) stands in for this one job. The Sound settings popover says so: "The text model on this Mac is not used for this." This means directing costs a paid text request and needs a connection to the server even on a set-up that is otherwise entirely on this Mac. To spend nothing, write emotions by hand and turn off "Direct each line from its scene before voicing" ([Change the Sound settings](#change-the-sound-settings)).

What can go wrong:

- An emotion is kept as one line of at most 200 characters.
- If the service gives the same sentence to three or more lines, those lines get nothing.
- If nothing usable comes back: "The text service did not return directions for “<scene>”." If every line already had one: "No direction was written: these lines already have one."

**What it saves:** the emotion on the line, in the project. It does not make the take again: voice the line again to hear the change ([Voice lines](#voice-lines)).

**Cost and plan:** typing is free. Writing from the scene is one paid text request per scene, however many of that scene's lines are asked for; the app shows no dollar figure for it. No plan lock.

> **For agents:** `sound_line_direct` (MCP) writes one line's emotion by hand: `line`, `direction` (an empty string clears it). The same tool marks sounds inside the line's words with `marked`, for Google's Gemini 3.8 voices ([Google's Gemini 3.8 voices](#googles-gemini-3-8-voices)); give `direction`, `marked` or both. It changes the project and spends nothing. `sound_lines_direct` has the text service write them from the scenes: `scene` and/or `lines` (default: the whole project), `replace` (default false; true writes over emotions that are there). It changes the project and spends one paid text request per scene, on an online text service whatever the Text Generation setting. Neither makes a take again; call `sound_lines_voice` with `regenerate`. The emotion is the line's `delivery` in the project, so `project_put` (MCP) with `kind: "dialogue"` and the line's `id` can write it too, and is the tool that changes the line's words (`text`) or speaker (`character`); it changes the project at once, with no approval, and spends nothing. For the emotion alone, use `sound_line_direct`.

## Voice lines

Voicing has the dialogue voice service speak lines, each in its character's voice and following its emotion, and keeps the result as the line's take.

**Where:**

| To voice | Do this | Asks first |
|---|---|---|
| One line with no take | **Voice this line**: side panel, Table Read row, or line menu | No |
| One line again | **New take**: side panel or line menu | No |
| A scene's lines that have no take | Select the scene, then **Voice** in the side panel | Yes |
| Everything missing | **Voice N missing lines · <price>** in the transport | Yes |

"Voice N missing lines" counts the selected scene's lines on the Table Read, and on the Score when a scene is selected. A scene is selected as soon as the section opens, so in practice the button works a scene at a time. To voice the whole film in one go, use Playback's **Voice all dialogue** (see `03-timing.md`).

1. Save the project if it has never been saved. Otherwise: "The project has not been saved yet."
2. Check the "A take would be made by" block ([Check what will speak a line](#check-what-will-speak-a-line)).
3. Press the button. For a scene or the missing lines, a confirmation reads "Voice N lines?" with either "About $X.XX with the dialogue voice service." or "Free: the lines are spoken by the voice model on this Mac." Press **Voice**.
4. Watch the transport: "Reading the scene…" while emotions are written, then "Voicing 3 of 12 · CHARACTER". **Stop** stops after the line in flight; what was made stays.

What happens, in order:

1. Playback stops.
2. If "Direct each line from its scene before voicing" is on (it is by default), each of these lines that has no emotion gets one from its scene first. This applies to a single line too, and it is a paid text request ([Write a line's emotion](#write-a-lines-emotion)). A failure here does not stop the voicing.
3. Every character with no voice is given one, and it is kept on the character ([Cast voices](#cast-voices)).
4. Lines are voiced one after another. Each take is attached to its line as it arrives.
5. The message reads "N lines voiced", with ", M directions written first" when emotions were written, or the first error.

**A take sets the line's length.** A voiced line lasts as long as its take plus 0.15 seconds, in the Score, on the Timeline and in Playback, so voicing a line moves everything after it in the film. A new take, another take put in use, or an edit that makes the sound shorter or longer changes the line's length again. The exception is a line whose length was set by hand on the Timeline: it keeps that length, so a longer take is cut off in Playback and a shorter one leaves silence. To make such a line follow its take again, right-click its block on the Timeline and choose **Follow the voice take**. See `03-timing.md`, sections "A voice take sets a line's length" and "Match a voiced line to its take".

What can go wrong:

- Three failures in a row stop a batch.
- An online voice now and then returns no sound for a short line; the app asks up to three times before counting it as a failure.
- **New take** writes over the line's take. The earlier take is not kept: see [Bring back an earlier take](#bring-back-an-earlier-take).

**What it saves:** a WAV file for each line in the project folder under `assets/audio/dialogues/`, named after the line, and the line pointed at it. Possibly an emotion on lines that had none, and a voice on characters that had none.

**Cost and plan:** the dialogue voice service: paid online, free on this Mac. "Voice N missing lines" needs the Creator plan, even when voicing is free on this Mac. Online voicing needs sign-in. Prices are in [What voicing costs](#what-voicing-costs).

> **For agents:** `sound_lines_voice` (MCP) voices lines: give `scene`, `character` or `lines` (line ids); with none of the three it refuses, because there is no whole-project default. `regenerate` (default false) makes takes again; `direct` (default true) writes missing emotions first and ignores the app's own switch. At most 60 lines per call; the result reports `voiced`, `failed`, `remaining`, `estimatedCost` and `onThisMac`. It changes the project and writes take files. It spends about $0.30 per 1,000 characters online (with a Gemini 3.8 model about $0.002 for 10 seconds of audio through 2026 and about $0.0045 from 2027), plus text requests when `direct` is on; it is free when dialogue is voiced on this Mac. A line with marked sounds is spoken with them only by a Gemini 3.8 model. MCP calls are not asked for approval and carry no plan check. Voicing all of one character's lines (`character`) has no button in the app. The in-app Assistant's equivalent is `generate_dialogue_audio` (one `scene`; needs approval and the Creator plan). A length set by hand is the line's `manual_duration`: `project_timing` (MCP) with `scene` returns each line's `start` and `seconds` and what decided the length (`by`: `hand`, `take` or `estimate`), and `project_put` (MCP) with `kind: "dialogue"`, the line's `id` and `value: {"manual_duration": null}` clears it, so the take decides again. Both are free; `project_timing` only reads.

## Use a file of your own or discard a take

A line's take does not have to come from a voice service. A sound file of your own, such as an actor's recording or a take made elsewhere, can be the take the line plays.

**Where:** any of these:

- the side panel with the line selected › **Use a File…**;
- the line menu › **Use a File…**;
- drop a sound file on the line's side panel, on its block in the Score, or on its row in the Table Read.

1. Save the project if it has never been saved. Otherwise: "Save the project first, so the sound file has somewhere to go."
2. Choose or drop the file: WAV, AIFF, CAF, MP3 or M4A, at most 10 minutes long.
3. A message confirms it: "“Anita take 3.m4a” is this line's take now. The take it had is kept in the line's takes."

What happens:

- The file is read and written into the project as a 16-bit WAV file at the file's own sample rate and channels. Your file is only read. It is never moved or changed.
- The take the line had is kept among the line's takes, so it can be put back: see [Bring back an earlier take](#bring-back-an-earlier-take).
- The file's take is kept there too, with the note "Your file “Anita take 3.m4a”". The side panel reads "Your file: Anita take 3.m4a" under **This take was made by**, and the Score shows "File" under the line ([Which engine voices a line](#which-engine-voices-a-line)).
- The line now lasts as long as the file on the Timeline and in Playback, as with any take, unless its length was set by hand. Playback that is open takes the new length in at once.

A file is refused, and nothing changes, when:

| It says | Meaning |
|---|---|
| "“notes.wav” cannot be read as sound. Use a WAV, AIFF, CAF, MP3 or M4A file." | The system's decoders could not read it |
| "“blip.wav” holds no sound." | It is shorter than a twentieth of a second |
| "“silence.wav” is silent." | Nothing in it is louder than about −50 dB |
| "“session.wav” is 10 minutes 1 second long. A line's take can be at most 10 minutes." | It is longer than 10 minutes: a whole session, not one line |
| "“t1.wav” is already the take this line plays." | The file chosen is the line's own take |

To throw a take away, choose **Discard the take** in the line menu. The line counts as unvoiced again.

**What it saves:** the line's take under `assets/audio/dialogues/`; the take it had and the file's take under `assets/audio/dialogues/takes/`, in the line's folder; and the record of who made it beside the sound. Discarding clears the line's take; the file stays in the project folder.

**Cost and plan:** free on every plan. Nothing leaves this Mac.

> **For agents:** `sound_line_use_file` (MCP) with `line` and `path` (the sound file, an absolute path on this Mac; `~` is expanded) does the same, by the same rules and with the same refusals; a path with no file is refused. It answers with `path`, `take`, `kept` (the id of the take the line had; absent when it had none), `seconds`, `sampleRate`, `channels` and `madeBy`. `sound_take_use` with the `kept` id puts the earlier take back. `sound_line_clear_take` (MCP) with `line` discards a line's take; it changes the project and leaves the file. `project_put` (MCP) with `kind: "dialogue"` can still point a line's `audio_file_path` at a file inside the project folder, but it copies nothing, keeps no earlier take and leaves no record, so that take reads "Not recorded".

## Record a line yourself

Speak a line into a microphone or a sound card and make that recording the take the line plays. The line to say is in front of you in large type while you record. Every attempt is a take in a list: you listen to each, approve the one you want and reject the ones you do not.

**Where:** either of these:

- the side panel with the line selected › **Record a Take…**;
- the line menu › **Record a Take…**.

The screen covers the Sound section until you close it. Nothing in the film changes until you choose **Use This Take**.

**What is on the screen**

| Part | What it is |
|---|---|
| Top bar | **‹ Sound** and **Close** go back to Sound. The character and the line, "Record a take · project name", what is happening ("Recording take 3", "Take 2 of 3 · with effects", "Take 2 approved · listening to take 3"), and **Use This Take** |
| **MICROPHONE** | The microphone or sound card to record from, each with its kind, its number of inputs and its rate ("USB · 2 inputs · 48 kHz"). The choice is for Directors Chair only: the Mac's own sound setting stays as it is. A sound card with more than one input also shows **Input 1**, **Input 2** and so on: the input the microphone is plugged into |
| **INPUT LEVEL** | How loud the microphone comes into the Mac. Shown only for a microphone whose level the Mac can set; a sound card usually has a knob of its own instead |
| **CUE** | Three switches: **3·2·1** counts three, two, one before recording starts; the next plays the line before this one, then records (off when that line has no take); the last shows the take the film plays above the new take, as a guide |
| **THIS RECORDING** | The format: for example "48 kHz · one channel · kept as it was recorded, effects are added after" |
| Left column | The scene's picture and name with who speaks, then **TAKES OF THIS LINE**: the take the film plays now (**In the film now**, with the kind of take it is and who made it), any recording kept with the line on another day, and each recording of this sitting, with its length, its shape and its loudest moment. See **Approve and reject takes** below |
| Middle | Before and while you record: **THE LINE TO SAY**, the line in large type, with the line before it above and the next line below, "How it is spoken:" with the line's emotion, two **A** buttons for the size of the words, and how long the line is in the film now. Under it: a time ruler; **GUIDE · THE TAKE IN THE FILM**; and the take being recorded, drawn as it comes in, with a dashed line where the take in the film ends. Once a take is recorded and chosen, the line moves to one row and the take's waveform takes the room |
| Meter | The level now, the loudest moment lately, a dashed box to aim for, and a lamp at the top that turns red if the recording distorts. **PEAK** is the loudest lately, in dB |
| Right column | **BEFORE YOU RECORD** and **WHILE RECORDING** (the keys). Once there is a take, the effects: see [Shape the sound of a take](#shape-the-sound-of-a-take) |
| Bottom bar | Back to the start, the red record button, play, the clock, **TAKE** and **LOUDEST SO FAR**, and a line saying what a press will do |

**The first time**

1. The screen reads "Directors Chair has not asked to use the microphone yet." Click **Allow the Microphone**. macOS asks once.
2. If you said no earlier, it reads "Directors Chair is not allowed to use the microphone. Allow it in System Settings, under Privacy & Security, Microphone." Click **Open System Settings**, turn Directors Chair on, and come back.

The microphone is open only while this screen is open. macOS shows its orange dot for as long as it is.

**Record**

1. Choose the microphone under **MICROPHONE**, and the input if the sound card has several.
2. Speak the line once at the level you will use and watch the meter. The bar should reach the dashed box and stay under the red lamp.

   | It says | Do this |
   |---|---|
   | "Waiting to hear you" | Speak |
   | "Too quiet. Come closer, or turn the level up." | Move closer, raise **INPUT LEVEL**, or turn up the sound card |
   | "The level is good" | Record |
   | "Too loud: the loudest moments would distort. Move back a little, or turn the level down." | Move back or lower the level |

3. Press **R** or the red button. With **3·2·1** on, the screen counts down first; press **R** again to call it off.
4. Read the line from the middle of the screen and speak. Make the words larger or smaller with the two **A** buttons, or **Command-plus** and **Command-minus**; a long line is made smaller by itself so that all of it shows. The waveform grows as you go; the dashed line shows where the take in the film ends, so you can match its length or not.
5. Press **R** or the red button to stop. The take joins the list ("Take 1", its length, its loudest moment) and is the one you are listening to.

| Key | What it does |
|---|---|
| **R** | Record, or stop |
| **Shift-R** | Stop and record again at once |
| **Option-R** | Play the line before this one, then record |
| **Space** | Listen to the chosen take, or pause |
| **Up arrow**, **Down arrow** | The take above or below becomes the one you are listening to. Rejected takes are passed over |
| **A** | Approve the take you are listening to. Again takes the mark off |
| **Delete** | Reject the take you are listening to |
| **Command-plus**, **Command-minus** | Larger or smaller words for the line to say |

Every recording is a take in the list. Click a take to hear it. A take that distorted somewhere says "distorted" under its waveform.

**Approve and reject takes**

Each recording in the list has three buttons: listen, approve (the tick) and reject (the cross).

- **Approve** marks the take you want. It turns teal, reads **APPROVED** and "goes into the film". One take is approved at a time: approving another moves the mark, and approving the approved take again takes the mark off. Approving a take does not reject the others.
- **Reject** strikes a take out. It is passed over by the arrow keys and cannot be listened to. **Put back** undoes it, until the screen closes.
- **In the film now** is the take the film plays. It is neither approved nor rejected, because it is in the film already; it can be listened to and given a sound.
- **Use This Take** puts the approved take in the film. With no take approved, it uses the one you are listening to. The top bar says which: "Take 2 approved · listening to take 3".

When the screen closes, with **Close** or after **Use This Take**:

| Take | What becomes of it |
|---|---|
| The take you used | It is the line's take |
| Rejected | Deleted |
| Neither used nor rejected (an approved take you did not use counts) | Kept with the line, as a recording among its takes. It is in this list again the next time you record the line, as "Take 1" with "kept 30 Dec" under it |

A message in Sound says what was kept: "2 takes you did not use are kept with this line, for another day." A take kept this way can be approved and used on another day, or rejected: then it is removed from the line's takes when the screen closes ("1 kept take you rejected was let go.").

**Listen and choose**

- **As recorded** / **With effects**: hear the take as it came from the microphone, or with the sound set on the right.
- **This line alone** / **In the scene**: hear the take by itself, or with the line before it and the line after it, each as the film plays it now. In the scene is offered when one of those lines has a take. The scene's music and ambience are not played.
- Click in the waveform to listen from there.
- **Use This Take** puts the approved take on the line, or the one you are listening to when none is approved: with its sound when With effects is what you are hearing, as it was recorded otherwise. A message in Sound confirms it: "The take you recorded is this line's take now, with “Warm narrator” on it. The recording as it was is kept too. The take it had is kept in the line's takes."
- **Open in the Editor** does the same and then opens the take in the waveform editor, to trim it or mend a word.
- **Close** leaves the film as it was. Rejected takes are let go; the others stay with the line, as above.

What happens when a take is used:

- The recording is written into the project as it was recorded: one channel, 24-bit, at the microphone's own rate. It is kept among the line's takes with the note "Recorded with Studio Display Microphone", whether or not a sound is put on it.
- With a sound, the take with the sound on it is a second take, and that is the one the line plays. The sound can be changed or taken off later: see [Shape the sound of a take](#shape-the-sound-of-a-take).
- The take the line had is kept among the line's takes, so it can be put back: see [Bring back an earlier take](#bring-back-an-earlier-take).
- The side panel reads "Recorded in the app" under **This take was made by**, and the Score shows "Recorded" under the line ([Which engine voices a line](#which-engine-voices-a-line)).
- The line now lasts as long as the take on the Timeline and in Playback, as with any take. The lines after it move by the difference.

What it says when something goes wrong:

| It says | Meaning |
|---|---|
| "No microphone is connected." | The Mac has no input to record from |
| "That take was too short to keep." | It was shorter than a third of a second |
| "The microphone was disconnected, so the take ended there. What was recorded is kept." | The microphone was unplugged or switched off mid-take. The Mac's own microphone is chosen in its place |
| "The microphone's settings changed while recording, so the take ended there. What was recorded is kept." | Its rate or format changed under the take: a wireless headset does this when it switches modes |
| "The microphone's settings changed. It stopped several times in a row, so it was left closed. Choose the microphone again to try once more." | It stopped every time it was opened |
| "A take can be at most 10 minutes long, so this one ended there. What was recorded is kept." | A recording left running is stopped at ten minutes |

**What it saves:** the film changes only with **Use This Take**. Then the line's take under `assets/audio/dialogues/`; the take it had, your recording and, with a sound, the take with the sound on it under `assets/audio/dialogues/takes/`, in the line's folder; and the record of who made it beside the sound. When the screen closes, the takes you neither used nor rejected are written into the same folder as recordings kept with the line, with the take the line plays beside them if it was never kept before; rejected takes are deleted. The microphone, the input, the three cue switches and the size of the words are remembered on this Mac for every project.

**Cost and plan:** free on every plan. Nothing leaves this Mac.

> **For agents:** no tool records: a microphone is for a person. An agent reads a recorded take like any other (`sound_takes_list`: `kind` `recorded`, `maker.service` `microphone`), can put a sound on it (`sound_line_effects`), and can bring in a recording made elsewhere with `sound_line_use_file`. A recording kept with the line without having been in the film has `spare: true` in `sound_takes_list`; `sound_take_use` makes it the take in use, like any kept take.

## Shape the sound of a take

Make a take sound finished: louder or quieter, cleaner, warmer or clearer, evened out, in a room, with an echo, or like a telephone or a radio. It works on any take a line plays: one you recorded, one a voice service made, or a file of your own. The effects are macOS's own audio tools and run on this Mac.

**Where:** any of these:

- the side panel with the line selected › **Shape the Sound…** (shown when the line has a take);
- the line menu › **Shape the Sound…**;
- **Record a Take…**: once a take is recorded, the same controls appear beside it.

Opened with Shape the Sound…, the screen shows the take the line has and the microphone stays closed. The red button still records a new take if you want one.

**A sound in one click.** Seven sounds set every control at once. Click one, listen, and adjust from there.

| Sound | What it is |
|---|---|
| Clean voice | Rumble out, a little less boxiness, a little more clarity and air, harsh "s" softened, gently evened out |
| Warm narrator | A fuller low end and a softer top, evened out more firmly and more slowly than Clean voice |
| Small room | Clean voice, placed in a small room |
| Large hall | Clean voice, placed in a large hall that rings on for about three seconds |
| Telephone | Only the narrow band a telephone line passes, slightly gritty, squashed hard |
| Radio | The low and the top end cut, overdriven a little, squashed hard |
| Echo | Clean voice with a fading echo a little over a quarter of a second behind |

A new recording starts on Clean voice. A take that already has a sound opens on that sound.

**The sound, in order.** The right-hand column holds the effects in the order the voice passes through them. The dot beside each name turns it on or off. Drag a dial up or down to change it; double-click to put it back. Changes are heard at once while the take plays.

| Effect | Controls | What it does |
|---|---|---|
| **Amplifier** | gain; a tick beside "matches the other lines" | Louder or quieter. With the tick on, the take is brought to the loudness of the film's other voiced lines by itself, and the gain is added on top. With no other voiced line it reads "set to a level for speech". Click the tick to turn the matching off |
| **Clean up** | rumble cut; voice only | Cuts low rumble below the frequency set, and turns down what is not a voice (hum, hiss, the room) |
| **Tone** | a curve with four points: low, mid, presence, air | Warmth and clarity. Drag a point sideways for where it works, up or down for how much |
| **Even out** | amount | A compressor: quiet words come up and loud ones are held down. The bar shows how much is being held down as the take plays ("holding down 4 dB") |
| **Room** | which room; how much | Puts the voice in a room. Thirteen rooms, from a small room to a cathedral |
| **Echo** | time; repeats; how much | A delay: the voice again, later and fading |
| **Character** | Off, Telephone or Radio; **pitch · speed** | A telephone or radio colour, and, behind the words "pitch · speed", a higher or lower, faster or slower voice. Changing the speed changes how long the take is |
| **Limiter** | always on | Never louder than −1 dB, so nothing distorts |

Every sound ends at the same loudness (−16 LUFS for the one-click sounds, or the level of the other lines when matched), so lines treated differently sit at one level.

With a room or an echo the sound rings on after the last word. The waveform shows it, marked "the room dies away here; it is kept": the take is that much longer, and so is the line on the Timeline.

**Listen.** **As recorded** / **With effects** compares the two as the take plays. **This line alone** / **In the scene** hears it by itself or between the line before and the line after. **Space** plays and pauses.

**Keep a sound of your own.** **Save mine…** keeps the sound as it is set now under a name of your own. It is offered beside the seven from then on, in every project on this Mac. A name that one of the seven has is refused: "“Echo” is the name of a sound that comes with the app. Give yours another name."

**Use it**

- **Use This Take** puts the take with the sound on the line. A message in Sound confirms it: "“Warm narrator” is on this line's take now. The take as it was is kept in the line's takes."
- **Use for all of Dana's lines…** gives the character's other lines the same sound. It asks first: "Put “Warm narrator” on Dana's other 13 lines?" and says how many of the character's lines have no take and are left alone. Each line keeps the take it had. This line itself gets the sound when you choose Use This Take. When it is done it reads, for example, "“Warm narrator” is on 13 lines of Dana's. Each kept the take it had."

**Change the sound later, or take it off.** A sound is never put on top of another. Open **Shape the Sound…** on the line again: it shows the take as it was before any sound, with the sound it has now. Choose another sound and **Use This Take** to change it. To take the sound off, switch to **As recorded** and choose **Use This Take**: the line plays the take as it was, unchanged. With As recorded chosen, **Use for all of …'s lines…** takes the sound off the character's other lines.

What happens when a sound is used:

- The take as it was is kept among the line's takes (it is kept first if it never was), and so is the take with the sound. Nothing is changed in place.
- The take with the sound is one channel, 16-bit, at the take's own rate.
- Who made the take stays who made it. The side panel adds "with the sound “Warm narrator” on it".
- The line lasts as long as the new take on the Timeline and in Playback.

**What it saves:** the line's take under `assets/audio/dialogues/`, and the take as it was and the take with the sound under `assets/audio/dialogues/takes/`, in the line's folder, with the sound's settings in the line's `takes.json`. Sounds kept with Save mine… are in the app's settings on this Mac, not in the project.

**Cost and plan:** free on every plan. Nothing leaves this Mac.

> **For agents:** `sound_line_effects` (MCP) does what Use This Take does here: `line`, a `sound` by name, and optionally `settings` with only what differs. Call it again to change the sound and with `sound` `As recorded` to take it off. `sound_effects` lists the sounds, the rooms and every setting with its range. `sound_effects_file` puts a sound on a file outside the project. There is no tool for all of a character's lines: call `sound_line_effects` once per line. Sounds kept with Save mine… are not offered to agents; send their settings instead.

## Edit a sound in the waveform editor

The waveform editor opens any one sound in the project (a line's take, a music track, or a sound note's file) to look at it, play it and change it: cut, fade, level, speed, pitch. For a voice take it also shows the line's words under the sound.

**Where:** it covers the Sound section until you close it. Ways in:

- double-click a voiced line, a music track, or a sound with a file in the Score;
- **Edit** in the side panel;
- **Open in the editor** in the line menu;
- double-click a take's waveform in the side panel or the Table Read.

Nothing touches the file until you press **Save**.

**Title bar:** **‹ Sound** (back; asks to save if the sound has changed), the sound's title, "Edited · not saved", **Show in Bubble** (voice takes), **Export a copy…**, **Save**.

**Tool strip:**

| Group | Controls |
|---|---|
| Tool | **Select (S)**: drag to select, click to place the playhead. **Move the view (H)**: drag the sound left and right. **Zoom (Z)**: click to zoom in, Option-click to zoom out. |
| History | **Undo (⌘Z)**, **Redo (⇧⌘Z)**, **What you have done** (the steps so far, newest first) |
| Edit | **Cut (⌘X)**, **Copy (⌘C)**, **Paste at the playhead, or over the selection (⌘V)**, **Delete the selection (Delete)**, **Keep only the selection (⌘T)**, **Silence the selection (⌘L)** |
| Level | **Louder or quieter…** (−24 to +24 dB in 0.5 dB steps), **Even out the level** (brings the loudest moment to −1 dB), **Fade in**, **Fade out** (on the selection, else the first or last half second) |
| Time | **Speed and pitch…** (Speed 0.50× to 2.00×, keeping the pitch; Pitch −12 to +12 semitones, keeping the speed; always the whole sound), **Reverse**, **Add a half-second pause at the playhead** |
| Clean up | **Trim the silent ends** (cuts everything quieter than −50 dB off both ends and leaves 30 ms), **Trim a voice take to its words** (finds the first and the last hundredth of a second louder than −42 dB and keeps 50 ms either side) |
| Direct (voice takes only) | **Direct with AI (D)**, **Takes of this line (T)** |
| View | **Zoom out (⌘−)**, **Zoom in (⌘+)**, **Fit the selection (⌘E)**, **Show the whole sound (⌘0)**, **Every shortcut (⌘/)** |

The Level and Time menus act on the selection, or on the whole sound when nothing is selected. The two Clean up edits always act on the whole sound.

**Which trim for a voice take.** Use **Trim a voice take to its words**. It is the same rule the app applies to every take it makes on this Mac, here for a take that is already saved: one made before 28 Dec 2026, or one from an online service. The words and the pauses between them are not touched. Why it exists, measured 28 Dec 2026: a copied voice leaves hiss at about −50 dB before and after its words, so **Trim the silent ends** removed only part of the silence (0.35 s of 0.66 s on one take). For music and other sounds, use **Trim the silent ends**.

**On the sound itself:**

- Drag to select; click to place the playhead.
- Two amber square handles sit at the sound's own start and end. Drag the left one to the right to fade in; drag the right one to the left to fade out.
- Beside a selection a small bar appears: the selection's length, **−** Level **+** (1 dB quieter or louder), play, **Silence**, **Keep only this**, **Delete**, and for a voice take **Direct with AI**.
- The strip above shows the whole sound: drag it to move what is shown below. Click or drag the ruler to move the playhead.
- Two fingers sideways, or the scroll wheel, moves along the sound. Pinch, or ⌘-scroll, zooms around the pointer.

**Transport:** go to the start, play or pause (the selection if there is one, else from the playhead), stop, go to the end, **Loop**; a time readout; three fields you can type in, **SELECTION START**, **END** and **LENGTH** (for example `0:02.810` or `62.5`); and on the right the sound's length with "Not edited before" or "The first version is kept".

**Keys** (⌘/ lists them all in the app):

| For | Keys |
|---|---|
| Playing | Space play or pause · L loop · Home / End go to the start / end · ← → step a tenth of a second · ⌥← ⌥→ step a second |
| Selecting | ⌘A all · ⇧← ⇧→ grow or shrink · ⇧Home / ⇧End select to the start / end · Esc select nothing, then, pressed again, go back to Sound |
| Editing | ⌘Z · ⇧⌘Z · ⌘X · ⌘C · ⌘V · Delete · ⌘T keep only the selection · ⌘L silence · ⌥⌘Z what you have done |
| Processing | ⌘G louder or quieter… · ⌘↑ / ⌘↓ 1 dB louder / quieter · ⇧⌘N even out · ⌘[ fade in · ⌘] fade out · ⌘R speed and pitch… · ⇧⌘R reverse · ⌘I half-second pause · ⇧⌘T trim the silent ends · ⌥⌘T trim a voice take to its words |
| Viewing | ⌘+ ⌘− zoom · ⌘E fit the selection · ⌘0 the whole sound · ⌘← ⌘→ move the view |
| File | ⌘S save · ⌥⌘E export a copy |

Things to know while editing:

- Levels never go past full scale: a gain that would clip is held back.
- Cut, Copy and Paste use the editor's own clipboard, kept only while that sound is open. It is not the Mac's clipboard.
- Undo history is held in memory; on a very long sound the oldest steps are dropped first.
- The words under a voice take are placed by an estimate made from the pauses in the sound. It is close enough to choose a phrase, not to cut on a syllable.
- Closing with unsaved changes asks "Save the changes to this sound?": **Save**, **Discard**, **Cancel**.

**What it saves:**

- **Save** on a WAV file: the first time, a copy of the untouched sound is put beside it (`<name>.original.wav`); then the edited sound is written over the file. Later saves keep that first copy.
- **Save** on any other kind of file (MP3, M4A and so on): the file is left alone, the edit is written beside it as a WAV, and the project is pointed at the new file.
- The saved file is always a 16-bit WAV. A music track's length and waveform are updated.
- For a voice take, saving also keeps the edited sound as a take of the line, in use, and keeps the take as it was before ([Bring back an earlier take](#bring-back-an-earlier-take)).
- **Export a copy…** writes a separate WAV wherever you choose and changes nothing in the project.

**Cost and plan:** none. Every edit is done on this Mac. (Direct with AI is separate.)

> **For agents:** `sound_file_info` (MCP) measures a sound: length, rate, channels, peak and average level in dB, where the pauses are, and whether a first version is kept. `sound_file_edit` applies a list of `edits` in order and saves: ops `delete`, `keep`, `silence`, `pause`, `gain`, `fade_in`, `fade_out`, `normalize`, `reverse`, `trim_silence`, `trim_speech`, `speed` (`rate` 0.5 to 2 and/or `semitones`). `trim_silence` cuts the silent ends (everything quieter than −50 dB). `trim_speech` is **Trim a voice take to its words**: it takes no arguments and also removes the hiss a copied voice leaves before and after its words, which `trim_silence` does not; use it on a voice take. Times are seconds from the start of the sound as it is when that edit runs. `sound_file_restore` puts the first version back; the app has no button for this. Name the sound by `line`, `track`, `note`, or a `path` inside the project folder. `sound_file_edit` and `sound_file_restore` rewrite a file in the project; none of the three spends. If the Sound section is open while a tool edits a file, it redraws.

## Direct a line or a phrase again

Direct with AI treats the voice like an actor. You point at some words, or the whole line, say how they should be spoken, hear three answers, and keep the one that is right: either the whole new take, or only those words joined into the take you already have.

**Where:** the waveform editor on a voice take › **Direct with AI** (D) in the tool strip, or **Direct with AI** in the bar beside a selection. A dock opens under the waveform.

1. Save any edits first. The button is off while the take has unsaved edits: "Save your edits first: the answers are made from the saved take."
2. Optional: choose the words. Click a word in the lane of words under the sound (Shift-click reaches to another word), or drag a selection on the sound. The dock heading reads **DIRECT THIS PART** with the words in quotes, or **DIRECT THE WHOLE LINE**.
3. Say what you want. Press any of the chips — **Softer**, **Harder**, **Breaking**, **Whisper**, **Slower**, **Faster**, **A pause before**, **Stress**, **A breath**, **Colder**, **Warmer** — and/or type in the box "In your own words: what should change, and why?".
4. Press **Perform 3 takes · <price>**, or Return in the box.
5. Three lanes, **A**, **B** and **C**, appear on the same time scale as the take, each lined up so its directed words sit under your selection. Press play on a lane. For a phrase, it plays the answer's words inside your take with a little before and after, so you hear them in context.
6. Choose **Use this part** (only the directed words are taken from the answer and joined into the take with a short blend; the rest of the performance stays) or **Use the whole take** (the answer replaces the take; the one that was in use is kept in Takes).

Above the sound, a lane shows how the line is played: the whole line's emotion as a long capsule, and each directed phrase as a capsule over its words. Click a capsule to select those words.

What can go wrong:

- "Use this part" depends on the estimated word positions in both takes. If they cannot be found: "Those words could not be found in both takes."
- If the service returns nothing usable: "The voice service returned nothing that could be read as sound."
- Answers you made earlier and did not choose are still listed when you open the dock again. They are deleted the next time you Perform or Use.

**What it saves:** each answer is kept as a take of the line, not in use. On **Use**, the line's take is replaced, the result is kept as a take, unused answers are deleted, and the line's emotion is rewritten to include the phrase direction ("…; on the words “…”: …"), so every later voicing of the line performs it the same way.

**Cost and plan:** three calls to the dialogue voice service. Each call speaks the whole line, even when only a phrase is directed, so the price shown is three times the line's price, or "free on this Mac". Needs the Creator plan, even on this Mac. Characters with no voice are cast first.

> **For agents:** `sound_line_words` (MCP) returns where each word of a line falls in its take, and the pauses. `sound_line_perform` makes answers: `line`, `direction`, optional `phrase` (the words as written in the line), `count` (1 to 5, default 3). It writes takes that are not in use and spends one voice call per answer (free on this Mac). `sound_take_use` chooses one: `line`, `take` (such as `take-3`), optional `phrase` to take only those words. It changes the project and spends nothing.

## Bring back an earlier take

The app keeps earlier performances of a line made in the waveform editor, with what was asked for, so any of them can be brought back.

**Where:** the waveform editor on a voice take › **Takes of this line** (T).

Each row has a play button, "Take N" (with "· in use" on the current one), a note on what was asked for, the time it was made, and **Use** on every take not in use. **Use** makes that take the line's take and reopens it in the editor.

When a take is kept, and when it is not:

| Kept | Not kept |
|---|---|
| **Save** in the waveform editor (the take as it was, then the edited one) | **Voice this line** and **New take** |
| **Perform** in Direct with AI (the take as it was, then each answer) | Voicing a scene or the missing lines |
| **Use this part** / **Use the whole take** | Voicing from the Bubble view, the Timeline or Playback |
| **Change N takes** in Sound › Cast and **Change This Take** in a line's side panel (the take as it was, then the changed one) | |
| **Use a File…**, and a sound file dropped on a line (the take as it was, then the file) | |
| **Use This Take** in Record a take (the take as it was, then your recording, then the recording with its sound when it has one) | |
| **Use This Take** in Shape the sound, and **Use for all of …'s lines…** (the take as it was, then the take with the sound) | |

So a plain **New take** replaces the take with no way back. If the performance you have is worth keeping, open it in the waveform editor and direct it from there instead.

**What it saves:** kept takes are files in the project folder under `assets/audio/dialogues/takes/`, in a folder for the line, with a small index of which is in use and how each was directed.

> **For agents:** `sound_takes_list` (MCP) with `line` lists the kept takes, which is in use, how each was directed, the line's emotion and its phrase directions. `sound_take_use` makes one the take in use. A take made by `sound_lines_voice` is not added to this list. A take changed by `sound_voice_change` is, with `kind` `changed` and `madeFrom`, the id of the take it was made from. A file used with `sound_line_use_file` is, with `kind` `recorded`. Each take carries `madeBy` and `maker`: see [Which engine voices a line](#which-engine-voices-a-line).

## Add and mix music tracks

Music tracks are music files you bring, laid under the film: where each starts, how loud, muted or not. The app does not compose or generate music.

**Where:** **Sound › Score**, the Music lane.

1. Save the project if it has never been saved.
2. Press **Add** on the Music lane and choose an audio file, or drop a music file anywhere on the lane.
3. Click the track. The side panel, headed **MUSIC TRACK**, shows its settings.

| Control | What it does |
|---|---|
| Name | Type and press Return |
| **Play** / **Stop** | Plays the file by itself |
| **Edit** | Opens the track in the waveform editor |
| **Mute** / **Muted** | Silences the track without removing it |
| **Level** | 0 to 100%. Off while muted. |
| **Starts at** | From 0:00 to the end of the film, in whole seconds |
| **Fade in**, **Fade out** | 0 to 10 seconds, in half-second steps. The track comes up to its level over the fade in and goes down to silence over the fade out at its end. |
| **Remove from the film** | Takes the track off. The file stays in the project folder. |

The track plays under the film from where it starts, in the Score and in Playback, at its level and with its fades. It stays at its second of the film when lines change length. These are the same music tracks the Timeline shows; to start a track at a moment you point at, see [Place sounds on the film](#place-sounds-on-the-film). A file that cannot be read as sound is refused: "“name” could not be added: …".

The music does not drop under the dialogue by itself. Under speech, a level of 15 to 35% keeps the voices clear.

**What it saves:** the file is copied into the project folder under `assets/audio/soundtracks/`, and a track is added to the project with its name, start, length, level, fades and mute.

**Cost and plan:** none.

> **For agents:** `sound_music_list` (MCP) lists the tracks and every music cue written into a scene. `sound_music_add` brings a file in: `path` (absolute), optional `name`, `start` (seconds), `level` (0 to 1), `fadeIn`, `fadeOut` (seconds). In place of `start` it takes `anchor` with `edge` and `offset`, worked out to a second once: the track does not follow the anchor afterwards. `sound_music_update` changes `name`, `level`, `muted`, `start`, `fadeIn` or `fadeOut` of a `track` (name or id); it accepts any start in seconds, where the screen snaps to whole seconds. `sound_music_remove` takes a track off and leaves the file. The last three change the project; none spends.

## Add sound notes and attach sound files

A sound note writes down something heard in a scene besides the dialogue. When you have the actual sound, you attach its file to the note. The app does not generate sound effects or ambience.

| Kind | What it is |
|---|---|
| **Ambience** | A bed under the scene: rain, traffic, a room |
| **Music cue** | A note for the composer: music wanted here |
| **Effect** | A spot sound: a door, a gunshot |
| **Voice effect** | A treatment of a voice, such as a phone or a radio |

**To add one:**

1. Open **Sound › Table Read** and choose the scene.
2. In the bottom row, "What else do we hear in this scene?", type what is heard and what it does for the moment.
3. Pick **Ambience**, **Effect** or **Music cue**, and press **Add** or Return.

Sound notes written in the Script or Bubble views appear here too.

**To work on one:** select it in the Score, in the Table Read, or in the scene panel's "Heard in this scene" list. The side panel shows:

| Control | What it does |
|---|---|
| Kind chips | **Ambience**, **Music cue**, **Effect**, **Voice effect** |
| Description | "What is heard, and what it does for the moment". A note must have one. |
| The dashed box | "Drop a sound file here, or click to choose one" (no file yet) |
| **Play** / **Stop**, **Edit**, **Replace…**, **Detach** | With a file attached. Edit opens the waveform editor. |
| **Level** | 0 to 100% |
| **Fade in**, **Fade out** | 0 to 10 seconds, in half-second steps |
| **Loops** | Repeats the file for as long as the sound runs |
| **Remove** | Deletes the note |

Under the controls, one line says where the sound is: "Heard in Playback and in the Score from 0:41.50 for 1.5 s…" when it has a file, or "Its place is 0:41.50…" when it has none.

You can also drop a file on the note's shape in the Score or on its row in the Table Read. The project must have been saved once.

**What it saves:** the note in its scene, with its kind, description, level, loop and fades. An attached file is copied into the project folder under `assets/audio/sound/`; a file already inside the project folder is used where it is. Detach and Remove leave the file in the project folder.

**Cost and plan:** none.

> **For agents:** `sound_notes_list` (MCP) lists the notes with when each starts and ends on the film's clock; filter with `scene` and `kind` (`ambient`, `music`, `effects`, `dialogue_sfx`). `sound_note_add` writes one: `description`, optional `kind` (default `ambient`), `level` (0 to 100), `loop`, `fadeIn`, `fadeOut`, `file` (an absolute path to attach), and where it goes (`scene`, or `anchor`, or `at`: see the next section). `sound_note_update` changes a `note` by id; an empty `file` detaches. `sound_note_remove` deletes one. The last three change the project and may copy a file in; none spends.

## Place sounds on the film

A sound note with a file is heard in Playback and in the Score, with the voices and the music. Where it is heard is where its block sits on the Timeline. This section says how that place is decided and how to set it.

**Where a sound is heard, when you have not placed it**

| Kind | Starts | Lasts |
|---|---|---|
| **Ambience** | At the start of its scene | To the end of its scene. With **Loops** off and a shorter file, once through the file. |
| **Effect**, **Music cue** | At the start of the first line, action or narration at or after its place in the scene. A note added in **Sound** comes after everything, so it starts at the end of the scene. | As long as its file. With no file, 3.0 s on the Timeline (a setting). |
| **Voice effect**, or any note attached to a line | With its line | As long as its file; with no file, as long as the line |

**To place a sound at an exact moment**

1. On the Timeline, right-click the ruler or an empty part of a lane at the moment you want, and choose **Add Sound Effect Here…**. Choose the file. See "Add a sound effect or a score at a moment" in `03-timing.md`.
2. Or drag an existing sound's block along the **Sound** lane of the Timeline.
3. Select the sound in the Score to set its **Level**, **Loops**, **Fade in** and **Fade out**.
4. Press Play in Playback, or in the Score, to hear it against the dialogue.

A sound placed this way is held against the line, action or narration under it. When an earlier line is voiced again and its length changes, the sound moves with its line. A sound dragged into another scene is pinned at that second of the film instead, and stays there.

**Levels that work**

| Sound | Level |
|---|---|
| A spot effect that must be noticed (a door, a shot) | 60 to 100% |
| An ambience under dialogue | 15 to 35% |
| A music track or music cue under dialogue | 15 to 35% |
| Music with no dialogue over it | 60 to 100% |

Nothing lowers music or ambience under the voices automatically. A sound that is cut before its file ends (a hand-set length, or the end of its scene) stops dead unless it has a fade out.

**What it saves:** on the sound note, what it is held against (a line, action, narration or the scene), which edge, and how many seconds from it; or the second it is pinned at; and a length when you trimmed it.

**Cost and plan:** none.

> **For agents:** every placement is one call, and the answer says where the sound landed. Say where with exactly one of: `anchor` (the id of a line, action, narration, shot or scene, from `project_timing` with a `scene`) with `edge` (`start`, the default, or `end`) and `offset` in seconds (negative is before the edge); or `at`, a second of the film, which pins it. With an `anchor` or `at`, `sound_note_add` needs no `scene`. An anchored note moves with what it is held against; a shot given as the anchor is stored as the line or action playing at that moment. `length` sets how long it runs (0 on `sound_note_update` takes a hand-set length away) and `unplace: true` on `sound_note_update` clears a pin or an anchor. The answer's `heard` gives `start`, `end`, `heardSeconds`, `placed`, `movesWithTheStory`, `startsDuring` (the scene, how far into which line, and the shot on screen) and `problems` when something would stop it being heard. `sound_film_mix` (read only) lists every sound of the film in the order it starts; filter with `scene`, `from`, `to`, `kind` or `problems: true`. Work in this order: `project_timing` for the moment, the placing call, then `sound_film_mix` for the scene to check what overlaps. An item's `start` from `project_timing` with a `scene` counts from the start of that scene, where `at` is a second of the whole film: add the scene's `start`, or use `anchor`. No tool plays sound to an agent: say what you placed and ask the person to listen. Full entries are in `11-agents-and-mcp.md`.

## Change the Sound settings

**Where:** the Sound toolbar › the gear › the popover **Sound settings**.

| Setting | What it does | Values |
|---|---|---|
| **Dialogue voices** | "Speaks every character's lines" | Google Gemini, ElevenLabs, On this Mac |
| **Narrator** | "Tells the story in Playback's Storyteller mode" | "Sulafat · Warm (standard)", then the other women's voices and the men's voices |
| **Assistant replies** | "Reads the assistant's answers aloud" | Gemini (~1¢/reply), On-device (free) |
| **Direct each line from its scene before voicing** | When on, a line with no emotion gets one from its scene before it is voiced. An emotion already on a line is kept. | On (the default), Off |

Under the switch, a line names the text service that will write the emotions, and adds "The text model on this Mac is not used for this." when Text Generation is set to this Mac.

The preferred model on this Mac is not in this popover. Set it in the side panel's **Change** menu or in **Settings › AI Services**.

**What it saves:** app settings shared with **Settings › AI Services**, not the project.

> **For agents:** `sound_voice_engine_set` (MCP) sets the dialogue voice service, the preferred model on this Mac and Google's voice model. No tool sets the narrator, the Assistant's reply voice or the direct-first switch; `sound_lines_voice` has its own `direct` argument.

## Export lists for the sound team

**Where:** the Sound toolbar › **Export**.

| Menu item | Holds | For |
|---|---|---|
| **Dialogue list…** | Every line in story order: number, scene, character, line, emotion, tags, take | A table read, a recording session or a dub |
| **Voice cast…** | Every character: role, gender, age, voice, tone, personality, pace, accent, voice age, style notes, number of lines | Casting and recording |
| **Music cue sheet…** | One row per music track, then one per music cue: start, length, level, muted, description or file | The composer, and clearances |
| **Sound cue list…** | Every sound note that is not a music cue: scene, kind, sound, level, loop, fades, file | The sound designer |

Choose one. A save panel opens in the project's `exports` folder with the name "<project name> - <list>.csv". The files are plain CSV.

**What it saves:** a CSV file where you choose. Nothing in the project changes.

> **For agents:** `sound_report` (MCP) writes one list: `kind` = `dialogue`, `voices`, `music` or `sound`; optional `path`. By default it writes into the project's `exports` folder, without the project name in the file name, and returns the path and the number of rows. It spends nothing.

## Write the takes out as files

The voice takes can be handed on as plain sound files: to a sound editor, to a dubbing or voice-conversion tool, or to any work outside the app. Every file is written the same way, whatever made the take: WAV, 24 kHz, mono, 16-bit.

**Where:** no button does this. An agent does it over MCP with `sound_takes_export`: see [Known limits](#known-limits).

| Written | What it holds | File name |
|---|---|---|
| One file a line (the default) | The line's take in use | `<scene number>-<Scene-name>_<line number>_<Speaker>.wav`, for example `01-The-Shore-Night_001_Mara.wav`. The scene number is the scene's place in the film; the line number is the line's place among all the film's lines |
| One file a scene | The scene's takes in story order, with 0.4 seconds of silence between two lines | `<scene number>-<Scene-name>.wav` |
| `lines.csv`, always | One row for every line asked for: number, line id, scene, speaker, text, marked text, direction, voice, file, where the line starts and ends in its file in seconds, and status | `lines.csv` |

The status of a line is "exported", "no take" or "take file missing". A line without a take is in the list with its status and no file, so the list also says what is still to voice.

The files go into the folder `audio_out` inside the project folder, unless another folder is named. A file of the same name is written over; nothing else in the folder is touched. Names keep the letters of any script, so a Malayalam scene or speaker keeps its name; characters a file name cannot hold become dashes.

**What it saves:** files in the folder. Nothing in the project changes, and the takes stay where they are.

**Cost and plan:** none.

> **For agents:** `sound_takes_export` (MCP) takes `folder` (an absolute path, or a name inside the project folder; default `audio_out`), `by` (`line` or `scene`; default `line`), and `scene` and `character` to narrow the lines. It returns `folder`, `list` (the path of `lines.csv`), `files`, `lines`, `exported`, `withoutTake` and `notExported` (each line that has no file, with its `status`). It changes nothing in the project and spends nothing. The full entry is in `11-agents-and-mcp.md`.

## What voicing costs

Prices below are as the app shows them, read on 2026-12-27.

| What | Shown as |
|---|---|
| One line, online (ElevenLabs, or Google Gemini with the server's own model) | "about $X.XX": $0.30 per 1,000 characters of spoken text, never shown as less than $0.01 |
| One line, online with a Gemini 3.8 model | "about $X.XX": by the second of sound. Gemini 3.8 Flash TTS is about $0.002 for 10 seconds through 31 Dec 2026 and about $0.0045 from 1 Jan 2027; Flash-Lite is about a third less. The line is estimated at ten characters a second, and never shown as less than $0.01 |
| One line, on this Mac | "free on this Mac" |
| Perform 3 takes | Three times the line's price |
| An audition or a Preview Voice | One voice call; nothing is kept |
| Writing emotions from the scene | "One paid text request" per scene; no dollar figure |

The price appears on the "Voice N missing lines" button, in the "Voice N lines?" confirmation, on the "Perform 3 takes" button, in the Voiced by block, and in the tooltips of the single-line buttons.

> **For agents:** `sound_lines_voice` reports `estimatedCost` and `onThisMac` in its result; the estimate is 0 on this Mac. `sound_speak` reports `estimatedCost` from the length of the sound it made. The MCP tools that spend (`sound_lines_voice`, `sound_line_perform`, `sound_lines_direct`, `sound_speak`) run without approval and without a plan check.

## Known limits

**Voices and services**

- **Recording and effects: what is not there.** You cannot hear yourself in headphones through the app while you record: through the Mac the voice comes back a moment late, so use a sound card's own direct monitoring. The effects work in one fixed order and cannot be rearranged. "In the scene" plays the line before and the line after around the take, without the scene's music and ambience. A recording is one channel. Softening a harsh "s" is an approximation, because macOS has no true de-esser, and nothing removes a room's echo, clicks or breaths from a recording. The settings of the one-click sounds come from measurement: judge them by ear before using one across a film.
- **A voice made from a description on this Mac is not the same from line to line.** Qwen3-TTS Voice Design builds the voice again for every line, and one character can sound like different people. Choosing a voice for the character fixes it: see "Choose a voice for a character" in [Story Design](04-story-design.md#choose-a-voice-for-a-character).
- **A chosen voice works only on this Mac and only with Qwen3-TTS Voice Copy downloaded.** An online service never uses it. A line in an Indian script never uses it: svara-TTS speaks that line in its own voice.
- **Choosing a voice does not re-make takes.** Lines voiced before keep their old takes until you voice them again.
- **A recording of a person copies their voice only on this Mac, and not for lines in an Indian script.** It needs Qwen3-TTS Voice Copy downloaded and dialogue voiced on this Mac. svara-TTS, which speaks Malayalam, Hindi and the other Indian languages, cannot copy a voice, so those lines do not sound like the recording. The voice changer can give those lines' takes the recording's voice afterwards: see [Change takes into a recorded voice](#change-takes-into-a-recorded-voice).
- **At most 15 seconds of a recording are used, and Qwen3-TTS Voice Copy needs its words typed.** The app does not write the words down for you. A recording kept without its words serves the voice changer only.
- **A take longer than 15 seconds cannot be chosen as a voice.**
- **The voice changer needs Seed-VC on this Mac.** The app downloads it when you ask (2.82 GB over the network, 3.71 GB on disk, Apple silicon only, from GitHub, the Python package index and Hugging Face), or runs a copy you installed yourself. Until one of the two is done **Takes in this voice** only says what is missing. Seed-VC is a GPL-3.0 program fetched from its public source and run separately; the app does not contain it.
- **The voice changer is slow, and slowest on short lines.** About 4 times a take's length plus 4 to 12 seconds for each take, measured twice on six takes of 1.5 to 20 seconds on an M3 Max with 36 GB of memory and macOS 15.0. A busy Mac is slower. No other Mac has been measured.
- **The voice changer keeps a take's timing and performance.** It cannot change the pace, lift a flat reading or add an emotion. A slow take stays slow in the new voice.
- **Whether a changed take sounds like the reference is for you to hear.** The app checks only that sound came back, and sets its loudness. Change a few takes and listen before you change a film.
- **A changed take is at 44.1 kHz; a voiced take is at 24 kHz.** Both play everywhere in the app. **Use this part** refuses to join a phrase from a 24 kHz answer into a changed take: put the original back, direct the phrase there, then change the take again.
- **Stop does not interrupt a take.** The take in hand is finished first, which can take a minute or more for a long line.
- **Changing takes has two buttons: Change N takes for a whole character, in Sound › Cast, and Change This Take for one line, in its side panel.** A chosen set of lines, a second pass over takes already changed, more steps and a pitch shift are reached only by the MCP tool `sound_voice_change`.
- **Who made a take is known only for takes made since the app began to record it.** Every earlier take reads "Not recorded". The app does not work it out from the settings, and it cannot be filled in by hand.
- **The record of who made a take is a file beside the sound.** A sound put at a line's path by another program, or a line pointed at another file with `project_put`, reads "Not recorded".
- **A Google take made with Server default names its model only when the server had listed its models.** Otherwise it reads "A Google voice model".
- **A file used as a take can be at most 10 minutes long,** and one line takes one file. A long recording is not cut into lines.
- **MP3 files are read by the system's decoder.** The app's own checks cover WAV, AIFF, CAF and M4A files; an MP3 the system cannot decode is refused with "cannot be read as sound".
- **New takes are not changed by themselves.** After voicing a line again, press **Change N takes** again.
- **The voice changer is in the desktop app only.**
- **The Gemini 3.8 voices need a server that offers them.** The DirectorsChair server has offered both since 30 December 2026. If the server the app talks to does not, every line sent with one of them chosen is refused and nothing is spent: "AI request failed: The server cannot speak with Gemini 3.8 Flash TTS yet. Choose Server default as the model for Dialogue Voices in Settings › AI Services, or try again once the server has been updated." The Model picker offers them whether or not the server has them. Malayalam lines have been spoken with Gemini 3.8 Flash TTS through the app; as this is written nobody has yet judged them by ear.
- **Sounds marked in a line are read only by a Gemini 3.8 model.** Every other voice speaks the line's plain words. Marks stop being used, without a message on the line, once the line's words are edited.
- **A Google voice is a fixed person, with a Gemini 3.8 model too.** The direction changes the performance, not who is heard: choose a named voice that fits the character.
- **Google does not copy a recording.** An actor's recording is copied only on this Mac, by Qwen3-TTS Voice Copy, and not for lines in an Indian script. A Malayalam line voiced by Google is spoken in one of the 30 named voices. The voice changer can then change that take into the recording's voice.
- **Google lists its older voice models for shutdown as early as 30 Jan 2027.** Gemini 2.5 Flash TTS, the server's own model today, is one of them. The Gemini 3.8 models are their replacement.
- **Writing the takes out as files has no button.** Only the MCP tool `sound_takes_export` does it.
- **ElevenLabs dialogue is unproven.** Only the line's words are passed to ElevenLabs: no character setting and no emotion. The app also sends the character's Google voice name where ElevenLabs expects one of its own voice ids. Whether such a request gives a usable take has not been confirmed. The Voice page shows nothing for ElevenLabs beyond "ElevenLabs · online".
- **An online named voice cannot be changed by the description.** If the named voice is a woman's and the character is Male, you hear a woman. The Voice page warns; the Cast panel does not.
- **svara-TTS ignores almost everything on the Voice page.** Age, tone, personality, pace, accent and style cannot reach it, and it has one man's and one woman's voice per language.
- **Language is decided by script alone.** All Devanagari text is treated as Hindi, Marathi included. svara-TTS is described as speaking nineteen languages; the app recognises eight scripts, and how lines in the other languages are handled is not confirmed.
- **A character left at Neutral or Other is voiced on this Mac by a guess.** The guess comes from the named voice, and automatic casting gives everyone who is not Female a man's voice, so such a character is voiced as a man unless you choose a woman's voice or set the gender. For a character with no voice yet, the Voice page says the model will choose for itself; in fact the character is cast first and the guess is made from that voice.
- **Gacrux and Sadachbia are filed differently in two places.** The Voice page lists Sadachbia with the women's voices and Gacrux with the men's; the casting rule treats both as neither.
- **A voice cannot be un-chosen on the Voice page or the Cast panel.** Only an MCP tool clears it: `sound_voice_set` with an empty `voice`, or `project_put` with `kind: "character"` and `value: {"voice": null}`.
- **Preview Voice is off until a named voice is chosen**, even when dialogue is voiced on this Mac, where no named voice is needed.
- **Auto-Detect from Script sends its text request to the service chosen for Dialogue Voices, not the one chosen for Text Generation.** With Dialogue Voices on ElevenLabs it asks a service that does not write text; with On this Mac it asks the text model on this Mac.
- **The Sound settings popover lists all three dialogue services** whether or not the server can serve them at that moment.

**Emotions**

- **Writing emotions from the scene never runs on this Mac**, whatever the Text Generation setting. It spends a paid text request each time.
- **Changing a line's emotion outside the waveform editor drops the phrase directions** kept for that line from Direct with AI.
- **The Bubble view cannot edit a line's emotion.** The bubble shows it, and its tooltip points to "the line's editor (Delivery)", but the **Edit Dialogue** window has no such field. Edit the emotion in Sound.

**Takes and timing**

- **A length set by hand on the Timeline wins over the take.** The Score draws such a line at its hand-set length, so a take that runs longer is not shown as overrunning, and Playback cuts it off. Nothing in Sound shows which lines have a hand-set length or removes one: use **Follow the voice take** on the Timeline. See `03-timing.md`. Over MCP, `project_timing` with `scene` marks such a line `by: "hand"`, `project_check` reports a hand-set length shorter than its take, and `project_put` with `kind: "dialogue"` and `value: {"manual_duration": null}` clears it.
- **"From now on every performance of this line is kept here"** (the Takes popover) is true only for performances made in the waveform editor. Voice this line, New take and batch voicing replace the take without keeping the old one. After a plain New take, the Takes list can still mark an older take as "in use".
- **Putting a sound back as it first was has no button.** The transport only says "The first version is kept". Only the MCP tool `sound_file_restore` does it.
- **Voicing all of one character's lines has no button.** Only `sound_lines_voice` with `character` does it.

**What is heard**

- **The Table Read plays one ambience and nothing else from the notes.** It always loops, at 35% of its level, whatever the note's own loop and fades. Effects, music cues and music tracks are heard in the Score and in Playback, not in the Table Read.
- **Nothing lowers music or ambience under the dialogue.** Each sound plays at its own level. Ducking exists only in the Editor's cut.
- **A sound's end is checked about 15 times a second.** A sound cut short can run up to 0.07 s over. Starts are exact.
- **Nobody has compared the mix by ear.** The tests check which sounds start and stop at which moments, not how the result sounds.
- **At most two ambiences per scene are drawn in the Score.**
- **The Table Read's add row offers three kinds.** Voice effect can be chosen only afterwards, in the side panel, or with `sound_note_add`.

**Cost and plan**

- **The price shown may not be the price charged.** The app prices every online line at $0.30 per 1,000 characters, except a line for a Gemini 3.8 model, which it prices by the second of sound from an estimate of ten characters a second. The server's own rate table lists Google speech at $0.015 per 1,000 characters and ElevenLabs at $0.30, and the app's usage widget counts speech at the lower figure. Which figure you are billed is not confirmed.
- **The plan lock does not line up.** "Voice N missing lines" and "Perform 3 takes" need the Creator plan even when voicing is free on this Mac. Voice this line, New take and the scene panel's Voice button carry no lock, and the MCP tools carry no plan check.
- **The lock's tooltip reads "Voice all dialogue is part of Creator — coming soon"** on both locked buttons, including Perform 3 takes.

## See also

- `02-writing.md`: the Script and Bubble views, where lines, tags and sound notes are written, and where a bubble shows the line's emotion without letting you edit it.
- `03-timing.md`: how long a line lasts, how its take sets that length, and Playback.
- `04-story-design.md`: characters and the rest of the character pages.
- `07-editor.md`: the Editor, where voiced takes and music tracks become sources for the cut.
- `09-ai-services.md`: **Settings › AI Services**, the services for each task, the models on this Mac, usage and plans.
- `10-assistant.md`: the in-app Assistant and its `generate_dialogue_audio` tool.
- `11-agents-and-mcp.md`: connecting an outside agent, and the full reference for the `sound_…` tools and the `project_…` tools.
- `12-project-file.md`: where voices, emotions, takes, music tracks and sound notes are kept in the project.
- `13-making-a-film.md`: where sound comes in a film's preparation from start to finish.
