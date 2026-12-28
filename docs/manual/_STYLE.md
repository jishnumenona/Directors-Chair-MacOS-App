# How the DirectorsChair manual is written

This file is the guide for whoever writes or updates a chapter. It is not part of the manual and is not shipped.

## Who reads the manual

1. **A filmmaker** using the app, who knows film-making and not software internals.
2. **An AI agent** driving the app (the in-app Assistant, or an outside agent over the app's MCP server), which reads a chapter or a section to learn what the app can do and which tool does it.

One text serves both. Write for the filmmaker; add what the agent needs in clearly marked blocks.

## The source of truth

The notes in `research_notes/DirectorsChair user manual/` (in the workspace, next to the repos) were read from the code and carry `path:line` evidence. Write from them. Where a note says "not confirmed", do not state it as fact. If two notes disagree, open the code and settle it. Spot-check the claims a reader will rely on most (labels, limits, what is saved) against the code before writing them down.

The manual describes the app **as it is on the branch being documented**. It never describes a planned feature as if it existed. When something on screen does nothing, or a promise in the app is not kept, say so plainly in the chapter's "Known limits" section: a manual that hides a gap sends both people and agents down dead ends.

## Chapter file

One Markdown file per chapter in `docs/manual/`, named `NN-short-name.md`. It starts with this front matter (the app, the MCP tools and the website all read it):

```
---
id: sound
title: Sound
summary: One sentence, under 160 characters, saying what the reader can do after this chapter.
order: 60
---
```

Then, in this order:

1. `# Title` and a short opening (two to four sentences): what this part of the app is for and when in a film's preparation you use it.
2. `## At a glance`: a table of the things you can do here, each with the section that explains it.
3. One `##` section per task or screen, named for what the reader wants to do ("Voice a line", not "SoundInspector"). Inside a section:
   - a sentence on what it is for;
   - **Where:** the path through the app with the exact on-screen labels in bold (`**Sound › Cast**`);
   - numbered steps;
   - a table of options with their allowed values, when there are more than three;
   - **What it saves:** in plain words (the project-file detail belongs in the Project file chapter);
   - **Cost and plan:** only when it spends money or needs a paid plan, and whether it can run on this Mac;
   - a `> **For agents:**` block (see below) when a tool does the same thing.
4. `## Known limits`: what does not work, is missing or behaves unexpectedly, each as one or two plain sentences.
5. `## See also`: links to other chapters by file name.

Section headings must be unique within a chapter and stable over time: agents and the Help search address a section as `chapter-id#heading-slug`.

## For agents

```
> **For agents:** `sound_lines_voice` (MCP) voices lines; give `scene`, `character` or `lines`. It spends money unless dialogue is voiced on this Mac. The in-app Assistant's equivalent is `generate_dialogue_audio`.
```

- Name the tool exactly, say whether it is an MCP tool (reachable by an outside agent) or an Assistant tool (reachable only by the in-app chat), the parameters that matter, whether it changes the project, and whether it spends money.
- If no tool exists for the task, say so: `> **For agents:** no tool does this; a person must do it in the app.` That sentence is as useful to an agent as a tool name.
- Do not copy whole parameter tables into every chapter: the full tool reference is its own chapter.

## Language

- Plain, direct sentences. "You" for the reader. Present tense. No marketing words.
- The exact words on screen, in bold, the first time a control is mentioned.
- One name per thing, the same in every chapter. Use the app's own words: a line's **emotion** (not "delivery direction"), a **take**, a **shot preview**, **On this Mac**.
- Numbers with units; prices as the app shows them, with the date they were read if they may change.
- No `path:line` references and no Swift type names in the manual: those stay in the notes.
- No "simply", "just", "easily". If a step is fiddly, say what makes it fiddly.

## Length

A chapter is as long as its tasks need and no longer. Prefer a table to a paragraph for options, and a numbered list for steps. Do not pad with restatements.
