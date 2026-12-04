#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
xcodebuild build \
  -project Euphona.xcodeproj \
  -scheme Euphona \
  -configuration Release \
  -destination "$1" \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  | xcbeautify --renderer github-actions
