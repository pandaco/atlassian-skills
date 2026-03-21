# Development Guide — atlassian-skills

This document describes the internal architecture of the skill, conventions for adding endpoints, and the process for maintaining the project.

---

## Project Structure

```
atlassian-skills/
├── SKILL.md                    # Agent entry point — loaded into context on invocation
├── README.md                   # User-facing installation and usage guide
├── DEVELOPMENT.md              # This file — maintainer guide
├── .gitignore                  # Protects .env files and build artifacts
├── references/
│   ├── jira-api.md             # 71 Jira endpoints across 14 sections
│   ├── confluence-api.md       # 24 Confluence endpoints across 6 sections
│   ├── bitbucket-api.md        # 30+ Bitbucket endpoints across 4 sections
│   ├── workflows.md            # 20 complete multi-step workflow scenarios
│   ├── auth.md                 # curl examples, encoding, error codes
│   └── install.md              # Installation guide per agent type
└── scripts/
    ├── atlassian-curl.sh       # Unified HTTP client (jira + confluence + bitbucket, cloud + server/dc)
    ├── resolve-credentials.sh  # Credential resolution (source, not execute)
    ├── check-services.sh       # Service health check — outputs JSON
    ├── test-connection.sh      # Human-readable connectivity test
    ├── build.sh                # Builds atlassian.skill zip archive
    ├── .env.atlassian.template # Credential template (committed, safe)
    └── .gitignore              # Protects local .env files
```

---

## How the Skill Works

1. The agent loads `SKILL.md` into its context when the skill is invoked.
2. `SKILL.md` contains rules (confirmation protocol, error handling, rate limiting) and pointers to `references/`.
3. The agent reads reference files on demand — they are not pre-loaded.
4. Scripts (`scripts/`) are bash utilities for humans and CI/CD, not used directly by the agent.

---

## Endpoint Inventory

### Jira (`references/jira-api.md`)

| Section | Endpoints | Operations |
|---------|-----------|------------|
| Issues | 8 | READ: search (JQL), get, changelog — WRITE: create, bulk create, update, transition |
| Comments | 3 | READ: list — WRITE: add, edit |
| Links | 6 | READ: types, list, remote links — WRITE: create, delete |
| Epics | 6 | READ: get, list issues, list epics, orphans — WRITE: edit, move/remove issues |
| Sprints & Backlog | 7 | READ: boards, sprints, issues, backlog — WRITE: create sprint, add/move issues |
| Projects & Versions | 5 | READ: projects, versions, components, issues by version — WRITE: create version |
| Fields & Metadata | 3 | READ: custom fields, select options, issue types |
| Worklogs | 2 | READ: list — WRITE: add |
| Users & Watchers | 4 | READ: profile, watchers — WRITE: add/remove watchers |
| Service Desk | 3 | READ: find desk, list queues, queue issues |
| Metrics & Dev | 2 | READ: SLA via changelog, dev info (GitHub links) |
| Saved Filters | 7 | READ: favourites, search, get, execute — WRITE: create, update, delete |
| Cross-Project Analysis | 4 | READ: multi-project search, cross-project deps (version), cross-project deps (sprint), multi-project dashboard |
| Backlog & Sprint Health | 4 | READ: backlog health audit, sprint health indicators, velocity, cumulative flow |

**Total: 71 endpoints** — 46 READ, 25 WRITE

### Confluence (`references/confluence-api.md`)

| Section | Endpoints | Operations |
|---------|-----------|------------|
| Search | 2 | READ: CQL search, user search |
| Reading Pages | 5 | READ: page, list pages in space, child pages, version history, list spaces |
| Creating/Editing Pages | 4 | READ: (GET before update) — WRITE: create, update, move, delete |
| Comments | 3 | READ: list — WRITE: add, reply |
| Labels | 3 | READ: list — WRITE: add, delete |
| Attachments | 3 | READ: list — WRITE: upload, delete |

**Total: 24 endpoints** — 16 READ, 8 WRITE

### Bitbucket (`references/bitbucket-api.md`)

| Section | Endpoints | Operations |
|---------|-----------|------------|
| Repositories | 1 | READ: list repos |
| Pull Requests | 14 | READ: list, detail, diffstat, commits, comments, activity, merge check — WRITE: create, update, merge, decline, approve, unapprove, comment |
| Branches & Tags | 4 | READ: list branches, get branch, list tags, get tag |
| Commits & Diffs | 5 | READ: branch commits, compare commits, commit detail, diffstat, full diff |

**Total: 24 endpoints** — 13 READ, 11 WRITE

> All Bitbucket endpoints document both Cloud (`/2.0/`) and Server/DC (`/rest/api/1.0/`) paths inline.

---

## Adding a New Endpoint

1. **Identify the section** — find the relevant section in `references/jira-api.md`, `references/confluence-api.md`, or `references/bitbucket-api.md`.

2. **Add a curl example** following the existing format:
   ```markdown
   #### 1.X — Operation Name
   ```bash
   curl -s -X METHOD "${ATLASSIAN_JIRA_URL}/rest/api/3/..." \
     -H "Authorization: ${ATLASSIAN_AUTH_HEADER}" \
     -H "Accept: application/json"
   ```
   **Response key fields:** `field1`, `field2`, `field3`
   ```

3. **Label it READ or WRITE** in a comment if the operation type is ambiguous.

4. **If it's a WRITE operation**, add it to the restricted/removed table in `SKILL.md` if it's irreversible or high-impact.

5. **Add a workflow** in `references/workflows.md` if the endpoint enables a common multi-step scenario.

6. **Update the quick reference** in `SKILL.md` if it's a frequently used endpoint.

---

## Conventions

### `atlassian-curl.sh` — unified HTTP client

The agent uses this wrapper for all API calls. It handles per-service routing:

| Service | Cloud | Server/DC |
|---------|-------|-----------|
| `jira` | `ATLASSIAN_JIRA_URL` + `ATLASSIAN_AUTH_HEADER` (Basic) | idem + `ATLASSIAN_AUTH_HEADER` (Bearer) |
| `confluence` | `ATLASSIAN_CONFLUENCE_URL` + `ATLASSIAN_CONFLUENCE_AUTH_HEADER` (Basic) | idem + `ATLASSIAN_CONFLUENCE_AUTH_HEADER` (Bearer, may differ from Jira) |
| `bitbucket` | `ATLASSIAN_BITBUCKET_URL` + `ATLASSIAN_BITBUCKET_AUTH_HEADER` (Basic) | idem + `ATLASSIAN_BITBUCKET_AUTH_HEADER` (Bearer) |

Path normalization done by the wrapper:
- **Jira**: `/rest/api/{any_version}/...` → `/rest/api/${ATLASSIAN_API_VERSION}/...` (3 for Cloud, 2 for Server/DC)
- **Jira Agile**: `/rest/agile/1.0/...` → unchanged (fixed version)
- **Confluence Cloud**: `/rest/api/...` or `/api/v2/...` → `/wiki/rest/api/...` or `/wiki/api/v2/...`
- **Confluence Server/DC**: `/wiki/rest/api/...` → `/rest/api/...` (strips `/wiki`)
- **Bitbucket**: no path normalization — Cloud (`/2.0/`) and Server/DC (`/rest/api/1.0/`) paths are fundamentally different

Retry behavior: 429 → read `Retry-After` header → sleep → retry up to 2 times.

Output modes:
- Default: `HTTP <code>\n<body>\n[ERROR: ...]` — for scripts/diagnostics
- `--body-only`: just the JSON body to stdout, errors to stderr — for agent parsing

Credentials are injected inside the script and never appear in stdout.

Credential caching: resolved credentials are written to `/tmp/.atlassian-creds-${UID}` (mode 600) and reused for 5 minutes, avoiding repeated .env parsing and base64 encoding.

Limitations:
- **Multipart uploads** (Confluence attachments via `-F "file=@..."`) are not supported — use raw curl
- **URL encoding** of query parameters is the caller's responsibility

### Script conventions (`scripts/`)

- Scripts that export variables must be **sourced**, not executed: `source scripts/resolve-credentials.sh`
- Scripts that produce output (check-services, test-connection) must be **executed**: `bash scripts/check-services.sh`
- All scripts use `set -euo pipefail`
- `.env` files are loaded via `_load_dotenv()` — never via `source` (security)
- Use per-service curl opts: `${ATLASSIAN_JIRA_CURL_OPTS:-}` for Jira, `${ATLASSIAN_CONFLUENCE_CURL_OPTS:-}` for Confluence, `${ATLASSIAN_BITBUCKET_CURL_OPTS:-}` for Bitbucket
- `ATLASSIAN_CURL_OPTS` is kept for backward compatibility (applies to all services)

### Credential variable naming

| Variable | Purpose |
|----------|---------|
| `ATLASSIAN_JIRA_URL` | Normalized Jira base URL (no trailing slash) |
| `ATLASSIAN_JIRA_USER` | Jira username / email |
| `ATLASSIAN_JIRA_TOKEN` | Jira API token or PAT |
| `ATLASSIAN_CONFLUENCE_URL` | Normalized Confluence base URL |
| `ATLASSIAN_CONFLUENCE_USER` | Confluence username / email |
| `ATLASSIAN_CONFLUENCE_TOKEN` | Confluence API token or PAT |
| `ATLASSIAN_AUTH_HEADER` | Pre-computed `Basic ...` or `Bearer ...` (Jira) |
| `ATLASSIAN_CONFLUENCE_AUTH_HEADER` | Pre-computed header for Confluence (may differ from Jira on Server/DC) |
| `ATLASSIAN_AUTH_MODE` | `cloud` or `server` |
| `ATLASSIAN_API_VERSION` | `3` (Cloud) or `2` (Server/DC) |
| `ATLASSIAN_JIRA_AVAILABLE` | `true` / `false` |
| `ATLASSIAN_CONFLUENCE_AVAILABLE` | `true` / `false` |
| `ATLASSIAN_JIRA_CURL_OPTS` | Per-service curl flags for Jira (e.g. `--insecure`) |
| `ATLASSIAN_CONFLUENCE_CURL_OPTS` | Per-service curl flags for Confluence |
| `ATLASSIAN_BITBUCKET_URL` | Normalized Bitbucket base URL (Cloud: `https://api.bitbucket.org`) |
| `ATLASSIAN_BITBUCKET_USER` | Bitbucket username |
| `ATLASSIAN_BITBUCKET_TOKEN` | Bitbucket app password (Cloud) or PAT (Server/DC) |
| `ATLASSIAN_BITBUCKET_AUTH_HEADER` | Pre-computed header for Bitbucket |
| `ATLASSIAN_BITBUCKET_AVAILABLE` | `true` / `false` |
| `ATLASSIAN_BITBUCKET_MODE` | `cloud` or `server` |
| `ATLASSIAN_BITBUCKET_CURL_OPTS` | Per-service curl flags for Bitbucket |
| `ATLASSIAN_CURL_OPTS` | Global curl flags (backward compatibility) |

### Reference file conventions

- One section per resource type (issues, comments, links…)
- Each endpoint: method + path + minimal curl example + key response fields
- ADF bodies documented inline in the section where they're used
- Server/DC differences noted inline as `> Server/DC: use /rest/api/2/ — no ADF`

---

## Building a Release

```bash
bash scripts/build.sh
```

Produces `atlassian.skill` at the project root — a zip archive containing all required files, excluding `.env*` (except the template) and `.DS_Store`.

The archive is ready to be distributed and installed by users via:
```bash
unzip atlassian.skill -d .github/skills/atlassian/
```

---

## Testing Credentials

```bash
# JSON output for scripts/agents
bash scripts/check-services.sh

# Human-readable diagnostic
bash scripts/test-connection.sh
```

`check-services.sh` exits 0 if at least one service is reachable, 1 if none.

---

## Compatibility Matrix

| Agent | Skill loading | Script execution |
|-------|--------------|-----------------|
| Claude Code (project) | `.github/skills/atlassian/SKILL.md` | Bash via tool use |
| Claude Code (personal) | `~/.claude/skills/atlassian/SKILL.md` | Bash via tool use |
| GitHub Copilot VS Code | `.github/skills/atlassian/SKILL.md` | Limited |
| GitHub Copilot Coding Agent | `.github/skills/atlassian/SKILL.md` | Via `copilot` environment secrets |
| GitHub Copilot CLI | `~/.config/github-copilot/skills/atlassian/SKILL.md` | Limited |
