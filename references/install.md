# Installation

## 1. Install the skill

The recommended approach is **user-level** (global) — the skill is available in all your projects, credentials are configured once.

### User-level (all projects)

```bash
# Claude Code
mkdir -p ~/.claude/skills/atlassian
unzip atlassian.skill -d ~/.claude/skills/atlassian

# GitHub Copilot
mkdir -p ~/.copilot/skills/atlassian
unzip atlassian.skill -d ~/.copilot/skills/atlassian
```

### Project-level (one project only)

```bash
# Works with both Claude Code and Copilot
mkdir -p .github/skills/atlassian
unzip atlassian.skill -d .github/skills/atlassian
```

> The folder must be named `atlassian`.

---

## 2. Configure credentials

Credentials are stored in `~/.atlassian/credentials` — a dedicated file with restricted permissions. No tokens in your shell profile.

```bash
mkdir -p ~/.atlassian
cp scripts/.env.atlassian.template ~/.atlassian/credentials
chmod 600 ~/.atlassian/credentials
```

Then edit `~/.atlassian/credentials`:

### Cloud

```ini
JIRA_URL=https://your-company.atlassian.net
JIRA_USERNAME=your.email@company.com
JIRA_API_TOKEN=your_api_token
```

Confluence uses the same credentials automatically. For Bitbucket Cloud, add:

```ini
BITBUCKET_USERNAME=your_username
BITBUCKET_APP_PASSWORD=your_app_password
```

### Server / Data Center

Each service has its own URL and Personal Access Token:

```ini
JIRA_URL=https://jira.internal.company.com
JIRA_PERSONAL_TOKEN=your_jira_pat

CONFLUENCE_URL=https://confluence.internal.company.com
CONFLUENCE_PERSONAL_TOKEN=your_confluence_pat

BITBUCKET_URL=https://bitbucket.internal.company.com
BITBUCKET_PERSONAL_TOKEN=your_bitbucket_pat
```

### Alternative locations

The skill resolves credentials in this order (first match wins):

1. Environment variables (`JIRA_URL`, `JIRA_USERNAME`, `JIRA_API_TOKEN`, …)
2. `~/.atlassian/credentials` (recommended for file-based setup)
3. `.env.atlassian` (project-level)
4. `.env`, `.env.local`
5. `~/.atlassian.env`, `~/.config/atlassian/credentials`

### GitHub Copilot coding agent (GitHub.com)

1. **Repository Settings** > Environments > create `copilot`
2. Secrets: `JIRA_TOKEN`, `ATLASSIAN_USER`
3. Variable: `JIRA_URL`

---

## 3. Get an API token

**Cloud** — [id.atlassian.com/manage-profile/security/api-tokens](https://id.atlassian.com/manage-profile/security/api-tokens)

**Server/DC** — Profile > Personal Access Tokens > Create

---

## 4. Verify

```bash
# Claude Code
claude --list-skills

# Copilot VS Code — type / in the chat panel

# Connectivity test
bash scripts/test-connection.sh
```

Then ask your agent: *"What Jira projects do I have access to?"*
