# Jira REST API Reference

Cloud: `Authorization: Basic base64(email:token)` — `/rest/api/3/`
Server/DC: `Authorization: Bearer PAT` — `/rest/api/2/`, no ADF

> POST/PUT/DELETE → confirmation required (see SKILL.md).

## Pagination

`?startAt=0&maxResults=50` — iterate while response length == maxResults.
Platform API: results in `issues`. Agile API: results in `values`.

---

## 1 — Issues

### 1.1 Search (JQL)
```
GET /rest/api/3/search?jql=...&startAt=0&maxResults=50&fields=summary,status,assignee,priority,issuetype
```
Common JQL: `assignee=currentUser() AND statusCategory!=Done` | `project=PROJ AND sprint in openSprints()` | `fixVersion="v2.1.0"` | `issue in (K1,K2,K3)` | `project in (P1,P2) AND statusCategory!=Done`

### 1.2 Get issue
```
GET /rest/api/3/issue/{key}?fields=summary,status,assignee,priority,issuetype,description,
    issuelinks,subtasks,parent,fixVersions,labels,components,customfield_10014,customfield_10016
    &expand=changelog
```
Key fields: `key`, `fields.status.statusCategory.key` (new/indeterminate/done), `fields.issuelinks[]` (see §3), `fields.subtasks[].key`.

### 1.3 Create issue ⚠️
```
POST /rest/api/3/issue
```
```json
{"fields":{"project":{"key":"PROJ"},"issuetype":{"name":"Story"},"summary":"...","description":{ADF},"priority":{"name":"High"},"assignee":{"accountId":"ID"},"fixVersions":[{"id":"10001"}],"labels":["backend"]}}
```
Response: `{"key":"PROJ-124","id":"10043"}`

### 1.4 Bulk create ⚠️
```
POST /rest/api/3/issue/bulk
```
Body: `{"issueUpdates":[{"fields":{...}},{"fields":{...}}]}`

### 1.5 Update issue ⚠️
```
PUT /rest/api/3/issue/{key}
```
Body: `{"fields":{"summary":"New title","priority":{"name":"Medium"}}}` — 204 on success.

### 1.6 Transitions
```
GET /rest/api/3/issue/{key}/transitions
```
→ `{"transitions":[{"id":"31","name":"Done"}]}`

⚠️ Apply: `POST /rest/api/3/issue/{key}/transitions` — Body: `{"transition":{"id":"31"}}` — 204.

### 1.7 Changelog
```
GET /rest/api/3/issue/{key}/changelog?startAt=0&maxResults=100
```
Each entry: `created`, `author`, `items[]` with `field`, `fromString`, `toString`.

### 1.8 Deletion
🚫 Removed. Use transition to "Cancelled".

---

## 2 — Comments

```
GET  /rest/api/3/issue/{key}/comment?startAt=0&maxResults=50
POST /rest/api/3/issue/{key}/comment ⚠️        — Body: {"body":{ADF}}
PUT  /rest/api/3/issue/{key}/comment/{id} ⚠️   — Same body format
```

---

## 3 — Links

### Link types
```
GET /rest/api/3/issueLinkType
```
Standard: Blocks (inward:"is blocked by", outward:"blocks"), Clones, Duplicate, Relates.

### Reading links
In `fields.issuelinks[]`: `inwardIssue` present → current issue IS BLOCKED BY it. `outwardIssue` present → current issue BLOCKS it.

### Dependency graph (max 3 requests)
1. `GET /issue/{key}?fields=summary,status,priority,issuelinks,subtasks,parent,fixVersions`
2. Batch linked keys: `GET /search?jql=issue in (K1,K2,K3)&fields=summary,status,priority,issuelinks`
3. Batch newly discovered keys from step 2 (if needed).

### Create link ⚠️
```
POST /rest/api/3/issueLink
```
Body: `{"type":{"name":"Blocks"},"inwardIssue":{"key":"PROJ-100"},"outwardIssue":{"key":"PROJ-123"}}`

### Delete link ⚠️
`DELETE /rest/api/3/issueLink/{linkId}` — ID from `issuelinks[].id`.

### Remote link ⚠️
```
POST /rest/api/3/issue/{key}/remotelink
```
Body: `{"object":{"url":"https://...","title":"Page Title"}}`

---

## 4 — Epics

```
GET  /rest/agile/1.0/epic/{keyOrId}
POST /rest/agile/1.0/epic/{keyOrId} ⚠️         — Body: {"name":"...","summary":"...","done":false}
GET  /rest/agile/1.0/epic/{keyOrId}/issue?startAt=0&maxResults=50&fields=summary,status,assignee
GET  /rest/agile/1.0/board/{boardId}/epic?startAt=0&maxResults=50&done=false
```

Orphans (no epic): `GET /search?jql=project=PROJ AND "Epic Link" is EMPTY AND issuetype!=Epic`

Move to epic ⚠️: `POST /rest/agile/1.0/epic/{keyOrId}/issue` — Body: `{"issues":["PROJ-1","PROJ-2"]}`
Remove from epic ⚠️: `POST /rest/agile/1.0/epic/none/issue` — Body: `{"issues":["PROJ-1"]}`

---

## 5 — Sprints & Backlog

```
GET  /rest/agile/1.0/board?projectKeyOrId=PROJ&startAt=0&maxResults=50
GET  /rest/agile/1.0/board/{boardId}/sprint?state=active,future&startAt=0&maxResults=50
GET  /rest/agile/1.0/sprint/{sprintId}/issue?startAt=0&maxResults=100&fields=summary,status,assignee,priority,customfield_10016
GET  /rest/agile/1.0/board/{boardId}/backlog?startAt=0&maxResults=100&fields=summary,status,priority
```

Create sprint ⚠️:
```
POST /rest/agile/1.0/sprint
```
Body: `{"name":"Sprint 42","originBoardId":42,"startDate":"2025-04-01T09:00:00.000Z","endDate":"2025-04-14T18:00:00.000Z","goal":"...","autoStartStop":false,"synced":false}`
> `autoStartStop` and `synced` are required.

Update sprint ⚠️: `PUT /rest/agile/1.0/sprint/{sprintId}` — If `state:"closed"`: show unfinished issues first.

Add to sprint ⚠️: `POST /rest/agile/1.0/sprint/{sprintId}/issue` — Body: `{"issues":["PROJ-1","PROJ-2"]}`
Move to backlog ⚠️: `POST /rest/agile/1.0/backlog/issue` — Body: `{"issues":["PROJ-1"]}`

---

## 6 — Projects & Versions

```
GET  /rest/api/3/project/search?startAt=0&maxResults=50&orderBy=name
GET  /rest/api/3/project/{key}/versions
GET  /rest/api/3/project/{key}/components
```

Create version ⚠️:
```
POST /rest/api/3/version
```
Body: `{"name":"v2.1.0","projectId":10000,"released":false,"releaseDate":"2025-06-30","description":"..."}`

Issues by version: `GET /search?jql=fixVersion="v2.1.0"` | `affectedVersion="v2.0.0"`

---

## 7 — Fields & Metadata

```
GET /rest/api/3/field                                        — all fields, search by name for customfield IDs
GET /rest/api/3/field/{fieldId}/context/option?maxResults=100 — select options
GET /rest/api/3/issuetype                                    — issue types
```

---

## 8 — Worklogs

```
GET  /rest/api/3/issue/{key}/worklog
POST /rest/api/3/issue/{key}/worklog ⚠️
```
Body: `{"started":"2025-03-19T09:00:00.000+0000","timeSpent":"2h 30m","comment":{ADF}}`

---

## 9 — Users & Watchers

```
GET    /rest/api/3/user?accountId={id}
GET    /rest/api/3/myself
GET    /rest/api/3/issue/{key}/watchers
POST   /rest/api/3/issue/{key}/watchers ⚠️          — Body: "accountId" (string)
DELETE /rest/api/3/issue/{key}/watchers?accountId={id} ⚠️
```

---

## 10 — Service Desk

```
GET /rest/servicedeskapi/servicedesk/projectKey:{key}
GET /rest/servicedeskapi/servicedesk/{id}/queue
GET /rest/servicedeskapi/servicedesk/{id}/queue/{queueId}/issue
```

---

## 11 — Metrics & Dev

### SLA (via changelog)
```
GET /rest/api/3/issue/{key}?expand=changelog&fields=created,resolutiondate,status
```
Lead time = `resolutiondate - created`. Cycle time = first "In Progress" transition → resolution.

### Dev info (Cloud only)
```
GET /rest/dev-status/1.0/issue/detail?issueId={numericId}&applicationType=GitHub&dataType=repository
```

---

## 12 — Saved Filters

```
GET    /rest/api/3/filter/favourite
GET    /rest/api/3/filter/search?filterName=...&orderBy=name&startAt=0&maxResults=50
GET    /rest/api/3/filter/{id}                    — includes jql, sharePermissions
DELETE /rest/api/3/filter/{id} ⚠️
```

Create filter ⚠️:
```
POST /rest/api/3/filter
```
Body: `{"name":"...","jql":"project=PROJ AND ...","description":"...","favourite":true,"sharePermissions":[{"type":"project","project":{"id":"10000"}}]}`
Share types: `global`, `project`, `group`, `authenticated`.

Update filter ⚠️: `PUT /rest/api/3/filter/{id}` — same body, partial updates supported.

Execute saved filter: `GET /filter/{id}` → extract `jql` → `GET /search?jql={extracted}`.

---

## 13 — Cross-Project Analysis

### Multi-project search
```
GET /rest/api/3/search?jql=project in (P1,P2,P3) AND statusCategory!=Done ORDER BY project ASC,priority DESC
    &fields=summary,status,assignee,priority,issuetype,project&maxResults=100
```
Group by `fields.project.key`.

### Cross-project deps (version)
```
GET /rest/api/3/search?jql=fixVersion="v2.1.0" AND issuelinks IS NOT EMPTY
    &fields=summary,status,priority,assignee,issuelinks,project&maxResults=100
```
Filter: linked issue keys with different project prefix → batch fetch externals:
```
GET /rest/api/3/search?jql=issue in (EXT-10,OTHER-5)&fields=summary,status,priority,assignee,fixVersions,project
```

### Cross-project deps (active sprint)
Same pattern: `jql=sprint in openSprints() AND project=PROJ AND issuelinks IS NOT EMPTY` → filter → batch externals.

### Multi-project dashboard
```
GET /rest/api/3/search?jql=project in (P1,P2,P3) AND sprint in openSprints()
    &fields=summary,status,assignee,priority,project,customfield_10016&maxResults=100
```
Group by project, then by `statusCategory.key` (new/indeterminate/done). Sum story points.

---

## 14 — Backlog & Sprint Health

### Backlog audit (1 request)
```
GET /rest/api/3/search?jql=project=PROJ AND statusCategory!=Done AND (
    customfield_10016 is EMPTY OR assignee is EMPTY OR updated<=-30d)
    ORDER BY priority DESC
    &fields=summary,status,priority,assignee,issuetype,created,updated,customfield_10016,components,labels
    &maxResults=100
```
Classify client-side: unestimated (SP empty), unassigned, stale (updated <= -30d).

### Sprint health
```
GET /rest/api/3/search?jql=sprint in openSprints() AND project=PROJ
    &fields=summary,status,assignee,priority,customfield_10016,issuelinks,labels,created
    &maxResults=100
```
Compute: scope creep (created after sprint start), blocked (issuelinks type Blocks inward or label "blocked"), unassigned, unestimated, at-risk (High priority + new statusCategory).

### Velocity (2 requests)
```
GET /rest/agile/1.0/board/{boardId}/sprint?state=closed&startAt=0&maxResults=10
GET /rest/api/3/search?jql=sprint in (40,41,42,43,44) AND statusCategory=Done AND project=PROJ
    &fields=customfield_10016,issuetype,sprint&maxResults=200
```
Group by sprint ID from `fields.sprint[]`, sum `customfield_10016`.

### Cumulative flow (2 requests)
```
GET /rest/agile/1.0/board/{boardId}/sprint?state=closed,active&startAt=0&maxResults={N}
GET /rest/api/3/search?jql=sprint in ({ids}) AND project=PROJ
    &fields=status,created,issuetype,customfield_10016&expand=changelog&maxResults=200
```
From `changelog.histories[].items[]` where `field=="status"`: extract date + fromString + toString. Build daily counts per status category. Initial status = `new` at `created` date.

> `expand=changelog` produces large payloads. Paginate for 200+ issues.

---

## ADF — Atlassian Document Format (Cloud only)

Server/DC uses plain text instead.

```json
{"type":"doc","version":1,"content":[{"type":"paragraph","content":[{"type":"text","text":"Content."}]}]}
```

Marks: `{"type":"strong"}` (bold), `{"type":"em"}` (italic), `{"type":"code"}`.
Heading: `{"type":"heading","attrs":{"level":2},"content":[...]}`.
Bullet: `{"type":"bulletList","content":[{"type":"listItem","content":[{paragraph}]}]}`.
Code block: `{"type":"codeBlock","attrs":{"language":"ts"},"content":[{"type":"text","text":"..."}]}`.
