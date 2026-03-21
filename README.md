# Atlassian Skill — Direct REST API for Jira and Confluence

A skill to interact directly with **Jira** and **Confluence** from your AI assistant, without Docker, without an MCP server, without any external process. The agent makes direct HTTP calls to the Atlassian REST APIs using your credentials.

---

## What This Skill Can Do

**Jira**
- Search issues with JQL, read full details, create, update, change status
- Reconstruct the full dependency graph of a ticket (blocks / blocked by, subtasks, epic)
- List all issues in a version to prepare a release or go/no-go decision
- Manage epics, sprints, backlog, and boards
- View changelog, SLA metrics, worklogs

**Confluence**
- Search pages with CQL, read, create, update
- Add comments and labels, manage attachments
- Navigate the hierarchy (child pages, parent page, history)

**Built-in Safety**
- Every write operation is preceded by a summary and requires explicit confirmation
- Jira issue deletion is disabled (irreversible — replaced by a transition to "Cancelled")
- Credentials never appear in plain text in the conversation

---

## Prerequisites

- An Atlassian Cloud account **or** access to a Jira / Confluence Server (v8.14+ / v6.0+)
- An Atlassian API token: [id.atlassian.com/manage-profile/security/api-tokens](https://id.atlassian.com/manage-profile/security/api-tokens)
- An AI assistant compatible with the Agent Skills standard: **Claude Code**, **GitHub Copilot** (VS Code, CLI, coding agent)

---

## Installation

### Step 1 — Install the Skill

Choose the location based on your use case, then unzip directly into it:

```bash
# For a shared project (Claude Code + Copilot, this project only)
mkdir -p .github/skills/atlassian
unzip atlassian.skill -d .github/skills/atlassian

# For personal use with Claude Code (all your projects)
mkdir -p ~/.claude/skills/atlassian
unzip atlassian.skill -d ~/.claude/skills/atlassian

# For personal use with GitHub Copilot (all your projects)
mkdir -p ~/.copilot/skills/atlassian
unzip atlassian.skill -d ~/.copilot/skills/atlassian
```

> The folder must be named **`atlassian`** — this is the name the agent uses to load the skill.

### Step 2 — Configure Credentials

**Option A — Environment variables** (recommended)

Add to your `~/.zshrc` or `~/.bashrc`:

```bash
export JIRA_URL="https://your-company.atlassian.net"
export JIRA_USERNAME="your.email@company.com"
export JIRA_API_TOKEN="your_api_token"
# CONFLUENCE_URL and CONFLUENCE_API_TOKEN inherit from Jira by default
```

**Option B — `.env` file in the project** (never commit)

Copy and fill in the provided template:

```bash
cp .github/skills/atlassian/scripts/.env.atlassian.template .env.atlassian
# Edit .env.atlassian with your values
```

Then add to `.gitignore`:
```
.env.atlassian
.env
```

**Option C — Automatic script** (smart resolution from all sources)

```bash
# In your terminal or in an agent hook
source .github/skills/atlassian/scripts/resolve-credentials.sh
# Exports: ATLASSIAN_AUTH_HEADER, ATLASSIAN_AUTH_MODE (cloud|server), ATLASSIAN_API_VERSION (2|3)
```

**For Server / Data Center**, use a personal access token (PAT):
```bash
export JIRA_URL="https://jira.internal.company.com"
export JIRA_PERSONAL_TOKEN="your_personal_access_token"
export CONFLUENCE_PERSONAL_TOKEN="your_personal_access_token"
```

> The script automatically detects the mode (Cloud vs Server/DC) and generates the appropriate header (Basic or Bearer).

---

## Verifying the Installation

### Claude Code
```bash
claude --list-skills
# → atlassian should appear in the list
```

### GitHub Copilot (VS Code)
Type `/` in the Copilot Chat panel — the `atlassian` skill should appear in the menu.

### GitHub Copilot CLI
```bash
gh copilot skills list
# → atlassian should appear in the list
```

---

## First Test

### Connectivity test (optional)

Verify that credentials work before using the skill:

```bash
bash .github/skills/atlassian/scripts/test-connection.sh
```

### Test with the agent

Once installed, simply ask:

> "What Jira projects are available?"

The agent resolves credentials automatically and makes the call. No additional configuration is needed.

More examples to test:
- "Show me my in-progress issues"
- "What is the dependency graph of PROJ-123?"
- "List the pages in the DEV space in Confluence"

---

## GitHub Copilot — Coding Agent (GitHub.com)

To use this skill with the Copilot coding agent on GitHub.com, credentials must be configured as secrets in the repository's `copilot` environment:

1. Go to **Repository Settings → Environments → New environment** → name it `copilot`
2. Add **secrets**: `JIRA_TOKEN`, `ATLASSIAN_USER`
3. Add **variables**: `JIRA_URL`

These values are automatically injected into the agent's environment on each run.

---

## Skill Structure

```
atlassian/
├── README.md                          ← this file
├── SKILL.md                           ← entry point, rules, quick reference
├── .gitignore                         ← protects sensitive files
├── references/
│   ├── jira-api.md                    ← all Jira endpoints (53 endpoints, 11 sections)
│   ├── confluence-api.md              ← all Confluence endpoints (24 endpoints + API v2 note)
│   ├── workflows.md                   ← 8 complete scenarios (release, graph, sprint…)
│   ├── auth.md                        ← curl examples, encoding, common errors
│   └── install.md                     ← detailed installation guide
└── scripts/
    ├── resolve-credentials.sh         ← automatic credential resolution (Cloud + Server/DC)
    ├── test-connection.sh             ← connectivity verification
    ├── build.sh                       ← .skill archive builder
    ├── .env.atlassian.template        ← configuration file template
    └── .gitignore                     ← protects local .env files
```

---

## Compatibility

| Agent | Read | Write | Recommended Credentials |
|---|---|---|---|
| Claude Code | ✅ | ✅ | Env variables or `.env.atlassian` |
| GitHub Copilot — agent mode (VS Code) | ✅ | ✅ | Shell env variables |
| GitHub Copilot CLI | ✅ | ✅ | Shell env variables |
| GitHub Copilot — coding agent (GitHub.com) | ✅ | ✅ | `copilot` environment secrets |
| Claude.ai | ✅ (read) | ❌ | Ask the user |

> **Note**: write operations (POST/PUT/DELETE) require `bash_tool` to execute `curl`. On Claude.ai, only reading via `web_fetch` is available.

---

## License

MIT — see `SKILL.md`
