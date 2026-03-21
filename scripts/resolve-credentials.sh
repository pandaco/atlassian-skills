#!/usr/bin/env bash
# resolve-credentials.sh
# Resolves Atlassian credentials from available sources.
# Usage: source resolve-credentials.sh
# Output: variables ATLASSIAN_JIRA_URL, ATLASSIAN_JIRA_USER, ATLASSIAN_JIRA_TOKEN,
#                    ATLASSIAN_CONFLUENCE_URL, ATLASSIAN_CONFLUENCE_USER, ATLASSIAN_CONFLUENCE_TOKEN
#                    ATLASSIAN_AUTH_HEADER (pre-computed Basic or Bearer header for Jira)
#                    ATLASSIAN_CONFLUENCE_AUTH_HEADER (pre-computed header for Confluence)
#                    ATLASSIAN_AUTH_MODE ("cloud" or "server")
#                    ATLASSIAN_API_VERSION ("3" for Cloud, "2" for Server/DC)
#                    ATLASSIAN_JIRA_AVAILABLE ("true" or "false")
#                    ATLASSIAN_CONFLUENCE_AVAILABLE ("true" or "false")
#                    ATLASSIAN_JIRA_CURL_OPTS, ATLASSIAN_CONFLUENCE_CURL_OPTS (e.g. "--insecure")
#                    ATLASSIAN_BITBUCKET_URL, ATLASSIAN_BITBUCKET_USER, ATLASSIAN_BITBUCKET_TOKEN
#                    ATLASSIAN_BITBUCKET_AUTH_HEADER (pre-computed header for Bitbucket)
#                    ATLASSIAN_BITBUCKET_AVAILABLE ("true" or "false")
#                    ATLASSIAN_BITBUCKET_CURL_OPTS (e.g. "--insecure")
#                    ATLASSIAN_BITBUCKET_MODE ("cloud" or "server")

set -euo pipefail

# ── Credential cache — avoid re-resolving on every atlassian-curl.sh call ────
_CRED_CACHE="/tmp/.atlassian-creds-${UID:-$(id -u)}"

if [[ -f "$_CRED_CACHE" ]]; then
  # Reuse cache if it's less than 5 minutes old
  local_now=$(date +%s)
  if command -v stat >/dev/null 2>&1; then
    if [[ "$(uname)" == "Darwin" ]]; then
      cache_mtime=$(stat -f%m "$_CRED_CACHE" 2>/dev/null || echo 0)
    else
      cache_mtime=$(stat -c%Y "$_CRED_CACHE" 2>/dev/null || echo 0)
    fi
  else
    cache_mtime=0
  fi

  if (( local_now - cache_mtime < 300 )); then
    # shellcheck disable=SC1090
    source "$_CRED_CACHE"
    echo "[atlassian] Credentials loaded from cache ($(( local_now - cache_mtime ))s old)" >&2
    return 0 2>/dev/null || exit 0
  fi
fi

# ── Utility functions ────────────────────────────────────────────────────────

_load_dotenv() {
  local file="$1"
  while IFS='=' read -r key value; do
    [[ -z "$key" || "$key" =~ ^[[:space:]]*# ]] && continue
    key=$(echo "$key" | xargs)
    value=$(echo "$value" | xargs)
    value="${value%\"}" ; value="${value#\"}"
    value="${value%\'}" ; value="${value#\'}"
    export "$key=$value"
  done < "$file"
}

_normalize_url() {
  echo "${1%/}"
}

_encode_base64() {
  if base64 --wrap=0 /dev/null 2>/dev/null; then
    echo -n "$1" | base64 --wrap=0
  else
    echo -n "$1" | base64
  fi
}

# ── DRY credential setter ───────────────────────────────────────────────────

_set_credentials() {
  local jira_url="$1" jira_user="$2" jira_token="$3"
  local conf_url="$4" conf_user="$5" conf_token="$6"
  export ATLASSIAN_JIRA_URL="$(_normalize_url "$jira_url")"
  export ATLASSIAN_JIRA_USER="$jira_user"
  export ATLASSIAN_JIRA_TOKEN="$jira_token"
  export ATLASSIAN_CONFLUENCE_URL="$(_normalize_url "$conf_url")"
  export ATLASSIAN_CONFLUENCE_USER="$conf_user"
  export ATLASSIAN_CONFLUENCE_TOKEN="$conf_token"
}

# ── Main resolution ─────────────────────────────────────────────────────────

_resolve_atlassian_credentials() {
  local found=0
  local mode="cloud"

  # ── Priority 1a: PAT Server/Data Center (environment variables) ─────────
  if [[ -n "${JIRA_URL:-}" && -n "${JIRA_PERSONAL_TOKEN:-}" ]]; then
    _set_credentials \
      "$JIRA_URL" "${JIRA_USERNAME:-}" "$JIRA_PERSONAL_TOKEN" \
      "${CONFLUENCE_URL:-${JIRA_URL}}" "${CONFLUENCE_USERNAME:-${JIRA_USERNAME:-}}" "${CONFLUENCE_PERSONAL_TOKEN:-$JIRA_PERSONAL_TOKEN}"
    mode="server"
    found=1
    echo "[atlassian] Credentials: environment variables (JIRA_PERSONAL_TOKEN — Server/DC)" >&2
  fi

  # ── Priority 1b: Cloud (email + API token) ─────────────────────────────
  if [[ $found -eq 0 && -n "${JIRA_URL:-}" && -n "${JIRA_USERNAME:-}" && -n "${JIRA_API_TOKEN:-}" ]]; then
    _set_credentials \
      "$JIRA_URL" "$JIRA_USERNAME" "$JIRA_API_TOKEN" \
      "${CONFLUENCE_URL:-${JIRA_URL}/wiki}" "${CONFLUENCE_USERNAME:-$JIRA_USERNAME}" "${CONFLUENCE_API_TOKEN:-$JIRA_API_TOKEN}"
    found=1
    echo "[atlassian] Credentials: environment variables (JIRA_USERNAME / JIRA_API_TOKEN — Cloud)" >&2
  fi

  # ── Priority 1c: Alternative aliases (ATLASSIAN_*) ─────────────────────
  if [[ $found -eq 0 && -n "${ATLASSIAN_JIRA_URL:-}" && -n "${ATLASSIAN_JIRA_USER:-}" && -n "${ATLASSIAN_JIRA_TOKEN:-}" ]]; then
    export ATLASSIAN_JIRA_URL="$(_normalize_url "$ATLASSIAN_JIRA_URL")"
    found=1
    echo "[atlassian] Credentials: environment variables (ATLASSIAN_*)" >&2
  fi

  # ── Priority 1d: Common aliases (ATLASSIAN_USER / ATLASSIAN_TOKEN) ─────
  if [[ $found -eq 0 && -n "${JIRA_URL:-}" && -n "${ATLASSIAN_USER:-}" && -n "${ATLASSIAN_TOKEN:-}" ]]; then
    _set_credentials \
      "$JIRA_URL" "$ATLASSIAN_USER" "$ATLASSIAN_TOKEN" \
      "${CONFLUENCE_URL:-${JIRA_URL}/wiki}" "${CONFLUENCE_USERNAME:-$ATLASSIAN_USER}" "${CONFLUENCE_API_TOKEN:-$ATLASSIAN_TOKEN}"
    found=1
    echo "[atlassian] Credentials: environment variables (ATLASSIAN_USER / ATLASSIAN_TOKEN)" >&2
  fi

  # ── Priority 2: .env file (secure loading) ─────────────────────────────
  local dotenv_candidates=(
    "${HOME}/.atlassian/credentials"
    ".env.atlassian"
    ".env"
    ".env.local"
    "${HOME}/.atlassian.env"
    "${HOME}/.config/atlassian/credentials"
  )

  if [[ $found -eq 0 ]]; then
    for f in "${dotenv_candidates[@]}"; do
      if [[ -f "$f" ]]; then
        _load_dotenv "$f"
        if [[ -n "${JIRA_URL:-}" && -n "${JIRA_PERSONAL_TOKEN:-}" ]]; then
          _set_credentials \
            "$JIRA_URL" "${JIRA_USERNAME:-}" "$JIRA_PERSONAL_TOKEN" \
            "${CONFLUENCE_URL:-${JIRA_URL}}" "${CONFLUENCE_USERNAME:-${JIRA_USERNAME:-}}" "${CONFLUENCE_PERSONAL_TOKEN:-$JIRA_PERSONAL_TOKEN}"
          mode="server"
          found=1
          echo "[atlassian] Credentials: file $f (Server/DC)" >&2
          break
        fi
        if [[ -n "${JIRA_URL:-}" && -n "${JIRA_USERNAME:-}" && -n "${JIRA_API_TOKEN:-}" ]]; then
          _set_credentials \
            "$JIRA_URL" "$JIRA_USERNAME" "$JIRA_API_TOKEN" \
            "${CONFLUENCE_URL:-${JIRA_URL}/wiki}" "${CONFLUENCE_USERNAME:-$JIRA_USERNAME}" "${CONFLUENCE_API_TOKEN:-$JIRA_API_TOKEN}"
          found=1
          echo "[atlassian] Credentials: file $f (Cloud)" >&2
          break
        fi
      fi
    done
  fi

  # ── Priority 3: macOS Keychain ─────────────────────────────────────────
  if [[ $found -eq 0 && "$(uname)" == "Darwin" ]]; then
    local token
    token=$(security find-generic-password -a "atlassian-api-token" -w 2>/dev/null || true)
    if [[ -n "$token" && -n "${JIRA_URL:-}" && -n "${JIRA_USERNAME:-}" ]]; then
      _set_credentials \
        "$JIRA_URL" "$JIRA_USERNAME" "$token" \
        "${CONFLUENCE_URL:-${JIRA_URL}/wiki}" "${CONFLUENCE_USERNAME:-$JIRA_USERNAME}" "${CONFLUENCE_API_TOKEN:-$token}"
      found=1
      echo "[atlassian] Credentials: macOS Keychain (token) + env variables (URL/user)" >&2
    fi
  fi

  if [[ $found -eq 0 ]]; then
    echo "[atlassian] ERROR: no credentials found. See references/install.md for configuration." >&2
    export ATLASSIAN_JIRA_AVAILABLE="false"
    export ATLASSIAN_CONFLUENCE_AVAILABLE="false"
    export ATLASSIAN_BITBUCKET_AVAILABLE="false"
    return 1
  fi

  # ── Bitbucket credentials (independent from Jira/Confluence) ─────────
  local bb_mode="cloud"
  export ATLASSIAN_BITBUCKET_AVAILABLE="false"

  # Server/DC: Bitbucket PAT
  if [[ -n "${BITBUCKET_URL:-}" && -n "${BITBUCKET_PERSONAL_TOKEN:-}" ]]; then
    export ATLASSIAN_BITBUCKET_URL="$(_normalize_url "$BITBUCKET_URL")"
    export ATLASSIAN_BITBUCKET_USER="${BITBUCKET_USERNAME:-}"
    export ATLASSIAN_BITBUCKET_TOKEN="$BITBUCKET_PERSONAL_TOKEN"
    bb_mode="server"
    export ATLASSIAN_BITBUCKET_AVAILABLE="true"
    echo "[atlassian] Bitbucket: Server/DC (Bearer PAT)" >&2
  # Cloud: Bitbucket app password
  elif [[ -n "${BITBUCKET_USERNAME:-}" && -n "${BITBUCKET_APP_PASSWORD:-}" ]]; then
    export ATLASSIAN_BITBUCKET_URL="$(_normalize_url "${BITBUCKET_URL:-https://api.bitbucket.org}")"
    export ATLASSIAN_BITBUCKET_USER="$BITBUCKET_USERNAME"
    export ATLASSIAN_BITBUCKET_TOKEN="$BITBUCKET_APP_PASSWORD"
    export ATLASSIAN_BITBUCKET_AVAILABLE="true"
    echo "[atlassian] Bitbucket: Cloud (Basic — app password)" >&2
  fi

  export ATLASSIAN_BITBUCKET_MODE="$bb_mode"

  # ── Service availability flags ─────────────────────────────────────────
  if [[ -n "${ATLASSIAN_JIRA_URL:-}" && -n "${ATLASSIAN_JIRA_TOKEN:-}" ]]; then
    export ATLASSIAN_JIRA_AVAILABLE="true"
  else
    export ATLASSIAN_JIRA_AVAILABLE="false"
  fi

  if [[ -n "${ATLASSIAN_CONFLUENCE_URL:-}" && -n "${ATLASSIAN_CONFLUENCE_TOKEN:-}" ]]; then
    export ATLASSIAN_CONFLUENCE_AVAILABLE="true"
  else
    export ATLASSIAN_CONFLUENCE_AVAILABLE="false"
  fi

  # ── Per-service SSL verification ───────────────────────────────────────
  local ssl_jira="${JIRA_SSL_VERIFY:-${ATLASSIAN_SSL_VERIFY:-true}}"
  local ssl_confluence="${CONFLUENCE_SSL_VERIFY:-${ATLASSIAN_SSL_VERIFY:-true}}"

  if [[ "$ssl_jira" == "false" ]]; then
    export ATLASSIAN_JIRA_CURL_OPTS="--insecure"
    echo "[atlassian] WARNING: SSL verification disabled for Jira" >&2
  else
    export ATLASSIAN_JIRA_CURL_OPTS=""
  fi

  if [[ "$ssl_confluence" == "false" ]]; then
    export ATLASSIAN_CONFLUENCE_CURL_OPTS="--insecure"
    echo "[atlassian] WARNING: SSL verification disabled for Confluence" >&2
  else
    export ATLASSIAN_CONFLUENCE_CURL_OPTS=""
  fi

  local ssl_bitbucket="${BITBUCKET_SSL_VERIFY:-${ATLASSIAN_SSL_VERIFY:-true}}"
  if [[ "$ssl_bitbucket" == "false" ]]; then
    export ATLASSIAN_BITBUCKET_CURL_OPTS="--insecure"
    echo "[atlassian] WARNING: SSL verification disabled for Bitbucket" >&2
  else
    export ATLASSIAN_BITBUCKET_CURL_OPTS=""
  fi

  # Keep ATLASSIAN_CURL_OPTS for backward compatibility
  if [[ "$ssl_jira" == "false" || "$ssl_confluence" == "false" || "$ssl_bitbucket" == "false" ]]; then
    export ATLASSIAN_CURL_OPTS="--insecure"
  else
    export ATLASSIAN_CURL_OPTS=""
  fi

  # ── Auth mode and API version ──────────────────────────────────────────
  export ATLASSIAN_AUTH_MODE="$mode"

  if [[ "$mode" == "server" ]]; then
    export ATLASSIAN_AUTH_HEADER="Bearer ${ATLASSIAN_JIRA_TOKEN}"
    export ATLASSIAN_API_VERSION="2"
    export ATLASSIAN_CONFLUENCE_AUTH_HEADER="Bearer ${ATLASSIAN_CONFLUENCE_TOKEN}"
    echo "[atlassian] Mode: Server/DC (Bearer) — API v2" >&2
    if [[ "${ATLASSIAN_CONFLUENCE_TOKEN}" != "${ATLASSIAN_JIRA_TOKEN}" ]]; then
      echo "[atlassian] Confluence uses a separate PAT (CONFLUENCE_PERSONAL_TOKEN)" >&2
    fi
  else
    export ATLASSIAN_AUTH_HEADER="Basic $(_encode_base64 "${ATLASSIAN_JIRA_USER}:${ATLASSIAN_JIRA_TOKEN}")"
    export ATLASSIAN_CONFLUENCE_AUTH_HEADER="Basic $(_encode_base64 "${ATLASSIAN_CONFLUENCE_USER:-${ATLASSIAN_JIRA_USER}}:${ATLASSIAN_CONFLUENCE_TOKEN}")"
    export ATLASSIAN_API_VERSION="3"
    echo "[atlassian] Mode: Cloud (Basic) — API v3" >&2
  fi

  # ── Bitbucket auth header ──────────────────────────────────────────────
  if [[ "${ATLASSIAN_BITBUCKET_AVAILABLE}" == "true" ]]; then
    if [[ "$bb_mode" == "server" ]]; then
      export ATLASSIAN_BITBUCKET_AUTH_HEADER="Bearer ${ATLASSIAN_BITBUCKET_TOKEN}"
    else
      export ATLASSIAN_BITBUCKET_AUTH_HEADER="Basic $(_encode_base64 "${ATLASSIAN_BITBUCKET_USER}:${ATLASSIAN_BITBUCKET_TOKEN}")"
    fi
  else
    export ATLASSIAN_BITBUCKET_AUTH_HEADER=""
  fi

  echo "[atlassian] Services: Jira=${ATLASSIAN_JIRA_AVAILABLE} Confluence=${ATLASSIAN_CONFLUENCE_AVAILABLE} Bitbucket=${ATLASSIAN_BITBUCKET_AVAILABLE}" >&2
  echo "[atlassian] Auth header computed for ${ATLASSIAN_JIRA_USER:-<PAT>}@${ATLASSIAN_JIRA_URL}" >&2

  # ── Write credential cache ─────────────────────────────────────────────
  {
    echo "export ATLASSIAN_JIRA_URL=\"${ATLASSIAN_JIRA_URL}\""
    echo "export ATLASSIAN_JIRA_USER=\"${ATLASSIAN_JIRA_USER}\""
    echo "export ATLASSIAN_JIRA_TOKEN=\"${ATLASSIAN_JIRA_TOKEN}\""
    echo "export ATLASSIAN_CONFLUENCE_URL=\"${ATLASSIAN_CONFLUENCE_URL}\""
    echo "export ATLASSIAN_CONFLUENCE_USER=\"${ATLASSIAN_CONFLUENCE_USER}\""
    echo "export ATLASSIAN_CONFLUENCE_TOKEN=\"${ATLASSIAN_CONFLUENCE_TOKEN}\""
    echo "export ATLASSIAN_AUTH_HEADER=\"${ATLASSIAN_AUTH_HEADER}\""
    echo "export ATLASSIAN_CONFLUENCE_AUTH_HEADER=\"${ATLASSIAN_CONFLUENCE_AUTH_HEADER}\""
    echo "export ATLASSIAN_AUTH_MODE=\"${ATLASSIAN_AUTH_MODE}\""
    echo "export ATLASSIAN_API_VERSION=\"${ATLASSIAN_API_VERSION}\""
    echo "export ATLASSIAN_JIRA_AVAILABLE=\"${ATLASSIAN_JIRA_AVAILABLE}\""
    echo "export ATLASSIAN_CONFLUENCE_AVAILABLE=\"${ATLASSIAN_CONFLUENCE_AVAILABLE}\""
    echo "export ATLASSIAN_JIRA_CURL_OPTS=\"${ATLASSIAN_JIRA_CURL_OPTS}\""
    echo "export ATLASSIAN_CONFLUENCE_CURL_OPTS=\"${ATLASSIAN_CONFLUENCE_CURL_OPTS}\""
    echo "export ATLASSIAN_CURL_OPTS=\"${ATLASSIAN_CURL_OPTS}\""
    echo "export ATLASSIAN_BITBUCKET_URL=\"${ATLASSIAN_BITBUCKET_URL:-}\""
    echo "export ATLASSIAN_BITBUCKET_USER=\"${ATLASSIAN_BITBUCKET_USER:-}\""
    echo "export ATLASSIAN_BITBUCKET_TOKEN=\"${ATLASSIAN_BITBUCKET_TOKEN:-}\""
    echo "export ATLASSIAN_BITBUCKET_AUTH_HEADER=\"${ATLASSIAN_BITBUCKET_AUTH_HEADER}\""
    echo "export ATLASSIAN_BITBUCKET_AVAILABLE=\"${ATLASSIAN_BITBUCKET_AVAILABLE}\""
    echo "export ATLASSIAN_BITBUCKET_CURL_OPTS=\"${ATLASSIAN_BITBUCKET_CURL_OPTS}\""
    echo "export ATLASSIAN_BITBUCKET_MODE=\"${ATLASSIAN_BITBUCKET_MODE}\""
  } > "$_CRED_CACHE"
  chmod 600 "$_CRED_CACHE"
}

_resolve_atlassian_credentials
