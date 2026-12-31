#!/bin/bash
# Makes every UI test screen recording (.mp4/.mov) under a folder fit a size limit, so it can be attached to a GitHub
# issue or pull request comment and kept as a workflow artifact without eating the 500 MB GitHub Free allows.
# The limit is VIDEO_MAX_MB, default 10 (GitHub's limit for a video in a comment on the Free plan; 100 on paid plans).
#   fit-videos.sh <folder> [label]      label (e.g. "iPhone-16-Pro-iPhone17,1-iOS-26.2-23C55") goes in the file names
# A video over the limit is re-encoded as H.264 (plays in every browser) with macOS's own avconvert, at smaller sizes
# until it fits: 1280 then 960 pixels on the long side (smaller is too small to read the screen). One that still does
# not fit is cut, at 960, into parts ("...-part1of3.mp4") that each fit. The full-size originals stay inside the .xcresult. Needs macOS (avconvert, swift).
set -euo pipefail
D=${1:?folder}; LABEL=${2:-}
MAX_MB=${VIDEO_MAX_MB:-10}
MAX=$(( MAX_MB * 1000 * 1000 ))          # decimal megabytes: a little under the limit however it is counted
LADDER=(Preset1280x720 Preset960x540)   # a portrait phone video: 588x1280, then 444x960
SPLIT=Preset960x540
size() { stat -f %z "$1"; }
seconds() { swift -e 'import AVFoundation; print(CMTimeGetSeconds(AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1])).duration))' "$1" 2>/dev/null | tail -1; }
mb() { awk -v b="$1" 'BEGIN { printf "%.1f MB", b / 1000000 }'; }
safe() { printf "%s" "$1" | tr -c "A-Za-z0-9.,_-" "-" | tr -s "-" | sed -e "s/^-//" -e "s/-$//"; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
find "$D" -type f \( -iname '*.mp4' -o -iname '*.mov' \) > "$T/videos"
[ -s "$T/videos" ] || { echo "fit-videos: no videos in $D"; exit 0; }
bad=0
while IFS= read -r f; do
  dir=$(dirname "$f"); base=$(basename "${f%.*}")
  [ -n "$LABEL" ] && base="$base--$(safe "$LABEL")"
  out="$dir/$base.mp4"
  orig=$(size "$f")
  if [ "$orig" -le "$MAX" ]; then
    [ "$f" = "$out" ] || mv "$f" "$out"
    echo "video $(basename "$out"): $(mb "$orig"), within ${MAX_MB} MB"; continue
  fi
  done_=
  for p in "${LADDER[@]}"; do
    avconvert -s "$f" -p "$p" -o "$T/try.mp4" --replace >/dev/null 2>&1 || continue
    if [ "$(size "$T/try.mp4")" -le "$MAX" ]; then
      mv "$T/try.mp4" "$out"; [ "$f" = "$out" ] || rm -f "$f"
      echo "video $(basename "$out"): $(mb "$orig") -> $(mb "$(size "$out")") ($p)"; done_=1; break
    fi
  done
  [ -n "$done_" ] && continue
  # still too big at 960: parts of equal length, each under the limit
  low=$(size "$T/try.mp4" 2>/dev/null || echo "$orig")
  dur=$(seconds "$f") || dur=; [ -n "$dur" ] || { echo "fit-videos: could not read the length of $f"; bad=1; continue; }
  n=$(( (low + MAX * 85 / 100 - 1) / (MAX * 85 / 100) )); [ "$n" -ge 2 ] || n=2
  while :; do
    len=$(awk -v d="$dur" -v n="$n" 'BEGIN { printf "%.3f", d / n + 0.05 }')
    rm -f "$T"/part*.mp4; ok=1
    for i in $(seq 1 "$n"); do
      st=$(awk -v l="$len" -v i="$i" 'BEGIN { printf "%.3f", (i - 1) * (l - 0.05) }')
      avconvert -s "$f" -p "$SPLIT" -o "$T/part$i.mp4" --replace --start "$st" --duration "$len" >/dev/null 2>&1 || { ok=0; break; }
      [ "$(size "$T/part$i.mp4")" -le "$MAX" ] || { ok=0; break; }
    done
    [ "$ok" = 1 ] && break
    n=$(( n * 3 / 2 + 1 ))
    [ "$n" -le 200 ] || { echo "fit-videos: could not fit $f"; bad=1; continue 2; }
  done
  for i in $(seq 1 "$n"); do mv "$T/part$i.mp4" "$dir/$base-part${i}of$n.mp4"; done
  rm -f "$f"
  echo "video $base: $(mb "$orig") -> $n parts of at most ${MAX_MB} MB ($base-part1of$n.mp4 ...)"
done < "$T/videos"
exit $bad
