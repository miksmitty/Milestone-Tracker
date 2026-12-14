# Tracker

A simple, zero-dependency tracker for one or more workspaces: define milestones and tasks in a CSV-backed editor, view them on a visually rich Gantt-style timeline, and collect periodic status reports.

## Run

```bash
node server.js
```

Then open http://localhost:3100 (set `PORT=xxxx` to use another port).

No `npm install` needed — plain Node (18+) and vanilla JS.

Always open the app through `node server.js`: it serves both the page and the CSV data, so opening `index.html` as a file or from another web server won't load anything. It works behind a proxy that serves it under a path (e.g. `https://host/proxy/3100/`), and reads CSVs re-saved by Excel (semicolon separated, Windows encoding or with a byte order mark); they are written back as UTF-8 CSV. If data doesn't load, the app shows why and can't be edited until it does (so a half-loaded page never saves over your files); the server's console says more. After updating the app, restart `node server.js` so it knows about any new data files.

**Date log:** every change to an item's dates is added to `date-changes.csv` (see **Date log** below).

**Item changes:** every change to an item, whatever the field, is added to `item-changes.csv` by the server, one row per field changed (an added or deleted item is one row), with who made it. The bottom right of the Gantt shows the latest one: when, which item (click it to go to it on the chart) and what changed; hover it for the 15 before it. **Clear history** empties a workspace's part of it, as it does the date log.

**Backups:** the first time each CSV is saved on a given day, the server copies the day's starting version to `backups/` (e.g. `backups/reports.2026-09-29.csv`), keeping the newest 30 per file. To undo a bad day, copy one back over the CSV and reload.

**Data folder:** the CSVs, the date log, `backups/`, `ids.json` and `attachments/` live next to `server.js` unless `DATA_DIR` names another folder (e.g. `DATA_DIR=/home/data node server.js`). It's created if it doesn't exist; a file that isn't there yet starts empty.

## Working together

Any number of people can have the app open and make changes at the same time:

- **Changes show up for everyone within moments.** The server tells every open page when a file changes (over `/api/events`), whether through the app or by editing a CSV on disk, and each page merges the change into what it's showing without a reload. If a proxy holds that connection back, each page also checks every 20 seconds and whenever its tab comes back into view.
- **Nobody's save overwrites anybody else's.** Every file has a version. A save says which version it was made from, and if someone else has saved since, the server sends the file back instead of writing it. The page then merges the two record by record and field by field and saves again. Two people editing different items, or different fields of the same item, both keep their changes.
- **When two people change the same field,** the first save is kept. The second person sees **Someone else changed the same things**, listing what clashed (theirs and yours), with **Use mine** to put their own change back. The same goes for something deleted by one person while another was changing it (**Put it back**) or the other way round (**Delete it**). Items that only moved because something they depend on moved aren't listed, since putting the change back moves them again.
- **Forms save only what you changed in them.** If someone else changes an item while you have its edit dialog open, saving the dialog keeps their changes to the fields you didn't touch. The same applies to reports, the report panel, workspace settings, RAG options and weekly updates.
- **Undo takes back only your change.** Anything changed since, by you or anyone else, is left as it is.
- **New records get their ids from the server** (`/api/ids`), so two people adding at the same moment can't both take the same number. The last id given out per file is kept in `ids.json`.

Run **one** copy of the server: two would each keep their own date log counter and only tell their own pages about saves.

## Deploying to Azure

The app runs on Azure App Service as it is: plain Node 18+, nothing to install.

1. Create a **Linux** App Service with a Node 18 or later runtime. Set the startup command to `node server.js`. App Service sets `PORT` itself.
2. Under **Configuration → Application settings**, set `DATA_DIR` to `/home/data`. `/home` is kept across restarts and redeployments; the app's own folder is replaced on each deploy (and is read-only when run from a package).
3. Keep the instance count at **1** (scale up, not out). Turn on **Always On** so the server isn't stopped when it's idle.
4. Deploy the repository (zip deploy, GitHub Actions or local Git). To start with existing data, copy the whole data folder into `/home/data` once: the CSVs (with `date-changes.csv` and `item-changes.csv`), `ids.json` (the last id given out for each file, so no id is used twice) and the `attachments/` folder (the files attached to meetings), and `backups/` too if What changed should compare with earlier days. Copy it, e.g. through the Kudu console or the SSH session, then restart. If the history that came with them shouldn't carry over (test changes, or data from before the move), clear it before anyone uses the app: in the SSH session, `cd` to the app and run `DATA_DIR=/home/data node server.js --clear-history all`, then restart. Or, with the app running, use **Workspace settings → Every workspace…** (see **Date log**).
5. `config.json` and the logo are read from the app's own folder, so they travel with the code. On a test instance, add the application setting `APP_ENVIRONMENT` = `Test` so its pages carry a Test band across the top (see **Title, logo and environment**); `APP_VERSION` can carry the build number.

To put it behind a corporate sign-in, turn on App Service **Authentication**. The signed-in user's login ID then arrives on every request (the `X-MS-CLIENT-PRINCIPAL-NAME` header), and `changedBy()` in server.js can return it for the date log.

On a Windows App Service, IIS holds back the event stream, so pages fall back to checking every 20 seconds. Linux is recommended.

## Title, logo and environment

`config.json`, next to `server.js`, sets the name shown at the top of the menu and in the browser tab, an optional logo, and which instance this is:

```json
{
  "title": "Tracker",
  "logo": "logo.png",
  "environment": "Test",
  "ganttView": "milestones"
}
```

- **title**: the app's name (default *Tracker*). Leave it empty (`""`) to show only the logo.
- **logo**: an image file (PNG, JPG, SVG, GIF or WebP), as a path relative to `config.json`, or a web address (`https://…`). It replaces the red diamond at the top of the menu, 28px tall and as wide as its shape needs. Leave it empty for the default mark.

- **environment**: a name for this copy of the app, e.g. *Test* or *UAT*. It shows as a coloured band across the top of every page (with the version), beside the app's name in the menu, and in the browser tab (`Dashboard · PLT — Tracker [Test]`), so a test instance is never mistaken for the live one. Leave it empty on the live instance. **environmentColor** (`#rrggbb`) changes the badge's colour from the default amber.

- **ganttView**: which items the Gantt chart shows when it opens, for workspaces that don't choose for themselves: `all` (the default), `milestones` or `tasks` (`top` shows top level only). Each workspace can choose its own in **Workspace settings → Details → Gantt opens on**, which wins over this. It sets the chart's **Type** filter, which anyone can still change; **Clear** goes back to it. A different Type shows as a filter. Filters set by clicking through from a dashboard figure, a RAG count or a link to an item are dropped when you leave the plan. It isn't kept in the page's address, so reloading goes back to this setting; a **Copy link** link carries it (`type=all` for All).

Since `config.json` travels with the code, an instance can set these itself instead: the `APP_ENVIRONMENT` environment variable overrides `environment` (and `APP_ENVIRONMENT_COLOR` the colour). The app's **version** (from `package.json`, or `APP_VERSION` if the deployment sets one, e.g. a build number or commit) is shown in the band and at the foot of the menu.

Changes show when the page is reloaded; there's no need to restart the server. If the file is missing, the defaults are used.

## Workspaces

Everything belongs to a **workspace**. The left-hand menu is in three groups: **Find…**; **Portfolio** (every workspace, as a table or as cards); the **Workspace** group, with a workspace switcher (and a ⚙ for **Workspace settings**) and the current workspace's **Dashboard**, **Plan** (the Gantt chart), **Items**, **Reports** (with a count of reports due), **RAID** (risks, issues and dependencies), **Meetings** (minutes, and the actions taken from them, with a count of actions open) and **Streams**; and **History**, with **What changed** and **Date log**. A **?** beside each page's title opens a short note on what the page is for. Every page's toolbar follows the same pattern: what to look at on the left (a switch, search, filters, a count), what to do on the right (the page's main action, **Import…** and an **Export** menu for CSV, PNG, copying). At the bottom, **Theme** switches between Auto (follows the system), Light and Dark, the **‹** arrow at the foot of the menu collapses it to icons (the workspace's code sits under its RAG dot, and clicking it opens the menu to switch; a dot on Reports means something is due) and the **«** arrow beside it hides the menu altogether (a **Menu** button at the top of the page brings it back); the app remembers the open workspace, view, theme and menu state per browser. A fresh browser opens on the Dashboard.

### Find (⌘K)

**Find…** in the menu, or ⌘K (Ctrl+K on Windows), opens one box to jump anywhere: any item in any workspace (by ref, title, owner or stream), a risk, issue or dependency, a meeting (by title, series, attendees, date or any words in its minutes) or an action, a workspace, or a page. Every word typed has to match; refs and the starts of titles rank first. ↑ ↓ to choose, Enter to open: an item opens on the Gantt chart, scrolled to and picked out.

### Links

The address bar says where you are, so a view can be bookmarked or sent to someone: the workspace, the view and, on the plan, its search and filters (e.g. `#/ws/1/gantt?stream=Delivery&stream=Design&rag=Red,Amber&late=1`, one `stream` per stream; `crit=1` is the critical path filter). **Export → Copy link** on the plan copies it, along with the Type filter, which the address bar leaves out. Addresses from before the pages were renamed (`#/overview`, `#/ws/1/editor`) still work. Adding `&item=12` opens the chart on item 12.

### Undo

Deleting (items, reports, weekly updates, a whole workspace), importing, bulk edits, dragging on the chart, quick updates, one-click RAG changes and setting a baseline all happen straight away, and the message at the foot of the window offers **Undo**; so does ⌘/Ctrl+Z when you're not typing in a box. Undo puts back what that change altered and saves it; anything changed since, by you or someone else, is kept. Closing a form with unsaved changes still asks first, since those changes aren't saved anywhere yet.

**Portfolio → Cards** shows a card per workspace: its RAG, code, program number, owner and area lead, trend, timeline, last report, a RAG breakdown of its items, its milestone overview and counts. Click a card to open its dashboard, **Edit** to change it, or **+ New workspace**. A workspace has:

- **Name** (required, unique), **Program number** (optional, unique, e.g. `101`), **Code** (e.g. `PLT`, shown beside the name), **Description**
- **Owner**, **Area lead**, **Overall RAG** and **Trend** (Improving, Stable or Declining)
- **Planned start / end**: optional; if blank, the card shows the span of the workspace's items
- **What does this workspace call things?**: the word for everything (default *Item*), for a single-date item (default *Milestone*) and for one with a date range (default *Task*). For example *Work item*, *Deliverable* and *Task*. The menu, buttons, badges, filters, legend and messages use these words; plurals are worked out automatically

### Dashboard

**Dashboard** answers "how is this workspace doing?" on one page, as of today:

- **At a glance** — the workspace's overall RAG and trend, owner, lead and dates, and its latest weekly update (flagged when there's none for this week); **Weekly update** records one.
- **Progress** — the page's headline number: the share of all task-days that are complete, against the share of the plan's time that has gone (the *today* marker on the bar), and how far ahead of or behind the time it is.
- **Tiles** — milestones closed, items overdue (and late starts), items due within the chosen horizon, reports due this period, open risks and issues (and how many are rated High), open dependencies (blocked / at risk), open meeting actions (and how many are overdue) and the number of date changes in the last 30 days. Each opens the plan, the register, the actions or the reports showing just those things.
- **Where things stand** — a stacked bar per kind of item (top level milestones, milestones, tasks) by RAG. **By stream** — the same per stream, with the stream's latest weekly RAG beside its name.
- **Weekly RAG** — the last 12 weeks of weekly updates as a cell per week for the program and each stream that has them; a cell opens that week's update.
- **Against the baseline** — how far each baselined item's end date has moved from its baseline, later to the right (red) and earlier to the left (blue).
- **Milestones by month** — the milestones by end date, month by month, by where they stand (closed, green, red/amber, not started), with this month highlighted.
- **Open items by owner** — who holds the open items, and how many of theirs are overdue.
- **Coming up** — what's overdue and what falls due within the horizon, soonest first. **Risks, issues & dependencies** — the open ones that matter most, by rating. **Meeting actions** — the open actions, soonest due first. **Latest reports** — the reports written most recently.

The **Coming up** selector (next 14, 30, 60 or 90 days) sets how far ahead the dashboard looks, and is remembered per browser. Every bar, cell and count is a way in: click one to see those items on the plan (with the filters set), the risk in the register, or the report. **Table** on a chart shows its numbers as a table instead, so nothing depends on colour. The charts use the workspace's own RAG colours. **Export → Download PNG** saves the page as an image.

### Portfolio

**Portfolio → Table** lists every workspace in a table, one row per workspace, in program number order (**Cards** shows the same workspaces as cards, above):

- **No.**, **Workspace** (click to open its dashboard; its overall RAG is shown underneath) and **Area lead**
- **Previous weekly RAG** and **Current weekly RAG**: from the two most recent weekly updates, with their week-ending dates. The date turns red when there's no update for this week yet
- **Trend**, shown as an arrow (↑ improving, → stable, ↓ declining; hover for the word), and the **summary of last week's progress** (key points for management) from the latest update
- **Milestones overview**: the program's milestones counted as **Not started**, **Green**, **Red/Amber**, **Closed** and **Total**. Done statuses (named or described as complete) are Closed, statuses that need a get to green plan (Amber and Red as standard) are Red/Amber, the default status is Not started, and anything else counts as Green, so the four add up to the total. A totals row sums every program

Each count in the milestones overview (here, on the stream overview and on the workspace cards) opens the plan showing just those milestones. **Export → Download PNG** saves the table as an image at 2× resolution, titled and dated, in the light colours and without the Weekly update buttons; **Streams** and **What changed** have the same.

**Weekly update** on a row records that workspace's weekly update: the week ending (defaults to this Friday), the weekly RAG, trend, summary (with formatting) and area lead. If the week already has an update it's opened for editing; a new one starts from last week's RAG, and the previous update is shown for reference. The trend is suggested from the change in RAG since last week until you pick one; the trend and area lead are saved to the workspace. **Export → Download CSV** saves the table.

### Streams

**Streams** is the same table for the current workspace, one row per stream in the order the plan lists them: **Stream** (click to show just that stream on the plan), **Area lead**, **Previous / Current weekly RAG**, **Trend**, the **summary** and the **milestones overview** of that stream's milestones, with a totals row that matches the program's. Each stream has its own weekly updates, area lead and trend, recorded with **Weekly update** exactly as for a workspace.

### Streams

A stream is a record of its own, with an id: items, weekly updates and the risks, issues and dependencies point at it, so **renaming a stream keeps everything that belongs to it**. Streams are added by giving an item one (type a new name in the Items table, or choose **+ New stream…** in the edit dialog) or in **Workspace settings → Streams**, which lists the workspace's streams with their area leads and what each holds. There a stream can be renamed, given a lead, added, or removed: one that's in use is removed by moving its items, updates and links to another stream.

Streams live in [streams.csv](streams.csv):

```
id,workspace_id,name,lead,trend
```

Weekly updates live in [updates.csv](updates.csv), one row per program or stream per week (`stream_id` is blank for the program itself):

```
id,workspace_id,stream_id,week_ending,rag,summary,author,created,updated
```

Files from before streams had ids (a `stream` column naming the stream on each item, update and RAID entry) are converted once, when the server starts: every name in use becomes a stream, the rows point at it, and the day's backup of each file is taken first.

### What changed

**What changed** compares the workspace with how it stood at the start of an earlier day: RAG changes (worst first), dates that moved (by how many days, slips first), items added and removed, and reports written or updated since. Click an item to see it on the plan. It defaults to about a week ago. The comparison comes from the daily backups (see **Backups** above), so the days you can pick are the days the items file changed, up to 30 back; on a new install there's nothing to compare with until the next day.

The page ends with a **summary** of the changes. **Copy summary** copies it as text (Markdown) for an email or chat, and **Use in weekly update** starts the program's weekly update with it.

### Date log

Every change to an item's dates is logged: its start and end, and its baseline. **Date log** lists them for the workspace, newest first:

- **When** and **Who**: the time of the save, and who made it. There's no sign-in yet, so **Who** is blank; once the app is behind a login, `changedBy()` in server.js returns the user's login ID and it's recorded with every change (on the server, so a browser can't claim to be someone else)
- **Item**: its ref and title at the time (click to see it on the plan)
- **Change**: from and to, with how many days it moved (a milestone's single date shows as one change)
- **How**: where the change was made (*Quick update panel*, *Dragged on the plan*, *Items table*, *Edit dialog*, *Import*, *Undo*, *Baseline*, …) and the message shown at the time. A label marks changes that weren't made to the item directly: **Knock-on** (it moved because something it depends on moved), **Added**, **Deleted**, **Edited outside the app** and **Logging started** (the dates each item had when the log began)

Search by item, person or note, pick a person (once logins are recorded), and tick **Baseline** or **Starting dates** to include those. **Date log** in an item's quick update panel or edit dialog shows just that item. **Export → Download CSV** saves the changes shown.

The log is kept by the server, not the browser: each time milestones.csv is saved it's compared with the file it replaces, so no way of changing a date can skip the log. Edits made to milestones.csv outside the app (in a spreadsheet, say) are noticed and logged, without a name, the next time the app reads or saves the file, or when the server starts. The log lives in [date-changes.csv](date-changes.csv), one row per date field changed, and is only ever added to. The one exception is **Clear history** (below), which empties one workspace's part of it, or all of it:

```
id,at,by,workspace_id,item_id,ref,title,field,from,to,days,action,via,note
```

#### Starting the history afresh

Deleting items (demo or test data, say) leaves them in the history on purpose: the Date log keeps their changes and deletion, and What changed lists them as removed. To start the history again, use **Workspace settings → Start the history afresh**:

- **Clear this workspace…** (it asks first) is for after deleting demo or test data. Other workspaces keep their history.
- **Every workspace…** (type CLEAR to confirm) is for after moving the data to a new platform, when everything in the log came from before the move. The same can be done with the app stopped: `node server.js --clear-history all`, or `--clear-history <workspace id>` for one workspace. It clears, prints what it did and exits.

Either way, nothing stale is left behind. The log loses the workspace's rows, and also any row for one of its items that carries another workspace or none, as rows from an older copy of the data can. Clearing every workspace empties it. It then starts again from the items' dates now (*Logging started*, via *History cleared*). In every daily copy in `backups/`, the workspace's items, reports and updates are replaced with today's, so What changed shows no change before today; a copy from before workspaces, which can't say whose rows are whose, is replaced with today's file outright. The server's memory of the items' dates is rebuilt from the cleared log, so the next save isn't compared with anything that was cleared. Pages other people have open drop what they'd loaded and show the cleared history straight away. The files as they were are kept in `backups/cleared-<date and time>/`, so a clear made by mistake can be put back by hand (stop the server, copy them back, start it). Log ids carry on from where they were, so none is reused.

### Risks, issues & dependencies

**RAID** is the workspace's register of **risks** (what might happen), **issues** (what has happened) and **dependencies** (what the plan needs from another team, supplier or project, or what they need from it). Every entry has a ref (R1, I1, D1… numbered per type, editable), title, description, owner, status, due and raised dates, a response (a risk's *mitigation*, an issue's *resolution plan*, a dependency's *agreement / next action*) and status updates. Beyond that:

- **Risks**: likelihood and impact; status *Open*, *In progress* or *Closed* by default
- **Issues**: impact; status *Open*, *In progress* or *Closed* by default
- **Dependencies**: stream, RAG (one of the workspace's RAG options), priority, dependency type, the other party, the **accountable people**, the **impact if it's delayed or blocked** and its **mitigation**; status *Not started*, *At risk*, *Blocked* or *Complete* by default

Every list the register offers is set per workspace in **Workspace settings → Register**: each kind's **statuses** (the last in the list is the one that closes an entry; *Blocked* and *At risk* are what the dashboard counts), the **likelihood and impact levels** (lowest first; by default *Low, Medium, High*), and a dependency's **priorities** (highest first, which is how they sort and colour; by default *Critical, Major, Medium, Minor*) and **types** (by default *External, Vendor, Resource, Technology, Governance, Operational*). Renaming a value there renames it on the workspace's entries; removing one leaves it on any entry that has it. Each list has a **Reset** to the standard one

**Status updates** work like a SharePoint "append changes" field: type an update and save, and it's added with the date and time, under the box, newest first. Updates are never edited or removed, only added to (deleting an entry removes its updates, and Undo brings them back). Each update is signed on the server with the login ID once the app is behind a sign-in (`changedBy()` in server.js), so a browser can't sign as someone else.

Each entry can be **linked to any number of items and whole streams** of its workspace, and an item or stream can have any number of entries linked to it. Pick them from **Linked to** in the entry's dialog (streams first, then each stream's items); click a link in the register to see it on the Gantt chart.

- **Rating**: a risk's is likelihood × impact, with the top third of the scale *High* and the bottom third *Low* (with the standard three levels, 6–9 is *High*, 3–4 *Medium*, 1–2 *Low*); an issue's is its impact, a dependency's its priority. The register lists blocked and at-risk entries first and closed or complete ones last, then highest rated and soonest due. A due date in red has passed while the entry is still open
- Filter by type, by status (*Not closed* by default) or by searching any text, including status updates and what an entry is linked to. The columns work as on Items: **▾** on a heading sorts by it or filters it to the values ticked (owner, rating, status, what it's linked to…), **Clear filters** shows everything again, drag a heading to move the column or its edge to resize it (double-click to fit), right-click for autofit. Showing **Dependencies** alone switches to their own columns: type, stream, owner, accountable people, priority, RAG, status and the latest update, with the impact if delayed under the title; each set keeps its own column order. **Export → Download CSV** saves the entries shown, with all their updates
- **Became an issue**, in a risk's dialog, is for a risk that has happened: the risk is closed with a status update naming the issue it became, and a new issue is raised with the risk's title, description, owner, impact, due date and links. The issue's first status update says which risk it came from, how it was rated and what the mitigation was, and the issue opens so its resolution plan can be written. Undo puts both back. (Changing an entry's **Type** instead converts it in place, keeping its ref and updates)
- **RAID** in an item's edit dialog opens the register showing just what's linked to that item (with the number open), and **+ Add** there links the new entry to it. An item's hover card on the plan says what's open against it
- The menu shows how many entries are open in the workspace, and **Find (⌘K)** searches them too
- A link to an item or stream that's since been deleted is kept and shown struck through; a renamed stream keeps its links

Entries live in [raid.csv](raid.csv), created when the first is added. `stream_id` is a dependency's own stream; `links` holds `item:<id>` and `stream:<id>` references, `;`-separated:

```
id,workspace_id,kind,ref,title,description,stream_id,owner,status,rag,priority,dep_type,likelihood,impact,due,party,response,impact_if,mitigation,accountable,reporting_level,escalation,links,raised,created,updated
```

`impact_if`, `mitigation` and `accountable` are a dependency's; `escalation` (Input for Management Escalation) is `Yes` or `No`; files without them still load. Status updates live in [raid-notes.csv](raid-notes.csv), one row per update (`raid_id` is the entry's `id`):

```
id,workspace_id,raid_id,at,by,text
```

A workspace's own register lists are kept in workspaces.csv (`risk_statuses`, `issue_statuses`, `dep_statuses`, `raid_levels`, `dep_priorities`, `dep_types`, `;`-separated; blank means the standard lists). Optional fields and features a workspace doesn't use are listed in `hidden` (`gitlab_url`, `use_case_url`, `key_results`, `metric_measures`, `reports`, `;`-separated): an optional field is hidden from Items, the edit dialog and the Gantt chart, and `reports` hides the Reports tab and every Provide report button. Nothing is deleted, so links and reports already entered come back when switched on again.

### Meetings

**Meetings** keeps the minutes of a workspace's regular meetings and tracks the actions agreed at them. Meetings and their series belong to the workspace. A meeting has a title, date, the **series** it's one of (or it's a one-off), attendees, an optional link to the recording or original notes, and its **minutes**, pasted in as they were written — by an LLM or a person. Minutes are stored as Markdown and shown formatted (headings, lists, bold, tables), so what an LLM produced reads as it was meant to.

- A **series** is a meeting that happens regularly — a weekly stand-up, a monthly steering group. **Series…** on the Minutes tab lists the workspace's series with how often each meets, how many meetings are recorded and what's next, and is where one is set up (**+ New series**, or **+ New series…** in a meeting's Series list): a name, how often (*Weekly*, *Fortnightly*, *Monthly*, or no fixed cadence), the date of its **first meeting** — the others are counted from it: the same weekday each week or fortnight, the same day each month (a 31st falls on the month's last day) — the usual attendees and notes. The dialog shows the dates that follow as you set it. Recording a meeting against a series fills in its name, attendees and date: the meeting due minutes if one has come round without any, otherwise the next to come. When a series' latest meeting has no minutes, the top of the list says so with a **Record minutes** button, and the series list says *Minutes due*. Deleting a series keeps its meetings as one-offs; Undo brings it back

- **Minutes** lists the meetings newest first, grouped by month, each with its series, attendees and a count of open actions; the selected one is read in a pane beside the list (↑ ↓ move through them; drag the divider to resize). The **search box reads everything**: title, series, attendees, the minutes themselves and their actions, with a snippet in the list and the matches marked in the pane. A **series** filter shows one kind of meeting. On a phone the list sits above the pane.
- **Extract actions** reads the minutes for action lines: every bullet or numbered line and every table row in a section headed *Actions*, *Action items*, *Action points*, *Next steps*, *Follow-ups* or *To do* (a bold line or one ending in a colon heads a section too), plus any line anywhere that starts *Action:* or with a checkbox (`- [ ]`, `- [x]` for one already done). From each it works out the **owner** (`**Jane**: do X`, `Jane to do X`, `do X — Jane`, `do X (Jane)`, `Owner: Jane`, `@jane`, a bullet that is just a name with the actions indented under it, or an *Owner* column) and the **due date** (`by Friday`, `due 10 Nov`, `by 14/11`, `2026-11-20`, `end of month`, `next week`, `tomorrow`, a *Due* column; day names and plain words are read from the meeting's date, and a day and month without a year is the next time that date comes round). The lines are put up for **review** first — tick the ones to add, put right anything misread, add a line it missed — and nothing is tracked until **Add**. A line that's already tracked in the workspace (the same wording, from this or an earlier meeting) is unticked and says which action it is, so minutes that carry actions forward don't add them twice. Saving a meeting with new minutes opens the review straight away when it finds anything; the pane says when there are lines not yet tracked.
- **Actions** lists every action in the workspace, open ones first and soonest due at the top: ref (A1, A2…), title (with its description under it), owner, due date (red once it's passed), the meeting it came from (click it to read the minutes), its status with a box to tick it off, and when it was done. The columns work as on Items: **▾** on a heading sorts or filters it to the values ticked (the **Open / Done / All actions** switch in the toolbar is the Status column's filter, starting at *Open*; **Clear filters** shows everything), drag a heading to move the column or its edge to resize it (double-click to fit), right-click for autofit. The search box reads every column too. Click an action to edit it: title, description, owner, due date, status, which meeting it belongs to, and the items or streams it concerns, as the register's entries are linked. **+ Add action** records one that didn't come from minutes. Done actions keep the date they were ticked off.
- The actions from a meeting are also listed under its minutes, where they can be ticked off, and the dashboard's **Open actions** tile and **Meeting actions** card show what's open and overdue; the menu's count turns red when an action is overdue. **Export → Download CSV** saves the meetings or the actions shown; **Export → Download all meetings & actions** saves every meeting and every action of the workspace, whatever the filters, as two files that **Import…** reads back with each action on the meeting it came from (see **Importing**). Deleting a meeting keeps its actions, marked as from a deleted meeting; Undo brings it back. **Import…** brings in meetings or actions from a CSV or pasted cells (see **Importing**).
- **Bulk changes**: tick meetings in the Minutes list, or actions in the Actions table (the box in the heading ticks every one shown; shift-click ticks a range), and a bar offers to change them all at once. For meetings: their **series**, **attendees**, **move the date** by a number of days, or tick off **their open actions**; **Delete selected** deletes them, keeping their actions unless **with their actions** is ticked. For actions: **status**, **owner**, **due date**, **move the due date** by a number of days, or the **meeting** they belong to; **Delete selected** deletes them. Only rows on screen stay ticked, so a change never reaches something filtered out of view, and each change can be undone.

Series live in [meeting-series.csv](meeting-series.csv), meetings in [meetings.csv](meetings.csv) and actions in [meeting-actions.csv](meeting-actions.csv), each created when the first is added:

```
id,workspace_id,name,cadence,start,attendees,notes,created,updated
id,workspace_id,title,date,series_id,attendees,link,minutes,created,updated
id,workspace_id,meeting_id,ref,text,description,owner,due,status,links,done_at,created,updated
```

A series' `cadence` is *Weekly*, *Fortnightly* or *Monthly* (blank for none) and `start` the date of its first meeting. A meeting's `series_id` is blank for a one-off; a file from before series were records, with a `series` column naming one, still loads: each name becomes a series of the workspace. `minutes` is Markdown (line breaks and all, quoted as CSV allows). An action's `text` is its title and `description` the detail (Markdown line breaks kept; a file without the column still loads). Its `meeting_id` is blank for one added by hand, `status` is *Open* or *Done* (`done_at` records when), and `links` holds `item:<id>` and `stream:<id>` references, `;`-separated, as in raid.csv.

### RAG options

**Workspace settings → RAG options** sets the RAG statuses a workspace uses. Every workspace starts with the standard five: Green (on track), Amber (at risk), Red (off track), Complete and Not Started, with Amber and Red needing a get to green plan and new items starting at Not Started. For each status you can set:

- **Colour**: used for the plan's shapes and bars, the RAG buttons, pills and the workspace cards
- **Name** and **Meaning**: shown in the **Gantt key** as “Name — meaning”
- **Get to green plan**: reports at this status must include one
- **Default**: the status new items start at
- **Not tracked**: for items you don't want chased. At such a status an item is never flagged overdue or late to start, has no report due, needs no get to green plan and is left out of the RAG overview counts. Name the status whatever you like

Reorder statuses with ↑ ↓, or Alt+↑ / Alt+↓ while typing in a row (the order is used in the key, the RAG buttons and when sorting by RAG), **+ Add status**, remove one with ✕, or **Reset to the standard RAG**. Renaming a status renames it on every item, report, weekly update and dependency in the workspace. Removing a status that's in use asks which status to move them to. A key preview shows the result before you save, and the workspace's own RAG is chosen from the same list.

RAG options are stored in [statuses.csv](statuses.csv), created the first time a workspace changes them. Workspaces without rows there use the standard five:

```
workspace_id,position,name,color,description,get_to_green,is_default,not_tracked
```

Deleting a workspace also deletes its items, reports, weekly updates, register entries, streams and comments: **Delete workspace** first asks, listing what goes with it, and the message afterwards offers **Undo**. There must always be at least one workspace.

Workspaces live in [workspaces.csv](workspaces.csv):

```
id,number,name,code,description,owner,lead,start,end,rag,trend,item_term,milestone_term,task_term,created,updated
```

Items and reports carry a `workspace_id`. Ids stay unique across all workspaces, and dependencies and summaries only link items in the same workspace. Files from before workspaces existed still load, as do the earlier `programs.csv`, `program_id`, `manager` and `sponsor` names: rows without a `workspace_id` join the first workspace (reports follow their item), and if `workspaces.csv` is missing one is created.

## Data

On screen every date reads dd/Mmm/yyyy (e.g. 05/Jan/2026), whatever the browser's language. Date boxes take a typed date (5 jan 2026, 05/01/2026 day first, or 2026-01-05) or a pick from the calendar icon. In the files, dates are yyyy-mm-dd.

Items live in [milestones.csv](milestones.csv) with columns:

```
id,workspace_id,ref,title,type,description,stream_id,substream,owner,start,end,rag,parent,depends_on,baseline_start,baseline_end,gitlab_url,use_case_url,key_results,metric_measures,summary_id,twin_id
```

- **workspace_id**: the workspace the item belongs to (`id` in workspaces.csv)

- **id**: the **primary key** — a positive integer assigned automatically, unique, never changed and never reused. `summary_id` and `depends_on` reference ids, so they map directly onto a foreign key / join table when the data moves to a database
- **ref**: your own human-facing reference, e.g. `4.1`, `5.6` (shown on the chart; duplicates are flagged; "Sort by ref" orders 4.2 before 4.10)
- **type**: `summary` (a bar over the items under it; see **Summaries**), `top` (a top level milestone: one date, under change control — anything that would move, delete or retype it asks for confirmation first — drawn as a diamond in a ring), `milestone` (one date, drawn as a diamond) or `task` (a start and end date, drawn as a bar). Change the type to give a milestone a date range, or to collapse a task to its end date. Files without a type column still load: a start before the end makes a task, otherwise a milestone. Older files with a `top_level` column (yes/no) and a `shape` column still load: top level milestones become `top`, and shape is ignored
- **start / end**: `YYYY-MM-DD`. A milestone's start and end are always the same, and **changing either one moves the milestone**. A task's dates are inclusive, so its bar runs to the end of its end date, and a one-day task can start and end on the same day
- **rag**: one of the workspace's RAG options (by default `Green` | `Amber` | `Red` | `Complete` | `Not Started`). Matching ignores case; a status that isn't in the list is kept and shown in grey. Files with the older `status` column still load
- **stream_id**: the item's stream (`id` in streams.csv; see **Streams**). An older file or backup with a `stream` column naming the stream still loads, matched by name. **Export → Download CSV** writes the stream's name, as Import expects
- **substream**: free text — each distinct value becomes a nested sub-stream within the stream
- **twin_id**: id of the milestone in another workspace that this milestone is a twin of, its **master** (see **Twins**). Milestones only; files without the column still load
- **summary_id**: id of the summary this item is under, its **Parent** (see **Summaries**). The only parent/child link: everything else is a dependency. Files without the column still load
- Older files with a `parent` ("rolls up to") column still load: each task that rolled up to a milestone becomes a dependency of that milestone on it, and the column is dropped at the next save
- **depends_on**: `;`-separated ids this item depends on (finish-to-start). A task that moves pushes the tasks after it along. A milestone never moves by itself: when something it depends on would end after it, you're asked whether to **move it** to fit or **keep its date and flag the clash** (shown in red on the plan and in the Items grid until it's resolved). This is how a milestone is tied to the tasks that deliver it
- **baseline_start / baseline_end**: the dates recorded by **View → Baseline → Set from current dates** on the plan, to measure slippage against (blank until a baseline is set). Files without these columns still load

Changing an item's end date in the **Items** screen shifts everything downstream of it by the same number of days; anything that would then start before a predecessor finishes is pushed later. Circular dependencies are rejected. The old `name,date,rag` CSV format still loads.

RAG and dates change far more often than anything else, so they are the quickest to update:

- **Plan**: right-click an empty spot to add a milestone or task there, in that stream and sub-stream, on the day under the pointer (a task starts a week long; on the stream names the date is today). Drag an item to move it, or drag either end of a task's bar to change its start or end (see **Plan** below). Or click (or right-click) an item to open the quick update panel, which opens beside it. Change its RAG, switch it between milestone and task, or change its dates, then **Save** (or Enter) — nothing changes until you do, and **Cancel** / Esc throws the changes away. Switching the type back and forth keeps both dates, and moving a milestone's date keeps the task's length if you switch back. Clicking away with unsaved changes gives the panel a nudge instead of losing them. The panel says how many dependent items will move. From there you can also write a *New report…*, see its *Reports* and *Date log*, or *Edit details…* for everything else.
- **Items → Quick update** (the default view): ref, title, type, owner, RAG and dates, all editable. The current RAG shows as a pill and the others as dots (hover for the name): click one to set it, or edit any cell. An end date in red means the item is overdue. Switch to **All fields** for streams, links and so on.
- The quick update panel on the chart also has a **Type** switch.

### Backup and restore

**Workspace settings → Details → Backup and restore** covers everything the app stores, for every workspace, in one `.json` file:

- every data CSV (workspaces, RAG options, items, reports, weekly updates, streams, the register and its notes, meetings, their actions, notes and attachment records, report comments, change freezes)
- the Date log (`date-changes.csv`), the item change log (`item-changes.csv`) and `ids.json`
- the attached files in `attachments/`
- the daily copies and cleared-history archives in `backups/` (so **What changed** still works after a restore)
- `config.json`, and the logo file it names

Text files are stored as text, so the backup can be read or searched; other files (most attachments) as base64.

**Download backup** saves it. **Restore…** takes one back (type RESTORE to confirm): every data file goes back to how it was, and data files that didn't exist when the backup was made are removed. Attachments and `backups/` only gain files, so nothing there is lost. Before restoring, the data as it is is saved to `backups/before-restore-<when>.json`, which can itself be restored to undo. The restore waits for any save under way and holds the rest until it's done, and every open page reloads to show the restored data. Restoring a backup from before streams were recorded by id converts it, as at start-up.

Without the app running (stop it before restoring):

```
node server.js --backup [file]
node server.js --restore <file>
```

### Summaries

A summary groups items under one bar, like a summary task in MS Project: a virtual overarching task whose dates and RAG come from what's under it. It's the only parent/child structure: **Show hierarchy** on the Items tab shows the outline, each item indented under its summary. In **Items**, tick the items and choose **Group under new summary…** on the selection bar: name it, and a summary is made over them (inside their own summary, if they shared one), with **Show hierarchy** turned on so they show indented beneath it. **⇥ Indent** puts each selected item under the one above it at its level in the outline, which becomes a summary if it's a task (as in MS Project; a milestone can't have items under it). **⇤ Outdent** moves the selected items up a level. The **Parent** column, the edit dialog and **Set → Parent** on the selection bar move an item under any summary; **＋** on a summary's row adds a new item under it. Changing a summary's type to anything else moves its items up a level. A summary's RAG can't be set by hand; changing its dates moves everything under it. **Download CSV** writes **parent** as the summary's ref, and **Import** reads a **Parent** column the same way.

### Importing

Generating files with an AI assistant? Give it [docs/AI-CSV-IMPORT-GUIDE.md](docs/AI-CSV-IMPORT-GUIDE.md): a self-contained briefing on every importer's columns, accepted values and examples.

**Items → Import…** brings a list of milestones and tasks into the current workspace, from a CSV file (comma, semicolon or tab separated; UTF-8 or Excel's Windows encoding) or from cells copied out of Excel or Sheets and pasted in. Excel workbooks can't be read directly: save as CSV, or copy and paste.

- **Columns** are matched to fields by their headings (e.g. *WBS* → Ref, *Task Name* → Title, *Finish* / *Due* → End date, *Status* → RAG, *Assigned To* → Owner, *Workstream* → Stream, *Predecessors* → Depends on), and each can be changed or left out. `workspace_id` is ignored: everything goes into the workspace you're in
- **Dates** can be written almost any way: `2026-03-31`, `31/03/2026`, `3/31/2026`, `31.03.26`, `31-Mar-26`, `31 March 2026`, `March 31, 2026`, `Tue 31st March 2026`, `20260331`, Excel date numbers, with or without a time. Whether `03/04/2026` is 3 April or 4 March is detected from the file (any day over 12 gives it away), otherwise it follows the browser's locale; you can override it. Each date column shows how its examples will be read
- **Type**: a type column (*milestone* / *task* / *summary*, the workspace's own words, or yes/no from a *Milestone?* column), otherwise a start before the end makes a task and a single date a milestone
- **What to do**: *Add new, update matching refs* (the default), *Add all as new*, or *Replace all*, which also deletes items that aren't in the file (their reports are kept). Blank cells leave an existing item's value alone; a filled *depends on* cell replaces its dependencies
- **Links** (parent, depends on, needed by) name items by their **ref** (e.g. a parent of `4` puts the row under the summary with ref 4, whether it's in the file or already in the workspace). A **Needed by** column (or an older download's **rolls_up_to**) names a milestone that depends on the row, separated by `;` `,` or spaces; MS Project style `3FS+2d` works too. Links that would make a circular dependency are left out
- **Summaries in a generated file** need no ref or id. A **Parent** cell can name the summary by its **title** (when that title is used once in the file, or by one summary in the workspace), or an **Outline level** column (1, 2, 3…, as MS Project exports it) puts each row under the nearest row above it one level up. A summary row needs no dates: its dates and RAG come from the items under it. A row with no date and nothing under it is skipped
- A **preview** shows every row as Add, Update, No change or Skip, with notes on anything it couldn't read (an unreadable date, a RAG the workspace doesn't use, an unknown link, a repeated ref). Nothing changes until you click **Import**

A file from **Export → Download CSV** imports straight back in, matched on ref (or id, as its links are ids), so you can edit a workspace's items in a spreadsheet and bring them back.

**RAID → Import…** does the same for the register, and is built for a **SharePoint list exported to CSV** (or pasted cells, or the register's own Download CSV):

- **Columns** are matched by heading: *Title*, *Risk owner* / *Assigned To*, *Probability* / *Likelihood*, *Impact* / *Severity*, *Mitigation*, *Target date*, *Date raised* (or SharePoint's *Created*), *Workstream*, *Dependent on*, *Related milestones*, *Comments* and so on; SharePoint's internal names (`Risk_x0020_Owner`) work too. SharePoint's own columns (*Item Type*, *Path*, *Created By*, *Modified By*…) are left out. Several columns can go into the description, the response (e.g. *Mitigation* and *Contingency*), the links or the status updates; each is kept under its heading. A dependency's *Impact if delayed*, *Mitigation* and *Accountable people* columns go to its own fields. A title row above the headings is passed over
- **Type**: a *Type* / *RAID type* column (*Risk*, *Issue*, *Dependency*; assumptions, actions and decisions are skipped), else a ref like `R-12` or `DEP3`, else the choice in the dialog (guessed from the file name, e.g. *Issues.csv*)
- **Ref**: a ref column, or else SharePoint's *ID* with the type's letter (ID 12 → R12, I12, D12). Rows update the entry with the same ref (or, with no ref, the same type and title), so importing a later export of the same list updates the register rather than adding everything again. **Replace those kinds** also deletes entries of the kinds in the file that aren't in it
- **Values**: rich text loses its formatting, lookups and people lose SharePoint's ids (`12;#Jane Doe` → *Jane Doe*). Likelihood and impact read *Low/Medium/High*, scores (1–3, 1–5 or 1–10, judged from the largest in the file), *Rare … Almost certain*, *Minor … Severe* or percentages. Statuses read the usual words (*Active*, *Mitigating* → In progress; *Resolved*, *Retired*, *Realised* → Closed; *Delivered* → Complete; *Delayed* → At risk); one that can't be placed is kept as written, with a note. Priorities read *P1*, *(1) High*, *Urgent* and so on against the workspace's list. Dates are read as for items, and a date that reads neither way doesn't upset the detection
- **Status updates**: a comments or updates column becomes status updates. A cell can hold several, each starting with a date (and who wrote it: `Jane Doe (10/14/2026 3:15 PM): …`, `[02/10/2026] …`, or Download CSV's `21 Oct 2026, 14:05 (Jane Doe): …`); otherwise it's one update dated by *Modified*. An update already on the entry isn't added again
- **Links** name items by ref, "ref title" or title, or a stream by name, separated by `;`, `,` or new lines; they're added to an entry's links, never removed. A risk or issue's stream becomes a link to the stream; a stream the workspace doesn't have yet is added
- The **preview** shows each row as Add, Update, No change or Skip, what it'll be rated, and anything to check. Import offers Undo

**Meetings → Import…** brings in a list of **meetings** or of **actions** (a CSV, pasted cells, or the page's own Download CSV). Which one is guessed from the file name and the headings, and can be switched in the dialog. Choose (or drop) a meetings file and an actions file together and the meetings are imported first, then the actions, each reviewed in turn:

- **Meetings**: *Date*, *Title*, *Series*, *Attendees*, *Link* and *Minutes* columns (several columns can go into the minutes, each under its heading). A row updates the meeting with the same date and title; the rest are added. A series is found by name, or added (with no cadence yet). Minutes are kept as written, Markdown and line breaks included. **Add the actions found in the minutes** reads new or changed minutes for action lines as **Extract actions** does, and an *Actions* column (one per line, as Download CSV writes them) adds those too; an action already tracked in the workspace isn't added twice. *Series cadence* and *Series start* set up a series that's added
- **Actions**: *Ref*, *Title* (or *Action*), *Description* (or *Details*, *Notes*; several columns are kept each under its heading), *Owner*, *Due date*, *Status*, *Done on*, *Meeting*, *Meeting date* and *Linked to*. A row updates the action with the same ref, or else the same title; a bare number (SharePoint's *ID*) becomes A12, and never takes over an action that says something else. Status reads *Done*, *Complete*, *Closed*, *Cancelled* and so on as done, anything else as open; a date in *Done on* marks it done too. The meeting is found by its title and date (or the title alone, or the date alone, if only one fits); links are read as on the register and added to the ones there
- **Referential integrity across an export and re-import**: Download CSV writes each meeting's **Meeting ID**, and each action the Meeting ID of its meeting. Imported, a meeting with a Meeting ID matches the same meeting (when the file came from this workspace) or the one it was imported as before (remembered by this browser), and two meetings with the same title and date stay two; the actions then find their meetings by that ID before falling back to title and date. A line in the meetings file's *Actions* column keeps its ref, so the actions file then updates those same actions rather than adding more; minutes aren't read for actions again (the box starts unticked), and in the actions file a blank owner, due date, description or meeting means blank. Imported the other way round (actions first), each action is put back on its meeting when the meetings follow. Re-importing the same pair changes nothing. Links to items or streams that aren't in the workspace are reported in the preview and left off
- **Add new, update matching** (the default) or **Add all as new**. Dates are read as for items. The preview shows each row as Add, Update, No change or Skip, with anything to check. Import offers Undo

Edit items in the app — in the **Items** table or by clicking an item on the chart. Every change saves to the CSV automatically. In the table, click a column header to sort (▲ / ▼ / off), use the filter row to narrow the list, and drag a header edge to resize a column (double-click to reset); sort and column widths are remembered per browser and never change the CSV order. To copy a value down a column, drag the small square at the corner of the cell you're in over the rows below (or above), as in a spreadsheet: they take its value in one change, with **Undo**. Refs aren't copied, since each is unique. Stream, owner and sub-stream are typed, with the values already in use suggested as you type; the ▾ at the right of the box lists them all to pick from (the same ▾ is on every box with suggestions, in the forms too). You can also edit the CSV in a spreadsheet tool; hit *Reload* in the app afterwards.

## Twins

A milestone can be the **twin** of a milestone in another workspace, its **master**: a project's copy of a programme milestone, say. The twin is an ordinary item in its own plan, moved and linked like any other, so a team can plan a new date before the master plan formally changes. The link only compares the two dates:

- A twin whose date differs from its master's is **out of step**: an amber **≠** on the plan, with a dashed outline where the master is. It clears by itself when the dates match again. Nothing ever moves across workspaces
- Set it in **Edit details → Twin of** (the master's workspace, then the milestone), or use **Twin from…** on the Items page to add twins of several master milestones at once, with their titles and dates
- **Right-click an item on the plan → Copy to another workspace…** adds it there (title, details, owner and dates; not its ref, RAG, dependencies or baseline; a top level milestone arrives as an ordinary one), in the stream of the same name, which is created if need be. Tick **Add as a twin of this one** to make the copy a twin (milestones only)
- From the plan the twin is in, **right-click a milestone → Twin with a master milestone…** to link it to one in another workspace (one with the same title is picked for you); the same menu changes or removes the link later
- The quick panel names the master and offers **Match master**, which puts the master's date in the panel to save as any other date change; the master's own panel and hover card list its twins and their dates
- **Items** has a **Master** column to sort and filter by (in step, out of step); the plan's Filter has **Only twins out of step**; the **Dashboard** counts them; **What changed** lists masters that have moved; and **Portfolio** lists every twin with both dates and the difference
- If a master is deleted its twins stay, flagged, until they're unlinked (**Twin of → Not twinned**)

## Reports

Owners provide a regular status report on any milestone or task. **Click an item on the plan → New report…**, use **New report** on a row of Items, or **+ New report** on the Reports page. The form has:

- **Cadence**: Weekly, Fortnightly or Monthly, plus the **period ending** date. It defaults to the coming Friday, or to month end for monthly reports. The period covered is worked out from these two.
- **RAG this period**: Green / Amber / Red / Complete / Not Started. It defaults to the item's current RAG. If you change it on the item's latest report, you can update the item's RAG on the chart at the same time.
- **Exec summary** (required), **Achievements last period**, **Next steps**
- **Get to green plan**: only shown for, and required by, Amber and Red reports
- **Reported by**: defaults to the item's owner

The exec summary, achievements, next steps and get to green plan are **formatted text**. Use the toolbar or ⌘/Ctrl+B, I and K for bold, italic and links (plus strikethrough), and bulleted or numbered lists; typing `- `, `1. ` or `> ` at the start of a line starts a list or quote, Tab / Shift+Tab nest a list item, Enter starts a new paragraph and Shift+Enter a new line. Pasted text keeps any Markdown formatting it has, and never brings in other HTML. Behind the scenes the text is stored as **Markdown** in reports.csv (and the CSV download), so it reads cleanly in a spreadsheet; click **Markdown** on a box to see and edit that text directly (`**bold**`, `*italic*`, `~~strike~~`, `` `code` ``, `#` headings, `- `/`1. ` lists, `> ` quotes, `[links](https://…)`, and `\` to keep a character literal). The Reports list shows the exec summary as plain text.

The item's previous report is shown in a panel beside the form while you write the new one, with ‹ › to step back through older reports. Its sections can be copied across: last period's *next steps* into this period's *achievements*, the *exec summary*, or the *get to green plan* (carried forward). When other items lead up to the one being reported on (a top level milestone, typically), the form and the report preview list **everything that leads up to it**: the items it depends on, followed all the way back, each with its RAG, dates and owner in date order, so the report can be written with its parts in view. It's the same chain the plan lights up when the item is hovered. You can only have one report per item per period; if one exists, you'll be offered a link to open it.

The **Reports** page has three views. **Item reports** lists every report in the current workspace, newest period first. **Weekly updates** lists the workspace's and its streams' weekly updates week by week (see **Portfolio** above): a row opens the update, and **+ New update** records this week's for the workspace. Switch to **Due** to see what still needs a report this period, grouped by owner, with **New report…** on each: anything that has started or already has reports, until it reaches a done status. Each follows the cadence of its latest report (weekly if it has none); a report whose period reaches into the current one covers it, and **periods missed** counts the periods since its last report. The menu shows how many are due. Like the Items grid, click a header to sort, use the filter row (item, RAG, cadence, text…) to narrow the list, and drag a header edge to resize a column; the toolbar search looks through every report field. **Reports (n)** in the item's edit dialog (under **Related**, with its date log and register entries), the quick update panel and the report form jumps here filtered to that item. Select a report to read it in the **preview** beside the list, and use **↑ ↓** to move through the list, like previewing files in a folder. Click into the preview (or press **Enter**, or double-click the row) to edit the report in place, with the previous report beside it as in the report form: **Save** (⌘/Ctrl+Enter) or **Cancel** (Esc). Moving to another report saves your edits if they're complete, and otherwise asks before discarding them. **Delete** is there too. If some reports belong to items that no longer exist (shown as *Deleted item #…*), **Delete N reports on deleted items** in the toolbar clears them all at once. Drag the divider to resize the list; double-click it to reset. Untick **Preview** to use the full-width list, where clicking a report opens it in the report form. Edits are tracked with `created` / `updated` timestamps. **Export → Download CSV** saves the reports currently listed (filters applied) with the item's `ref` and `title` added for readability.

Reports are stored in [reports.csv](reports.csv), one row per report:

```
id,workspace_id,item_id,cadence,period_start,period_end,rag,exec_summary,achievements,next_steps,get_to_green,author,created,updated
```

- **workspace_id**: the workspace the report belongs to

- **id**: the report's primary key (never reused)
- **item_id**: foreign key to the item's `id` in milestones.csv. Deleting an item keeps its reports.

### Comments on a report

Anyone reading a report in the preview can comment on a particular passage, as you would in PowerPoint or Word. **Select some words** in the exec summary, achievements, next steps or get to green plan and click the **Comment** button that appears beside them; write the comment, put your name against it (remembered in this browser) and **Comment** (⌘/Ctrl+Enter). The words are **highlighted** in the report and the thread is listed under it, with the quoted passage. Click a highlight to pick out its thread, or the quote on a thread to find the words in the report. Anyone can **Reply** in a thread. **Resolve** a thread once it's been dealt with: its highlight goes and it's hidden until **Show resolved** is ticked (**Reopen** brings it back). **Delete** removes a thread with its replies (Undo puts it back). The list shows how many threads are open on each report, and the preview's toolbar shows the count too. Comments arrive on everyone's screen as they're added, like other changes.

A comment is pinned to its section, where the words sit in it and the words themselves. If the report is edited, the words are found again wherever they've moved to; if they're no longer there, the thread is kept and marked *text since changed*. Deleting a report deletes its comments.

Change freezes are company wide and stored in [freezes.csv](freezes.csv), one row per freeze: `id,name,start,end,color`, with `start` and `end` both included and `color` as `#rrggbb`.

Comments are stored in [report-comments.csv](report-comments.csv), one row per comment or reply:

```
id,workspace_id,report_id,field,quote,start,end,parent_id,at,by,text,resolved
```

- **report_id**: foreign key to the report's `id` in reports.csv
- **field**: the section commented on (`exec_summary`, `achievements`, `next_steps` or `get_to_green`); **quote**, **start**, **end**: the words selected and where they sit in that section's plain text
- **parent_id**: blank on a comment; on a reply, the `id` of the comment it answers (replies have no passage of their own)
- **at**, **by**: when it was written and by whom; **resolved**: `yes` on a thread that's been resolved

## Plan (Gantt chart)

- Streams with alternating backgrounds and colour accents
- Streams with nested sub-streams
- Milestones drawn as RAG-coloured diamonds (top level ones ringed), tasks as bars, with title, dates and owner; overlapping items stack automatically
- Each task shows its duration in days after its title (e.g. **24d**, counting start and end day)
- Each milestone that depends on tasks shows its **% complete**: the share of those tasks' total duration that is at a complete RAG (a status named or described as Complete / Done). Tasks behind other milestones it depends on count too, and the hover card shows the days and tasks behind it
- Dependency arrows, with rounded corners and the vertical run just before what they lead to. **View → Dependency lines** shows them always, only for the item under the pointer, or not at all
- **Hover an item to trace its chain**: everything it waits on and everything waiting on it, however distant, stays lit (its own links strongest) and the rest fades. The hover card counts them (*waits on 9 · holds up 6*) and sits on whichever side covers least of the chain. While an item's quick update panel is open, its chain stays lit
- **Drag to reschedule**: drag an item to move it, or the left or right end of a task's bar to change its start or end. Days snap as you drag, and the card beside the pointer shows the new dates and how many items downstream move with it. Let go to save (Esc cancels); **Undo** takes it back
- **Critical path**: **View → Critical path** picks out the items that have no room to slip: the chains where any delay moves a top level milestone (or, with none downstream, the plan's end). They keep their colours and get a red outline (a top level milestone's ring turns red), the links between them are drawn red and thick, and everything else fades; the View menu says how many items are on it and what they lead to. Hover any item for its **float**: *can slip 4 days before 6.1 Go-live moves*, or *on the critical path: any slip moves 6.1 Go-live*; a top level milestone says how many items are on the path to it. Float counts the day between two tasks (a task starts the day after the one it depends on finishes); a milestone can fall on the day what it depends on ends. Items already done stay on the path, so it reads from start to finish, but their cards say nothing about float since they can't slip; an item linked to nothing has no float to show. **Filter → Only the critical path** shows just those items, and the PNG export keeps the highlight. The choice is remembered per browser
- **Overdue** items (past their end date and not at a done status) get a red **!**, and tasks that should have started but are still at the default status an amber one; the hover card says by how much. **Filter → Only overdue or late starting** shows just those
- **Baseline**: **View → Baseline → Set from current dates** records every item's dates as the plan. Where an item has moved since, a grey bar under a task (or a dashed outline of a milestone) shows where it was planned, and the hover card says *slipped 12 days* or *3 days early*. **View → Baseline** hides them; **Clear** removes the baseline
- **Summaries**, as in MS Project: a summary is a slim bar with its ends pointing down, over the items under it. It runs from their earliest start to their latest end, and its RAG is the worst of theirs (worked out, not typed in). Its items sit below it in its sub-stream, and summaries can be nested. Click the caret (▾) beside a summary to **collapse** it to its bar alone, labelled with how many items it holds and with their milestones as small diamonds on it; **View → Summaries → Collapse all / Expand all**. Dragging a summary moves everything under it. Make one on the plan by **⌘-clicking** (Ctrl- or Shift-clicking) the items to select them and choosing **Group under new summary…** on the bar that appears (**⇤ Outdent** there moves them out of their summary; Esc clears the selection); or with **Group under new summary…** or **⇥ Indent** on the Items selection bar, by setting an item's type to **Summary**, or with **Parent** in the quick update panel, the edit dialog or the grid. Collapsing is remembered per workspace, per browser
- **Fold a stream** by clicking its name: it shows only the top of its outline: its summaries that aren't under another one (collapsed), and its top level milestones. Everything else is hidden, with nothing worked out behind the scenes, so a folded plan reads as a high-level view for a slide. A folded stream with neither just shows its name and lead. **View → Streams → Fold all / Unfold all**. Folding is remembered per workspace, per browser
- **Keyboard**: Tab into the chart, then ← → move along a stream, ↑ ↓ to the row above or below, Enter opens the quick update panel and Esc lets go. Enter on a stream's name folds it. In the panel (and the Items grid's quick update mode) the RAG and type buttons are one tab stop each: ← → move the choice, and Tab goes round the panel
- **View → Row height** — below 40px the dates/owner line under each item is hidden for a compact view
- Hover an item for a summary card (including its last report, and a task's length in working days, Monday to Friday, and elapsed calendar days); **click it** to update its RAG or dates, provide a report, see its reports or edit its details (**+ Add** for a new item)
- In the edit dialog a task's **Duration** is its length in working days (Monday to Friday, counting the start and end day). Type a number, or weeks such as *2w*, and the end date moves to suit; changing the dates updates it
- The chart fills the window below its toolbar and scrolls inside its own panel
- One toolbar: **Search**, **Filter**, **Sort** and **View** menus on the left; the date range, zoom and actions on the right
- Timescale, as in MS Project: **Years** (years over quarters, zoomed out for long plans), **Quarters** (quarters over months, fitted to the window), **Months** (months over weeks) or **Weeks** (weeks over days, with day names). Years, Months and Weeks open scrolled to today, weekends are shaded once days are wide enough, and the choice is remembered per browser
- The stream column and the timescale header stay pinned while the chart scrolls. The stream and sub-stream columns fit their names; drag a column's edge to set its width (double-click the edge to fit the names again), remembered per workspace in this browser
- Zoom: − **Fit** + (auto-fits until you zoom manually; **Fit** fits the chart to the items the filters show, not the whole plan, and to what's drawn of them: items hidden in a folded stream or a collapsed summary don't stretch it. It leaves a few days before the first item and room after the last for its label), with a finer slider under **View**; header labels shorten to fit as you zoom
- The date range button shows the months in view; open it to pick dates, or **Fit to items** to fit the range to everything shown
- Items dated outside the range are named under the toolbar, with a link to fit the range to everything; adding or moving an item beyond the range widens it so the item stays on the chart
- **Search** by ref, title, description, owner or stream, and **Filter** by stream (tick one or more), sub-stream, owner, type and RAG (pick one or more). The sub-streams on offer follow the streams ticked (every stream's when none is), each named with its stream when there's more than one; unticking a stream lets go of its sub-streams. Active filters show as chips under the toolbar, each with ✕ to remove it, with a count of what's shown and **Clear all**; the Filter menu has **Clear all filters** too. Dependency arrows to hidden items are left out, and filters reset when you switch workspace
- **Sort** streams A–Z (the default), as listed, by earliest start, by latest end, or most at risk first (most items at an off-track RAG). Items are packed several to a row by date, or choose one per row sorted by start, end, ref, title, RAG or owner, ascending or descending. A dot on **Sort** shows it's changed from the default, and the sort is remembered per browser
- **View** toggles the **top** and **bottom timescale**, **today line** (labelled in the timescale header, so it never covers an item), **change freezes** and **baseline**, and sets the dependency lines, folding and baseline
- **Change freezes** are periods when nothing should go live. They're company wide: every workspace's plan shades them across all its streams, each in its own colour, see-through so the items stay readable, with its name at the top when there's room; hover the band for its dates. Add or change them from **View → Change freezes → Edit…**, **Edit change freezes…** in a workspace's settings, or by typing *freeze* in **Find** (⌘K): a name, the first and last day (both included) and a colour. A new one takes the previous one's colour. Saving offers **Undo**, and deleting a workspace leaves them alone
- **Export → Download PNG** exports the chart at 2× resolution for slide decks / screenshots, named after the workspace, always in the light colours
- **Export → Copy link** copies a link to the chart with its filters (see **Links**)
