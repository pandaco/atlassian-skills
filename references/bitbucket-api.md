# Bitbucket REST API Reference

Cloud: `Authorization: Basic base64(username:app_password)` — `https://api.bitbucket.org/2.0/`
Server/DC: `Authorization: Bearer PAT` — `{BASE_URL}/rest/api/1.0/`

> POST/PUT/DELETE → confirmation required (see SKILL.md).
> Server/DC differences noted inline with `> Server/DC:` markers.

## Pagination

Cloud: `?page=1&pagelen=25` — follow `next` URL in response. Results in `values`.
Server/DC: `?start=0&limit=25` — check `isLastPage`, use `nextPageStart`. Results in `values`.

## Key naming differences

| Aspect | Cloud | Server/DC |
|---|---|---|
| PR path | `pullrequests` | `pull-requests` |
| Activity path | `activity` | `activities` |
| Branch ref | `"main"` | `"refs/heads/main"` |
| Source/dest | `source.branch.name` | `fromRef.id` |
| Commit ID field | `hash` | `id` |
| Timestamps | ISO-8601 (`created_on`) | Unix ms (`createdDate`) |
| Reviewer in create | `{"uuid":"..."}` | `{"user":{"name":"..."}}` |

---

## 1 — Repositories

```
GET /2.0/repositories/{workspace}?role=member&page=1&pagelen=25
```
> Server/DC: `GET /rest/api/1.0/projects/{project}/repos?start=0&limit=25`

Key fields: `slug`, `full_name`, `project.key`, `links.clone`, `mainbranch.name`.

---

## 2 — Pull Requests

### List PRs
```
GET /2.0/repositories/{workspace}/{repo}/pullrequests?state=OPEN&pagelen=25
```
States: `OPEN`, `MERGED`, `DECLINED`, `SUPERSEDED`.
> Server/DC: `GET /rest/api/1.0/projects/{project}/repos/{repo}/pull-requests?state=OPEN&limit=25`
> Server/DC states: `OPEN`, `MERGED`, `DECLINED`, `ALL`. Add `&order=NEWEST` or `&at=refs/heads/main` (target filter).

Key fields: `id`, `title`, `state`, `source.branch.name`, `destination.branch.name`, `author.display_name`, `created_on`, `updated_on`, `comment_count`, `task_count`.
> Server/DC: `fromRef.displayId`, `toRef.displayId`, `author.user.displayName`, `createdDate`, `updatedDate`.

### Get PR detail
```
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}
```
> Server/DC: `GET /rest/api/1.0/projects/{project}/repos/{repo}/pull-requests/{id}`

Reviewers: Cloud `participants[]` with `role:"REVIEWER"`, `approved:true/false`, `state:"approved"/"changes_requested"`. Server/DC `reviewers[]` with `approved`, `status:"APPROVED"/"UNAPPROVED"/"NEEDS_WORK"`.

### PR diffstat
```
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/diffstat?pagelen=100
```
Response: `status` (added/removed/modified/renamed), `old.path`, `new.path`, `lines_added`, `lines_removed`.
> Server/DC: `GET .../pull-requests/{id}/changes?start=0&limit=100` — returns file paths with `changeScope`.

### PR commits
```
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/commits?pagelen=100
```
> Server/DC: `GET .../pull-requests/{id}/commits?start=0&limit=100`

### PR comments
```
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/comments?pagelen=50
```
> Server/DC: `GET .../pull-requests/{id}/comments?start=0&limit=50` (or `/activities` for full activity log)

### PR activity
```
GET /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/activity?pagelen=50
```
> Server/DC: `GET .../pull-requests/{id}/activities?start=0&limit=50`

### Merge check (Server/DC only)
> Server/DC: `GET .../pull-requests/{id}/merge` → `canMerge`, `vetoes[]` (blocking conditions).
> Cloud: no dedicated endpoint — attempt merge and handle errors.

### Create PR ⚠️
```
POST /2.0/repositories/{workspace}/{repo}/pullrequests
```
Body: `{"title":"...","description":"...","source":{"branch":{"name":"feature"}},"destination":{"branch":{"name":"main"}},"reviewers":[{"uuid":"..."}],"close_source_branch":true}`
> Server/DC: `POST .../pull-requests` — Body: `{"title":"...","description":"...","fromRef":{"id":"refs/heads/feature"},"toRef":{"id":"refs/heads/main"},"reviewers":[{"user":{"name":"username"}}]}`

### Update PR ⚠️
```
PUT /2.0/repositories/{workspace}/{repo}/pullrequests/{id}
```
Partial update supported.
> Server/DC: `PUT .../pull-requests/{id}` — requires current `version` field for optimistic locking.

### Merge PR ⚠️
```
POST /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/merge
```
Body: `{"merge_strategy":"merge_commit"}` — options: `merge_commit`, `squash`, `fast_forward`.
> Server/DC: `POST .../pull-requests/{id}/merge?version={version}`

### Decline PR ⚠️
```
POST /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/decline
```
> Server/DC: `POST .../pull-requests/{id}/decline?version={version}`

### Approve / Unapprove ⚠️
```
POST   /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/approve
DELETE /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/approve
```
> Server/DC: same pattern with `pull-requests`.

### Add comment ⚠️
```
POST /2.0/repositories/{workspace}/{repo}/pullrequests/{id}/comments
```
Body: `{"content":{"raw":"Comment text"}}`
> Server/DC: `POST .../pull-requests/{id}/comments` — Body: `{"text":"Comment text"}`

---

## 3 — Branches & Tags

### List branches
```
GET /2.0/repositories/{workspace}/{repo}/refs/branches?pagelen=25&sort=-target.date
```
Filter: `q=name ~ "feature"`. Key fields: `name`, `target.hash`, `target.date`, `target.message`.
> Server/DC: `GET .../branches?filterText=feature&orderBy=MODIFICATION&limit=25` — fields: `displayId`, `latestCommit`, `isDefault`.

### Get branch
```
GET /2.0/repositories/{workspace}/{repo}/refs/branches/{name}
```
> Server/DC: no single-branch endpoint — use `?filterText={name}&limit=1`.

### List tags
```
GET /2.0/repositories/{workspace}/{repo}/refs/tags?pagelen=25&sort=-name
```
Key fields: `name`, `target.hash`, `target.date`, `message` (annotated tags).
> Server/DC: `GET .../tags?filterText=...&orderBy=MODIFICATION&limit=25` — fields: `displayId`, `latestCommit`.

### Get tag
```
GET /2.0/repositories/{workspace}/{repo}/refs/tags/{name}
```
> Server/DC: no single-tag endpoint — use `?filterText={name}&limit=1`.

---

## 4 — Commits & Diffs

### Commits on a branch
```
GET /2.0/repositories/{workspace}/{repo}/commits/{branch}?pagelen=25
```
> Server/DC: `GET .../commits?until={branch}&limit=25`

### Commits between two refs (branch vs main)
```
GET /2.0/repositories/{workspace}/{repo}/commits?include={branch}&exclude={main}&pagelen=50
```
> Server/DC: `GET .../commits?since={main}&until={branch}&limit=50` (since=exclusive, until=inclusive)

Key fields: Cloud `hash`, `message`, `date`, `author.user`. Server/DC `id`, `message`, `authorTimestamp`, `author`.

### Get commit detail
```
GET /2.0/repositories/{workspace}/{repo}/commit/{hash}
```
> Server/DC: `GET .../commits/{commitId}`

### Diffstat between refs
```
GET /2.0/repositories/{workspace}/{repo}/diffstat/{main}..{branch}?pagelen=100
```
Response: `status`, `old.path`, `new.path`, `lines_added`, `lines_removed`.
> Server/DC: `GET .../compare/diff?from={branch}&to={main}` or `.../changes?since={main}&until={branch}`

### Full diff between refs
```
GET /2.0/repositories/{workspace}/{repo}/diff/{main}..{branch}
```
> Server/DC: `GET .../compare/diff?from={branch}&to={main}`
