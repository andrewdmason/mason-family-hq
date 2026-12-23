#!/bin/bash
# Puts Tuttles as it is here on a phone as "Tuttles Preview", an app of its own
# beside the real one: sample data only, no sign-in. It isn't given the shared
# keychain, so it couldn't reach the family's records if it tried. Delete it
# from the phone when done.
#   scripts/preview-on-phone.sh <device udid>     (xcrun devicectl list devices)
set -euo pipefail
cd "$(dirname "$0")/.."
phone=$1
build=${BUILD_DIR:-$(mktemp -d)}
id=io.mason.tuttles.preview

xcodegen generate >/dev/null
xcodebuild build -project MasonApps.xcodeproj -scheme Tuttles -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$build" CODE_SIGNING_ALLOWED=NO -quiet
app="$build/Build/Products/Release-iphoneos/Tuttles.app"

plist() { /usr/libexec/PlistBuddy -c "$1" "$app/Info.plist"; }
plist "Set :CFBundleIdentifier $id"
plist "Set :CFBundleDisplayName Tuttles Preview"
# Newer than any release, so it's never offered the published build.
plist "Set :CFBundleVersion 999999999"
# The sign-in link belongs to the real one.
plist "Delete :CFBundleURLTypes" 2>/dev/null || true

# Xcode's own development profile for any app, if it knows this phone.
profile=""
for f in ~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/*.mobileprovision; do
  security cms -D -i "$f" -o "$build/profile.plist" 2>/dev/null || continue
  [[ $(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$build/profile.plist") == *.'*' ]] || continue
  [[ $(/usr/libexec/PlistBuddy -c 'Print :Entitlements:get-task-allow' "$build/profile.plist") == true ]] || continue
  if grep -q "$phone" "$build/profile.plist"; then profile=$f; break; fi
done
[[ -n $profile ]] || { echo "No development profile here covers that phone." >&2; exit 1; }
security cms -D -i "$profile" -o "$build/profile.plist"
team=$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$build/profile.plist")
cp "$profile" "$app/embedded.mobileprovision"
cat > "$build/preview.entitlements" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>application-identifier</key><string>$team.$id</string>
<key>com.apple.developer.team-identifier</key><string>$team</string>
<key>get-task-allow</key><true/>
</dict></plist>
PLIST
if [[ -d $app/Frameworks ]]; then
  find "$app/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -exec codesign -f -s "Apple Development" {} \;
fi
codesign -f -s "Apple Development" --entitlements "$build/preview.entitlements" "$app"
codesign --verify --deep --strict "$app"
xcrun devicectl device install app --device "$phone" "$app"
