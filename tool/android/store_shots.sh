#!/usr/bin/env bash
# Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
# Google Play screenshots of FirstDay Bible on a running Android emulator, for .github/workflows/play-listing.yml. Runs
# integration_test/store_shots_test.dart (built as a debug APK) at two screen sizes, both 9:16 as Play asks:
#   phone   1080 x 1920 (411 dp wide)  -> phoneScreenshots
#   tablet  1440 x 2560 (960 dp wide)  -> sevenInchScreenshots and tenInchScreenshots
# and writes <out>/<size>-<n>-<name>.png, framed with the headlines in tool/android/store/captions.json.
#   bash tool/android/store_shots.sh <debug apk> <out dir>
# With SHOTS_IN_LOG=1 it prints small previews in the log between STORESHOT lines (base64 JPEG).
# One size failing doesn't stop the other; failures are listed at the end.
set -uo pipefail
APK=${1:?usage: store_shots.sh <apk> <out dir>}; OUT=${2:?out dir}
PKG=app.firstdaystudio.bible
mkdir -p "$OUT"

adb install -r -g "$APK" || exit 1
# the word study picture needs a download, so wait until the emulator can look up github.com (GitHub's runners drop pings,
# so only the lookup counts)
for i in $(seq 30); do
  adb shell ping -c 1 -W 1 github.com 2>&1 | grep -q '^PING github.com' && { echo "network ready"; break; }
  [ "$i" = 30 ] && { echo "::warning::the emulator can't look up github.com"; adb shell dumpsys connectivity | head -n 30; }
  sleep 2
done
# a tidy status bar: 9:41, full signal and battery, no notifications
adb shell settings put global sysui_demo_allowed 1
demo() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }

shoot() {   # shoot <size> <WxH> <density>
  local size=$1 wh=$2 dpi=$3 seen=0 waited=0 log="$OUT/$1.log" dir="$OUT/raw-$1"
  echo "== $size $wh at $dpi dpi"
  rm -rf "$dir"; mkdir -p "$dir"
  adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null
  adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>/dev/null
  adb shell wm size "$wh"; adb shell wm density "$dpi"; sleep 5
  demo enter; demo clock -e hhmm 0941; demo battery -e level 100 -e plugged false
  demo network -e wifi show -e level 4; demo notifications -e visible false
  adb logcat -c
  adb shell am start -W -n "$PKG/.MainActivity" >/dev/null
  while :; do
    adb logcat -d -s flutter:V > "$log"
    local name; name=$(grep -o 'STORE_SHOTS ready [A-Za-z0-9-]*' "$log" | awk '{print $3}' | sed -n "$((seen + 1))p")
    if [ -n "$name" ]; then
      sleep 2
      adb exec-out screencap -p > "$dir/$name.png"
      # tells the app to go on; Dart's temp folder on Android is the app's code_cache or cache
      adb shell "run-as $PKG sh -c 'touch code_cache/$name.taken cache/$name.taken'"
      echo "took $name"; seen=$((seen + 1)); continue
    fi
    grep -q 'STORE_SHOTS done' "$log" && break
    if [ "$waited" -ge 300 ] || grep -qE 'Some tests failed|\[E\]|EXCEPTION CAUGHT|Test failed' "$log"; then
      echo "::error::the $size screenshots failed or hung"; tail -n 60 "$log"
      adb exec-out screencap -p > "$OUT/hang-$size.png"; return 1
    fi
    sleep 2; waited=$((waited + 2))
  done
  local f n=0
  for f in "$dir"/*.png; do
    python3 - "$f" "$wh" <<'PY' || return 1
import sys
from PIL import Image
im = Image.open(sys.argv[1]); got = '%dx%d' % im.size
if got != sys.argv[2]: sys.exit(f'::error::{sys.argv[1]} is {got}, expected {sys.argv[2]}')
PY
    cp "$f" "$OUT/$size-$(basename "$f")"; n=$((n + 1))
  done
  [ "$n" -eq 4 ] || { echo "::error::$n $size screenshots, expected 4"; return 1; }
  python3 tool/ios/store-frame.py tool/android/store/captions.json bible "$OUT/$size"-[0-9]-*.png --out "$OUT"
}

failed=""
shoot phone 1080x1920 420 || failed="$failed phone"
shoot tablet 1440x2560 240 || failed="$failed tablet"
adb shell wm size reset; adb shell wm density reset
rm -rf "$OUT"/raw-*
if [ "${SHOTS_IN_LOG:-0}" = 1 ]; then
  for f in "$OUT"/*.png; do
    echo "STORESHOT $(basename "$f")"
    python3 -c "
import base64, io, sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB'); im.thumbnail((400, 720)); b = io.BytesIO(); im.save(b, 'JPEG', quality=70)
print(base64.b64encode(b.getvalue()).decode())" "$f"
    echo "STORESHOT end"
  done
fi
[ -z "$failed" ] || { echo "::error::no screenshots for:$failed"; exit 1; }
