---
id: production
title: "Production: schedule, plan, people, money and equipment"
summary: Schedule scenes, plan tasks on a Gantt chart, keep cast, crew and equipment lists, track the budget and expenses, and export the accounts.
order: 80
---

# Production: schedule, plan, people, money and equipment

The **Production** section holds the practical side of the film: the date each scene shoots, the wider plan of tasks, the cast and crew, the money and the gear. You use it once the script has scenes with dialogue, locations and props, because a schedule item takes its cast, props, shots and location from the scene.

It is a set of lists and calculations kept inside the project. It does not produce call sheets, a schedule document or a budget document: read [Known limits](#known-limits) before you plan to rely on it for paperwork.

## At a glance

| You want to | Section |
|---|---|
| Open Production and move between its five tabs | [Open the Production section](#open-the-production-section) |
| Put a scene on a shoot date | [Schedule a scene](#schedule-a-scene) |
| See the schedule by month, week or day; remove an item | [Read the schedule](#read-the-schedule) |
| Find double-booked cast and clashing locations | [Check the schedule for conflicts](#check-the-schedule-for-conflicts) |
| Lay out prep, shooting and post as bars over time | [Build the production plan on the Gantt tab](#build-the-production-plan-on-the-gantt-tab) |
| Describe one task, its dependencies and its resources | [Add or edit a plan task](#add-or-edit-a-plan-task) |
| See when a person or a piece of gear is booked twice | [See resource bookings in the Resource View](#see-resource-bookings-in-the-resource-view) |
| List actors, their characters, contact details and pay | [Keep the cast list](#keep-the-cast-list) |
| List crew by department | [Keep the crew list](#keep-the-crew-list) |
| Name a unit or a department group | [Create a team](#create-a-team) |
| Understand the Accounting sub-tabs | [Find your way around Accounting](#find-your-way-around-accounting) |
| Check the budget on one screen | [Check the budget on the Overview](#check-the-budget-on-the-overview) |
| Set an amount for each budget category | [Set the budget on the Top Sheet](#set-the-budget-on-the-top-sheet) |
| See spend, commitments and forecast per category | [Read the Cost Report](#read-the-cost-report) |
| Record money spent, with a receipt | [Record an expense](#record-an-expense) |
| Fill an expense from a receipt picture | [Read a receipt with AI](#read-a-receipt-with-ai) |
| Record money promised to a supplier | [Track purchase orders](#track-purchase-orders) |
| Estimate what cast, crew and rented gear will cost | [Project payroll and rental costs](#project-payroll-and-rental-costs) |
| Hand the accounts to a spreadsheet, Xero or Tally | [Export the accounts](#export-the-accounts) |
| List gear and book it to shoot days | [Keep the equipment list](#keep-the-equipment-list) |
| Get a stripboard or a planned cut out of the app | [Export a stripboard and a planned cut](#export-a-stripboard-and-a-planned-cut) |
| Know what Production reads from the script | [What Production takes from the script](#what-production-takes-from-the-script) |
| Have the Assistant do production work | [Ask the Assistant to do production work](#ask-the-assistant-to-do-production-work) |
| Know what reaches the web portal | [What the web portal shows](#what-the-web-portal-shows) |

## Open the Production section

Production has five tabs, in this order: **Schedule**, **Gantt**, **Cast & Crew**, **Accounting**, **Equipment**. It opens on **Schedule**.

**Where:** the **Production** button in the toolbar (theatre masks icon), or ⌘7, or **View › Go to View › Production**. The command palette (⌘K) also lists **Go to Production** and one entry per tab, for example **Production: Accounting**.

1. Open a project. Production needs one.
2. Click **Production**.
3. Click a tab in the bar under the project banner.

Each tab loads its data when you open it, and again when the project changes from elsewhere (a sync, a rename, a script edit).

**What it saves:** every change in every tab goes straight into the project. There is no Save button inside Production.

**Cost and plan:** the whole section needs the **Creator** plan or **Studio**. On the Free plan, and when you are not signed in, the toolbar button shows a lock badge and the section opens a page reading **Creator — coming soon** in place of its content. No purchase button exists yet. Nothing in Production spends money except [Read a receipt with AI](#read-a-receipt-with-ai).

> **For agents:** `navigate` (Assistant tool) with `view: "production"` and optional `production_tab` (`Schedule`, `Gantt`, `Cast & Crew`, `Accounting`, `Equipment`; `cast`, `crew` and `budget` are also accepted) opens a tab. It changes only what is on screen and is free. An outside agent runs it, and any other Assistant tool named in this chapter, with `assistant_run` (MCP): the tool acts at once, with no approval card and no plan check. An outside agent over MCP also works on the production data itself with the project tools: `project_list` and `project_get` read, `project_put` creates or changes and `project_delete` removes, with `kind` one of `schedule_item`, `gantt_task`, `cast_member`, `crew_member`, `team`, `equipment` and `equipment_allocation`. The budget is the project's own `project_budget` field, read and written with `kind: "project"`. These tools take effect at once, with no approval card, and spend nothing. They check no plan, so they work on production items even when the Production section is locked in the app. They do only what you write: `project_put` copies nothing from a scene into a schedule item and runs no **Sync**, no payroll sum and no conflict check. The keys are in `12-project-file.md` (section "Production"), the tools in "Tools: the project" in `11-agents-and-mcp.md`.

## Schedule a scene

A schedule item is one scene placed on one date, with a part of the day, a length, a place and a status. Picking the scene from the project fills in its cast, props, shots and location.

**Where:** **Production › Schedule › Add Item**. The same sheet opens from **Schedule Scene** on an empty day, and, for an existing item, from a double-click, **Edit**, or **Edit Item**.

1. Click **Add Item**. The sheet **Schedule Scene** opens. The shoot date starts on the day selected in the calendar.
2. In **SELECT SCENE**, keep **Pick from Project**, choose a sequence, then a scene. A search box narrows the list, and a scene already on the schedule carries a **SCHEDULED** badge. If the scene is not in the project, choose **Manual Entry** and type **Scene Name** and **Sequence Name**.
3. In **SCHEDULE DETAILS**, set **Shoot Date**, **TIME SLOT** and **STATUS**.
4. Set the length. Either drag the **DURATION** slider, or turn on **Set Exact Time** and set **START** and **END**; the length is then worked out from the two times, and they become the item's call and wrap times.
5. Check **REQUIREMENTS (AUTO-POPULATED)**: **CAST**, **PROPS** and **SHOTS**. These are shown for information and cannot be edited here.
6. Correct **LOCATION** if needed. It is filled from the scene's location, or the sequence's if the scene has none.
7. Type any **PRODUCTION NOTES**.
8. Click **Save**. It is enabled once there is a scene name.

| Option | Values | Default |
|---|---|---|
| **TIME SLOT** | Morning, Afternoon, Evening, Night, Full Day | Full Day |
| **DURATION** slider | 0.5 to 16 hours, in half-hour steps | 4.0 hours; picking a scene replaces it with an estimate |
| **Set Exact Time** | Off, or on with **START** and **END** | Off. Turning it on fills the times from the slot: Morning 06:00–12:00, Afternoon 12:00–18:00, Evening 18:00–22:00, Night 22:00–06:00, Full Day 06:00–22:00 |
| **STATUS** | Planned, Scheduled, In Progress, Complete, Cancelled, Postponed | Planned |

How the automatic values are worked out:

- **CAST** is the set of characters who have a dialogue line in the scene. A character who is present but silent is not listed. The names are character names, not actors' names.
- **PROPS** is the scene's prop list. **SHOTS** is the number of shots planned for the scene.
- The estimated length is 15 minutes for each dialogue line and each action in the scene, never less than 1 hour or more than 16, rounded to the half hour.

**What it saves:** the schedule item (scene, sequence, shots, date, time slot, length, status, location, cast, props, notes, call and wrap times). Saving also writes the chosen status onto the scene itself, where scene cards and the scene list show it.

Two things are fiddly. The sheet has no field for crew or equipment, so an item never carries either. And once **Set Exact Time** has been saved, turning it off does not clear the call and wrap times; they stay on the item.

> **For agents:** `schedule_scene` (Assistant tool, Creator plan) adds an item: `scene` (exact name), `date` (`YYYY-MM-DD`), `time_slot` (`Morning`, `Afternoon`, `Full Day` or `Night`; `Evening` is refused), optional `location`, `cast`, `call_time`, `wrap_time`. It changes the project after the person approves the card and spends nothing. Unlike the sheet it fills in nothing from the scene: pass `cast` and `location` yourself or the item has none, and it gets no props, shots or sequence name, a length of 4 hours and the status Planned. It does not change the scene's own status. `update_schedule_item` (`scene`, plus `date` when the scene is scheduled more than once, and any of `new_date`, `new_time_slot`, `new_status`, `new_location`, `new_cast`, `new_call_time`, `new_wrap_time`) edits an item; `new_status` is stored exactly as given, so use one of the six words above. Over MCP, `project_put` with `kind: "schedule_item"` and a `value` creates an item (no `id`) or changes one (with `id`), at once, with no approval and no plan check. It fills in nothing from the scene: write `scene_id`, `scene_name`, `sequence_name`, `shoot_date` (`YYYY-MM-DD`), `time_slot`, `estimated_duration_hours`, `status`, `location`, `required_actors` (character names) and `required_props` yourself. Always give `shoot_date`: the app's own sheet never saves an item without one. It does not write the status onto the scene; that is the scene's own `production_status` (`kind: "scene"`).

## Read the schedule

The Schedule tab shows the same items three ways.

**Where:** **Production › Schedule**, then the chips **Month**, **Week** or **Day** in the top bar.

| View | What it shows | How to move |
|---|---|---|
| **Month** | **PRODUCTION CALENDAR**, a panel for the selected day, and **SCHEDULE OVERVIEW** | Arrows step one month; **Today** returns. The week starts on Sunday |
| **Week** | **WEEKLY VIEW**: seven days across, the five time slots down | **Prev**, **Today**, **Next** |
| **Day** | **DAILY SCHEDULE**, in call-time order, and **DAILY SUMMARY** | **Prev**, **Today**, **Next** |

In the **Month** view:

1. Click a day. It becomes the selected day and its first item is selected.
2. Read the day's badges: **Scenes**, **Hours**, **Locations**, **Cast**, **Props**, **Crew**, **Equipment**. Click a badge for the list behind the number.
3. Click an item to see **ITEM DETAILS** on the right: scene, sequence, status, **SHOOT DATE**, **TIME SLOT**, **DURATION**, **LOCATION**, **CALL**, **WRAP**, **CAST**, **PROPS**, **EQUIPMENT**, **SHOTS**, **NOTES**. Double-click it, or click **Edit** or **Edit Item**, to change it.
4. When no item is selected (an empty day, or after **Today**), the right-hand card is **RESOURCE AVAILABILITY** and lists **LOCATIONS IN USE**, **CAST COMMITTED** and **EQUIPMENT IN USE** for that date.
5. **SCHEDULE OVERVIEW** gives **Total**, **Shoot Days**, **Est. Hours** and a count per status.

In the **Week** view, click an item to edit it. **Items This Week** and **Total Hours** are under the grid. An item appears in the row of its time slot.

In the **Day** view, each row shows call time, wrap time, scene, slot, hours, location and status; click a row to edit it. Items with no call time come first.

To delete an item, select it and click **Remove**. It is deleted at once, with no confirmation. Removing an item does not set the scene's status back.

The chips **All**, **This Week** and **Planned** on the right of the bar filter the **Week** grid only. The Month and Day views always show every item for the date.

**What it saves:** nothing by reading. **Remove** deletes the item from the project.

> **For agents:** `get_schedule` (Assistant tool, Free plan) reads the items, optionally filtered by `status` or `date` (`YYYY-MM-DD`); it runs at once and changes nothing. `remove_schedule_item` (Assistant tool, Creator plan; `scene`, plus `date` when needed) removes an item after approval and leaves the scene untouched. Over MCP, `project_list` with `kind: "schedule_item"` lists every item with its id, scene name, status and location, but not its date; `project_get` with `kind: "schedule_item"` and the `id` returns one item in full, with `shoot_date`, `time_slot`, `call_time` and the rest. `project_delete` with the same `kind` and `id` removes an item at once, with no approval; no tool undoes it. All three work on any plan and spend nothing.

## Check the schedule for conflicts

The app checks every pair of items on the same date whose time slots are the same, or where either is Full Day. It reports a conflict when the two share a cast name, share an equipment or crew name, or are at two different locations.

**Where:** the Schedule tab does not show conflicts anywhere. Ask the Assistant.

1. Open the Assistant (double-tap Shift, or ⌘⇧Space).
2. Ask it to check the schedule for conflicts.
3. Fix each one by editing the item, or ask the Assistant to move it.

When the Assistant proposes a new or changed schedule item, any conflict the change would create is shown as a warning on the approval card before you apply it. With the Assistant's heads-up bell turned on, opening the chat posts one line when the schedule has conflicts.

Because items made in the sheet carry only cast and location, the checks that fire in practice are a character in two items in the same slot, and two locations in the same slot.

**What it saves:** nothing.

> **For agents:** `get_schedule_conflicts` (Assistant tool, Free plan, no parameters) runs the checker and returns each conflict with its severity and the scenes involved. It changes nothing. `schedule_scene` and `update_schedule_item` return new conflicts as warnings. Over MCP, `assistant_run` with `tool: "get_schedule_conflicts"` runs the same check. `project_put` does not warn when a schedule item it writes clashes with another: run the check afterwards. An outside agent can also read the items (`project_list`, then `project_get`, `kind: "schedule_item"`) and compare `shoot_date`, `time_slot`, `required_actors` and `location` itself, by the rule at the top of this section.

## Build the production plan on the Gantt tab

The production plan is a bar chart over time of everything that has to happen: prep, shooting and post. Tasks can depend on each other, carry progress, and name the people and gear they need.

**Where:** **Production › Gantt**. The task list (**TASKS**, with a count) is on the left, the timeline on the right, a status line at the bottom.

1. Click **Sync** to bring the shooting schedule in. Every schedule item with a date becomes a task in the category Shooting, or refreshes the task made for it earlier.
2. Click **Add Task** for everything else (see [Add or edit a plan task](#add-or-edit-a-plan-task)).
3. Drag a bar to move its start date. Drag its right edge to change its length.
4. Double-click a task in the list to edit it, or right-click it for **Edit Task**, **Duplicate** (the copy's name ends in "(Copy)") or **Delete**. Delete has no confirmation.
5. Use the zoom chips **Day**, **Week**, **Month** to change the scale, the category chips to show only some categories, and the search box to find a task by text.
6. Click the filter button (funnel icon) for more.

| Filter panel | Values |
|---|---|
| **CATEGORY** | Any of the twelve task categories |
| **STATUS** | Not Started, In Progress, Complete, On Hold, Cancelled |
| **GROUP BY** | None, Category, Location, Status, Assignee |
| **SORT BY** | Start Date, Priority, Category, Status, Name |

The timeline shades weekends, marks today, draws an arrow for each dependency and outlines the tasks on the critical path (the chain of dependent tasks that sets the earliest finish). The status line shows **Tasks**, **Complete**, **Progress** (average completion), **Critical Path** in days, **Est. Cost**, and **Showing x of y**.

What **Sync** copies from a schedule item: name, start date, status, location, cast, props, notes. The length in days is the item's hours divided by 8, rounded up, at least 1. Statuses map as follows: In Progress stays In Progress, Complete stays Complete, Cancelled stays Cancelled, Postponed becomes On Hold, and Planned and Scheduled both become Not Started.

**Sync** goes one way and only when you click it. If you drag a synced shooting bar, the schedule does not change, and the next **Sync** puts the bar back on the schedule's date. Deleting a schedule item does not delete its task; delete the bar yourself.

**What it saves:** the tasks of the production plan. The schedule is never changed from this tab.

> **For agents:** `get_gantt` (Assistant tool, Free plan) reads every task with its id, dates, status, completion and dependencies, and reports dependency problems the screen itself never shows. `remove_gantt_task` (Assistant tool, Creator plan; `task` by name or id) deletes a task after approval, and tasks that depended on it lose that dependency. No tool runs **Sync** or duplicates a task; a person must do those in the app. Over MCP, `project_list` with `kind: "gantt_task"` lists every task with its id, name, dates, status and category, and `project_get` returns one in full. `project_put` with `kind: "gantt_task"` and the task's `id` moves or resizes a bar by writing `start_date` and `duration_days` (or `end_date`), and `project_delete` removes a task; both act at once, with no approval and no plan check. `project_delete` leaves the task's id in the `depends_on` lists of other tasks: rewrite those lists too.

## Add or edit a plan task

A task is one job in the plan: what it is, when it starts, how long it takes, what must finish first, and who and what it needs.

**Where:** **Production › Gantt › Add Task** opens the sheet **New Task**. Double-click a task, or right-click it and choose **Edit Task**, for the same sheet titled **Edit Task**.

1. In **TASK INFO**, type **Task Name** and a **DESCRIPTION**, and pick a **CATEGORY**. Turn on **Milestone (zero duration)** for a date marker with no length.
2. In **SCHEDULE**, set **START DATE**, **Duration (days)**, **STATUS**, **Priority (1-5)** and **Completion %**.
3. In **DEPENDENCIES**, under **Depends on (finish-to-start):**, tick the tasks that must finish before this one starts.
4. In **RESOURCES**, click chips under **CAST**, **CREW**, **CHARACTERS**, **PROPS**, **EQUIPMENT** and **LOCATIONS**. The chips come from the project's own lists.
5. In **CUSTOM TAGS**, type tags separated by commas, or click a tag already in use.
6. In **BUDGET**, type **ESTIMATED COST** and **ACTUAL COST**.
7. Type **NOTES**, then click **Save**. It needs a task name.

| Option | Values |
|---|---|
| **CATEGORY** | Shooting, Pre-Production, Post-Production, Props, Wardrobe, Locations, Cast/Talent, Crew, Equipment, VFX, Sound, Custom |
| **STATUS** | Not Started, In Progress, Complete, On Hold, Cancelled |
| **Priority (1-5)** | 1 to 5; a number outside the range is pulled back into it |
| **Completion %** | 0 to 100; a number outside the range is pulled back into it |

**What it saves:** one task with everything above. A milestone is saved with a length of 0 days.

> **For agents:** `add_gantt_task` (Assistant tool, Creator plan): `name` (must be new), `category` (one of the twelve above), `start_date` (`YYYY-MM-DD`), optional `end_date`, `milestone`, `depends_on` (task names or ids; a cycle is refused). `update_gantt_task`: `task` (name or id; use the id from `get_gantt` when a name is ambiguous) and any of `new_name`, `new_start_date`, `new_end_date`, `new_status`, `new_completion` (0 to 100), `new_depends_on` (replaces the list). `new_status` is stored exactly as given, so use one of the five words above. Both change the project after approval and spend nothing. Neither sets a task's resources, tags, costs, priority, description or notes. Over MCP, `project_put` with `kind: "gantt_task"` writes every field of a task at once, with no approval: `name`, `category` (exactly one of the twelve above), `start_date` and `end_date` (`YYYY-MM-DD`), `duration_days`, `is_milestone`, `status`, `completion_percentage`, `priority`, `depends_on` (task ids), `task_description`, `notes`, `custom_tags`, `estimated_cost`, `actual_cost`, and the resources `assigned_cast_ids`, `assigned_crew_ids`, `assigned_character_names`, `required_prop_ids`, `required_equipment_ids` and `location_names`. A list is replaced whole. It does not check that the name is new or that the dependencies make no cycle.

## See resource bookings in the Resource View

The Resource View turns the chart on its side: one lane for each person or piece of gear, showing the tasks that use them, so that a double booking is visible.

**Where:** **Production › Gantt**, the button at the right end of the toolbar. Its tooltip reads **Show Resource View**, then **Show Gantt Chart** to go back.

1. Assign cast, crew or equipment to tasks in the task sheet.
2. Click the button. Each assigned resource has a lane with its tasks as bars.
3. Look for the red band: it marks dates where two of that resource's tasks overlap.

With nothing assigned the view reads **No resources assigned to tasks**.

**What it saves:** nothing.

> **For agents:** no tool shows the Resource View or reports a double booking. `get_gantt` (Assistant tool) does not return a task's resources. Over MCP, `project_get` with `kind: "gantt_task"` returns a task's `assigned_cast_ids`, `assigned_crew_ids` and `required_equipment_ids` with its dates, so an outside agent can work out the overlaps itself.

## Keep the cast list

The cast list holds each actor, the character they play, how to reach them and what they are paid. Pay entered here feeds [Project payroll and rental costs](#project-payroll-and-rental-costs).

**Where:** **Production › Cast & Crew**, chip **Cast**. The list is the card **CAST MEMBERS**; the selected person is shown in **DETAILS**. The search box at the top right matches actor and character names.

1. Click **Add**. The sheet **Add Cast Member** opens.
2. Type **Actor Name**. Under **CHARACTER**, type the character name or pick one of the project's characters from the suggestions.
3. Pick a **ROLE TYPE** and a **UNION STATUS**.
4. Type **Email** and **Phone** under **CONTACT**.
5. Under **PAYMENT**, choose **Daily Rate** or **One Time** and type the amount.
6. Under **PHOTO**, click **Add** and choose an image. **Change** and **Remove** appear once there is one.
7. Click **Save**. It needs both the actor name and the character name.

To change someone, select them and click **Edit**, or double-click the row. **Delete** removes the selected person at once, with no confirmation, and takes them out of any team.

| Option | Values |
|---|---|
| **ROLE TYPE** | Principal, Supporting, Background, Extra, Stunt Double |
| **UNION STATUS** | SAG-AFTRA, Non-Union, Equity |
| **PAYMENT TYPE** | Daily Rate, One Time |

The **DETAILS** card shows the photo or an initial, "as" the character, contact details, pay, the number of **Scenes** and **Shoot Days**, and a **SCENES & SCHEDULE** list with each date and status. The badges above the list count **Total**, **Principal** and **Supporting**.

Scenes and shoot days are found by name. A schedule item counts for an actor when its cast list contains the actor's name or the character name. The schedule stores the character names from the script's dialogue, so the **Character Name** here must match the script's spelling exactly, or the actor shows 0 scenes and costs nothing in Payroll.

**What it saves:** the cast member. The photo is copied into the project folder under `assets/cast_photos/`.

> **For agents:** `add_cast_member` (Assistant tool, Creator plan): `actor`, `character`, optional `role_type` (one of the five above) and `union_status`. It changes the project after approval and spends nothing. Pay, contact details and the photo can only be entered by a person in the app, and no tool edits or deletes a cast member. `get_people` (Assistant tool, Free plan) reads cast, crew and teams; it never returns pay or contact details. Over MCP, `project_list` and `project_get` with `kind: "cast_member"` return each record as stored, pay and contact details included. `project_put` with that `kind` creates or changes a cast member at once, with no approval and no plan check: `actor_name`, `character_name` (the script's spelling), `role_type`, `union_status`, `payment_type`, `daily_rate` or `one_time_payment`, `email`, `phone`, and the fields no screen types, such as `notes`. `photo_path` stores a path and copies no file. `project_delete` removes a cast member but does not take them out of a team: rewrite the team's `cast_member_ids`.

## Keep the crew list

The crew list holds each crew member, their role and department, how to reach them and what they are paid.

**Where:** **Production › Cast & Crew**, chip **Crew**. The **DEPARTMENT** chip row filters the list; **CREW MEMBERS** is the list and **DETAILS** shows the selected person. The search box matches name and role.

1. Click **Add**. The sheet **Add Crew Member** opens.
2. Type **Name** and **Role** (for example Gaffer).
3. Pick a **DEPARTMENT** and an **EMPLOYMENT TYPE**.
4. Type **Email** and **Phone**.
5. Under **PAYMENT**, choose **Daily Rate** or **One Time** and type the amount.
6. Add a **PHOTO** if you have one.
7. Click **Save**. It needs a name and a role.

**Edit** and **Delete** work as for cast. Delete has no confirmation.

| Option | Values |
|---|---|
| **DEPARTMENT** | Production, Camera, Lighting, Sound, Art, Wardrobe, Makeup, Stunts, Locations, Post, VFX |
| **EMPLOYMENT TYPE** | Staff, Freelance, Intern, Volunteer |
| **PAYMENT TYPE** | Daily Rate, One Time |

**DETAILS** shows pay, **Kit Fee** when the person has one, **Shoot Days**, **SCENES & SCHEDULE** and **NOTES**. The badges count **Total** and **Departments**. Because a schedule item made in the app never names crew, a crew member's shoot days are counted as every shoot day on the schedule.

**What it saves:** the crew member. The photo is copied into the project folder under `assets/crew_photos/`.

> **For agents:** `add_crew_member` (Assistant tool, Creator plan): `name`, `role`, optional `department`. It changes the project after approval and spends nothing. It cannot set pay, contact details or the photo, and no Assistant tool edits or deletes a crew member. Over MCP, `project_list`, `project_get`, `project_put` and `project_delete` with `kind: "crew_member"` read, create, change and remove crew members at once, with no approval and no plan check: `name`, `role`, `department`, `employment_type`, `payment_type`, `daily_rate` or `one_time_payment`, `kit_fee`, `email`, `phone`, `notes`. `photo_path` stores a path and copies no file.

## Create a team

A team is a named group, such as a second unit or a department, with a type and a lead.

**Where:** **Production › Cast & Crew**, chip **Teams**. Cards **TEAMS** and **TEAM DETAILS**.

1. Click **Add**. The sheet **Add Team** opens.
2. Type **Team Name** and **Description**.
3. Pick a **TEAM TYPE**: Shooting Unit, Department or Special Team.
4. Under **TEAM LEAD**, pick **None** or one crew member.
5. Click **Save**. It needs a name.

**TEAM DETAILS** shows the team's **Cast** and **Crew** counts and its lead. The sheet has no way to add members, so a team made in the app always shows 0 cast and 0 crew.

**What it saves:** the team's name, description, type and lead.

> **For agents:** `project_put` (MCP) with `kind: "team"` creates or changes a team at once, with no approval and no plan check: `name`, `description`, `team_type` (`Shooting Unit`, `Department` or `Special Team`), `team_lead_id` (a crew member's `id`), and the members, which the app's sheet cannot set: `cast_member_ids` and `crew_member_ids` (lists of ids, each replaced whole). `project_list` and `project_get` with `kind: "team"` read teams and `project_delete` removes one. No Assistant tool creates or changes a team; `get_people` (Assistant tool) reads them.

## Find your way around Accounting

Accounting holds the film's money: a budget by category, what has been spent, what has been promised, what people and gear are projected to cost, and exports for an accountant.

**Where:** **Production › Accounting**. A row of chips switches between the sub-tabs.

| Chip | What it is | Button at the right |
|---|---|---|
| **Overview** | One-screen totals and charts | none |
| **Top Sheet** | Budget categories with allocated and spent amounts | **Add Category** |
| **Cost Report** | Per category: this week, to date, committed, forecast | none |
| **Expenses** | The ledger of money spent, with receipts | **Add Expense** |
| **Purchase Orders** | Money promised to suppliers | **New PO** |
| **Payroll** | Projected cast, crew and rental costs | none |
| **Export** | CSV, Xero CSV and Tally XML files | none |

The first time you open Accounting in a project, the app creates 23 standard budget categories, all at 0 (listed under [Set the budget on the Top Sheet](#set-the-budget-on-the-top-sheet)).

Four figures that the calculations use cannot be changed in the app: the total budget (0), the currency (US dollars), the contingency rate (10%) and the fringe rate (30%). See [Known limits](#known-limits).

**What it saves:** the budget categories, expenses and purchase orders, in the project. The other sub-tabs are calculated each time and save nothing.

> **For agents:** `get_budget_summary` (Assistant tool, Free plan, no parameters) returns the currency, total budget, total spent, remaining, and each category with its account code, group, allocated and spent amounts. Until a person has opened **Production › Accounting** once in that project, there is no budget: `get_budget_summary` returns none, and the tools that change the budget refuse with "no budget is set up for this project". That first visit creates the budget and its 23 categories. Over MCP the budget is the project's `project_budget` field: `project_get` with `kind: "project"` returns it with the project's other fields, and `project_put` with `kind: "project"` and `value: {"project_budget": {…}}` changes it at once, with no approval and no plan check. Its own keys are merged, so `{"total_budget": 50000}` sets the total and leaves the rest; `currency`, `contingency_percentage` and `fringe_rate` (fractions: 0.10 is 10%) are set the same way. These are the four figures the app cannot change. Its lists `categories`, `expenses` and `purchase_orders` are each replaced whole: read the budget, change the list and send all of it. Writing `project_budget` in a project that has none creates the budget; the app adds its 23 categories only when Accounting is opened on a budget with no categories.

## Check the budget on the Overview

The Overview puts the budget, the spending, the commitments and the forecast on one screen.

**Where:** **Production › Accounting › Overview**. Read-only.

| Figure | How it is worked out |
|---|---|
| **Total Budget** | The project's total budget figure |
| **Total Spent** | The sum of all expenses |
| **Committed** | Purchase orders with the status Approved or Committed |
| **Remaining** | Total Budget minus Total Spent minus Committed; red when negative |
| **Daily Burn** | Total of expenses divided by the number of shoot days (distinct dates on the schedule, at least 1) |
| **Projected** | All allocations, plus Committed, plus projected cast and crew pay with fringes, plus projected equipment rental and prop costs |
| **Variance** | Total Budget minus Projected |
| **Contingency** | The allocations in the BTL and Post groups, times 10% |

Below the figures:

- **BUDGET PROGRESS**: a bar and "% of budget used". Green up to 80%, orange above 80%, red above 100%.
- **SPENDING BY DEPARTMENT**: the ten largest departments by spent plus committed. An expense with no department counts under its category; a purchase order with no department counts under "General".
- **RECENT ACTIVITY**: the three newest purchase orders and the three newest expenses.
- **COST BY SCENE**: estimated and actual cost per scheduled scene.

Three things make this screen read oddly in a project made entirely in the app. **Total Budget** is 0, so **Remaining** and **Variance** are negative and the progress bar stays empty. **COST BY SCENE** has no figures, because no screen enters a cost on a schedule item. And **Projected** counts cast pay twice if you also allocate it in the Cast category.

**What it saves:** nothing.

> **For agents:** `get_budget_summary` (Assistant tool) returns the totals and per-category figures, not the projections on this screen. No tool returns Daily Burn, Projected, Variance or Contingency.

## Set the budget on the Top Sheet

The Top Sheet is the budget summary. Each row is a budget category (an account, with an account code such as 3300 for Camera) showing what was allocated and what has been spent, grouped above and below the line.

**Where:** **Production › Accounting › Top Sheet**. Cards **ABOVE THE LINE**, **BELOW THE LINE — PRODUCTION**, **POST-PRODUCTION**, **OTHER** and **GRAND TOTAL**. Columns: **Account**, **Description**, **Allocated**, **Spent**, **Variance**.

1. Double-click a category row. The sheet **Edit Category** opens.
2. Type the **Allocated Amount**.
3. Click **Save**.

To add a category of your own, click **Add Category**, fill in **Category Name**, **Description**, **Account Code (e.g. 3300)** and **CATEGORY GROUP**, then **Allocated Amount**, and click **Save**. It needs a name.

| Option | Values | Default |
|---|---|---|
| **CATEGORY GROUP** | ATL, BTL, Post, Other | BTL |
| **Allocated Amount** | A number | 0 |
| **Spent Amount** | A number; expenses also add to it and subtract from it | 0 |

The 23 categories created for you:

| Group | Categories (account code and name) |
|---|---|
| ATL | 1100 Story & Rights, 1200 Producers, 1300 Directors, 1400 Cast |
| BTL | 2000 Production Staff, 2200 Set Design, 2300 Set Construction, 2500 Set Operations, 2800 Props, 2900 Wardrobe, 3100 Makeup & Hair, 3200 Lighting, 3300 Camera, 3400 Sound, 3500 Transportation, 3600 Locations |
| Post | 4500 Post Supervision, 4600 Music, 5000 Visual Effects, 5100 Editing & Finishing |
| Other | 6700 Insurance, 6800 General & Admin, 7000 Contingency |

Leave **Spent Amount** alone. Each expense you record adds its amount to its category's spent figure, and deleting the expense subtracts it. If you type over the figure, the Top Sheet no longer agrees with the expense ledger.

A category is one allocated figure; it has no line items under it. Expenses are tied to a category by its name, and renaming a category renames it on its expenses.

**What it saves:** the category (name, description, account code, group, allocated and spent amounts).

> **For agents:** `add_budget_category` (Assistant tool, Creator plan): `name` (must be new), `allocated` (not negative), optional `account_code` and `group` (`ATL`, `BTL`, `Post` or `Other`). `update_budget_category`: `category` (name or account code) and `new_allocated`; it changes the allocation only. Both change the project after approval and spend nothing. No Assistant tool renames or deletes a category or sets the total budget. Over MCP, `project_put` with `kind: "project"` writes the whole `categories` list inside `project_budget` (each entry needs `name`; `allocated`, `spent`, `category_group`, `account_code` and `description` are optional), so an outside agent can add, change, rename or remove a category by sending the list back changed; `total_budget` is a key of the same object (see [Find your way around Accounting](#find-your-way-around-accounting)). A rename made this way does not rename the category on its expenses: change each expense's `category` in the same call.

## Read the Cost Report

The Cost Report is the accountant's weekly view: for each category, what was spent this week and to date, what is committed, and where the category will land.

**Where:** **Production › Accounting › Cost Report**. Read-only, one row per category and a **TOTAL** row.

| Column | Meaning |
|---|---|
| **This Week** | Expenses in this category dated in the last 7 days |
| **To Date** | All expenses in this category |
| **Committed** | Purchase orders that are Approved or Committed and whose account code equals this category's account code, or whose department equals this category's name |
| **Total** | To Date plus Committed |
| **ETC** | Estimate to complete: allocated minus Total, never below 0 |
| **EFC** | Estimated final cost: Total plus ETC |
| **Budget** | The allocated amount |
| **Variance** | Budget minus EFC; negative when the category is over |

With no categories it reads **No cost data — add budget categories and expenses**.

**What it saves:** nothing.

> **For agents:** no tool returns the Cost Report. `get_budget_summary` (Assistant tool) gives allocated and spent per category. Over MCP, `project_get` with `kind: "project"` returns the stored `project_budget`: the categories, every expense with its `date`, `category` and `amount`, and every purchase order with its `status`, `account_code` and `department`. An outside agent can work the other columns out from those by the rules in the table above.

## Record an expense

An expense is money actually spent, booked to one budget category, with a receipt if you have one.

**Where:** **Production › Accounting › Expenses**. Click **Add Expense** at the right of the chip row, or **Add** in the **EXPENSES** card.

1. Click **Add Expense**. The sheet **Add Expense** opens.
2. Under **RECEIPT**, click **Attach Receipt** and choose an image or a PDF (optional). **Analyze** can then fill the form for you: see [Read a receipt with AI](#read-a-receipt-with-ai).
3. Under **CATEGORY**, click the budget category this belongs to.
4. Under **EXPENSE DETAILS**, set **Date** and type **Description**, **Vendor**, **Added By**, **Department** and **Account Code**.
5. Under **AMOUNT & PAYMENT**, type **Amount**, pick **PAYMENT METHOD** and **STATUS**, and tick **Tax Qualifying Expense** if it applies.
6. Click **Save**. It needs a category and a description.

| Option | Values | Default |
|---|---|---|
| **PAYMENT METHOD** | Card, Check, PettyCash, Wire, PO | Card |
| **STATUS** | Pending, Approved, Paid | Pending |
| **Department**, **Account Code** | Free text | The project's expense defaults |

The defaults for **Department** and **Account Code** are set in **Project Settings › Accounting**, card **EXPENSE DEFAULTS** (**Default Department**, **Default Account Code**).

In the list, the chip row filters by department or category; the badges show **Total** (the count) and **Total Amount**. Select an expense to see it in **EXPENSE DETAILS**, with a preview of its **Receipt**. Double-click it, or click **Edit**, to change it. **Delete** removes it at once, with no confirmation.

**Vendor** is free text. There is no vendor list to pick from.

**What it saves:** the expense, and its amount is added to the category's spent figure. The receipt file is copied into the project folder under `assets/receipts/`. If the project has never been saved to a folder, the receipt is not copied and the expense points at the original file.

> **For agents:** `add_expense` (Assistant tool, Creator plan): `description`, `amount` (positive), `category` (category name or account code), optional `date` (`YYYY-MM-DD`), `vendor`, `payment_method`. It is treated as a spending action because it records money in the budget: the person approves it on a card first. It costs nothing in AI charges. An overrun of the category's allocation, or of the total budget when one is set, comes back as a warning. It cannot attach a receipt file, and no Assistant tool edits or deletes an expense. Over MCP, expenses are the `expenses` list inside `project_budget`: read it with `project_get` (`kind: "project"`), add, change or remove an entry (`date`, `category` as a category's name, `amount`, `description`, `vendor`, `payment_method`, `status`), and send the whole list back with `project_put` (`kind: "project"`). It takes effect at once, with no approval card and no overrun warning. The tool does no sums: it does not add the amount to the category's `spent`, so write that figure in the same call. `receipt_path` stores a path and copies no file.

## Read a receipt with AI

**Analyze** reads a picture or PDF of a receipt and fills in the expense: vendor, date, amount, description and the best-fitting category. A receipt with several lines can become several expenses.

**Where:** **Production › Accounting › Expenses › Add Expense**, card **RECEIPT**, button **Analyze** (sparkles icon). It appears once a receipt is attached.

1. Click **Attach Receipt** and choose the file (an image, PNG, JPEG or PDF).
2. Click **Analyze**. For a PDF, only the first page is read.
3. If the receipt has one item, the form is filled and **Receipt analyzed successfully** appears. Check every field, then **Save**.
4. If it has several, the alert **Multiple Items Detected** offers three choices.

| Choice | Result |
|---|---|
| **Create N Expenses** | One expense per line is saved at once, all sharing the receipt file, and the sheet closes |
| **Single Expense** | The amounts are added up and the descriptions joined with "; " in the open form |
| **Cancel** | Nothing changes |

The category is matched by name: the AI's suggestion is compared with your category names, and either name containing the other counts as a match. If nothing matches, a single expense keeps the category you had picked, and an item in a batch goes to the first category in the budget. Check the category before saving.

**What it saves:** nothing until you save the form, except **Create N Expenses**, which saves the expenses immediately.

**Cost and plan:** this is an online AI request and needs the AI server; if the server cannot be reached it stops with "Could not reach the AI server. Check your connection in Settings." It uses the service chosen for text in the AI settings (see `09-ai-services.md`) and is billed as a text request. The app shows no price per receipt; its rate card for text is $0.30 per million input tokens and $2.50 per million output tokens (read 27 December 2026). It cannot run on this Mac: with the text service set to **On this Mac**, the receipt picture is not passed to the local model, so the result is not based on your receipt. There is no plan check beyond the Creator plan the whole section needs.

> **For agents:** no tool does this; a person must click **Analyze** in the expense sheet. The description of `add_expense` (Assistant tool) speaks of reading a receipt photo the person attaches, but the chat has no way to attach a file: the only picture the Assistant receives is that of the item selected in the app. Ask the person for the vendor, date and amount and pass them to `add_expense`. No MCP tool reads a receipt.

## Track purchase orders

A purchase order (PO) records money promised to a supplier before the bill arrives, and moves it from draft through approval to paid.

**Where:** **Production › Accounting › Purchase Orders**. Status chips **All**, **Draft**, **Approved**, **Committed**, **Paid**, **Cancelled** filter the list; **PURCHASE ORDERS** is the list and **PO DETAILS** shows the selected one.

1. Click **New PO**. The sheet **New Purchase Order** opens. **PO NUMBER** is assigned for you ("PO-001", then one more than the highest) and cannot be edited.
2. Under **ATTACHMENTS**, click **Attach Files** to add any files, several at once (optional).
3. Pick a **STATUS**.
4. Under **PO DETAILS**, type **Vendor**, **Description**, **Approved By**, **Department** and **Account Code**.
5. Under **AMOUNT & NOTES**, type **Amount** and **Notes**.
6. Click **Save**. It needs a vendor and an amount above 0.

Move a PO forward with the buttons in **PO DETAILS**:

| Current status | Buttons | Effect |
|---|---|---|
| Draft | **Approve**, **Cancel** | Approve sets Approved and records today as the approval date |
| Approved | **Commit**, **Mark Paid**, **Cancel** | Commit sets Committed |
| Committed | **Mark Paid**, **Cancel** | Mark Paid sets Paid and records today as the paid date |
| Paid, Cancelled | none | |

Rules that decide where a PO's money shows up:

- Only Approved and Committed POs count as **Committed** on the Overview and the Cost Report.
- A PO reaches a Cost Report row only when its **Account Code** equals a category's account code, or its **Department** equals a category's name.
- Marking a PO Paid does not create an expense. Add the expense yourself, or the money leaves Committed and appears nowhere.
- Changing **STATUS** in the edit sheet does not record an approval or paid date; only the buttons do.

Double-click a PO, or click **Edit**, to change it. **Delete** has no confirmation. The badges show **Total POs** and **Total Amount**.

**What it saves:** the purchase order. Attachments are copied into the project folder under `assets/po_attachments/`.

> **For agents:** no Assistant tool does this. Over MCP, purchase orders are the `purchase_orders` list inside `project_budget`: read it with `project_get` (`kind: "project"`), add or change an entry (`po_number`, `vendor`, `description`, `amount`, `status`, `department`, `account_code`), and send the whole list back with `project_put` (`kind: "project"`), which acts at once and with no approval. The tool assigns no PO number and records no dates: write `po_number` yourself, and `date_approved` or `date_paid` when you set `status` to `Approved` or `Paid`. `attachments` stores paths and copies no file.

## Project payroll and rental costs

Payroll is an estimate of what cast, crew and rented gear will cost, worked out from their rates and the schedule. It records no payments.

**Where:** **Production › Accounting › Payroll**. Read-only. Badges **Cast Total**, **Crew Total**, **Equipment**, **Grand Total**; cards **CAST PAYROLL PROJECTION**, **CREW PAYROLL PROJECTION**, **EQUIPMENT RENTAL PROJECTION** and **FRINGE RATE**.

| Row | How the total is worked out |
|---|---|
| Cast, daily rate | Rate times the number of distinct shoot dates whose cast list names the actor or the character |
| Cast, one time | The flat amount |
| Crew, daily rate | Rate plus kit fee, times every shoot day on the schedule (counted as 1 while the schedule is empty) |
| Crew, one time | The flat amount |
| Equipment with a daily rental rate | Rate times allocated days times quantity; for **Full Production**, every shoot day times quantity |
| Fringes | 30% of each cast and crew figure, added on top |

To make the figures right:

1. Give every cast and crew member a rate (see [Keep the cast list](#keep-the-cast-list) and [Keep the crew list](#keep-the-crew-list)).
2. Make each cast member's character name match the script's spelling, so the schedule finds their days. An actor with no matching schedule item shows 0 days and costs nothing.
3. Give rented equipment a **Daily Rate** and an allocation (see [Keep the equipment list](#keep-the-equipment-list)). Rented gear with no allocation shows 0 days.

**What it saves:** nothing.

> **For agents:** no tool returns the payroll projection, and `get_people` (Assistant tool) never returns pay. Over MCP, `project_get` with `kind: "cast_member"` or `"crew_member"` returns `payment_type`, `daily_rate`, `one_time_payment` and `kit_fee`, with `kind: "equipment"` the `rental_daily_rate`, and with `kind: "schedule_item"` the shoot dates and `required_actors`; an outside agent can work the projection out from those by the table above. `project_put` runs no payroll sum when it changes a rate or the schedule.

## Export the accounts

The Export sub-tab writes the books to a file for a spreadsheet or for accounting software, optionally filtered.

**Where:** **Production › Accounting › Export**. **FILTERS** on the left; **FILTERED DATA SUMMARY** and **EXPORT FORMATS** on the right. These exports are not in the **Export** menu.

1. Set any filters you need. **Reset All Filters** appears once one is active.
2. Check **FILTERED DATA SUMMARY** for what will be written.
3. In **EXPORT FORMATS**, click the export button (arrow icon) at the right of a format row.
4. Choose where to save. A banner reads "Exported successfully to" and the file name for 4 seconds.

| Filter | Values |
|---|---|
| **DATE RANGE** | All Time, This Week, This Month, This Quarter, Custom (with **From** and **To**) |
| **DEPARTMENT** | The departments in use |
| **CATEGORY GROUP** | ATL, BTL, Post, Other |
| **EXPENSE STATUS** | Pending, Approved, Paid |
| **PO STATUS** | Draft, Approved, Committed, Paid, Cancelled |
| **PAYMENT METHOD** | Card, Check, PettyCash, Wire, PO |
| **AMOUNT RANGE** | **Min**, **Max** |

| Format | Suggested file name | Contents |
|---|---|---|
| **CSV / Excel** | `production_accounting_export.csv` | One file in five sections: budget summary, expenses, purchase orders, payroll, cost report |
| **Xero CSV** | `production_xero_import.csv` | One invoice line per expense, numbered DC-EXP-0001 upward; the contact is the vendor, or "Production" when empty; the account code is the expense's, or 400 when empty; tax type Tax Exempt |
| **Tally XML** | `production_tally_import.xml` | One payment voucher per expense, numbered DC-PAY-0001 upward, with a ledger entry named after the category and a balancing Cash entry |

Things to know before you send a file on:

- **CSV / Excel** is a plain `.csv` text file, not an `.xlsx` workbook.
- Its payroll section does not match the Payroll sub-tab: it charges every daily-rate person for every shoot day and leaves fringes out.
- Payroll rows ignore every filter. **CATEGORY GROUP** filters categories, expenses and the cost report, not purchase orders.
- Xero and Tally files contain expenses only.
- A cell that starts with `=`, `+`, `-` or `@` is written with a leading apostrophe, so a spreadsheet does not run it as a formula.

**What it saves:** a file where you choose. Nothing in the project changes.

> **For agents:** no tool does this; a person must export from the app. No MCP tool or Assistant tool writes any production document.

## Keep the equipment list

The equipment list is the gear you own or rent: how many units, their condition, and the shoot days each item is booked for.

**Where:** **Production › Equipment**. The **EQUIPMENT LIBRARY** card is the list, with badges **Items**, **Units**, **Allocated** and **Daily Rental**. The selected item is shown in **EQUIPMENT DETAILS**, **PRODUCTION ALLOCATION** and **USAGE SUMMARY**.

To add an item:

1. Click **Add Equipment**. The sheet **Add Equipment** opens.
2. Under **BASIC INFORMATION**, type **Name**, **Manufacturer**, **Model**, **Description** and **Serial Number**.
3. Pick a **CATEGORY** and a **CONDITION**.
4. Under **QUANTITY**, set **Owned** and **Available** with the steppers.
5. Under **RENTAL**, choose **Rental** or **Not Rental**. For a rental, type **Rental Company**, **Daily Rate** and **Weekly Rate**.
6. Under **STORAGE & RESPONSIBILITY**, type **Storage Location** and **Responsible Person**.
7. Type **NOTES** and click **Save**. It needs a name.

To book an item to shoot days:

1. Select the item in the list.
2. In **PRODUCTION ALLOCATION**, click **Full Production** (every shoot day) or **Specific Days**.
3. Set **Quantity Allocated** with the stepper, from 1 up to the number owned.
4. For **Specific Days**, pick a date under **ALLOCATED DATES** and click **Add Date**; repeat for each day.
5. Click **Clear** to remove the allocation.

| Option | Values |
|---|---|
| **CATEGORY** | Camera, Lighting, Sound, Grip, Electric, Post, Other |
| **CONDITION** | Excellent, Good, Fair, Needs Repair |
| **Owned** | 0 to 100 |
| **Available** | 0 up to the number owned |
| Allocation | **Full Production**, **Specific Days**, or none |

The chips above the list filter by allocation (**All**, **Full Production**, **Specific Days**, **Unallocated**) and by category. **Edit** and **Delete** are in **EQUIPMENT DETAILS**; double-clicking an item also edits it. Deleting an item deletes its allocation, with no confirmation.

Allocation is by date, not by scene. Equipment booked here does not appear on schedule items, so the schedule's **Equipment** badge and its equipment conflict check do not see it. The **Weekly Rate** is stored, but every projection uses the **Daily Rate**.

**What it saves:** the item, and its allocation (mode, dates, quantity).

> **For agents:** `add_equipment_item` (Assistant tool, Creator plan): `name` (must be new), `category`, optional `quantity` (at least 1) and `rental` (true or false). It changes the project after approval and spends nothing. `get_equipment` (Assistant tool, Free plan) reads the list with quantities, condition, rental status and allocations. No Assistant tool sets rates, condition or an allocation, or edits or deletes an item. Over MCP, `project_put` with `kind: "equipment"` creates or changes an item at once, with no approval and no plan check (`name`, `category`, `quantity_owned`, `quantity_available`, `condition`, `is_rental`, `rental_company`, `rental_daily_rate`), and with `kind: "equipment_allocation"` books it: `equipment_item_id` (the item's `id`), `allocation_mode` (exactly `full_production` or `specific_days`), `allocated_dates` (`YYYY-MM-DD`, for specific days) and `quantity_allocated`. `project_list` with either `kind` gives the ids (an item with its name and category, an allocation with its id only) and `project_get` the rest. `project_delete` removes an item or an allocation; deleting an item this way leaves its allocation in the project, so delete that too.

## Export a stripboard and a planned cut

Three items in the **Export** menu produce files a production office or an editor can use. They are built from the script and the shot list, not from the Schedule tab.

**Where:** menu bar **Export**.

| Menu item | File | Contents |
|---|---|---|
| **Export Stripboard CSV...** | "(project name) - stripboard.csv" | One row per scene in story order: Strip, Sequence, Scene, Set / Location, INT/EXT, Time of Day, Characters, Shots, Est. Minutes, Synopsis |
| **Export Shot List EDL...** | "(project name) - planned cut.edl" | One event per shot in story order, starting at 01:00:00:00, at 24 frames per second |
| **Export Final Cut Pro XML...** | "(project name) - planned cut.fcpxml" | A timeline of title placeholders, one per shot, with its length and description |
| **Export All...** | A folder | The three files above plus the screenplay as Fountain, FDX, PDF and HTML |

1. Choose the menu item.
2. Choose where to save.

In the stripboard, **Characters** are the characters who speak in the scene, **Shots** is the number of planned shots, **Est. Minutes** is the sum of the shots' lengths (a shot with no known length counts as 4 seconds), and **Synopsis** is the scene description. **INT/EXT** and **Time of Day** are read from the scene's location text when it is written as a scene heading, for example "INT. KITCHEN - DAY"; otherwise they are left blank. The file has no dates, call times or day breaks.

The EDL and the Final Cut Pro XML hold placeholders with lengths, not media. The shot list itself is covered in `05-shots-and-storyboard.md`, and the screenplay exports in `02-writing.md`.

**What it saves:** a file where you choose. Nothing in the project changes.

**Cost and plan:** all four need the **Creator** plan; on the Free plan a "coming soon" sheet appears. They are free to run and work offline.

> **For agents:** no tool does this; a person must use the Export menu. The MCP server exports a movie and sound lists only (see `11-agents-and-mcp.md`).

## What Production takes from the script

Production reads from the script and the story design so that you do not retype them. Keeping these right in the script keeps Production right.

| From the script or story design | Goes to |
|---|---|
| Scene name, sequence name, the scene's shots | The schedule item, when you pick the scene from the project |
| Characters with dialogue in the scene | The schedule item's **CAST** |
| The scene's prop list | The schedule item's **PROPS** |
| The scene's location, or the sequence's | The schedule item's **LOCATION** |
| The project's characters | Suggestions for a cast member's character name; **CHARACTERS** chips on a plan task |
| The project's props, locations, cast, crew and equipment | Resource chips on a plan task |
| The scene's location text written as a heading | **INT/EXT** and **Time of Day** in the Stripboard CSV only |

One thing goes the other way: saving a schedule item writes its status onto the scene.

The schedule reads these when you pick the scene. If you later add a speaking character or a prop to the scene, the item keeps the old lists. To refresh it, open the schedule item, click the scene again in the picker and save. This also resets the location and the length estimate, so check both.

Not used by Production: a scene's own time-of-day and weather fields, its costume assignments, and any count of pages. The app has no page counts in eighths.

> **For agents:** the Assistant tools that write the script (`add_scene`, `add_dialogue`, `add_prop`, `update_scene_fields` and others, see `10-assistant.md`) do not update schedule items that already exist. Pass the cast to `update_schedule_item` with `new_cast` when the scene's speakers change. The same holds over MCP: `project_put` on a scene or its lines changes no schedule item, so write the item's `required_actors` and `required_props` (`kind: "schedule_item"`) yourself.

## Ask the Assistant to do production work

The in-app Assistant can read every production list and can add to most of them. It is the only place the app reports schedule conflicts and plan dependency problems.

**Where:** double-tap Shift, or ⌘⇧Space, with the project open. Ask in plain words, for example "schedule the kitchen scene for 14 March, morning" or "what did we spend on Camera".

1. Type the request.
2. Reading happens at once and the answer appears in the chat.
3. For a change, the Assistant shows a card, **PROPOSED CHANGES**, with each change, its old and new values and any warning (a new schedule conflict, a budget overrun).
4. Apply the ticked changes, or click **Decline**. Nothing changes until you apply.

| Tool | What it does | Plan |
|---|---|---|
| `get_schedule`, `get_schedule_conflicts` | Read the schedule; run the conflict check | Free |
| `get_gantt` | Read the production plan and its dependency problems | Free |
| `get_budget_summary` | Read budget totals and categories | Free |
| `get_people`, `get_equipment` | Read cast, crew and teams; read the equipment list | Free |
| `schedule_scene`, `update_schedule_item`, `remove_schedule_item` | Add, change or remove a schedule item | Creator |
| `add_gantt_task`, `update_gantt_task`, `remove_gantt_task` | Add, change or remove a plan task | Creator |
| `add_budget_category`, `update_budget_category` | Add a category; change an allocation | Creator |
| `add_expense` | Record an expense | Creator |
| `add_cast_member`, `add_crew_member`, `add_equipment_item` | Add a person or an item | Creator |

What the Assistant cannot do in Production: edit or delete a cast member, crew member, equipment item, expense or budget category; create a team or a purchase order; set pay, contact details, rates or allocations; run **Sync** on the Gantt tab; or export anything.

The reading tools work on the Free plan, although the Production section itself is locked there.

**What it saves:** only the changes you apply on the card. The app keeps a copy of the project before applying, and **Undo assistant changes** puts it back in one step, for the most recent card only.

**Cost and plan:** the tools themselves cost nothing. The chat is an online AI request and is counted as Assistant use (see `10-assistant.md`). With the chat set to the model on this Mac, the Assistant can talk but cannot use any tool.

> **For agents:** all of the tools in this table are Assistant tools, called directly by the model inside the in-app chat. An outside agent over MCP runs one with `assistant_run` (no approval card, no plan check; `assistant_tools` lists them); it also reads and writes the same data with `project_list`, `project_get`, `project_put` and `project_delete`, which need no approval and check no plan (see the block under [Open the Production section](#open-the-production-section)). The Assistant's reading tools run at once; every other tool is proposed and applied only after the person approves the card. Scenes, categories and tasks are addressed by exact name; a wrong name is refused with the list of known names. Full parameters are in `10-assistant.md`.

## What the web portal shows

When the project syncs, the desktop app sends a read-only production summary for the web portal's Production tab: the schedule (scene, date, slot, hours, cast and props), the plan tasks, the cast with their shoot-day counts, the crew, the teams, the budget (currency, totals, categories with group and account code, spend by department) and the equipment (quantities, rental rate, allocation). When all of those are empty, nothing is sent and the portal hides the tab.

Nothing can be entered on the portal: production data is typed in the desktop app, and the portal's copy is refreshed only when the desktop syncs.

> **For agents:** no tool does this; syncing is started by a person in the app.

## Known limits

**Documents the app does not make**

- There are no call sheets, although the welcome screens mention them.
- There is no schedule PDF or CSV, no one-line schedule, no day-out-of-days report, no budget PDF, no breakdown sheet, no cast or crew contact list and no equipment list export. The only production files are the three accounting exports and the Stripboard CSV.
- There is no stripboard screen and no script-breakdown screen. The Stripboard CSV is built from the script, with no dates.
- There are no page counts in eighths.

**Built but not in this version**

- A Vendors sub-tab in Accounting, with a vendor directory and Autodetect from a pasted link, and a display of set frames photographed on the iPad for takes that have no footage, are built but not in this version. Here a vendor is a text box on an expense and on a purchase order.

**Schedule**

- **Optimize** does nothing when clicked. The texts "use AI Optimize to auto-schedule", "AI can auto-schedule based on these constraints" and "AI will use these requirements to optimize scheduling and detect conflicts" describe a feature that does not exist. Nothing in the app schedules scenes for you.
- Conflicts are never shown on the Schedule tab. Only the Assistant reports them.
- A schedule item has no field for crew or equipment, so the **Crew** and **Equipment** badges stay at 0 and the crew and equipment conflict checks have nothing to compare.
- The cast on a schedule item is the scene's speaking characters only, and it cannot be edited in the sheet.
- "HIGH PRIORITY" never appears on an item made in the app: there is no priority field. The same is true of address, weather, backup plan, special requirements, cost and completion; they exist in the project file only.
- The filter chips affect the Week view only.
- In the Week view the day names are fixed as Mon to Sun, while the dates under them start on your Mac's first day of the week. On a Mac whose week starts on Sunday, the names are one day off. Trust the date numbers.
- The scene's status is found by sequence name and scene name. Two scenes with the same name in one sequence cannot be told apart.
- The schedule writes its own six status words onto the scene, which are not the scene status words used elsewhere in the app (Planning, Scheduled, Ready, Shooting, Shot, Complete).
- A shoot date is always set. An item cannot be saved without one.

**Gantt**

- **Sync** is one-way and manual. It overwrites a dragged shooting bar and never removes the bar of a deleted schedule item.
- A synced shooting task carries the schedule's character names, where a task made by hand is linked to people in the cast list. A synced task therefore appears in no actor's lane in the Resource View and has no cast chip ticked in the task sheet. If you tick the chips yourself, the next **Sync** replaces them with the names again.
- The Gantt tab does not warn about broken dependencies or double-booked resources, apart from the red band in the Resource View. Ask the Assistant for dependency problems.
- A task cannot have sub-tasks or costumes.
- **Est. Cost** on the status line is always shown with a dollar sign.

**Cast, crew and teams**

- A team cannot be given members in the app.
- Many details have no field: for cast, address, emergency contact, agent, overtime rate, measurements, wardrobe sizes, contract status and notes; for crew, kit fee, overtime, start and end dates, skills, certifications, contract and tax-form status and notes. **NOTES** and **Kit Fee** are displayed when the project file has them, but cannot be typed.
- Crew cannot be assigned to shoot days, so every crew member is counted on every shoot day.
- Deleting a person, a team, a schedule item, an expense, a purchase order, a plan task or an equipment item has no confirmation and no undo inside Production.

**Accounting**

- The total budget cannot be set in the app. **Total Budget** in **Project Settings › Accounting** is a separate text note that Accounting does not read. A project made in the app therefore has a total budget of 0.
- The currency (US dollars), the contingency rate (10%) and the fringe rate (30%) cannot be changed in the app.
- A budget category cannot be deleted in the app.
- A category's **Spent Amount** can be typed over, which breaks its link with the expenses. The Overview's progress bar uses the categories' spent figures while **Total Spent** uses the expenses, so the two can disagree.
- **COST BY SCENE** and the prop costs inside **Projected** depend on figures no screen can enter.
- An expense cannot be linked to a purchase order, scene, shot, location or equipment item. "PO" under **PAYMENT METHOD** is only a label.
- A paid purchase order does not become an expense.
- The Cost Report identifies rows by account code. Two categories with the same account code, or with none, may not display correctly; give each category its own account code.
- An AI Usage sub-tab (a tally of AI spending and a cost estimator) exists in the app but no chip opens it. AI usage is shown elsewhere: see `09-ai-services.md`.
- No AI estimates a budget. The only AI in Production is **Analyze** on a receipt, which needs the AI server and cannot run on this Mac.

**Equipment**

- Equipment is booked to dates, not scenes, and is unknown to the schedule.
- The weekly rate is never used in a calculation.
- **Responsible Person** is free text, not a link to a crew member. There are no fields for specifications, purchase date or maintenance dates.

**Agents and plans**

- An outside agent over MCP reads and writes the production data (schedule items, plan tasks, cast, crew, teams, equipment, allocations and the budget) with the project tools, and runs the Assistant's production tools, the conflict check among them, with `assistant_run` (no approval card, no plan check). Nothing else in this chapter is open to it: no tool runs **Sync**, the payroll projection or **Analyze**, and none exports a production file. The Assistant's tools are listed in [Ask the Assistant to do production work](#ask-the-assistant-to-do-production-work).
- The project tools check no plan. An outside agent can read and change production items in a project whose Production section is locked in the app.
- `project_put` does only what it is given: it copies nothing from a scene into a schedule item, adds no expense to its category's spent figure, assigns no PO number and warns of no conflict or overrun.
- `project_list` shows a schedule item without its date and an equipment allocation with its id only; `project_get` returns every field.
- The Assistant's budget tools refuse until a person has opened Accounting once in the project.
- `schedule_scene` does not fill in cast, props, shots or location from the scene, and does not accept the Evening slot.
- When you are not signed in, the app treats you as on the Free plan and Production is locked.

## See also

- `02-writing.md`: scenes, dialogue, props and locations, which the schedule reads; the screenplay exports.
- `04-story-design.md`: characters, locations and props that appear as chips and suggestions here.
- `05-shots-and-storyboard.md`: the shot list, and logging and rating takes on the day, which is done there and not in Production.
- `09-ai-services.md`: choosing the text service that **Analyze** uses, and where AI usage and costs are shown.
- `10-assistant.md`: the Assistant, its approval card and the full parameters of the tools named here.
- `11-agents-and-mcp.md`: what an outside agent can and cannot do.
- `12-project-file.md`: how the schedule, plan, people, budget and equipment are stored, including the fields no screen edits.
- `13-making-a-film.md`: where scheduling and budgeting fit in the whole process.
