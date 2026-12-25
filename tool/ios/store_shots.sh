#!/usr/bin/env bash
# App Store screenshots of FirstDay Bible on iOS simulators (macOS with Xcode and Flutter), for
# .github/workflows/ios-store-shots.yml. Builds integration_test/store_shots_test.dart as the app and runs it on:
#   iphone69  6.9" iPhone (Pro Max)  1320 x 2868  -> APP_IPHONE_67
#   iphone63  6.3" iPhone (Pro)      1206 x 2622  -> APP_IPHONE_61
#   ipad13    13" iPad Pro           2064 x 2752  -> APP_IPAD_PRO_3GEN_129
# and writes <out>/<size>-<n>-<name>.png. Each picture's size is checked against Apple's list.
#   bash tool/ios/store_shots.sh <out dir>
# With UPLOAD=1 (and ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8) it then replaces the screenshots of the version being
# prepared in App Store Connect. With SHOTS_IN_LOG=1 it prints small previews in the log between STORESHOT lines
# (base64 PNG), for checking them where workflow artifacts can't be downloaded.
set -euo pipefail
OUT=${1:?usage: store_shots.sh <out dir>}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
BUNDLE=app.firstdaystudio.bible

runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
r=[x for x in json.load(sys.stdin)["runtimes"] if x.get("isAvailable") and x["name"].startswith("iOS")]
r.sort(key=lambda x: [int(p) for p in x["version"].split(".")])
print(r[-1]["identifier"] if r else "")')
[ -n "$runtime" ] || { echo "no iOS simulator runtime on this Mac" >&2; exit 1; }
echo "runtime $runtime"

# first device type that exists, of the names given (newest first)
devtype() {
  xcrun simctl list devicetypes -j | python3 -c '
import json,sys
have={d["name"]:d["identifier"] for d in json.load(sys.stdin)["devicetypes"]}
for n in sys.argv[1:]:
    if n in have: print(have[n]); break' "$@"
}

# The app with integration_test/store_shots_test.dart as its entry point, built once for every simulator
flutter build ios --simulator --debug --no-pub -t integration_test/store_shots_test.dart
APP=build/ios/iphonesimulator/Runner.app
[ -d "$APP" ] || { echo "::error::no $APP after the build"; exit 1; }

shoot() {   # shoot <size> <expected WxH> <device names...>
  local size=$1 want=$2; shift 2
  local t; t=$(devtype "$@")
  [ -n "$t" ] || { echo "none of these simulators exist: $*" >&2; exit 1; }
  local udid; udid=$(xcrun simctl create "store-$size" "$t" "$runtime")
  echo "== $size on $t ($udid)"
  xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance light || true
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
  xcrun simctl install "$udid" "$APP"
  # a fresh simulator shows system banners (e.g. "Ready for Apple Intelligence") a little after it boots; let them
  # come and go before the app starts, so none lands on a screenshot or the preview
  sleep "${FD_SETTLE:-60}"
  local dir="$OUT/raw-$size" log="$OUT/console-$size.log"; rm -rf "$dir"; mkdir -p "$dir"; : > "$log"
  # Dart's print goes to the simulator's unified log (not the launch console): follow the app's lines there
  xcrun simctl spawn "$udid" log stream --style compact --level debug \
    --predicate 'processImagePath ENDSWITH "/Runner"' > "$log" 2>&1 &
  local pid=$! seen=0 waited=0
  sleep 2
  # the App Preview (iPhone 6.9" and iPad 13" only): record the screen while the screens are shown, each held longer
  local rec="" recpid="" hold=2 first="" last=""
  case "$size" in iphone69|ipad13) [ "${FD_PREVIEW:-1}" = 1 ] && { rec="$OUT/rec-$size.mov"; hold=5; } ;; esac
  if [ -n "$rec" ]; then
    xcrun simctl io "$udid" recordVideo --codec=h264 --force "$rec" > "$OUT/rec-$size.log" 2>&1 & recpid=$!
    local t0; t0=$(date +%s); sleep 1
  fi
  xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" >/dev/null
  # At each "ready" line take the picture, then write <app tmp>/<name>.taken so the app goes on to the next
  # screen (one screen at a time, however late the log delivers its lines); at most 10 minutes in all.
  # Only a failure before "done" counts: Flutter's end-of-test checks can complain after the last screen.
  local tmp; tmp="$(xcrun simctl get_app_container "$udid" "$BUNDLE" data)/tmp"
  while :; do
    local names; names=$(grep -o 'STORE_SHOTS ready [A-Za-z0-9-]*' "$log" | awk '{print $3}' || true)
    local count; count=$(printf '%s\n' "$names" | grep -c . || true)
    if [ "$count" -gt "$seen" ]; then
      local name; name=$(printf '%s\n' "$names" | sed -n "$((seen + 1))p")
      sleep "$hold"
      xcrun simctl io "$udid" screenshot "$dir/$name.png" >/dev/null
      [ -n "$first" ] || first=$(( $(date +%s) - hold )); last=$(date +%s)
      mkdir -p "$tmp"; touch "$tmp/$name.taken"
      echo "took $name"; seen=$((seen + 1))
      continue
    fi
    grep -q 'STORE_SHOTS done' "$log" && break
    sleep 1; waited=$((waited + 1))
    grep -q 'STORE_SHOTS done' "$log" && continue   # arrived during the sleep: take any last screen, then stop
    if [ "$waited" -ge 600 ] || grep -qE 'Some tests failed|EXCEPTION CAUGHT|Test failed' "$log"; then
      echo "::error::the screenshot run on $size failed or hung; its console:"
      grep -E 'flutter|STORE_SHOTS|EXCEPTION|Error|error' "$log" | tail -n 80
      xcrun simctl io "$udid" screenshot "$OUT/hang-$size.png" >/dev/null 2>&1 && sips -Z 360 "$OUT/hang-$size.png" >/dev/null &&
        { echo "STORESHOT hang-$size.png"; base64 -i "$OUT/hang-$size.png" | tr -d '\n'; echo; echo "STORESHOT end"; }
      kill "$pid" 2>/dev/null || true; exit 1
    fi
  done
  kill "$pid" 2>/dev/null || true
  if [ -n "$recpid" ]; then
    kill -INT "$recpid" 2>/dev/null; wait "$recpid" 2>/dev/null || true
    local dev=iphone; [ "$size" = ipad13 ] && dev=ipad
    if [ -s "$rec" ] && bash tool/ios/store-preview.sh "$rec" "$t0" "$first" "$last" "$dev" "$OUT/preview-$size.mov"; then
      echo "preview for $size: $(du -h "$OUT/preview-$size.mov" | cut -f1)"
    else echo "::error::the App Preview for $size could not be made (see $OUT/rec-$size.log)"; PREVIEW_FAILED="${PREVIEW_FAILED:-} $size"; fi
    rm -f "$rec"
  fi
  xcrun simctl shutdown "$udid" || true; xcrun simctl delete "$udid" || true
  local n=0
  for f in $(ls "$dir"/*.png | sort); do
    local got; got=$(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixelWidth/{w=$2}/pixelHeight/{h=$2}END{print w"x"h}')
    [ "$got" = "$want" ] || { echo "::error::$f is $got, Apple wants $want for $size"; exit 1; }
    cp "$f" "$OUT/$size-$(basename "$f")"; n=$((n+1))
  done
  [ "$n" -eq 4 ] || { echo "::error::$n screenshots for $size, expected 4"; exit 1; }
  rm -rf "$dir"
}

shoot iphone69 1320x2868 'iPhone 17 Pro Max' 'iPhone 16 Pro Max'
shoot iphone63 1206x2622 'iPhone 17 Pro' 'iPhone 16 Pro'
shoot ipad13 2064x2752 'iPad Pro 13-inch (M5)' 'iPad Pro 13-inch (M4)'
# the promotional frames: each screenshot on the app's colours with its headline (tool/ios/store_captions.json)
if [ "${FD_FRAME:-1}" = 1 ]; then
  "${FD_PYTHON:-python3}" tool/ios/store-frame.py tool/ios/store_captions.json bible $(ls "$OUT"/*-[0-9]-*.png | sort) --out "$OUT"
fi
ls -l "$OUT"

if [ "${SHOTS_IN_LOG:-0}" = 1 ]; then
  for f in "$OUT"/*.png; do
    p="${RUNNER_TEMP:-/tmp}/preview.png"; sips -Z 360 "$f" --out "$p" >/dev/null
    echo "STORESHOT $(basename "$f")"; base64 -i "$p" | tr -d '\n'; echo; echo "STORESHOT end"
  done
  for f in "$OUT"/preview-*.mov; do [ -f "$f" ] || continue
    for t in 2 8 14; do
      p="${RUNNER_TEMP:-/tmp}/frame.png"; ffmpeg -y -loglevel error -ss "$t" -i "$f" -frames:v 1 -vf scale=300:-2 "$p" || continue
      echo "STORESHOT $(basename "$f" .mov)-${t}s.png"; base64 -i "$p" | tr -d '\n'; echo; echo "STORESHOT end"
    done
  done
fi

if [ "${UPLOAD:-0}" = 1 ]; then
  : "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_P8:?}"
  key=$(mktemp); trap 'rm -f "$key"' EXIT
  printf '%s' "$ASC_KEY_P8" > "$key"
  export ASC_KEY_P8_FILE="$key"
  # each size on its own: one refused upload doesn't stop the others; the run fails at the end if any did
  failed=""
  up() { local display=$1 size=$2; node tool/ios/asc.mjs screenshots "$BUNDLE" "$display" $(ls "$OUT"/$size-*.png | sort) ||
    { echo "::error::upload of the $size screenshots ($display) failed (see above)"; failed="$failed $size"; }; }
  up APP_IPHONE_67 iphone69
  up APP_IPHONE_61 iphone63
  up APP_IPAD_PRO_3GEN_129 ipad13
  pv() { local type=$1 size=$2; [ -s "$OUT/preview-$size.mov" ] && node tool/ios/asc.mjs previews "$BUNDLE" "$type" "$OUT/preview-$size.mov" ||
    { echo "::error::upload of the $size App Preview ($type) failed (see above)"; failed="$failed preview-$size"; }; }
  pv IPHONE_67 iphone69
  # The store shows the 6.3" pictures on its web page and on phones of that size, and a video only when that size has
  # its own: the same recording fits both.
  pv IPHONE_61 iphone69
  pv IPAD_PRO_3GEN_129 ipad13
  [ -z "$failed" ] || { echo "::error::not uploaded:$failed"; exit 1; }
fi
[ -z "${PREVIEW_FAILED:-}" ] || { echo "::error::no App Preview for:$PREVIEW_FAILED"; exit 1; }
