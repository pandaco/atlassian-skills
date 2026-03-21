#!/usr/bin/env bash
# test-connection.sh
# Verifies that Atlassian credentials are correctly configured.
# Usage: bash scripts/test-connection.sh
# Returns 0 if the connection works, 1 otherwise.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Credential resolution ────────────────────────────────────────────────────
echo "=== Atlassian Connection Test ===" >&2
echo "" >&2

# shellcheck source=resolve-credentials.sh
source "${SCRIPT_DIR}/resolve-credentials.sh"

echo "" >&2
errors=0

# ── Jira Test ─────────────────────────────────────────────────────────────────
echo "--- Jira (${ATLASSIAN_JIRA_URL}) ---" >&2

jira_endpoint="/rest/api/${ATLASSIAN_API_VERSION}/myself"
jira_response=$(curl -sf -w "\n%{http_code}" \
  ${ATLASSIAN_JIRA_CURL_OPTS:-} \
  -H "Authorization: ${ATLASSIAN_AUTH_HEADER}" \
  -H "Accept: application/json" \
  "${ATLASSIAN_JIRA_URL}${jira_endpoint}" 2>/dev/null) || true

jira_http_code=$(echo "$jira_response" | tail -1)
jira_body=$(echo "$jira_response" | sed '$d')

if [[ "$jira_http_code" == "200" ]]; then
  display_name=$(echo "$jira_body" | grep -o '"displayName":"[^"]*"' | head -1 | cut -d'"' -f4)
  email=$(echo "$jira_body" | grep -o '"emailAddress":"[^"]*"' | head -1 | cut -d'"' -f4)
  echo "  Jira connection : OK" >&2
  echo "  User            : ${display_name:-unknown} (${email:-?})" >&2
else
  echo "  Jira connection : ERROR (HTTP ${jira_http_code:-timeout})" >&2
  case "${jira_http_code:-}" in
    401) echo "  Probable cause: invalid API token or incorrect email" >&2 ;;
    403) echo "  Probable cause: insufficient permissions" >&2 ;;
    404) echo "  Probable cause: incorrect Jira URL (${ATLASSIAN_JIRA_URL})" >&2 ;;
    *)   echo "  Check URL and credentials" >&2 ;;
  esac
  errors=$((errors + 1))
fi

echo "" >&2

# ── Confluence Test ───────────────────────────────────────────────────────────
echo "--- Confluence (${ATLASSIAN_CONFLUENCE_URL}) ---" >&2

# Use per-service auth header: on Server/DC, Confluence may have a separate PAT
conf_auth="${ATLASSIAN_CONFLUENCE_AUTH_HEADER:-${ATLASSIAN_AUTH_HEADER}}"

_confluence_probe() {
  local path="$1"
  curl -sf -w "\n%{http_code}" \
    ${ATLASSIAN_CONFLUENCE_CURL_OPTS:-} \
    -H "Authorization: ${conf_auth}" \
    -H "Accept: application/json" \
    "${ATLASSIAN_CONFLUENCE_URL}${path}" 2>/dev/null || true
}

if [[ "${ATLASSIAN_AUTH_MODE:-cloud}" == "server" ]]; then
  # Server/DC: Confluence is never under /wiki
  confluence_response=$(_confluence_probe "/rest/api/space?limit=1")
  confluence_http_code=$(echo "$confluence_response" | tail -1)
else
  # Cloud: try /wiki first, then without (URL may already include /wiki)
  confluence_response=$(_confluence_probe "/wiki/rest/api/space?limit=1")
  confluence_http_code=$(echo "$confluence_response" | tail -1)
  if [[ "$confluence_http_code" != "200" ]]; then
    confluence_response=$(_confluence_probe "/rest/api/space?limit=1")
    confluence_http_code=$(echo "$confluence_response" | tail -1)
  fi
fi

if [[ "$confluence_http_code" == "200" ]]; then
  # Fetch current user info
  if [[ "${ATLASSIAN_AUTH_MODE:-cloud}" == "server" ]]; then
    conf_user_response=$(curl -sf \
      ${ATLASSIAN_CONFLUENCE_CURL_OPTS:-} \
      -H "Authorization: ${conf_auth}" \
      -H "Accept: application/json" \
      "${ATLASSIAN_CONFLUENCE_URL}/rest/api/user/current" 2>/dev/null) || true
    conf_display=$(echo "$conf_user_response" | grep -o '"displayName":"[^"]*"' | head -1 | cut -d'"' -f4)
  else
    conf_user_response=$(curl -sf \
      ${ATLASSIAN_CONFLUENCE_CURL_OPTS:-} \
      -H "Authorization: ${conf_auth}" \
      -H "Accept: application/json" \
      "${ATLASSIAN_CONFLUENCE_URL}/wiki/rest/api/user/current" 2>/dev/null) || true
    conf_display=$(echo "$conf_user_response" | grep -o '"displayName":"[^"]*"' | head -1 | cut -d'"' -f4)
    if [[ -z "$conf_display" ]]; then
      conf_user_response=$(curl -sf \
        ${ATLASSIAN_CONFLUENCE_CURL_OPTS:-} \
        -H "Authorization: ${conf_auth}" \
        -H "Accept: application/json" \
        "${ATLASSIAN_CONFLUENCE_URL}/rest/api/user/current" 2>/dev/null) || true
      conf_display=$(echo "$conf_user_response" | grep -o '"displayName":"[^"]*"' | head -1 | cut -d'"' -f4)
    fi
  fi
  echo "  Confluence connection : OK" >&2
  [[ -n "${conf_display:-}" ]] && echo "  User                  : ${conf_display}" >&2
else
  echo "  Confluence connection : ERROR (HTTP ${confluence_http_code:-timeout})" >&2
  case "${confluence_http_code:-}" in
    401) echo "  Probable cause: invalid API token or PAT" >&2 ;;
    403) echo "  Probable cause: insufficient Confluence permissions" >&2 ;;
    404) echo "  Probable cause: incorrect Confluence URL or Confluence not enabled" >&2 ;;
    *)   echo "  Check Confluence URL and credentials" >&2 ;;
  esac
  errors=$((errors + 1))
fi

echo "" >&2

# ── Bitbucket Test ────────────────────────────────────────────────────────────
if [[ "${ATLASSIAN_BITBUCKET_AVAILABLE:-false}" == "true" ]]; then
  echo "--- Bitbucket (${ATLASSIAN_BITBUCKET_URL}) ---" >&2

  bb_auth="${ATLASSIAN_BITBUCKET_AUTH_HEADER}"

  if [[ "${ATLASSIAN_BITBUCKET_MODE:-cloud}" == "server" ]]; then
    bb_endpoint="/rest/api/1.0/users"
  else
    bb_endpoint="/2.0/user"
  fi

  bb_response=$(curl -sf -w "\n%{http_code}" \
    ${ATLASSIAN_BITBUCKET_CURL_OPTS:-} \
    -H "Authorization: ${bb_auth}" \
    -H "Accept: application/json" \
    "${ATLASSIAN_BITBUCKET_URL}${bb_endpoint}" 2>/dev/null) || true

  bb_http_code=$(echo "$bb_response" | tail -1)
  bb_body=$(echo "$bb_response" | sed '$d')

  if [[ "$bb_http_code" == "200" ]]; then
    if [[ "${ATLASSIAN_BITBUCKET_MODE:-cloud}" == "server" ]]; then
      bb_user=$(echo "$bb_body" | grep -o '"displayName":"[^"]*"' | head -1 | cut -d'"' -f4)
      bb_login=$(echo "$bb_body" | grep -o '"name":"[^"]*"' | head -1 | cut -d'"' -f4)
    else
      bb_user=$(echo "$bb_body" | grep -o '"display_name": *"[^"]*"' | head -1 | sed 's/.*: *"//;s/"//')
      bb_login=$(echo "$bb_body" | grep -o '"username": *"[^"]*"' | head -1 | sed 's/.*: *"//;s/"//')
    fi
    echo "  Bitbucket connection : OK" >&2
    echo "  User                 : ${bb_user:-unknown} (${bb_login:-?})" >&2
  else
    echo "  Bitbucket connection : ERROR (HTTP ${bb_http_code:-timeout})" >&2
    case "${bb_http_code:-}" in
      401) echo "  Probable cause: invalid app password or PAT" >&2 ;;
      403) echo "  Probable cause: insufficient permissions" >&2 ;;
      404) echo "  Probable cause: incorrect Bitbucket URL (${ATLASSIAN_BITBUCKET_URL})" >&2 ;;
      *)   echo "  Check URL and credentials" >&2 ;;
    esac
    errors=$((errors + 1))
  fi
else
  echo "--- Bitbucket ---" >&2
  echo "  Bitbucket connection : SKIPPED (not configured)" >&2
fi

echo "" >&2

# ── Summary ───────────────────────────────────────────────────────────────────
if [[ $errors -eq 0 ]]; then
  echo "=== Result: everything is working ===" >&2
  exit 0
else
  echo "=== Result: ${errors} error(s) detected ===" >&2
  echo "See references/install.md for credential configuration." >&2
  exit 1
fi
