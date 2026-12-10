# Briefing for an AI that writes CSV files for the Tracker

Give this whole file to the AI (or paste it into the skill's instructions). It describes what the Tracker can import, which columns it understands, and how to write a file that comes in cleanly the first time.

---

## What the Tracker is

A delivery-tracking tool. Everything belongs to a **workspace** (a programme or project). Inside a workspace there are:

- **Items**: the plan. Each is a **milestone** (one date, a diamond), a **top level milestone** (a milestone under change control), a **task** (start and end date, a bar) or a **summary** (a bar grouping the items under it; its dates and RAG are worked out from them). Items sit in **streams** (workstreams), optionally in a **sub-stream**, and can depend on one another.
- **RAID register**: risks, issues and dependencies.
- **Meetings**, with their minutes, and the **actions** taken from them.

There are three importers, one per area: **Items → Import…**, **RAID → Import…** and **Meetings → Import…**. Each takes one CSV (meetings can take a meetings file and an actions file together). The user picks the workspace in the app; the file never says which workspace it's for.

## How every importer behaves

These hold for all three, so you don't need to be precise about formatting:

- **Format**: comma, semicolon or tab separated; UTF-8 (preferred) or Excel's Windows encoding. One header row. Quote any cell containing a comma, quote or line break, and double any quote inside it (`"He said ""yes"""`). Line breaks inside a quoted cell are fine and are kept.
- **Headings are matched loosely**: case, spaces and punctuation are ignored (`Due Date`, `due_date` and `DUEDATE` are the same), and many synonyms are understood (listed below). The user sees the matching and can change it before importing, but use the **preferred heading** in the tables below and nothing needs changing.
- **Dates** can be almost any format. **Write them as `YYYY-MM-DD`** (e.g. `2026-03-31`): it's never ambiguous.
- **A preview** shows every row as Add, Update, No change or Skip, with a note on anything it couldn't read. Nothing is saved until the user clicks Import, and an import can be undone.
- **Re-importing updates rather than duplicates**, as long as rows keep the same matching key (described per importer). So it's safe to generate a corrected file and import it again.
- **Blank cells don't wipe anything** on an existing record (with the exceptions noted). Leave a column out entirely if you have nothing for it.
- Don't include database columns such as `id` or `workspace_id` unless told to: `workspace_id` is ignored anyway.

---

## 1. Items (the plan) — Items → Import…

One row per milestone, task or summary.

| Preferred heading | What it holds | Also recognised as |
|---|---|---|
| `Ref` | Your own short reference, unique in the workspace, e.g. `1`, `1.2`, `4.10`. **The key for updating on re-import, and how other rows link to this one.** | Reference, WBS, No, Number, Key, Outline number |
| `Title` | Name of the item. Required. | Name, Task name, Milestone, Activity, Deliverable |
| `Type` | `milestone`, `top`, `task` or `summary` (see below) | Kind, Item type |
| `Description` | Free text, line breaks allowed | Details, Notes, Comments |
| `Stream` | Workstream name. A stream that doesn't exist yet is created. A new item with no stream goes into "General". | Workstream, Team, Area, Category, Theme, Project |
| `Sub-stream` | Free text; each distinct value becomes a group within the stream | Sub-workstream, Subcategory |
| `Owner` | Person's name | Assigned to, Assignee, Responsible, Lead, Resource names |
| `Start` | Start date (tasks) | Start date, Planned start, Begin, From |
| `End` | End date of a task, or **the date of a milestone** | End date, Due, Finish, Deadline, Target date, Milestone date |
| `RAG` | One of the workspace's RAG statuses. Standard set: `Green`, `Amber`, `Red`, `Complete`, `Not Started` (case doesn't matter). An unknown word is kept but shown grey. Leave blank on summaries. | Status, RAG status, Health |
| `Parent` | The **summary** this row sits under: the summary's Ref, or its Title | Parent ref, Summary task, Phase |
| `Outline level` | Alternative to Parent: `1` = top level, `2` = under the nearest level-1 row above it, and so on (as MS Project exports) | Level, Indent, WBS level |
| `Depends on` | Refs of items that must finish before this one (finish-to-start), separated by `;` | Predecessors, Dependencies |
| `Needed by` | The reverse: refs of milestones that depend on this row | Delivers to, Rolls up to |
| `Baseline start`, `Baseline end` | Original planned dates, to measure slippage against | Baseline finish, Baseline date |
| `Key results` | Expected outcomes | KRs, OKRs, Outcomes |
| `Metric measures` | How success is measured | Metrics, KPIs, Success criteria |
| `GitLab URL`, `Use case URL` | Links | Repo, Use case |

**Type rules**

- `milestone`: give only `End` (or the same date in Start and End).
- `top`: a top level milestone. Same as a milestone, but under change control (moving or deleting it asks for confirmation). Use for the handful of key commitments. A `Top level` column with yes/no does the same.
- `task`: give `Start` and `End`; both dates are inclusive, and a one-day task has the same date in both.
- `summary`: a grouping bar. **Give it no dates and no RAG**: they come from the items under it.
- If there's no Type column, a row with a start before its end becomes a task and a row with one date becomes a milestone.
- Some workspaces rename these (e.g. "Work package" for task). The workspace's own words work too, but the four words above always work.

**Structure and links**

- Summaries can nest (a summary under a summary). Milestones can't have anything under them.
- The only parent/child link is a summary. Everything else is a dependency.
- Links name items by **Ref**, and can point to items in the file or already in the workspace. Separate several with `;`. MS Project style `3FS+2d` is accepted in Depends on.
- If you don't want to invent refs, summaries can be named by **Title** in the Parent column (as long as the title is unique), or use Outline level. A row with no dates and nothing under it is skipped.
- Circular dependencies are dropped, with a note in the preview.

**Import mode** (chosen by the user in the dialog): *Add new, update matching refs* (default), *Add all as new*, or *Replace all* (deletes items that aren't in the file). Write files that work with the default: stable refs, one row per item.

**Example**

```csv
Ref,Title,Type,Stream,Sub-stream,Owner,Start,End,RAG,Parent,Depends on,Description
1,Mobilisation,summary,Governance,,Sam Lee,,,,,,
1.1,Kick-off,milestone,Governance,,Sam Lee,,2026-01-12,Green,1,,Team onboarded and plan agreed
1.2,Requirements workshops,task,Business,Discovery,Ana Ruiz,2026-01-13,2026-02-06,Amber,1,1.1,
2,Build,summary,Technology,,,,,,,,
2.1,Build the data pipeline,task,Technology,Data,Raj Patel,2026-02-09,2026-04-17,Not Started,2,1.2,
2.2,Pipeline ready for testing,top,Technology,Data,Raj Patel,,2026-04-17,Not Started,2,2.1,Key commitment to the board
```

---

## 2. RAID register — RAID → Import…

One row per risk, issue or dependency. Built to read SharePoint list exports, so it is forgiving.

| Preferred heading | What it holds | Also recognised as |
|---|---|---|
| `Type` | `Risk`, `Issue` or `Dependency`. (Assumptions, actions and decisions are skipped.) If absent, a ref like `R12` / `I3` / `D7` tells it, or the user picks one kind for the whole file. | RAID type, Category, Kind |
| `Ref` | `R1`, `I1`, `D1`… **The key for updating on re-import.** With no ref, a bare `ID` column of numbers becomes R12/I12/D12; with neither, rows match on type + title. | Reference, Risk ID, Issue ID, Dependency ID |
| `Title` | Short headline. Required. | Name, Subject, Summary, Risk, Issue |
| `Description` | Full text. Several columns can be mapped here; each is kept under its heading. | Details, Background, Cause, Effect |
| `Stream` | Workstream name; created if new | Workstream, Team, Area |
| `Owner` | Person's name | Risk owner, Assigned to, Responsible |
| `Status` | See values below | State, Stage, Progress |
| `Likelihood` | Risks: `Low`, `Medium`, `High` (scores 1–3 / 1–5 / 1–10, percentages, Rare…Almost certain also read) | Probability |
| `Impact` | Risks and issues: `Low`, `Medium`, `High` (Minor…Severe and scores also read) | Severity, Consequence |
| `Due date` | Target resolution / needed-by date | Target date, Deadline, Need by date |
| `Date raised` | When it was logged | Raised, Created, Date identified |
| `Response` | Risks: mitigation. Issues: resolution plan. Dependencies: agreement / next action. | Mitigation, Resolution, Action plan, Next steps, Contingency |
| `Other party` | Dependencies: who it's on | Dependent on, Supplier, Provider, Third party |
| `Dependency type` | `External`, `Vendor`, `Resource`, `Technology`, `Governance`, `Operational` | Direction |
| `Priority` | Dependencies: `Critical`, `Major`, `Medium`, `Minor` (P1, Urgent etc. also read) | Criticality |
| `RAG` | Dependencies: Green / Amber / Red etc. | RAG status |
| `Impact if delayed` | Dependencies | Impact if blocked |
| `Fallback` | Dependencies: mitigation if it doesn't arrive | Workaround, Dependency mitigation |
| `Accountable people` | Dependencies | Escalate to |
| `Reporting level` | `Workstream` or `Program` | Governance level |
| `Linked to` | Items (by ref, "ref title" or title) or existing streams (by name), separated by `;` or new lines. Added to existing links, never removed. Links to things not in the workspace are left off, with a note. | Related milestones, Linked items, Affected milestones |
| `Comments` | Status updates. One cell can hold several, each starting with a date, e.g. `2026-10-14 (Jane Doe): Supplier confirmed new date` on its own line. Updates already there aren't added twice. | Updates, Notes, Latest update, Commentary |

**Status values** (standard lists; the usual synonyms like Active, Mitigating, Resolved, Delivered are mapped automatically):

- Risks and issues: `Open`, `In progress`, `Closed`
- Dependencies: `Not started`, `At risk`, `Blocked`, `Complete`

One file can mix all three kinds with a Type column.

**Example**

```csv
Type,Ref,Title,Stream,Owner,Status,Likelihood,Impact,Due date,Response,Other party,Priority,Linked to,Comments
Risk,R1,Supplier may miss data extract deadline,Technology,Tom Reed,Open,High,Medium,2026-10-15,Weekly check-ins; fallback extract script prepared,,,2.1,"2026-10-01 (Tom Reed): Supplier flagged staffing gap"
Issue,I1,Test environment unavailable,Technology,Ana Ruiz,In progress,,High,2026-10-20,Second environment being provisioned,,,,
Dependency,D1,Legacy team to provide test data,Technology,Helen Carter,Blocked,,,2026-10-30,Escalated to programme board,Legacy platform team,Major,2.1;2.2,
```

---

## 3. Meetings and actions — Meetings → Import…

Two kinds of file. The importer guesses which from the file name and headings (name them e.g. `meetings.csv` and `actions.csv`). Both can be imported together: meetings first, then actions.

### Meetings file

| Preferred heading | What it holds | Also recognised as |
|---|---|---|
| `Date` | Meeting date | Meeting date, Held on |
| `Title` | Meeting title. **Date + Title is the key for updating.** | Meeting, Subject, Topic |
| `Series` | Recurring series name (found, or created) | Meeting type, Forum, Committee, Board |
| `Series cadence` | For a new series, e.g. `Weekly`, `Fortnightly`, `Monthly` | Cadence, Frequency |
| `Attendees` | Names, comma separated | Participants, Present |
| `Link` | Recording or notes URL | Recording, Teams link |
| `Minutes` | The minutes, kept as written. **Markdown and line breaks work** (headings, bullets, bold). | Notes, Summary, Discussion |
| `Actions` | Actions agreed, one per line | Action items, Next steps |

The user can tick "Add the actions found in the minutes": action lines in the minutes become tracked actions (the user reviews them first). Action lines are: bullets under a heading such as `## Actions` or `## Next steps`, any line starting `Action:`, or a checkbox line `- [ ]`. Write them as `- Tom Reed to chase the supplier by 2026-11-06` or `- **Tom Reed**: chase the supplier, due 2026-11-06` so the owner and due date are picked up. Actions already tracked aren't added twice.

### Actions file

| Preferred heading | What it holds | Also recognised as |
|---|---|---|
| `Ref` | `A1`, `A2`… **The key for updating**; without it, rows match on title | Action ID, No |
| `Title` | What's to be done | Action, Action item, Task |
| `Description` | More detail | Details, Notes |
| `Owner` | Person's name | Assigned to, Who |
| `Due date` | Date | Due, By when, Deadline |
| `Status` | `Open` or `Done` (Complete, Closed, Cancelled count as done) | State |
| `Done on` | Date completed; also marks it done | Completed on, Closed date |
| `Meeting` | Title of the meeting it came from | Raised at, Source |
| `Meeting date` | Date of that meeting (with Meeting, pins down which one) | Date raised |
| `Linked to` | Items by ref or title, or existing streams by name, `;` separated (not RAID entries) | Related items |

**Example (meetings.csv)**

```csv
Date,Title,Series,Attendees,Minutes
2026-11-03,Weekly stand-up,Weekly stand-up,"Sam Lee, Ana Ruiz, Raj Patel","## Progress
- Pipeline build on track
- Test environment still down

## Actions
- Tom Reed to chase the supplier by 2026-11-06"
```

**Example (actions.csv)**

```csv
Ref,Title,Owner,Due date,Status,Meeting,Meeting date,Linked to
A1,Chase supplier for revised extract date,Tom Reed,2026-11-06,Open,Weekly stand-up,2026-11-03,2.1
A2,Book board slot for escalation,Helen Carter,2026-11-10,Open,Weekly stand-up,2026-11-03,2.2
```

---

## Checklist before handing a file over

1. One file per importer (items / RAID / meetings / actions). Never mix them.
2. Use the preferred headings above.
3. Dates as `YYYY-MM-DD`.
4. Every row has a stable, unique **Ref** (items: `1`, `1.1`…; RAID: `R1`, `I1`, `D1`…; actions: `A1`…), so a corrected file can be re-imported to update rather than duplicate.
5. Items: summaries have no dates or RAG; milestones have one date (End); tasks have Start and End.
6. Links (Parent, Depends on, Needed by, Linked to) use refs, separated by `;`, and only point at refs that exist in the file or the workspace.
7. RAG and status words from the lists above.
8. Quote cells that contain commas or line breaks; use UTF-8.
9. Leave out columns you have no data for, rather than filling them with placeholders like `N/A` or `TBC` (these would be imported as text, or as unreadable dates).
10. Tell the user which importer each file is for.

## Things the importers can't do

- Choose the workspace: the user imports into whichever one is open.
- Read Excel workbooks (.xlsx): save as CSV.
- Create workspaces, change RAG option lists, or set up change freezes or reports.
- Remove links on the RAID register or actions (links are only ever added).
- Set a summary's dates or RAG directly (they come from the items under it).
