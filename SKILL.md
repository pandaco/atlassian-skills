---
name: atlassian-skills
description: >-
  Jira, Confluence, and Bitbucket REST APIs — search, create, update, transition
  issues; manage pages, comments, sprints, epics, filters; analyze PRs, branches,
  velocity, cumulative flow, cross-project dependencies, backlog health, release
  stats. Direct HTTPS, no Docker/MCP.
argument-hint: "[project key, issue key, repo slug, or Confluence space key]"
user-invocable: true
disable-model-invocation: false
license: MIT
---

# Atlassian Skill

Direct HTTPS calls to Jira, Confluence, and Bitbucket REST APIs.

## Rules

### Confirmation protocol

Any POST/PUT/DELETE operation requires: (1) display summary of action + impact, (2) wait for explicit user confirmation, (3) proceed. Skip only if user said "without confirmation" or "directly".

### Restricted operations

| Operation | Rule |
|---|---|
| `DELETE /issue/{key}` | **Removed.** Use transition to Cancelled. |
| Sprint close (`state=closed`) | Show incomplete issues first. |
| Bulk create/reorder | Show full list first. |
| `DELETE` issueLink / page / attachment | Show details first. |
| PR merge / decline | Show PR summary and review status first. |

### Credential security

**Never display tokens, auth headers, or `*_TOKEN` / `*_PASSWORD` variables in the conversation.**

Use `scripts/atlassian-curl.sh` for all API calls — it injects credentials internally:
```bash
bash scripts/atlassian-curl.sh --service jira GET /rest/api/3/issue/PROJ-123
bash scripts/atlassian-curl.sh --service jira --body-only POST /rest/api/3/issue '{"fields":{...}}'
bash scripts/atlassian-curl.sh --service confluence GET /wiki/rest/api/space?limit=10
bash scripts/atlassian-curl.sh --service bitbucket GET /2.0/repositories/{workspace}/{repo}/pullrequests?state=OPEN
```

The wrapper handles: Cloud/Server-DC routing, API version normalization, Confluence `/wiki` prefix, SSL, 429 retry.

If wrapper unavailable, use raw curl but always redact Authorization in conversation output.

Credential resolution: `source scripts/resolve-credentials.sh` (silent, never echo output).

### Error handling

Never retry without diagnosing. Key codes: 401=check credentials, 403=permissions, 404=check key/ID, 409=re-fetch version then retry, 429=wait `Retry-After` seconds (max 2 retries).

### Response handling

Never dump raw JSON. Extract and present as list/table:
- Jira: `key, summary, status.name, assignee.displayName, priority.name`
- Confluence: `id, title, space.key, version.number, _links.webui`
- Bitbucket PR: `id, title, state, source.branch.name, author, created_on, approvals`

## Optimization

**Fields**: always use `fields=` param. Minimal: `summary,status,priority,assignee`. Full: add `issuelinks,subtasks,parent,fixVersions,labels,components,customfield_10016`.

**Batching**: never fetch issues one by one — use `jql=issue in (K1,K2,K3)`.

**JQL shortcuts**: `sprint in openSprints() AND project=PROJ` replaces board→sprint→issues chain (3 req → 1). `fixVersion="v1.0" ORDER BY statusCategory ASC` replaces separate done/undone queries.

**Caching** (per conversation): board IDs, sprint IDs, project keys, custom field IDs, issue types, link types, `/myself`, workspace/repo slugs.

**Dependencies**: max 3 requests for 3-level graph (root → batch linked → batch newly discovered).

**Confluence expand**: listing=none, update=`version,body.storage`, read=`body.view`.

**Bitbucket pagination**: Cloud uses `page`/`pagelen` + follow `next` URL. Server/DC uses `start`/`limit` + check `isLastPage`.

## Reference Files

| File | Content |
|---|---|
| `references/jira-api.md` | 71 endpoints — issues, comments, links, epics, sprints, projects, versions, fields, worklogs, users, Service Desk, filters, cross-project, backlog/sprint health, velocity, CFD |
| `references/confluence-api.md` | 24 endpoints — search, pages, comments, labels, attachments |
| `references/bitbucket-api.md` | 30+ endpoints — repositories, PRs (list/detail/diff/merge/approve), branches, tags, commits, diffs, compare |
| `references/workflows.md` | 20 scenarios — Jira (standup, sprint, release, deps, health), Confluence (doc, update), Bitbucket (PR analysis, branch analysis, remaining work, lifecycle, release stats, PR dashboard) |
| `references/auth.md` | Encoding, error examples |
| `references/install.md` | Installation guide |

Consult reference files on demand for endpoint details, JSON bodies, and workflow steps.
