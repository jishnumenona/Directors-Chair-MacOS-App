---
id: start-here
title: Start here
summary: Learn what DirectorsChair is, how this manual is organised, and where a filmmaker or an AI agent should begin reading.
order: 0
---

# Start here

DirectorsChair is a native macOS app for preparing a film before it is shot. One project holds the script, the characters, places, costumes and props, every shot with its picture, the voices and music, the schedule and budget, and a cut of the film. AI services draw the pictures, speak the lines and help with the writing, online or on this Mac, and an AI agent can do parts of the work for you.

This chapter says how the manual is organised and where to begin. Read it once.

## At a glance

| You want to | Section |
|---|---|
| Open this manual inside the app | [Open the manual in the app](#open-the-manual-in-the-app) |
| Find the chapter for a part of the app | [How the manual is organised](#how-the-manual-is-organised) |
| Begin as a filmmaker | [Read the manual as a filmmaker](#read-the-manual-as-a-filmmaker) |
| Begin as an AI agent | [Read the manual as an AI agent](#read-the-manual-as-an-ai-agent) |
| Know why every chapter lists what does not work | [What the Known limits sections are for](#what-the-known-limits-sections-are-for) |

## Open the manual in the app

The manual is part of the app. It opens in a window of its own, so you can read it beside the project. The window shows the same chapters that the website shows and that an agent reads with the `manual_*` tools.

**Where:** the **Help** menu in the menu bar. It works with or without a project open.

| Menu item | Opens |
|---|---|
| **DirectorsChair Manual** (⌘?) | The manual's contents: the list of chapters |
| **Making a Film: the Order of Work** | The chapter [Making a film](13-making-a-film.md) |
| **For AI Agents** | The chapter [Agents and MCP](11-agents-and-mcp.md) |

1. Choose an item. The window **DirectorsChair Manual** opens. If it is already open, it goes to the page you chose.
2. Click a link to go to another chapter or section.
3. Use the three toolbar buttons: **Back**, **Forward** and **Contents**. Contents returns to the list of chapters. A two-finger swipe left or right also goes back and forward.

A link to a web address opens in your web browser, not in this window.

**What it saves:** nothing in the project. Reading changes nothing.

> **For agents:** no tool opens the Help window; a person opens it from the Help menu. An outside agent reads the same text with `manual_index`, `manual_read` and `manual_search` (MCP).

## How the manual is organised

Chapters 01 to 12 and 14 are reference: each covers one part of the app, task by task. Chapter 13 is the method: the order to do the tasks in. The word in code type after each title is the chapter's id, which agents use to ask for it.

| Chapter | What it covers | When you need it |
|---|---|---|
| [Getting started](01-getting-started.md) `getting-started` | The window and its sections, projects on disk, Project Settings, accounts and plans, cloud sync, every export | First, and whenever you move, share, back up or export a project |
| [Writing](02-writing.md) `writing` | The Script page, the Bubble view, sequences and scenes, linking lines to shots | When you write or import the script, and each time it changes |
| [Timing](03-timing.md) `timing` | How long every line, action, scene and shot lasts; the Timeline; Playback | When the pacing looks or sounds wrong, and after you voice the dialogue |
| [Story Design](04-story-design.md) `story-design` | Characters, locations, costumes, props and their reference pictures; the Vision Board; Assets | After the script has scenes and speakers, and before any shot picture |
| [Stage](14-stage.md) `stage` | 3D models of sets, props and figures: bringing them in from Blender and other tools, looking at them at real size, the check | When you have a 3D model of a place or an object, or an agent is to read and measure one |
| [Shots and storyboard](05-shots-and-storyboard.md) `shots` | The Shot List, shot previews, the Studio, video, takes and Curation | When you break scenes into shots and make their pictures |
| [Sound](06-sound.md) `sound` | Voices, each line's emotion, takes, music, sound notes, lists for the sound team | When the dialogue is settled and you want to hear the film |
| [The Editor](07-editor.md) `editor` | Cutting the project's pictures, takes and sound into a movie with an agent | When shots have pictures and lines have takes |
| [Production](08-production.md) `production` | Schedule, production plan, cast and crew, budget and expenses, equipment | When you plan the shoot |
| [AI services](09-ai-services.md) `ai-services` | Which service does each AI task, the models that run on this Mac, prices | Before the first picture or voice, and when you want to work offline or stop spending |
| [The Assistant](10-assistant.md) `assistant` | The chat inside the app, its approval cards and every tool it has | When you want the app to do a job you describe in words |
| [Agents and MCP](11-agents-and-mcp.md) `agents` | Connecting an outside AI agent, its rules, every MCP tool, worked recipes | When an agent outside the app drives it |
| [The project file](12-project-file.md) `project-file` | Every key of `project.json`, the folder layout, rules for writing a file by hand | When you inspect, script or repair a project without the app, and when an agent changes the open project: its keys are the ones the agent's project tools take |
| [Making a film](13-making-a-film.md) `making-a-film` | The order of work from an empty project to an exported cut, and why the order matters | When you start a film, and when you check that a project is complete |

Every reference chapter has the same shape: a short opening, **At a glance** (a table of tasks), one section per task, **Known limits**, and **See also**. Inside a task section, **Where:** gives the path through the app with the labels as they appear on screen, **What it saves:** says what changes in the project, and **Cost and plan:** says what it spends and which plan it needs.

## Read the manual as a filmmaker

1. Read [Making a film](13-making-a-film.md) first. It gives the whole path in order and links to the section that explains each task.
2. Read "A map of the app" in [Getting started](01-getting-started.md#a-map-of-the-app) to learn the window.
3. Before you generate anything, read [AI services](09-ai-services.md#every-ai-task-its-services-and-its-price) for what costs money and what runs free on this Mac, and "What each plan locks" in [Getting started](01-getting-started.md#what-each-plan-locks).
4. After that, open a chapter when you reach its part of the app, and go to the task you need from its **At a glance** table.

You can skip the blocks that begin **For agents:**, [Agents and MCP](11-agents-and-mcp.md) and [The project file](12-project-file.md) unless you work with an agent or with the file itself.

## Read the manual as an AI agent

An agent connected to the app's MCP server reads this manual with three tools. They read nothing from the project and spend nothing. The server itself runs only while a saved project is open in the app.

| Tool | What it returns |
|---|---|
| `manual_index` | Every chapter with its id, title, summary and sections |
| `manual_read` | One chapter, or one section given as `chapter-id#section-slug`, for example `sound#voice-lines`. A long chapter comes back as its opening and its list of sections: ask for the section you need |
| `manual_search` | The sections that best match a few words |

The same server gives an outside agent the project itself. Eleven `project_*` tools work on the open project. Nine of them read and change everything it holds as data: its settings, sequences, scenes, dialogue, actions, shots, characters, locations, props, wardrobe, vision cards and production items. `project_put` creates or changes any of them, with the keys listed in [The project file](12-project-file.md); `project_check` says what is missing; `project_timing` says how long everything lasts. These take effect at once, with no approval, and spend nothing. `project_reference_pictures` makes the reference pictures that are missing (characters, locations, costumes, props, location angles) and `project_shot_pictures` makes the shot previews that are missing; both spend money when pictures are drawn online. Other tools on the server work on the project's sound and on the Editor's cut.

Two more tools reach the in-app Assistant's own tools: `assistant_tools` lists them, and `assistant_run` runs one at once, with no approval card. Through them an outside agent can have the app make the pictures of a character, a location or a scene, make a video of a shot and import a screenplay. A tool that spends, spends. No MCP tool creates or opens a project: [Agents and MCP](11-agents-and-mcp.md#what-you-cannot-do-today) has the full list of what no tool does.

Begin in this order:

1. Call `manual_index`, then read [Agents and MCP](11-agents-and-mcp.md) (id `agents`): its ground rules, "What you can do today" and "What you cannot do today".
2. Call `project_overview`, to see what the open project holds, and `project_check`, to see what it lacks.
3. Read "For agents: building a project" in [Making a film](13-making-a-film.md#for-agents-building-a-project) to plan which steps are yours, which belong to the in-app Assistant and which need a person.
4. Before you work in a part of the app, read that part's chapter, a section at a time. Before you write a kind of item with `project_put`, read its section of [The project file](12-project-file.md) for the keys and their allowed values.

How to read the **For agents:** blocks:

- A block names the tool for the task and says whether it is an **MCP tool** (an outside agent calls it directly) or an **Assistant tool** (one of the tools of the chat inside the app). The two sets have no tool in common. An outside agent can still run an Assistant tool: it calls `assistant_run` (MCP) with the tool's name and its arguments. Run that way, the tool acts at once: nobody is shown an approval card, and the plan is not checked. Wherever a chapter says an Assistant tool "needs approval", that is true in the chat and not true through `assistant_run`.
- It says whether the tool changes the project and whether it spends money.
- When no tool exists, the block says so and says that a person must do the task in the app. Treat that as final: ask the person, and do not approximate the task with a different tool.
- A block that names `project_put` gives the `kind` and the keys that matter for that task. The full list of kinds is in "Tools: the project" in [Agents and MCP](11-agents-and-mcp.md#tools-the-project), and every key is in [The project file](12-project-file.md).
- Never assume a capability the manual does not state. If a task is described only as steps for a person, no tool does it.

The in-app Assistant does not have the three `manual_*` tools. Its own `get_app_help` returns a short built-in guide, parts of which are out of date (see [The Assistant](10-assistant.md#known-limits)).

> **For agents:** `manual_index`, `manual_read` and `manual_search` (MCP) read this manual; they change nothing and spend nothing. In Claude Code they are not among the tools loaded at the start: find them by tool search.

## What the Known limits sections are for

Each chapter ends its task sections with **Known limits**: controls that do nothing, settings that are saved and ignored, things the screen says that are not what happens, failures that show no message, and jobs that have no tool. They are there so that neither a person nor an agent plans around something that does not work.

Read a chapter's **Known limits** before you rely on that part of the app for a deadline or a paid run. When a task section and a known limit seem to disagree, the limit is the more careful statement.

## Known limits

These are limits of the manual itself.

- **It describes one version of the app.** The chapters were written from the app's code as it stood on 2026-12-27, and brought up to date on 2026-12-28 for the agent's project tools, the Help window, a chosen voice for a character, and the tools that make shot pictures. In an earlier or later version a label, a limit or a tool can differ.
- **Most of it was read from the code, not observed in a running app.** Where a chapter says "read from the code, not tested", treat the statement as likely, not proven.
- **Prices carry the date they were read.** Every price is the app's own figure on that date. The server keeps the real count, and some of the app's figures disagree with each other: see [AI services](09-ai-services.md#known-limits).
- **"Not confirmed" means what it says.** A statement marked that way could not be settled. Do not build a plan on it without checking in the app.
- **The manual describes what exists.** A feature that the app's own screens promise and the manual does not describe is either absent or listed under a chapter's **Known limits**.
- **Chapters repeat some facts,** so that each can be read alone. If two chapters differ on a detail, the chapter whose subject it is carries the fuller account: plans in [Getting started](01-getting-started.md), timing in [Timing](03-timing.md), reference pictures in [Story Design](04-story-design.md) and [Shots and storyboard](05-shots-and-storyboard.md), tools in [The Assistant](10-assistant.md) and [Agents and MCP](11-agents-and-mcp.md).

## See also

- [Making a film](13-making-a-film.md): the order of work, and the checklist for a complete project.
- [Getting started](01-getting-started.md): the window, projects, plans and exports.
- [AI services](09-ai-services.md): what each AI task costs and what runs on this Mac.
- [Agents and MCP](11-agents-and-mcp.md): the first chapter for an outside agent.
- [The Assistant](10-assistant.md): the chat inside the app.
