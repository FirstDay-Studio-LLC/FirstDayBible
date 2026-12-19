#!/bin/bash
# An App Store App Preview from a simulator recording (FirstDayDisplayPro issue #457), for tool/ios/store_shots.sh.
#   store-preview.sh <recording.mov> <recording start, epoch s> <first screenshot, epoch s> <last screenshot, epoch s> <iphone|ipad> <out.mov>
# Keeps from 0.5 s before the first screenshot to 0.8 s after the last (never the launch or the home screen), sped up to fit 29 s when longer and held on the
# last frame to 15.5 s when shorter (Apple takes 15 to 30 s), at the size App Store Connect takes (886 x 1920 for
# iPhones, 1200 x 1600 for the 13" iPad), 30 fps H.264 High@4.0 ~10 Mbps with a silent 256 kbps stereo AAC track
# (Apple's App preview specifications). Needs ffmpeg (installed with Homebrew when missing).
set -euo pipefail
REC=$1; T0=$2; FIRST=$3; LAST=$4; DEV=$5; OUT=$6
case "$DEV" in iphone) W=886; H=1920 ;; ipad) W=1200; H=1600 ;; *) echo "device must be iphone or ipad"; exit 2 ;; esac
command -v ffmpeg >/dev/null || brew install ffmpeg >/dev/null
# the recording can stop before 3 s after the last screenshot: count only what it has
RL=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$REC")
read -r S D <<<"$(awk -v f="$FIRST" -v l="$LAST" -v t="$T0" -v r="$RL" 'BEGIN{s=f-t-0.5; if(s<0)s=0; e=l-t+0.8; if(e>r)e=r; printf "%.2f %.2f", s, e-s}')"
VF="fps=30"
read -r SPEED PAD <<<"$(awk -v d="$D" 'BEGIN{sp=1; pad=0; if(d>29) sp=d/29; else if(d<15.5) pad=15.5-d; printf "%.4f %.2f", sp, pad}')"
[ "$SPEED" != 1.0000 ] && VF="setpts=PTS/$SPEED,$VF"
[ "$PAD" != 0.00 ] && VF="$VF,tpad=stop_mode=clone:stop_duration=$PAD"
VF="$VF,scale=$W:$H:force_original_aspect_ratio=decrease:flags=lanczos,pad=$W:$H:(ow-iw)/2:(oh-ih)/2:color=black,setsar=1,format=yuv420p"
echo "preview: ${D}s from ${S}s, speed x$SPEED, hold ${PAD}s, ${W}x$H"
ffmpeg -y -loglevel error -ss "$S" -t "$D" -i "$REC" -f lavfi -i anullsrc=r=48000:cl=stereo \
  -vf "$VF" -r 30 -c:v libx264 -profile:v high -level 4.0 -b:v 10M -maxrate 12M -bufsize 20M -pix_fmt yuv420p \
  -c:a aac -b:a 256k -ar 48000 -ac 2 -shortest -t 29.5 -movflags +faststart "$OUT"
LEN=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$OUT")
awk -v l="$LEN" 'BEGIN{exit !(l>=15 && l<=30)}' || { echo "::error::the preview is ${LEN}s; Apple takes 15 to 30 s"; exit 1; }
echo "preview length ${LEN}s"
