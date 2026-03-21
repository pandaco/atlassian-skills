#!/usr/bin/env bash
# build.sh
# Builds the distributable .skill archive.
# Usage: bash scripts/build.sh
# Output: atlassian.skill in the current directory

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUTPUT_FILE="${PROJECT_DIR}/atlassian.skill"

echo "=== Building atlassian.skill ===" >&2

# Check that essential files exist
required_files=(
  "SKILL.md"
  "README.md"
  "scripts/atlassian-curl.sh"
  "scripts/resolve-credentials.sh"
  "scripts/check-services.sh"
  "scripts/test-connection.sh"
  "scripts/.env.atlassian.template"
  "references/jira-api.md"
  "references/confluence-api.md"
  "references/bitbucket-api.md"
  "references/workflows.md"
  "references/auth.md"
  "references/install.md"
)

for f in "${required_files[@]}"; do
  if [[ ! -f "${PROJECT_DIR}/${f}" ]]; then
    echo "ERROR: missing file — ${f}" >&2
    exit 1
  fi
done

# Remove old archive if it exists
rm -f "$OUTPUT_FILE"

# Create the archive from the project directory
cd "$PROJECT_DIR"
zip -r "$OUTPUT_FILE" \
  SKILL.md \
  README.md \
  DEVELOPMENT.md \
  scripts/atlassian-curl.sh \
  scripts/resolve-credentials.sh \
  scripts/check-services.sh \
  scripts/test-connection.sh \
  scripts/.env.atlassian.template \
  scripts/.gitignore \
  references/ \
  .gitignore \
  -x "*.DS_Store" \
  -x "__MACOSX/*" \
  -x ".env*" \
  -x "!scripts/.env.atlassian.template" \
  -x "!scripts/.gitignore"

size=$(du -h "$OUTPUT_FILE" | cut -f1 | xargs)
echo "" >&2
echo "=== atlassian.skill created (${size}) ===" >&2
echo "Path: ${OUTPUT_FILE}" >&2
