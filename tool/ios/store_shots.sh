#!/usr/bin/env bash
# App Store screenshots of FirstDay Bible on iOS simulators (macOS with Xcode and Flutter), for
# .github/workflows/ios-store-shots.yml. Runs integration_test/store_shots_test.dart with `flutter drive` on:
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

shoot() {   # shoot <size> <expected WxH> <device names...>
  local size=$1 want=$2; shift 2
  local t; t=$(devtype "$@")
  [ -n "$t" ] || { echo "none of these simulators exist: $*" >&2; exit 1; }
  local udid; udid=$(xcrun simctl create "store-$size" "$t" "$runtime")
  echo "== $size on $t ($udid)"
  xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance light || true
  local dir="$OUT/raw-$size"; rm -rf "$dir"
  # at most 20 minutes per device (macOS has no `timeout`); on a hang, show what the simulator shows
  local log="$OUT/drive-$size.log"
  if ! SHOTS_DIR="$dir" perl -e 'alarm shift; exec @ARGV' 1200 flutter drive --verbose \
      --driver=test_driver/integration_test.dart --target=integration_test/store_shots_test.dart \
      -d "$udid" --no-pub > "$log" 2>&1; then
    echo "::error::flutter drive failed or hung on $size; its last lines:"
    grep -v '^\[ *+\?[0-9]* ms\] *$' "$log" | tail -n 120 || true
    xcrun simctl io "$udid" screenshot "$OUT/hang-$size.png" >/dev/null 2>&1 && sips -Z 360 "$OUT/hang-$size.png" >/dev/null &&
      { echo "STORESHOT hang-$size.png"; base64 -i "$OUT/hang-$size.png" | tr -d '\n'; echo; echo "STORESHOT end"; }
    exit 1
  fi
  grep -E 'STORE_SHOTS|All tests passed|Some tests failed' "$log" || true
  xcrun simctl shutdown "$udid" || true; xcrun simctl delete "$udid" || true
  local n=0
  for f in $(ls "$dir"/*.png | sort); do
    local got; got=$(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixelWidth/{w=$2}/pixelHeight/{h=$2}END{print w"x"h}')
    [ "$got" = "$want" ] || { echo "::error::$f is $got, Apple wants $want for $size"; exit 1; }
    cp "$f" "$OUT/$size-$(basename "$f")"; n=$((n+1))
  done
  [ "$n" -ge 3 ] || { echo "::error::only $n screenshots for $size"; exit 1; }
  rm -rf "$dir"
}

shoot iphone69 1320x2868 'iPhone 17 Pro Max' 'iPhone 16 Pro Max'
shoot iphone63 1206x2622 'iPhone 17 Pro' 'iPhone 16 Pro'
shoot ipad13 2064x2752 'iPad Pro 13-inch (M5)' 'iPad Pro 13-inch (M4)'
ls -l "$OUT"

if [ "${SHOTS_IN_LOG:-0}" = 1 ]; then
  for f in "$OUT"/*.png; do
    sips -Z 360 "$f" --out "$RUNNER_TEMP/preview.png" >/dev/null 2>&1 || sips -Z 360 "$f" --out /tmp/preview.png >/dev/null
    p="${RUNNER_TEMP:-/tmp}/preview.png"
    echo "STORESHOT $(basename "$f")"; base64 -i "$p" | tr -d '\n'; echo; echo "STORESHOT end"
  done
fi

if [ "${UPLOAD:-0}" = 1 ]; then
  : "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_P8:?}"
  key=$(mktemp); trap 'rm -f "$key"' EXIT
  printf '%s' "$ASC_KEY_P8" > "$key"
  export ASC_KEY_P8_FILE="$key"
  node tool/ios/asc.mjs screenshots "$BUNDLE" APP_IPHONE_67 $(ls "$OUT"/iphone69-*.png | sort)
  node tool/ios/asc.mjs screenshots "$BUNDLE" APP_IPHONE_61 $(ls "$OUT"/iphone63-*.png | sort)
  node tool/ios/asc.mjs screenshots "$BUNDLE" APP_IPAD_PRO_3GEN_129 $(ls "$OUT"/ipad13-*.png | sort)
fi
