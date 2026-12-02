# Database readiness review

Reviewed 2026-11-24 at `e99ac25`. Covers `server.js`, the data layer in `public/app.js` and all 15 data files.

## Verdict

**The data is ready. The way it is written is not.** Every row fits a strict relational schema today. The obstacles are in behaviour: files are saved one at a time with no transaction, the browser repairs data as it reads it, the server validates nothing, and deletes leave references that foreign keys refuse.

Two of these already lost data with CSVs (findings 1 and 2). Findings 1–4 have since been fixed (2026-12-02); see each one.

## What was checked

- Every CSV loaded into [database-schema.sql](database-schema.sql) with foreign keys, types, unique and check constraints on: **520 rows in, 0 rejected**. Includes `depends_on` and `links` split into join tables.
- No orphans, cross-workspace references, duplicate ids or refs, or badly formed dates. Four date log rows name a deleted item, which is right for an audit log.
- All 15 column lists match between server and browser, and every CSV header matches.
- The failures below marked *reproduced* were run against a copy of the app and data, using two headless browsers where two people are involved.

The data is small test data (38 items, 264 reports), so a clean load shows the shape is right, not that production data will be clean.

## Already in good shape

- Integer primary keys everywhere except RAG options, never reused, issued by the server in blocks. This maps directly to a sequence.
- References are by id (streams, parents, dependencies, reports, meetings, actions).
- `workspace_id` on every table except freezes, which are company wide.
- ISO dates and UTC timestamps. Notes are separate, append-only rows.
- All browser storage goes through one registry (`FILES`) and three functions (`loadData`, `saveCSV`, `pullChanges`), and the server through one request handler. The swap is contained.
- Version check, conflict merge and change events already exist, so optimistic locking is a refinement rather than a new idea.

## Findings

### Fixed before migrating

**1. Undoing a workspace delete moves its items into another workspace.** *Reproduced; loses data.* Undo saves items before workspaces (`UNDO_KEYS`, `app.js:892`). Another open browser receives items whose workspace it doesn't know, and `rowsToItems` (`app.js:312`) reassigns them to the first workspace. That person's next edit saves it. In the test all 11 items of workspace 2 ended up in workspace 1.

**2. Deleting a workspace brings some of its rows back.** *Reproduced.* Another browser drops the workspace, then parses the old files as if the rows never existed, so its own copies look newly added. Its next save wrote 2 weekly updates and 4 streams back as orphans.

Both share a cause: reading one file depends on the current state of another, and read-time repair or filtering is indistinguishable from a user's edit. Parsing should be pure; repair belongs in the migration.

*Fixed:* reading a file no longer depends on the workspaces loaded. Only rows with no workspace (files from before workspaces) are placed; rows of an unknown workspace are kept as they are, sort last and are left out of Find. Undo saves parents first and deleting a workspace saves it last. Rerun of both tests: workspace 2 comes back intact after undo, and stays empty after a delete.

**3. Renaming a RAG option misses weekly updates and dependencies.** *Reproduced.* `applyPgStatuses` (`app.js:7621`) updates items and reports only. Renaming Red and Amber left 2 updates and 1 dependency on the old names. `statusUsage` (`app.js:7454`) has the same gap, so removing an option in use there isn't caught. Renames would break the `rag` foreign keys.

*Fixed:* renames and usage counts cover weekly updates and dependencies' RAG too, and those files are saved.

**4. `ids.json` and `attachments/` are missing from the deployment steps.** *Reproduced for ids.* README "Deploying to Azure" step 4 copies only CSVs. Without `ids.json` the next item id is 40 rather than 117, so later items inherit the date history of deleted ones (the log names ids up to 90). Without `attachments/`, attachment rows have no file. Sequences must start above the highest of `ids.json`, the table and the date log.

*Fixed:* the deployment steps list the whole data folder, and new item ids also stay above every item the date log mentions, so without `ids.json` the next is 91 rather than 40.

### Must be designed into the database layer

**5. One action spans several saves, with no transaction.** *Order recorded.* Deleting a workspace saves items, reports, workspaces, updates, streams…; undo saves items before the workspace they need. A failure part-way leaves half a change, and immediate foreign keys reject both orders. Needs one request carrying all the changes, applied in one transaction.

**6. Deletes keep references.** *Four of the five deletes tried were refused by the foreign keys.*

| Deleting | Leaves behind |
|---|---|
| an item | its reports, and register and action links |
| a meeting | its actions and attachments |
| an action | its notes |
| a series | nothing: meetings are cleared first (accepted) |

This is intended, and Undo relies on it. Use **soft delete** (`deleted_at`): references stay valid and Undo clears a flag. `ON DELETE CASCADE` would remove rows the app promises to keep.

**7. The server validates nothing.** *Reproduced.* Garbage text, an impossible date, a non-numeric id and a comment on a missing report were all accepted with 200. A save with no `X-Base-Version` skips the version check. Rules live only in the browser: one report per item and period, unique refs and names, no circular dependencies.

**8. Whole-file saves and whole-database reads.** Every save rewrites all workspaces' rows and every browser loads everything, so there's no place for per-workspace permissions. Two people editing different records still collide and have to merge and retry. Needs row-level changes with a version per row; `merge3` already compares against a base, so the difference is available to send.

**9. Identity is only half server-side.** *Reproduced.* `stampAuthors` (`server.js:495`) signs only blank `by` values, and report comments send a typed name, so a comment can be signed as anyone once login exists. Nothing stops an existing note's author or text being changed. `at`, `created` and `updated` are the browser's clock. No table has `created_by` / `updated_by`; items, streams, freezes and RAG options have no timestamps.

**10. History depends on files.** What changed reads daily CSV copies, the date log compares whole files, and Clear history edits both. Needs a history table or temporal tables for items, with the log written in the same transaction. Today the log is written after the save and a failure is only printed. Under heavy parallel reads, saves were also logged as outside edits (54 false rows in 60 saves with 12 constant readers; none with one).

**11. One server only.** Locks, audit counter, event listeners and file watching are in memory. Versions need to live in the database, with events from a notification or a polled version table. Editing CSVs on disk stops being possible; import and export replace it.

### Schema choices

**12. Lists in cells.** `depends_on`; `links` on `raid` and `meeting-actions` (`item:19;stream:4`, a polymorphic reference); seven option lists and `hidden` on `workspaces`. Each becomes a child table. Links need two nullable keys, exactly one set.

**13. RAG is stored by name, and the standard options aren't stored.** A foreign key needs rows for every workspace, so seed the five defaults (the test load did). Give options an id so a rename touches one row. Values outside the list are currently kept; migrate them as inactive options.

**14. File order carries meaning.** Workspace order, the plan's "as listed" order and the default Items order come from row position. Add `position` to workspaces, streams and items.

**15. Blank means both empty and unknown.** Store NULL for blank dates, numbers, keys and refs, and always send '' to the browser. Mixing them would show up as false conflicts. Two unique rules need care with NULL: weekly updates (blank stream means the whole workspace) and optional refs. SQL Server treats NULLs as equal in unique indexes, so use filtered indexes.

**16. Refs are numbered in the browser.** `R1`, `I1`, `A1` are highest + 1, so two people can take the same one. Add a unique index and assign on the server.

**17. Names.** `start`, `end`, `from`, `to`, `by`, `at`, `text`, `date`, `file` and `position` are reserved or awkward in at least one database. `rag` is `status` in the browser except on RAID, which has both. Rename in the tables and map in one place; the schema does this.

**18. People are free text.** Owners, leads, authors, accountable people and attendees. Keep as text for now and add a nullable user id later.

## Suggested order

1. **Fix in CSV form:** findings 1–4. Done.
2. **Storage interface:** put the dataset reads and writes, ids, audit and history behind one module, with one schema definition shared by server and browser. CSV stays the first implementation. Add validation, and tests (there are none).
3. **Change-set API:** one request of inserts, updates and deletes across tables, with row versions. Add soft delete and server-set author and time.
4. **Database implementation:** schema, sequences, transactions, history, events. Adds the first npm dependency (the driver).
5. **Migrate:** load into staging, report problems, repair, set sequences, copy attachments, compare counts and a field-by-field export, then switch with the CSVs read-only.

Keeping the CSV API and only changing what's behind it is tempting, but leaves 5, 7, 8 and 9 in place.

## Decisions needed

- **Which database?** PostgreSQL and SQL Server both fit. It settles the dialect, the event mechanism and the history mechanism.
- **Deleted rows:** keep for ever, or purge after a time?
- **Existing history:** bring the date log and daily copies, or start afresh with Clear history?
- **Attachments:** on disk, in blob storage, or in the database (25 MB limit each)?
