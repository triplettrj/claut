#!/bin/zsh
# Archives a Release build and uploads it to App Store Connect for the team in Config/Local.xcconfig.
# The app has to exist in App Store Connect first. Build numbers are assigned on upload.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$HOME/Library/Developer/ClautBuilds/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"

echo "Archiving to $OUT"
xcodebuild -project Claut.xcodeproj -scheme Claut -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$OUT/Claut.xcarchive" -allowProvisioningUpdates archive > "$OUT/archive.log" 2>&1 \
  || { grep -E "error:" "$OUT/archive.log" | sort -u; echo "ARCHIVE FAILED"; exit 1; }

echo "Uploading"
xcodebuild -exportArchive -archivePath "$OUT/Claut.xcarchive" -exportOptionsPlist scripts/export-upload.plist \
  -exportPath "$OUT/upload" -allowProvisioningUpdates > "$OUT/upload.log" 2>&1 \
  || { tail -20 "$OUT/upload.log"; echo "UPLOAD FAILED"; exit 1; }
echo "UPLOADED"
