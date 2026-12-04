#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$ROOT/.build/DerivedData/Build/Products/Debug/Euphona.app"
OUT="$ROOT/.build/shots/mac"
NAME=$1; shift
mkdir -p "$OUT"

osascript -e 'tell application id "net.lumysia.Euphona" to quit' 2>/dev/null || true
for _ in $(seq 1 5); do pgrep -f "Euphona.app/Contents/MacOS/Euphona" >/dev/null || break; sleep 1; done
pkill -f "Euphona.app/Contents/MacOS/Euphona" 2>/dev/null && sleep 1 || true
open "$APP" --args "$@"
sleep "${WAIT:-6}"

n=0
swift "$ROOT/tools/screenshots/mac_windows.swift" Euphona | while read -r id size title; do
  n=$((n + 1))
  screencapture -x -o -l "$id" "$OUT/$NAME-$n.png"
  echo "$OUT/$NAME-$n.png $size $title"
done
