# Workflow Scenarios

> Write operations follow the confirmation protocol (SKILL.md). Always use `fields=` and batching (SKILL.md § Optimization).

---

## 1 — Daily Summary (standup)

**1 request:**
```
GET /rest/api/3/search
  ?jql=assignee=currentUser() AND statusCategory!=Done ORDER BY priority ASC,updated DESC
  &maxResults=20&fields=summary,status,priority,updated,issuetype
```
Present as prioritized list with status and last update time.

---

## 2 — Sprint Review

**1 request** (replaces board→sprint→issues chain):
```
GET /rest/api/3/search
  ?jql=sprint in openSprints() AND project=PROJ
  &maxResults=100&fields=summary,status,assignee,priority,issuetype,customfield_10016
```
Split by `status.statusCategory.key`: `done` / `indeterminate` / `new`. Sum `customfield_10016` on Done for velocity. If sprint name/dates needed, add 1 cached request: `GET /rest/agile/1.0/board/{id}/sprint?state=active`.

---

## 3 — Release Notes & Go/No-Go

**1-2 requests:**
```
GET /rest/api/3/search
  ?jql=project=PROJ AND fixVersion="v2.1.0" ORDER BY statusCategory ASC,priority DESC
  &maxResults=100&fields=summary,status,issuetype,assignee,priority,issuelinks
```
Split by `statusCategory`: done=release notes, indeterminate/new=blockers. If blockers have links, batch-fetch:
```
GET /rest/api/3/search?jql=issue in (PROJ-60,PROJ-100)&fields=summary,status,priority,assignee
```

---

## 4 — Dependency Graph

**3 requests max** for 3-level graph:
1. Root issue: `GET /issue/{key}?fields=summary,status,priority,issuetype,assignee,issuelinks,subtasks,parent,fixVersions,customfield_10014`
2. Batch all linked keys: `GET /search?jql=issue in (K1,K2,K3)&fields=summary,status,priority,assignee,issuetype,issuelinks`
3. Batch newly discovered keys from step 2: same pattern.

Link direction: `inwardIssue` → IS BLOCKED BY, `outwardIssue` → BLOCKS. Render as tree with status indicators.

---

## 5 — Pre-Release Impact Analysis

**2 requests:**
```
GET /rest/api/3/search
  ?jql=fixVersion="v2.1.0" AND statusCategory!=Done
  &fields=summary,status,priority,assignee,issuelinks
```
Collect blocker keys from `issuelinks[].inwardIssue` where `type.name=="Blocks"`, then batch:
```
GET /rest/api/3/search?jql=issue in (K1,K2)&fields=summary,status,priority,assignee,issuelinks
```
Build blocking chain client-side. Highlight unassigned blockers.

---

## 6 — Triage Unassigned Issues

**1 request** (+1 cached for components):
```
GET /rest/api/3/search
  ?jql=project=PROJ AND assignee is EMPTY AND priority in (Highest,High)
       AND statusCategory!=Done ORDER BY created ASC
  &maxResults=20&fields=summary,status,priority,created,components,issuelinks
```
Suggest assignee from `components[].lead` or cache `GET /project/{key}/components`.

---

## 7 — Documenting an Issue in Confluence

**3 requests** (1 read + 2 writes):
1. `GET /rest/api/3/issue/PROJ-456?fields=summary,description,assignee,priority,fixVersions`
2. ⚠️ `POST /wiki/rest/api/content` — create page with issue context (XHTML body)
3. ⚠️ `POST /rest/api/3/issue/PROJ-456/remotelink` — link page back to issue

---

## 8 — Updating a Confluence Page (append)

**2 requests** (1 read + 1 write):
1. `GET /wiki/rest/api/content/{id}?expand=version,body.storage` — get current version + content
2. ⚠️ `PUT /wiki/rest/api/content/{id}` — body = old content + new content, `version.number` = current+1

---

## 9 — Velocity Report (multi-sprint)

**2 requests:**
```
GET /rest/agile/1.0/board/{boardId}/sprint?state=closed&startAt=0&maxResults=5
GET /rest/api/3/search
  ?jql=sprint in (40,41,42,43,44) AND statusCategory=Done AND project=PROJ
  &fields=customfield_10016,issuetype,sprint&maxResults=200
```
Group by sprint ID from `fields.sprint[]`, sum story points per sprint. Compute average, trend, standard deviation.

---

## 10 — Backlog Health Check

**1 request:**
```
GET /rest/api/3/search
  ?jql=project=PROJ AND statusCategory!=Done AND (
       customfield_10016 is EMPTY OR assignee is EMPTY OR updated<=-30d)
       ORDER BY priority DESC
  &fields=summary,status,priority,assignee,issuetype,created,updated,
          customfield_10016,components,labels&maxResults=100
```
Classify each issue: unestimated (SP empty/0), unassigned, stale (>30d). Flag issues matching multiple conditions.

---

## 11 — Cross-Project Dashboard

**1 request:**
```
GET /rest/api/3/search
  ?jql=project in (P1,P2,P3) AND sprint in openSprints()
  &fields=summary,status,assignee,priority,issuetype,project,customfield_10016&maxResults=100
```
Group by `fields.project.key`, sub-group by `status.statusCategory.key`. Sum story points. Compute % done per project.

---

## 12 — Cumulative Flow Diagram

**2 requests:**
```
GET /rest/agile/1.0/board/{boardId}/sprint?state=closed,active&startAt=0&maxResults={N}
GET /rest/api/3/search
  ?jql=sprint in ({ids}) AND project=PROJ
  &fields=status,created,issuetype,customfield_10016&expand=changelog&maxResults=200
```
From `changelog.histories[].items[]` where `field=="status"`: extract timestamp + fromString + toString. Build daily snapshot: count issues per status category per day. Initial status = `new` at issue `created` date. Detect scope creep (total increases) and bottlenecks (category buildup).

> Large payloads with `expand=changelog`. Paginate for 200+ issues.

---

## 13 — Cross-Project Dependencies (Version)

**2 requests:**
```
GET /rest/api/3/search
  ?jql=fixVersion="v2.1.0" AND issuelinks IS NOT EMPTY
  &fields=summary,status,priority,assignee,issuelinks,project&maxResults=100
```
Filter `issuelinks[]` where linked issue has different project prefix. Batch externals:
```
GET /rest/api/3/search?jql=issue in (EXT-10,OTHER-5)
  &fields=summary,status,priority,assignee,fixVersions,project&maxResults=50
```
Classify: inbound blockers (external blocks our version), outbound (our version blocks external), related.

---

## 14 — Cross-Project Dependencies (Active Sprint)

**2 requests:**
```
GET /rest/api/3/search
  ?jql=sprint in openSprints() AND project=PROJ AND issuelinks IS NOT EMPTY
  &fields=summary,status,priority,assignee,issuelinks,project&maxResults=100
```
Same filtering as §13. Batch externals with `sprint` field added:
```
GET /rest/api/3/search?jql=issue in (EXT-10,AUTH-15)
  &fields=summary,status,priority,assignee,fixVersions,sprint,project&maxResults=50
```
Flag external blockers without sprint assignment as high risk.

---

## Scenario 15 — Open PR Analysis (Bitbucket)

Analyze all open PRs for a repository: age, review status, conflicts.

**2 requests:**
```
# Step 1 — List open PRs (1 request)
GET /2.0/repositories/{workspace}/{repo}/pullrequests?state=OPEN&pagelen=50

# Step 2 — Diffstat for each PR (batch — 1 request per PR, or summarize from step 1)
# If detailed file changes needed:
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/diffstat?pagelen=100
```

From step 1, compute per PR: age (`now - created_on`), review status (scan `participants[]` for approvals), task count, comment count. Flag PRs older than 7 days or with 0 approvals.

> Server/DC: use merge check `GET .../pull-requests/{id}/merge` to detect merge conflicts (`vetoes[]`).

---

## Scenario 16 — Branch Analysis (what does a branch do)

Identify all changes introduced by a feature branch vs main.

**2 requests:**
```
# Step 1 — Commits unique to the branch (1 request)
GET /2.0/repositories/{workspace}/{repo}/commits?include={branch}&exclude=main&pagelen=50

# Step 2 — Diffstat vs main (1 request)
GET /2.0/repositories/{workspace}/{repo}/diffstat/main..{branch}?pagelen=100
```

From step 1: list commits with authors, count, date range. From step 2: files changed, lines added/removed. Summarize scope (components touched, languages, test files vs production).

> Server/DC: step 1 = `GET .../commits?since=main&until={branch}`, step 2 = `GET .../compare/diff?from={branch}&to=main`.

---

## Scenario 17 — Branch Remaining Work

Identify what's left to do before a branch can be merged.

**2-3 requests:**
```
# Step 1 — Get PR for this branch (1 request)
GET /2.0/repositories/{workspace}/{repo}/pullrequests?state=OPEN&pagelen=10
# Filter client-side: source.branch.name == {branch}

# Step 2 — PR detail with review status (1 request, if PR exists)
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}

# Step 3 — Open tasks/comments (1 request)
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/comments?pagelen=100
```

Assess: pending reviewers (participants with `approved:false`), open tasks (`task_count`), unresolved comments, CI status. If no PR exists, report "no PR created yet".

> Server/DC: add merge check `GET .../pull-requests/{id}/merge` for `canMerge` + `vetoes[]`.

---

## Scenario 18 — Branch Lifecycle (creation to merge time)

Measure time from branch creation to merge for completed branches.

**2 requests:**
```
# Step 1 — Merged PRs (1 request)
GET /2.0/repositories/{workspace}/{repo}/pullrequests?state=MERGED&pagelen=50

# Step 2 — For each PR, first commit date (batch, or use PR created_on as proxy)
# If precise branch creation needed:
GET /2.0/repositories/{workspace}/{repo}/commits?include={source_branch}&exclude={dest_branch}&pagelen=1&sort=date
# → oldest commit = branch creation date (approximation)
```

Compute per PR: `merge_time = updated_on - created_on` (PR lifetime) or `updated_on - first_commit_date` (branch lifetime). Aggregate: average, median, P90 cycle time.

> Server/DC: `state=MERGED`, timestamps in `createdDate`/`updatedDate` (Unix ms → divide by 1000).

---

## Scenario 19 — Version/Release Stats (Bitbucket)

Analyze a release by comparing two tags (or tag vs previous tag on main).

**3 requests:**
```
# Step 1 — List recent tags to identify the version range (1 request, cacheable)
GET /2.0/repositories/{workspace}/{repo}/refs/tags?pagelen=10&sort=-name

# Step 2 — Commits between two tags (1 request)
GET /2.0/repositories/{workspace}/{repo}/commits?include={tag_new}&exclude={tag_old}&pagelen=200

# Step 3 — Diffstat between tags (1 request)
GET /2.0/repositories/{workspace}/{repo}/diffstat/{tag_old}..{tag_new}?pagelen=200
```

From step 2: commit count, unique authors, date range, merge commits (PRs merged). From step 3: files changed, lines added/removed. Identify: features (merge commits from feature branches), fixes, contributors.

Alternative: if releases are merge-based (release branch merged to main), use the merge commit's parents to identify the range.

> Server/DC: step 2 = `GET .../commits?since={tag_old}&until={tag_new}`, step 3 = `GET .../compare/diff?from={tag_new}&to={tag_old}`.

---

## Scenario 20 — PR Cycle Time Dashboard

Aggregate PR metrics across a time window for team performance analysis.

**1-2 requests:**
```
# Step 1 — All merged PRs in a time window (1 request, paginate if needed)
GET /2.0/repositories/{workspace}/{repo}/pullrequests?state=MERGED&pagelen=50
# Filter client-side: updated_on >= {start_date}

# Step 2 — If need reviewer response time, fetch activity per PR
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/activity?pagelen=50
```

Compute: PR count, avg/median/P90 time to merge, avg time to first review (from activity log: first approval or comment after creation), PRs merged without review, PRs with changes_requested cycles.

> Server/DC: timestamps are Unix ms. Use `&order=NEWEST` to get recent PRs first.

---

## Request Count Summary

| # | Scenario | Requests |
|---|----------|----------|
| 1 | Daily Summary | 1 |
| 2 | Sprint Review | 1 (+1 cached) |
| 3 | Release Notes | 1-2 |
| 4 | Dependency Graph | 3 max |
| 5 | Impact Analysis | 2 |
| 6 | Triage | 1 (+1 cached) |
| 7 | Confluence Doc | 3 |
| 8 | Page Update | 2 |
| 9 | Velocity Report | 2 |
| 10 | Backlog Health | 1 |
| 11 | Cross-Project Dashboard | 1 (+N cached) |
| 12 | Cumulative Flow | 2 |
| 13 | Deps (Version) | 2 |
| 14 | Deps (Sprint) | 2 |
| 15 | Open PR Analysis | 1-2 |
| 16 | Branch Analysis | 2 |
| 17 | Branch Remaining Work | 2-3 |
| 18 | Branch Lifecycle | 2 |
| 19 | Version/Release Stats | 3 |
| 20 | PR Cycle Time Dashboard | 1-2 |
