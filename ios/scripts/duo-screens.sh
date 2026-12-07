#!/bin/bash
# Screenshots of each family app on the iPhone Duo simulator: closed (the outer
# display), open, and open turned sideways (the inner display), to see how the
# layouts sit on both. Run from ios/ after `xcodegen generate`, with Xcode 27.1
# or later. Folds the simulator with `hinge` (brew install
# artemnovichkov/tap/hinge), since simctl has no command for it.
# Usage: scripts/duo-screens.sh [out-dir] [App ...]   (default: every app)
set -uo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/duo-screens}"; shift || true
APPS=("$@")
[ ${#APPS[@]} -eq 0 ] && APPS=(Calendar Todos Practice Workouts MusicMinusOne Tuttles)
mkdir -p "$OUT"

# The iPhone Duo on iOS 27.1, booted.
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
d = json.load(sys.stdin)['devices']
print(next(x['udid'] for k, v in d.items() if k.endswith('iOS-27-1') for x in v if x['name'] == 'iPhone Duo'))")
xcrun simctl boot "$UDID" 2>/dev/null || true
open -a Simulator --args -CurrentDeviceUDID "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl io "$UDID" enumerate > "$OUT/displays.txt" 2>&1 || true

bundle() {
  case "$1" in
    Calendar) echo io.mason.calendar ;; Todos) echo io.mason.todos ;;
    Practice) echo io.mason.practice ;; Workouts) echo io.mason.workouts ;;
    MusicMinusOne) echo io.mason.music-minus-one ;; Tuttles) echo io.mason.tuttles ;;
  esac
}

# Outer display is 1 and inner 3 (`simctl io enumerate`, saved beside the shots).
pose() { hinge -d "$UDID" orient "$1"; hinge -d "$UDID" "$2"; sleep 6; }
shot() {
  local app=$1 name=$2 display=$3 id; id=$(bundle "$app")
  xcrun simctl terminate "$UDID" "$id" 2>/dev/null || true
  # --demo: made-up data, no sign-in; --local: Todos on what's on the phone, unsynced.
  xcrun simctl launch "$UDID" "$id" --demo --local >/dev/null
  sleep 8
  xcrun simctl io "$UDID" screenshot --display="$display" "$OUT/$app-$name.png" || echo "no $app-$name"
}

for APP in "${APPS[@]}"; do
  xcodebuild -project MasonApps.xcodeproj -scheme "$APP" \
    -destination "id=$UDID" -derivedDataPath build/dd \
    CODE_SIGNING_ALLOWED=NO -quiet build || { echo "build failed: $APP"; continue; }
  xcrun simctl install "$UDID" "build/dd/Build/Products/Debug-iphonesimulator/$APP.app"
  # Asked for up front, so no permission alert sits over the screenshots.
  for service in reminders contacts photos camera microphone; do
    xcrun simctl privacy "$UDID" grant "$service" "$(bundle "$APP")" 2>/dev/null || true
  done
done

pose portrait close
for APP in "${APPS[@]}"; do shot "$APP" 1-closed 1; done
pose portrait open
for APP in "${APPS[@]}"; do shot "$APP" 2-open 3; done
pose landscape-left open
for APP in "${APPS[@]}"; do shot "$APP" 3-open-sideways 3; done
hinge -d "$UDID" posture > "$OUT/posture.txt" 2>&1 || true
ls -la "$OUT"
