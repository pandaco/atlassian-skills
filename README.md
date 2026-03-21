# Atlassian Skill

> Talk to Jira, Confluence, and Bitbucket from your AI agent.
> No Docker. No MCP server. No external process. Just direct REST API calls.

Works with **Claude Code** and **GitHub Copilot** (VS Code, CLI, coding agent).

---

## What can it do?

| Jira | Confluence | Bitbucket |
|------|------------|-----------|
| Search with JQL, create, update, transition issues | Search with CQL, create, update pages | List PRs, branches, commits |
| Dependency graphs, epics, sprints, boards | Comments, labels, attachments | Create PRs, approve, merge |
| Release notes, velocity, backlog health | Page hierarchy, history | Diffs, branch analysis, release stats |

**71 Jira endpoints. 24 Confluence endpoints. 24+ Bitbucket endpoints. 20 ready-to-use workflow scenarios.**

Cloud and Server/Data Center. Zero dependencies beyond `bash` and `curl`.

---

## Quick Start

### 1. Install

```bash
# Shared project (Claude Code + Copilot)
mkdir -p .github/skills/atlassian
unzip atlassian.skill -d .github/skills/atlassian

# Personal — Claude Code (all projects)
mkdir -p ~/.claude/skills/atlassian
unzip atlassian.skill -d ~/.claude/skills/atlassian

# Personal — GitHub Copilot (all projects)
mkdir -p ~/.copilot/skills/atlassian
unzip atlassian.skill -d ~/.copilot/skills/atlassian
```

### 2. Configure credentials

Credentials go in `~/.atlassian/credentials` — not in your shell profile.

```bash
mkdir -p ~/.atlassian
cp scripts/.env.atlassian.template ~/.atlassian/credentials
chmod 600 ~/.atlassian/credentials
```

Then edit the file:

```ini
# Cloud
JIRA_URL=https://your-company.atlassian.net
JIRA_USERNAME=your.email@company.com
JIRA_API_TOKEN=your_api_token
```

> Need a token? [Generate one here](https://id.atlassian.com/manage-profile/security/api-tokens).

<details>
<summary>Server / Data Center</summary>

```ini
JIRA_URL=https://jira.internal.company.com
JIRA_PERSONAL_TOKEN=your_jira_pat
```

The skill auto-detects Cloud vs Server/DC and uses the right auth method.
</details>

<details>
<summary>Other credential locations</summary>

The skill resolves credentials from (first match wins): environment variables, `~/.atlassian/credentials`, `.env.atlassian`, `.env`, `.env.local`.

See [references/install.md](references/install.md) for details.
</details>

### 3. Verify

```bash
# Claude Code
claude --list-skills

# Copilot VS Code — type / in the chat panel

# Connectivity test
bash .github/skills/atlassian/scripts/test-connection.sh
```

### 4. Use it

Just ask your agent:

- *"What Jira projects are available?"*
- *"Show me my in-progress issues"*
- *"What is the dependency graph of PROJ-123?"*
- *"List open PRs on the backend repo"*
- *"Create a Confluence page summarizing the last sprint"*

---

## Safety

Every write operation shows a summary and waits for your explicit confirmation before executing.

- Issue deletion is **disabled** (replaced by transition to "Cancelled")
- Credentials are **never** displayed in the conversation
- Auth tokens are cached locally (mode 600, 5-minute TTL)

---

## Copilot Coding Agent (GitHub.com)

For the coding agent running on GitHub infrastructure:

1. **Repository Settings** > Environments > create `copilot`
2. Add secrets: `JIRA_TOKEN`, `ATLASSIAN_USER`
3. Add variable: `JIRA_URL`

---

## Compatibility

| Agent | Read | Write | Credentials |
|-------|:----:|:-----:|-------------|
| Claude Code | yes | yes | `~/.atlassian/credentials` |
| Copilot — VS Code | yes | yes | `~/.atlassian/credentials` |
| Copilot — CLI | yes | yes | `~/.atlassian/credentials` |
| Copilot — coding agent | yes | yes | `copilot` environment secrets |
| Claude.ai | yes | no | ask the user |

---

## Project Structure

```
atlassian/
├── SKILL.md                        # Entry point loaded by the agent
├── references/
│   ├── jira-api.md                 # 71 endpoints, curl examples
│   ├── confluence-api.md           # 24 endpoints, XHTML format
│   ├── bitbucket-api.md            # 24+ endpoints, Cloud + Server/DC
│   ├── workflows.md                # 20 multi-step scenarios
│   ├── auth.md                     # Auth details and error codes
│   └── install.md                  # Detailed installation guide
└── scripts/
    ├── atlassian-curl.sh           # HTTP client (routing, retry, auth)
    ├── resolve-credentials.sh      # Multi-source credential resolution
    ├── test-connection.sh          # Connectivity check
    ├── check-services.sh           # Health check (JSON output)
    ├── build.sh                    # Builds .skill archive
    └── .env.atlassian.template     # Config template
```

---

MIT
