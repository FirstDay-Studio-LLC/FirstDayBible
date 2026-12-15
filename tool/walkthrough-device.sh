#!/bin/bash
# Runs FirstDay Bible's walkthrough UI test (ios/RunnerUITests/WalkthroughUITests) on a connected iPhone or iPad and keeps the screen
# recording Xcode makes of it. The video comes from the test plan Runner.xctestplan ("preferredScreenCaptureFormat":
# "video", kept always), the same way as on a simulator; this script only picks the device, signs and runs.
#
#   tool/walkthrough-device.sh [device UDID] [results folder]
#
# Safe on a phone with real bookmarks, notes, highlights, plans and settings: the walkthrough only looks, and cancels
# every dialog (see the comment at the top of WalkthroughUITests.swift). Installing the Profile build keeps the app's data.
#
# The device: plugged in (or paired over Wi-Fi), unlocked, "Trust This Computer" answered, Developer Mode on
# (Settings > Privacy & Security), and Settings > Developer > Enable UI Automation on.
# This Mac: an Apple Development certificate for team $TEAM (Xcode > Settings > Accounts, FirstDay Studio LLC,
# Manage Certificates), or ASC_KEY_PATH + ASC_KEY_ID + ASC_ISSUER_ID (an App Store Connect API key file) so Xcode
# can make the development profiles and register the device itself.
# Results: <folder>/walkthrough.xcresult (open it in Xcode to watch the full-size video beside the steps),
# <folder>/device-info.txt (model, model id, chip, iOS version and build) and <folder>/attachments (the screenshots and
# the video, named after the device and at most VIDEO_MAX_MB, default 10 MB, each; see fit-videos.sh).
set -euo pipefail
TEAM=${TEAM:-9NP8R76CN3}
DIR=$(cd "$(dirname "$0")/../ios" && pwd)
cd "$DIR"
OUT=${2:-$HOME/walkthrough-videos/bible-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

# 1. the device, and what it is (shown here and kept with the video)
xcrun devicectl list devices --json-output "$T/devices.json" >/dev/null 2>&1 ||
  { echo "devicectl could not list devices. If Xcode says its components are out of date, run: sudo xcodebuild -runFirstLaunch"; exit 1; }
UDID=${1:-}
if [ -z "$UDID" ]; then
  jq -r '.result.devices[]
         | select((.hardwareProperties.platform // "") == "iOS")
         | select((.hardwareProperties.reality // "physical") == "physical")   # devicectl also lists simulators
         | select((.connectionProperties.pairingState // "") == "paired")
         | select((.connectionProperties.tunnelState // "") != "unavailable")
         | "\(.hardwareProperties.udid)\t\(.hardwareProperties.marketingName // .hardwareProperties.productType // "?")\tiOS \(.deviceProperties.osVersionNumber // "?")"' \
     "$T/devices.json" > "$T/list"
  n=$(wc -l < "$T/list" | tr -d ' ')
  [ "$n" -gt 0 ] || { echo "No paired iPhone or iPad is connected. Plug one in, unlock it and answer 'Trust This Computer'."; exit 1; }
  [ "$n" -eq 1 ] || { echo "More than one device; pass the UDID you want:"; cat "$T/list"; exit 1; }
  UDID=$(cut -f1 "$T/list")
fi
# The phone's own name, UDID and serial number stay out of the files (they may end up attached on GitHub).
jq --arg u "$UDID" '[.result.devices[] | select(.hardwareProperties.udid == $u) | select((.hardwareProperties.reality // "physical") == "physical")][0] // {} | {
    model: (.hardwareProperties.marketingName // null), productType: (.hardwareProperties.productType // null),
    hardwareModel: (.hardwareProperties.hardwareModel // null), chip: (.hardwareProperties.cpuType.name // null),
    deviceType: (.hardwareProperties.deviceType // null), os: "iOS", osVersion: (.deviceProperties.osVersionNumber // null),
    osBuild: (.deviceProperties.osBuildUpdate // null), developerMode: (.deviceProperties.developerModeStatus // null),
    connection: (.connectionProperties.transportType // null) }' "$T/devices.json" > "$OUT/device.json"
j() { jq -r ".$1 // \"?\"" "$OUT/device.json"; }
[ "$(j productType)" != "?" ] || { echo "Device $UDID is not connected (see: xcrun devicectl list devices)."; exit 1; }
TUNNEL=$(jq -r --arg u "$UDID" '[.result.devices[] | select(.hardwareProperties.udid == $u)][0].connectionProperties.tunnelState // ""' "$T/devices.json")
[ "$TUNNEL" != unavailable ] ||
  { echo "The $(j model) is not reachable now: unlock it and keep it on this Mac's Wi-Fi (or plug it in), then run again."; exit 1; }
{
  echo "Device:   $(j model) ($(j productType), $(j hardwareModel), $(j chip))"
  echo "iOS:      $(j osVersion) ($(j osBuild))"
  echo "Xcode:    $(xcodebuild -version 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
  echo "App:      FirstDay Bible, $(git -C "$DIR" rev-parse --short HEAD 2>/dev/null || echo '?')"
  echo "Run:      $(date '+%Y-%m-%d %H:%M %Z')"
} > "$OUT/device-info.txt"
echo "--------------------------------------------------------------"
cat "$OUT/device-info.txt"
echo "Name:     $(jq -r --arg u "$UDID" '[.result.devices[] | select(.hardwareProperties.udid == $u)][0].deviceProperties.name // "?"' "$T/devices.json") ($UDID; not saved)"
echo "--------------------------------------------------------------"
[ "$(j developerMode)" = "enabled" ] || [ "$(j developerMode)" = "?" ] ||
  { echo "Developer Mode is $(j developerMode) on the device: Settings > Privacy & Security > Developer Mode."; exit 1; }
LABEL="$(j model) $(j productType) iOS $(j osVersion) $(j osBuild)"

# 2. the project
FLUTTER=${FLUTTER:-$(command -v flutter || echo "$HOME/dev/flutter/bin/flutter")}
# Flutter debug builds only start on a device under the flutter tool or Xcode's debugger, so a device run uses Profile.
( cd .. && "$FLUTTER" pub get )
# The cross references and Strong's numbers are built, not committed (as in CI): downloaded and checked once. Without
# them the app still runs, and those screens say they could not be read.
for t in cross_references:crossrefs tagged_text:tagged; do
  ls "../assets/${t#*:}"/*.gz >/dev/null 2>&1 ||
    ( cd .. && "$(dirname "$FLUTTER")/dart" run "tool/build_${t%%:*}.dart" ) ||
    echo "Note: tool/build_${t%%:*}.dart failed; the walkthrough runs without that data."
done
( cd .. && "$FLUTTER" build ios --profile --config-only )

# 3. signing: automatic, team $TEAM; Xcode makes the development profiles for the app and the UI test runner
AUTH=()
if [ -n "${ASC_KEY_PATH:-}" ]; then
  AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "${ASC_KEY_ID:?ASC_KEY_ID}" -authenticationKeyIssuerID "${ASC_ISSUER_ID:?ASC_ISSUER_ID}")
elif ! security find-identity -v -p codesigning | grep -q "Apple Development"; then
  echo "Note: no Apple Development certificate in the keychain. Xcode will try to make one (needs the team's account"
  echo "signed in to Xcode > Settings > Accounts, or ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID)."
fi

# 4. the walkthrough, recorded
set +e
xcodebuild test -workspace Runner.xcworkspace -scheme "Runner" -testPlan "Runner" -configuration "Profile" \
  -destination "id=$UDID" -only-testing:"RunnerUITests/WalkthroughUITests" \
  -resultBundlePath "$OUT/walkthrough.xcresult" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration ${AUTH[@]+"${AUTH[@]}"} \
  DEVELOPMENT_TEAM="$TEAM" > "$OUT/xcodebuild.log" 2>&1
code=$?
set -e
grep -E "^Test Case .*(passed|failed|skipped)|: error: |^Executed|\*\* (BUILD|TEST) " "$OUT/xcodebuild.log" | tail -n 60 || true

# 5. the video: named after the device, and made to fit VIDEO_MAX_MB (default 10 MB) by fit-videos.sh
if [ -d "$OUT/walkthrough.xcresult" ]; then
  xcrun xcresulttool export attachments --path "$OUT/walkthrough.xcresult" --output-path "$OUT/attachments" >/dev/null 2>&1 || true
  # readable names: screenshots by their step ("01 Reader.png"), the video "<app>-walkthrough.mp4"; Xcode's
  # own debug files (UI snapshots, element descriptions) go to attachments/debug
  if [ -f "$OUT/attachments/manifest.json" ]; then
    mkdir -p "$OUT/attachments/debug"
    jq -r '.[].attachments[] | "\(.exportedFileName)\t\(.suggestedHumanReadableName)"' "$OUT/attachments/manifest.json" |
    while IFS=$'\t' read -r f n; do
      [ -f "$OUT/attachments/$f" ] || continue
      case "$n" in
        "Screen Recording"*) mv "$OUT/attachments/$f" "$OUT/attachments/bible-walkthrough.${f##*.}" ;;
        *.png|*.jpg|*.jpeg|00-device*) clean=$(printf '%s' "$n" | sed -E 's/_[0-9]+_[0-9A-F-]{36}(\.[a-z]+)$/\1/' | tr '/:' '--')
                   mv "$OUT/attachments/$f" "$OUT/attachments/$clean" ;;
        *) mv "$OUT/attachments/$f" "$OUT/attachments/debug/" ;;
      esac
    done
    mv "$OUT/attachments/manifest.json" "$OUT/attachments/debug/"
  fi
  cp "$OUT/device-info.txt" "$OUT/attachments/" 2>/dev/null || true
  if [ -n "$(find "$OUT/attachments" -type f \( -iname '*.mp4' -o -iname '*.mov' \) 2>/dev/null)" ]; then
    "$DIR/../tool/fit-videos.sh" "$OUT/attachments" "$LABEL" || code=1
    echo "Videos:"; find "$OUT/attachments" -type f -iname '*.mp4' | sort
  else echo "No video in the results (is the test plan Runner in use?)"; [ $code -ne 0 ] || code=1; fi
fi
[ $code -eq 0 ] && echo "WALKTHROUGH PASSED on $(j model), iOS $(j osVersion): $OUT" || echo "Walkthrough failed (exit $code); log: $OUT/xcodebuild.log"
exit $code
