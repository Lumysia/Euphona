#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION=${1#v}
NOTES=$(awk -v version="$VERSION" '
  /^## / { inside = ($2 == version || $2 == "[" version "]"); next }
  inside { print }
' CHANGELOG.md | sed -e '/./,$!d')
if [ -z "$NOTES" ]; then
  echo "CHANGELOG.md has no section for $VERSION" >&2
  exit 1
fi
printf '%s\n' "$NOTES"
