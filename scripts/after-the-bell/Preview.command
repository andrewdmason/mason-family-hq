#!/bin/bash
# Double-click to play the local demo, or pass --watch and a zero-based zone.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")/../../ios"
args=(--demo --math --math-open)
if [[ "${1:-}" == "--watch" ]]; then
    args+=(--math-auto --math-god --math-run --math-stats --math-seed 157)
    shift
elif [[ "${1:-}" == "--crash" ]]; then
    # A real unprotected collision with the cafeteria vending machine.
    args+=(--math-run --math-seed 23)
    set -- 2
fi
args+=(--math-level "${1:-0}")
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
print(next((v["udid"] for group in json.load(sys.stdin)["devices"].values()
            for v in group if v["name"] == "Bell Preview"),""))')
if [[ -z "$device" ]]; then
    device=$(xcrun simctl create "Bell Preview" com.apple.CoreSimulator.SimDeviceType.iPhone-17)
fi
xcrun simctl bootstatus "$device" -b
xcodegen generate
data="$PWD/build/AfterTheBell"
xcodebuild -project MasonApps.xcodeproj -scheme Tuttles -configuration Debug \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$data" \
    CODE_SIGNING_ALLOWED=NO -quiet build
xcrun simctl install "$device" "$data/Build/Products/Debug-iphonesimulator/Tuttles.app"
hub="$(xcode-select -p)/../Applications/DeviceHub.app"
if [[ -d "$hub" ]]; then
    open "$hub"
else
    open -a Simulator --args -CurrentDeviceUDID "$device"
fi
xcrun simctl launch --terminate-running-process "$device" io.mason.tuttles "${args[@]}"
