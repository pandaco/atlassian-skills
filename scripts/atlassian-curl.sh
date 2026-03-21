#!/usr/bin/env bash
# atlassian-curl.sh
# Unified HTTP client for Atlassian REST APIs (Jira + Confluence, Cloud + Server/DC).
#
# Handles: credential injection, URL routing, API version normalization,
#          Confluence wiki prefix, per-service SSL opts, retry on 429.
# Credentials are never exposed in output.
#
# Usage:
#   bash scripts/atlassian-curl.sh --service <jira|confluence> [OPTIONS] METHOD PATH [BODY_JSON]
#
# Options:
#   --service <jira|confluence>   Required. Target service.
#   --body-only                   Output only the response body (no HTTP status line, no ERROR line).
#
# Examples:
#   bash scripts/atlassian-curl.sh --service jira GET /rest/api/3/issue/PROJ-123
#   bash scripts/atlassian-curl.sh --service jira --body-only GET /rest/api/3/search?jql=project=PROJ
#   bash scripts/atlassian-curl.sh --service jira POST /rest/api/3/issue '{"fields":{...}}'
#   bash scripts/atlassian-curl.sh --service confluence GET /wiki/rest/api/space?limit=10
#   bash scripts/atlassian-curl.sh --service bitbucket GET /2.0/repositories/workspace/repo/pullrequests?state=OPEN
#   bash scripts/atlassian-curl.sh --service jira GET /rest/agile/1.0/board?projectKeyOrId=PROJ
#
# Path conventions (wrapper auto-normalizes for Cloud vs Server/DC):
#   Jira:       /rest/api/3/... or /rest/api/2/... → version replaced with ATLASSIAN_API_VERSION
#               /rest/agile/1.0/... → unchanged (fixed version)
#   Confluence: /wiki/rest/api/... or /wiki/api/v2/... → /wiki prefix stripped on Server/DC
#
# Output (stdout):
#   HTTP <code>              ← omitted with --body-only
#   <response body JSON>
#   ERROR: <message>         ← omitted with --body-only (sent to stderr instead)
#
# Limitations:
#   - Multipart uploads (Confluence attachments) are NOT supported.
#     Use raw curl with -F "file=@..." for attachment uploads.
#   - URL encoding of query parameters is NOT done by the wrapper.
#     The agent must encode JQL special characters in the URL.
#     Use --data-urlencode with raw curl if needed.
#
# Exit: 0 on 2xx, 1 on error

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Load credentials (stderr suppressed — credentials must not appear in output) ──
source "${SCRIPT_DIR}/resolve-credentials.sh" 2>/dev/null || {
  echo "HTTP 000"
  echo "ERROR: Credential resolution failed. Run: bash scripts/test-connection.sh"
  exit 1
}

# ── Argument parsing ───────────────────────────────────────────────────────────
service=""
body_only=0
positional=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --service) service="$2"; shift 2 ;;
    --body-only) body_only=1; shift ;;
    --) shift; positional+=("$@"); break ;;
    -*) echo "HTTP 000"; echo "ERROR: Unknown option: $1"; exit 1 ;;
    *)  positional+=("$1"); shift ;;
  esac
done

if [[ ${#positional[@]} -lt 2 ]]; then
  echo "HTTP 000"
  echo "ERROR: Usage: atlassian-curl.sh --service <jira|confluence> [--body-only] METHOD PATH [BODY_JSON]"
  exit 1
fi

method="${positional[0]}"
req_path="${positional[1]}"
body="${positional[2]:-}"

case "$method" in
  GET|POST|PUT|DELETE|PATCH) ;;
  *) echo "HTTP 000"; echo "ERROR: Invalid HTTP method: $method"; exit 1 ;;
esac

if [[ -z "$service" ]]; then
  echo "HTTP 000"
  echo "ERROR: --service is required (jira or confluence)"
  exit 1
fi

# ── Path normalization ─────────────────────────────────────────────────────────

_normalize_jira_path() {
  local p="$1"
  if [[ "$p" =~ ^/rest/api/[0-9]+/ ]]; then
    local suffix
    suffix=$(echo "$p" | sed 's|^/rest/api/[0-9]*/||')
    p="/rest/api/${ATLASSIAN_API_VERSION}/${suffix}"
  fi
  echo "$p"
}

_normalize_confluence_path() {
  local p="$1"
  if [[ "${ATLASSIAN_AUTH_MODE:-cloud}" == "server" ]]; then
    p="${p#/wiki}"
    if [[ "$p" != /rest/* && "$p" != /api/* ]]; then
      p="/rest/api${p}"
    fi
  else
    if [[ "$p" == /rest/api/* || "$p" == /api/v2/* ]]; then
      p="/wiki${p}"
    fi
  fi
  echo "$p"
}

# ── Service routing ────────────────────────────────────────────────────────────
base_url=""
auth_header=""
curl_opts=""

case "$service" in
  jira)
    if [[ "${ATLASSIAN_JIRA_AVAILABLE:-false}" != "true" ]]; then
      echo "HTTP 000"
      echo "ERROR: Jira not configured. Set JIRA_URL and credentials. Run: bash scripts/check-services.sh"
      exit 1
    fi
    base_url="${ATLASSIAN_JIRA_URL}"
    auth_header="${ATLASSIAN_AUTH_HEADER}"
    curl_opts="${ATLASSIAN_JIRA_CURL_OPTS:-${ATLASSIAN_CURL_OPTS:-}}"
    req_path="$(_normalize_jira_path "$req_path")"
    ;;

  confluence)
    if [[ "${ATLASSIAN_CONFLUENCE_AVAILABLE:-false}" != "true" ]]; then
      echo "HTTP 000"
      echo "ERROR: Confluence not configured. Set CONFLUENCE_URL and credentials. Run: bash scripts/check-services.sh"
      exit 1
    fi
    base_url="${ATLASSIAN_CONFLUENCE_URL}"
    auth_header="${ATLASSIAN_CONFLUENCE_AUTH_HEADER:-${ATLASSIAN_AUTH_HEADER}}"
    curl_opts="${ATLASSIAN_CONFLUENCE_CURL_OPTS:-${ATLASSIAN_CURL_OPTS:-}}"
    req_path="$(_normalize_confluence_path "$req_path")"
    ;;

  bitbucket)
    if [[ "${ATLASSIAN_BITBUCKET_AVAILABLE:-false}" != "true" ]]; then
      echo "HTTP 000"
      echo "ERROR: Bitbucket not configured. Set BITBUCKET_URL/BITBUCKET_USERNAME and credentials. Run: bash scripts/check-services.sh"
      exit 1
    fi
    base_url="${ATLASSIAN_BITBUCKET_URL}"
    auth_header="${ATLASSIAN_BITBUCKET_AUTH_HEADER}"
    curl_opts="${ATLASSIAN_BITBUCKET_CURL_OPTS:-${ATLASSIAN_CURL_OPTS:-}}"
    # No path normalization for Bitbucket — Cloud and Server/DC paths are fundamentally different
    ;;

  *)
    echo "HTTP 000"
    echo "ERROR: Unknown service '${service}'. Valid: jira, confluence, bitbucket"
    exit 1
    ;;
esac

full_url="${base_url}${req_path}"

# ── HTTP request with retry on 429 ────────────────────────────────────────────
MAX_RETRIES=2
tmpfile=$(mktemp)
headers_file=$(mktemp)
trap 'rm -f "$tmpfile" "$headers_file"' EXIT

_do_request() {
  local curl_args=(
    -s
    -D "$headers_file"
    -o "$tmpfile"
    -w "%{http_code}"
    -H "Accept: application/json"
    --connect-timeout 10
    --max-time 30
    -X "$method"
  )

  # Per-service SSL opts
  # shellcheck disable=SC2086
  [[ -n "$curl_opts" ]] && curl_args+=($curl_opts)

  # Authorization header injected here — never echoed to stdout
  curl_args+=(-H "Authorization: ${auth_header}")

  if [[ -n "$body" ]]; then
    curl_args+=(-H "Content-Type: application/json" --data-raw "$body")
  fi

  curl_args+=("$full_url")

  curl "${curl_args[@]}" 2>/dev/null || echo "000"
}

_retry_after() {
  local after
  after=$(grep -i "^Retry-After:" "$headers_file" 2>/dev/null | awk '{print $2}' | tr -d '\r' || echo "")
  if [[ "$after" =~ ^[0-9]+$ ]]; then
    echo "$after"
  else
    echo "10"
  fi
}

http_code=""
attempt=0

while [[ $attempt -le $MAX_RETRIES ]]; do
  http_code=$(_do_request)

  if [[ "$http_code" == "429" && $attempt -lt $MAX_RETRIES ]]; then
    wait_s=$(_retry_after)
    echo "[atlassian-curl] Rate limited (429). Waiting ${wait_s}s — retry $((attempt+1))/${MAX_RETRIES}..." >&2
    sleep "$wait_s"
    attempt=$((attempt + 1))
    continue
  fi
  break
done

# ── Output ─────────────────────────────────────────────────────────────────────

_error_message() {
  case "${http_code:-000}" in
    000) echo "Connection failed — check URL and network" ;;
    301|302|307|308) echo "Redirect — check base URL (${service} URL may have wrong prefix)" ;;
    400) echo "Bad request — check JSON body syntax and required fields" ;;
    401) echo "Authentication failed — check credentials (mode: ${ATLASSIAN_AUTH_MODE:-unknown})" ;;
    403) echo "Insufficient permissions — check project/space access rights" ;;
    404) echo "Not found — check the resource key or page ID" ;;
    405) echo "Method not allowed — check HTTP method for this endpoint" ;;
    409) echo "Conflict — for Confluence updates, re-fetch version.number with GET first, then retry" ;;
    413) echo "Payload too large — reduce body size or use chunked attachment upload" ;;
    422) echo "Unprocessable — check required fields (depends on issue type/scheme)" ;;
    429) echo "Rate limit — retried ${MAX_RETRIES} times without success. Try again later." ;;
    500) echo "Atlassian internal error — try again or check status.atlassian.com" ;;
    503) echo "Service unavailable — check status.atlassian.com" ;;
    *)   echo "HTTP ${http_code}" ;;
  esac
}

if [[ $body_only -eq 1 ]]; then
  # --body-only: just the body, errors to stderr
  cat "$tmpfile"
  echo ""
  if [[ ! "${http_code:-000}" =~ ^2 ]]; then
    echo "ERROR: $(_error_message)" >&2
    exit 1
  fi
else
  # Default: HTTP status line + body + error line
  echo "HTTP ${http_code:-000}"
  cat "$tmpfile"
  echo ""
  if [[ ! "${http_code:-000}" =~ ^2 ]]; then
    echo "ERROR: $(_error_message)"
    exit 1
  fi
fi

exit 0
