#!/bin/bash
# Build Journal for the Mac and put it in Applications as "Family Journal",
# replacing the copy that's there and reopening it. It's signed to run on this
# Mac only (see JournalMac in project.yml).
# Usage: scripts/install-journal-mac.sh   (from ios/)
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild -project MasonApps.xcodeproj -scheme JournalMac \
  -destination "platform=macOS" -derivedDataPath build/dd \
  -configuration Release -quiet build
BUILT="build/dd/Build/Products/Release/Family Journal.app"
DEST="/Applications/Family Journal.app"

# Asked to quit, not killed: it saves what's being written on the way out.
osascript -e 'if application id "io.mason.journal" is running then tell application id "io.mason.journal" to quit' || true
for _ in $(seq 20); do pgrep -x "Family Journal" >/dev/null || break; sleep 0.5; done
rm -rf "$DEST"
ditto "$BUILT" "$DEST"
touch "$DEST"
open "$DEST"
echo "Installed. Family Journal is in Applications."
