#!/usr/bin/env bash
# check-services.sh
# Checks which Atlassian services are configured and reachable.
# Outputs a JSON summary readable by the agent.
# Usage: bash scripts/check-services.sh
# Returns 0 if at least one service is available, 1 if none.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Credential resolution ────────────────────────────────────────────────────
# shellcheck source=resolve-credentials.sh
source "${SCRIPT_DIR}/resolve-credentials.sh" 2>/dev/null || {
  cat <<EOF
{
  "available_services": [],
  "unavailable_services": {
    "jira": "No credentials found. See references/auth.md.",
    "confluence": "No credentials found. See references/auth.md.",
    "bitbucket": "No credentials found. See references/auth.md."
  },
  "auth_mode": null,
  "api_version": null,
  "ssl_verify": true
}
EOF
  exit 1
}

# ── Probe each service ───────────────────────────────────────────────────────
available_services=()
declare -A unavailable_services

_probe() {
  local url="$1"
  local endpoint="$2"
  local auth_header="$3"
  local service_curl_opts="${4:-}"
  local full_url="${url}${endpoint}"

  # shellcheck disable=SC2086
  local http_code
  http_code=$(curl -s -o /dev/null -w "%{http_code}" \
    ${service_curl_opts} \
    -H "Authorization: ${auth_header}" \
    -H "Accept: application/json" \
    --connect-timeout 5 \
    --max-time 10 \
    "$full_url" 2>/dev/null) || http_code="000"

  echo "$http_code"
}

# ── Jira ─────────────────────────────────────────────────────────────────────
jira_reason=""
if [[ "${ATLASSIAN_JIRA_AVAILABLE:-false}" == "true" ]]; then
  jira_code=$(_probe "${ATLASSIAN_JIRA_URL}" "/rest/api/${ATLASSIAN_API_VERSION}/myself" "${ATLASSIAN_AUTH_HEADER}" "${ATLASSIAN_JIRA_CURL_OPTS:-${ATLASSIAN_CURL_OPTS:-}}")
  if [[ "$jira_code" == "200" ]]; then
    available_services+=("jira")
  else
    case "$jira_code" in
      000) jira_reason="Connection timeout or DNS failure (${ATLASSIAN_JIRA_URL})" ;;
      401) jira_reason="Authentication failed — check email/token (mode: ${ATLASSIAN_AUTH_MODE})" ;;
      403) jira_reason="Authenticated but insufficient permissions" ;;
      404) jira_reason="Endpoint not found — check Jira URL" ;;
      *)   jira_reason="HTTP ${jira_code} — check URL and credentials" ;;
    esac
    unavailable_services["jira"]="$jira_reason"
  fi
else
  unavailable_services["jira"]="Not configured (missing JIRA_URL or credentials)"
fi

# ── Confluence ───────────────────────────────────────────────────────────────
# Server/DC: Confluence is never under /wiki — path is /rest/api/space directly
# Cloud:     Confluence URL may or may not already include /wiki
confluence_reason=""
if [[ "${ATLASSIAN_CONFLUENCE_AVAILABLE:-false}" == "true" ]]; then
  conf_auth="${ATLASSIAN_CONFLUENCE_AUTH_HEADER:-${ATLASSIAN_AUTH_HEADER}}"
  conf_ssl="${ATLASSIAN_CONFLUENCE_CURL_OPTS:-${ATLASSIAN_CURL_OPTS:-}}"

  if [[ "${ATLASSIAN_AUTH_MODE:-cloud}" == "server" ]]; then
    # Server/DC: no /wiki prefix ever
    conf_code=$(_probe "${ATLASSIAN_CONFLUENCE_URL}" "/rest/api/space?limit=1" "$conf_auth" "$conf_ssl")
  else
    # Cloud: try /wiki prefix first (URL may be base domain), then without (URL may already include /wiki)
    conf_code=$(_probe "${ATLASSIAN_CONFLUENCE_URL}" "/wiki/rest/api/space?limit=1" "$conf_auth" "$conf_ssl")
    if [[ "$conf_code" != "200" ]]; then
      conf_code=$(_probe "${ATLASSIAN_CONFLUENCE_URL}" "/rest/api/space?limit=1" "$conf_auth" "$conf_ssl")
    fi
  fi

  if [[ "$conf_code" == "200" ]]; then
    available_services+=("confluence")
  else
    case "$conf_code" in
      000) confluence_reason="Connection timeout or DNS failure (${ATLASSIAN_CONFLUENCE_URL})" ;;
      401) confluence_reason="Authentication failed — check email/token (mode: ${ATLASSIAN_AUTH_MODE})" ;;
      403) confluence_reason="Authenticated but insufficient permissions" ;;
      404) confluence_reason="Endpoint not found — check Confluence URL or ensure Confluence is enabled" ;;
      *)   confluence_reason="HTTP ${conf_code} — check URL and credentials" ;;
    esac
    unavailable_services["confluence"]="$confluence_reason"
  fi
else
  unavailable_services["confluence"]="Not configured (missing CONFLUENCE_URL or credentials)"
fi

# ── Bitbucket ────────────────────────────────────────────────────────
bitbucket_reason=""
if [[ "${ATLASSIAN_BITBUCKET_AVAILABLE:-false}" == "true" ]]; then
  bb_auth="${ATLASSIAN_BITBUCKET_AUTH_HEADER}"
  bb_ssl="${ATLASSIAN_BITBUCKET_CURL_OPTS:-${ATLASSIAN_CURL_OPTS:-}}"

  if [[ "${ATLASSIAN_BITBUCKET_MODE:-cloud}" == "server" ]]; then
    # Server/DC: probe the REST API root
    bb_code=$(_probe "${ATLASSIAN_BITBUCKET_URL}" "/rest/api/1.0/users" "$bb_auth" "$bb_ssl")
  else
    # Cloud: probe the user endpoint
    bb_code=$(_probe "${ATLASSIAN_BITBUCKET_URL}" "/2.0/user" "$bb_auth" "$bb_ssl")
  fi

  if [[ "$bb_code" == "200" ]]; then
    available_services+=("bitbucket")
  else
    case "$bb_code" in
      000) bitbucket_reason="Connection timeout or DNS failure (${ATLASSIAN_BITBUCKET_URL})" ;;
      401) bitbucket_reason="Authentication failed — check username/app_password or PAT (mode: ${ATLASSIAN_BITBUCKET_MODE:-cloud})" ;;
      403) bitbucket_reason="Authenticated but insufficient permissions" ;;
      404) bitbucket_reason="Endpoint not found — check Bitbucket URL" ;;
      *)   bitbucket_reason="HTTP ${bb_code} — check URL and credentials" ;;
    esac
    unavailable_services["bitbucket"]="$bitbucket_reason"
  fi
else
  unavailable_services["bitbucket"]="Not configured (missing BITBUCKET_URL or credentials)"
fi

# ── JSON output ──────────────────────────────────────────────────────────────
ssl_verify="true"
[[ -n "${ATLASSIAN_CURL_OPTS:-}" ]] && ssl_verify="false"

# Build available_services JSON array
available_json="["
for i in "${!available_services[@]}"; do
  [[ $i -gt 0 ]] && available_json+=", "
  available_json+="\"${available_services[$i]}\""
done
available_json+="]"

# Build unavailable_services JSON object
unavailable_json="{"
first=1
for key in "${!unavailable_services[@]}"; do
  [[ $first -eq 0 ]] && unavailable_json+=", "
  unavailable_json+="\"${key}\": \"${unavailable_services[$key]}\""
  first=0
done
unavailable_json+="}"

cat <<EOF
{
  "available_services": ${available_json},
  "unavailable_services": ${unavailable_json},
  "auth_mode": "${ATLASSIAN_AUTH_MODE:-null}",
  "api_version": "${ATLASSIAN_API_VERSION:-null}",
  "ssl_verify": ${ssl_verify}
}
EOF

# ── Exit code ────────────────────────────────────────────────────────────────
if [[ ${#available_services[@]} -eq 0 ]]; then
  exit 1
fi
exit 0
