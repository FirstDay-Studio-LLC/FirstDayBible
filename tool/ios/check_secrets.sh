#!/bin/bash
# Checks the five Apple signing secrets without a Mac and without printing them (run by the "Check signing
# secrets" job in .github/workflows/ios-testflight.yml on Linux): the .p12 opens with its password and holds an
# unexpired Apple Distribution certificate for team 9NP8R76CN3 with its private key, the App Store Connect key
# signs in, the certificate is in the developer account and the FirstDay Bible app record exists.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEAM=9NP8R76CN3; BUNDLE=app.firstdaystudio.bible
missing=""
for n in IOS_DIST_P12 P12_PASSWORD ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8; do [ -n "${!n:-}" ] || missing="$missing $n"; done
[ -z "$missing" ] || { echo "::error::Not set:$missing"; exit 1; }
umask 077; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
fail=0
# 1. the certificate
if ! printf '%s' "$IOS_DIST_P12" | tr -d ' \r\n' | base64 --decode > "$W/d.p12" 2>/dev/null; then
  echo "::error::IOS_DIST_P12 is not valid base64 (it should be the output of: base64 -i dist.p12)"; fail=1
else
  export P12_PASSWORD
  if openssl pkcs12 -in "$W/d.p12" -passin env:P12_PASSWORD -nodes -out "$W/d.pem" 2>/dev/null \
     || openssl pkcs12 -legacy -in "$W/d.p12" -passin env:P12_PASSWORD -nodes -out "$W/d.pem" 2>/dev/null; then
    grep -q 'PRIVATE KEY' "$W/d.pem" || { echo "::error::IOS_DIST_P12 has the certificate but not its private key (export it from My Certificates with the key)"; fail=1; }
    openssl x509 -in "$W/d.pem" -out "$W/c.pem"
    SUBJ=$(openssl x509 -in "$W/c.pem" -noout -subject -nameopt RFC2253)
    END=$(openssl x509 -in "$W/c.pem" -noout -enddate | cut -d= -f2)
    SERIAL=$(openssl x509 -in "$W/c.pem" -noout -serial | cut -d= -f2)
    if [[ "$SUBJ" == *"Apple Distribution"* && "$SUBJ" == *"$TEAM"* ]]; then echo "OK  certificate: Apple Distribution for team $TEAM, expires $END"
    else echo "::error::IOS_DIST_P12 is not an Apple Distribution certificate for team $TEAM"; fail=1; fi
    openssl x509 -in "$W/c.pem" -noout -checkend 0 >/dev/null || { echo "::error::the certificate has expired"; fail=1; }
  else
    echo "::error::IOS_DIST_P12 does not open with P12_PASSWORD (wrong password, or not a .p12)"; fail=1
  fi
fi
rm -f "$W/d.p12" "$W/d.pem"
# 2. the App Store Connect key
printf '%s' "$ASC_KEY_P8" > "$W/k.p8"
if ! CHECK_ONLY=1 bash "$ROOT/tool/ios/testflight.sh" "$W/out" >/dev/null 2>"$W/shape"; then
  echo "::error::$(cat "$W/shape")"; exit 1
fi
export ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8_FILE="$W/k.p8"
if APPID=$(node "$ROOT/tool/ios/asc.mjs" app "$BUNDLE" 2>"$W/err"); then
  echo "OK  App Store Connect key signs in"
  if [ "$APPID" = none ]; then echo "::error::no App Store Connect app for $BUNDLE"; fail=1; else echo "OK  app record for $BUNDLE: $APPID"; fi
else
  echo "::error::the App Store Connect key was refused: $(grep -m1 -E "Error|error" "$W/err" || tail -1 "$W/err")"; exit 1
fi
if [ -n "${SERIAL:-}" ]; then
  if out=$(node "$ROOT/tool/ios/asc.mjs" cert "$SERIAL" 2>"$W/err"); then echo "OK  certificate $out"
  else echo "::error::$(grep -m1 -E "Error|error" "$W/err" || tail -1 "$W/err")"; fail=1; fi
fi
[ "$fail" = 0 ] && echo "All five signing secrets work." || exit 1
