#!/bin/bash
# Build a family app and install it on Andrew's iPhone (cable or same Wi-Fi).
# Usage: scripts/install-on-phone.sh [App]   (from ios/; App defaults to Practice)
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${1:-Practice}"

# Xcode 27.1 or later: built with an older one, an app runs on an iPhone Duo in
# a smaller frame beside the status bar and camera instead of across the screen.
XCODE=$(xcodebuild -version | awk 'NR==1 {print $2}')
if ! awk -v v="$XCODE" 'BEGIN { split(v, a, "."); exit !(a[1] > 27 || (a[1] == 27 && a[2] >= 1)) }'; then
  echo "Xcode $XCODE is selected; the iPhone Duo needs Xcode 27.1 or later (xcode-select -s)." >&2
  exit 1
fi

# The phone: PHONE if set, else the one iPhone paired with this Mac (the old
# "iPhone Andrew" id, 00008150-00043D561A87801C, went with that phone).
if [ -z "${PHONE:-}" ]; then
  LIST=$(mktemp)
  xcrun devicectl list devices --json-output "$LIST" >/dev/null
  PHONE=$(python3 -c '
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
phones = [d["hardwareProperties"]["udid"] for d in devices
          if d.get("hardwareProperties", {}).get("deviceType") == "iPhone"]
print(phones[0] if len(phones) == 1 else "")' "$LIST")
  rm -f "$LIST"
  if [ -z "$PHONE" ]; then
    echo "Couldn't pick one iPhone; set PHONE to its id (xcrun devicectl list devices)." >&2
    exit 1
  fi
fi

xcodegen generate --quiet
xcodebuild -project MasonApps.xcodeproj -scheme "$APP" \
  -destination "id=$PHONE" -derivedDataPath build/dd \
  -configuration Debug -allowProvisioningUpdates -quiet build
BUILT="build/dd/Build/Products/Debug-iphoneos/$APP.app"
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUILT/Info.plist")
xcrun devicectl device install app --device "$PHONE" "$BUILT"
xcrun devicectl device process launch --device "$PHONE" "$BUNDLE" || true
echo "Installed. Open $APP on the phone."
