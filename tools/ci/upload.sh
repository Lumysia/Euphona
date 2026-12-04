#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
platform=$1
build=$2
work="${RUNNER_TEMP:-.build}/upload-$platform"
auth=(-allowProvisioningUpdates
      -authenticationKeyPath "$ASC_KEY_PATH"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")
rm -rf "$work"
mkdir -p "$work"

xcodebuild archive \
  -project Euphona.xcodeproj \
  -scheme Euphona \
  -configuration Release \
  -destination "generic/platform=$platform" \
  -archivePath "$work/Euphona.xcarchive" \
  CURRENT_PROJECT_VERSION="$build" \
  "${auth[@]}" \
  | xcbeautify --renderer github-actions

app="$work/Euphona.xcarchive/Products/Applications/Euphona.app"
rm -rf "$app/Frameworks/onnxruntime.framework" "$app/Contents/Frameworks/onnxruntime.framework"

xcodebuild -exportArchive \
  -archivePath "$work/Euphona.xcarchive" \
  -exportOptionsPlist tools/ci/ExportOptions.plist \
  -exportPath "$work/export" \
  "${auth[@]}"
