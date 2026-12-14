-- Proposed relational schema for the tracker. See database-readiness.md.
-- SQLite dialect: checked by loading every CSV into it on 2026-11-24 (520 rows, none rejected).
-- For PostgreSQL / SQL Server: dates become DATE, *_at and `at` become timestamptz / datetimeoffset,
-- 0/1 flags become boolean / bit, TEXT on SQL Server becomes nvarchar(n) where indexed and
-- nvarchar(max) otherwise, and expression indexes become computed columns or a case-insensitive
-- collation. Ids come from sequences, not identity columns.
-- Still to decide, so deliberately not here: deleted_at, row_version and created_by / updated_by.
PRAGMA foreign_keys = ON;
CREATE TABLE workspaces (id INTEGER PRIMARY KEY, number TEXT, name TEXT NOT NULL, code TEXT, description TEXT, owner TEXT, lead TEXT,
  start_date TEXT CHECK (start_date IS NULL OR date(start_date)=start_date), end_date TEXT CHECK (end_date IS NULL OR date(end_date)=end_date),
  rag TEXT, trend TEXT CHECK (trend IN ('Improving','Stable','Declining')), item_term TEXT, milestone_term TEXT, task_term TEXT,
  gantt_view TEXT CHECK (gantt_view IN ('all','milestones','tasks','top')), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, CHECK (end_date>=start_date));
CREATE UNIQUE INDEX ux_ws_name ON workspaces(lower(name)); CREATE UNIQUE INDEX ux_ws_number ON workspaces(number) WHERE number IS NOT NULL;
CREATE TABLE workspace_options (workspace_id INTEGER NOT NULL REFERENCES workspaces, list_key TEXT NOT NULL, position INTEGER NOT NULL, value TEXT NOT NULL, PRIMARY KEY(workspace_id,list_key,position));
CREATE TABLE workspace_hidden (workspace_id INTEGER NOT NULL REFERENCES workspaces, field TEXT NOT NULL, PRIMARY KEY(workspace_id,field));
CREATE TABLE rag_options (workspace_id INTEGER NOT NULL REFERENCES workspaces, name TEXT NOT NULL, position INTEGER NOT NULL, color TEXT, description TEXT, get_to_green INTEGER NOT NULL, is_default INTEGER NOT NULL, not_tracked INTEGER NOT NULL DEFAULT 0 CHECK(not_tracked IN(0,1)), PRIMARY KEY(workspace_id,name));
CREATE TABLE streams (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, name TEXT NOT NULL, lead TEXT, trend TEXT, UNIQUE(workspace_id,id));
CREATE UNIQUE INDEX ux_stream ON streams(workspace_id, lower(name));
CREATE TABLE items (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, ref TEXT, title TEXT NOT NULL, type TEXT NOT NULL CHECK(type IN('top','milestone','task','summary')), description TEXT, stream_id INTEGER, substream TEXT, owner TEXT,
  start_date TEXT CHECK(date(start_date)=start_date), end_date TEXT CHECK(date(end_date)=end_date), rag TEXT NOT NULL, baseline_start TEXT, baseline_end TEXT, gitlab_url TEXT, use_case_url TEXT, key_results TEXT, metric_measures TEXT, summary_id INTEGER,
  twin_id INTEGER, -- a milestone's master in another workspace: no foreign key, so a deleted master leaves its twins flagged
  UNIQUE(workspace_id,id), FOREIGN KEY(workspace_id,stream_id) REFERENCES streams(workspace_id,id), FOREIGN KEY(workspace_id,summary_id) REFERENCES items(workspace_id,id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY(workspace_id,rag) REFERENCES rag_options(workspace_id,name), CHECK(end_date>=start_date), CHECK(type IN('task','summary') OR start_date=end_date));
CREATE UNIQUE INDEX ux_item_ref ON items(workspace_id,ref) WHERE ref IS NOT NULL;
CREATE TABLE item_dependencies (workspace_id INTEGER NOT NULL, item_id INTEGER NOT NULL, depends_on_id INTEGER NOT NULL, position INTEGER NOT NULL, PRIMARY KEY(item_id,depends_on_id), CHECK(item_id<>depends_on_id),
  FOREIGN KEY(workspace_id,item_id) REFERENCES items(workspace_id,id), FOREIGN KEY(workspace_id,depends_on_id) REFERENCES items(workspace_id,id));
CREATE TABLE reports (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, item_id INTEGER NOT NULL, cadence TEXT NOT NULL CHECK(cadence IN('Weekly','Fortnightly','Monthly')), period_start TEXT NOT NULL CHECK(date(period_start)=period_start), period_end TEXT NOT NULL CHECK(date(period_end)=period_end), rag TEXT NOT NULL, exec_summary TEXT NOT NULL, achievements TEXT, next_steps TEXT, get_to_green TEXT, author TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
  FOREIGN KEY(workspace_id,item_id) REFERENCES items(workspace_id,id), FOREIGN KEY(workspace_id,rag) REFERENCES rag_options(workspace_id,name), UNIQUE(item_id,cadence,period_end));
CREATE TABLE report_comments (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, report_id INTEGER NOT NULL REFERENCES reports, field TEXT, quote TEXT, start_pos INTEGER, end_pos INTEGER, parent_id INTEGER REFERENCES report_comments, at TEXT NOT NULL, by_user TEXT, body TEXT NOT NULL, resolved INTEGER NOT NULL);
CREATE TABLE weekly_updates (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, stream_id INTEGER, week_ending TEXT NOT NULL CHECK(date(week_ending)=week_ending), rag TEXT NOT NULL, summary TEXT, author TEXT, created_at TEXT, updated_at TEXT, FOREIGN KEY(workspace_id,stream_id) REFERENCES streams(workspace_id,id), FOREIGN KEY(workspace_id,rag) REFERENCES rag_options(workspace_id,name));
CREATE UNIQUE INDEX ux_upd ON weekly_updates(workspace_id, coalesce(stream_id,0), week_ending);
CREATE TABLE raid (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, kind TEXT NOT NULL CHECK(kind IN('risk','issue','dependency')), ref TEXT, title TEXT NOT NULL, description TEXT, stream_id INTEGER, owner TEXT, status TEXT NOT NULL, rag TEXT, priority TEXT, dep_type TEXT, likelihood TEXT, impact TEXT, due TEXT CHECK(date(due)=due), party TEXT, response TEXT, impact_if TEXT, mitigation TEXT, accountable TEXT, reporting_level TEXT, escalation INTEGER NOT NULL DEFAULT 0 CHECK(escalation IN(0,1)), raised TEXT CHECK(date(raised)=raised), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, FOREIGN KEY(workspace_id,stream_id) REFERENCES streams(workspace_id,id), FOREIGN KEY(workspace_id,rag) REFERENCES rag_options(workspace_id,name));
CREATE UNIQUE INDEX ux_raid_ref ON raid(workspace_id, upper(ref)) WHERE ref IS NOT NULL;
CREATE TABLE raid_links (raid_id INTEGER NOT NULL REFERENCES raid, position INTEGER NOT NULL, item_id INTEGER REFERENCES items, stream_id INTEGER REFERENCES streams, PRIMARY KEY(raid_id,position), CHECK((item_id IS NULL)<>(stream_id IS NULL)));
CREATE TABLE raid_notes (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, raid_id INTEGER NOT NULL REFERENCES raid, at TEXT NOT NULL, by_user TEXT, body TEXT NOT NULL);
CREATE TABLE meeting_series (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, name TEXT NOT NULL, cadence TEXT, start_date TEXT CHECK(date(start_date)=start_date), attendees TEXT, notes TEXT, created_at TEXT, updated_at TEXT);
CREATE TABLE meetings (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, title TEXT NOT NULL, meeting_date TEXT CHECK(date(meeting_date)=meeting_date), series_id INTEGER REFERENCES meeting_series, attendees TEXT, link TEXT, minutes TEXT, created_at TEXT, updated_at TEXT);
CREATE TABLE meeting_actions (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, meeting_id INTEGER REFERENCES meetings, ref TEXT, title TEXT NOT NULL, description TEXT, owner TEXT, due TEXT CHECK(date(due)=due), status TEXT NOT NULL CHECK(status IN('Open','Done')), done_at TEXT, created_at TEXT, updated_at TEXT);
CREATE UNIQUE INDEX ux_act_ref ON meeting_actions(workspace_id, upper(ref)) WHERE ref IS NOT NULL;
CREATE TABLE action_links (action_id INTEGER NOT NULL REFERENCES meeting_actions, position INTEGER NOT NULL, item_id INTEGER REFERENCES items, stream_id INTEGER REFERENCES streams, PRIMARY KEY(action_id,position), CHECK((item_id IS NULL)<>(stream_id IS NULL)));
CREATE TABLE action_notes (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, action_id INTEGER NOT NULL REFERENCES meeting_actions, at TEXT NOT NULL, by_user TEXT, body TEXT NOT NULL);
CREATE TABLE meeting_attachments (id INTEGER PRIMARY KEY, workspace_id INTEGER NOT NULL REFERENCES workspaces, meeting_id INTEGER NOT NULL REFERENCES meetings, name TEXT NOT NULL, file_key TEXT NOT NULL UNIQUE, size_bytes INTEGER, media_type TEXT, at TEXT NOT NULL, by_user TEXT);
CREATE TABLE freezes (id INTEGER PRIMARY KEY, name TEXT, start_date TEXT NOT NULL CHECK(date(start_date)=start_date), end_date TEXT NOT NULL CHECK(date(end_date)=end_date), color TEXT, CHECK(end_date>=start_date));
CREATE TABLE date_changes (id INTEGER PRIMARY KEY, at TEXT NOT NULL, by_user TEXT, workspace_id INTEGER NOT NULL, item_id INTEGER NOT NULL, ref TEXT, title TEXT, field TEXT NOT NULL, from_date TEXT, to_date TEXT, days INTEGER, action TEXT NOT NULL, via TEXT, note TEXT);
