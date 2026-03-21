# Authentication and Call Examples

> **Setup:** store your credentials in `~/.atlassian/credentials`. See [install.md](install.md) for details.

## Cloud — Basic Auth (email + API token)

### Building the Authorization Header

```bash
# Base64 token computation
AUTH_HEADER="Basic $(echo -n "$JIRA_USERNAME:$JIRA_API_TOKEN" | base64)"

# Final header
# Authorization: Basic dXNlckBleGFtcGxlLmNvbTphcGlfdG9rZW4=
```

### curl Examples

```bash
# Expected environment variables
# JIRA_URL, JIRA_USERNAME, JIRA_API_TOKEN

AUTH_HEADER="Basic $(echo -n "$JIRA_USERNAME:$JIRA_API_TOKEN" | base64)"

# Read (GET) — read an issue
curl -sf \
  -H "Authorization: $AUTH_HEADER" \
  -H "Accept: application/json" \
  "$JIRA_URL/rest/api/3/issue/PROJ-123"

# JQL search with proper parameter encoding
curl -sf -G \
  -H "Authorization: $AUTH_HEADER" \
  -H "Accept: application/json" \
  --data-urlencode "jql=assignee = currentUser() AND status != Done" \
  --data-urlencode "maxResults=20" \
  "$JIRA_URL/rest/api/3/search"

# Write (POST) — create an issue
curl -sf -X POST \
  -H "Authorization: $AUTH_HEADER" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{"fields":{"project":{"key":"PROJ"},"issuetype":{"name":"Task"},"summary":"My task"}}' \
  "$JIRA_URL/rest/api/3/issue"

# Update (PUT) — 204 response = success with no body
curl -sf -X PUT \
  -H "Authorization: $AUTH_HEADER" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{"fields":{"summary":"New title"}}' \
  "$JIRA_URL/rest/api/3/issue/PROJ-123"

# Status transition
curl -sf -X POST \
  -H "Authorization: $AUTH_HEADER" \
  -H "Accept: application/json" \
  -H "Content-Type: application/json" \
  -d '{"transition":{"id":"31"}}' \
  "$JIRA_URL/rest/api/3/issue/PROJ-123/transitions"
```

---

## Server / Data Center — Personal Access Token (PAT)

```bash
PAT="your_personal_access_token"

curl -sf \
  -H "Authorization: Bearer $PAT" \
  -H "Accept: application/json" \
  "$JIRA_URL/rest/api/2/issue/PROJ-123"
```

> On Server/DC: use `/rest/api/2/` (not `/rest/api/3/`). ADF format does not apply — descriptions are in plain text or wiki markup.

---

## URL Encoding for Query Parameters

Special characters in query strings must be encoded:

| Character | Encoded |
|---|---|
| space | `%20` or `+` |
| `=` | `%3D` |
| `"` | `%22` |
| `(` | `%28` |
| `)` | `%29` |
| `!` | `%21` |

Encoded JQL example:
```
assignee = currentUser() AND status != "Done"
→ assignee%20%3D%20currentUser()%20AND%20status%20!%3D%20%22Done%22
```

With curl, prefer `--data-urlencode` (avoids manual encoding errors):
```bash
curl -sf -G \
  -H "Authorization: $AUTH_HEADER" \
  --data-urlencode "jql=assignee = currentUser() AND status != Done" \
  "$JIRA_URL/rest/api/3/search"
```

---

## Getting Your Account ID

```bash
curl -sf \
  -H "Authorization: $AUTH_HEADER" \
  -H "Accept: application/json" \
  "$JIRA_URL/rest/api/3/myself"
# → { "accountId": "...", "displayName": "...", "emailAddress": "..." }
```

---

## Common Errors

| Code | Meaning | Solution |
|---|---|---|
| 401 | Authentication failure | Check email address, token, and base64 encoding |
| 403 | Insufficient permissions | Check Jira project permissions |
| 404 | Issue or page not found | Check the key or ID |
| 409 | Update conflict (Confluence) | Incorrect version number — re-fetch with GET |
| 422 | Missing required field | Check the JSON body being sent |
| 400 | Malformed request | Check JSON syntax and required fields |
