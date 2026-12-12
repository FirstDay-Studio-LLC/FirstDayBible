#!/usr/bin/env bash
# Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
# Checks that a release AAB and APK are signed with the expected key: the certificate's SHA-256
# fingerprint must equal the given one, for every signer of both files.
#
#   bash tool/android/sign_check.sh <app-release.aab> <app-release.apk> <expected SHA-256, with or without colons>
#
# The AAB is checked with keytool (an AAB is signed with a JAR signature); the APK with apksigner from the Android SDK's
# newest build-tools (ANDROID_HOME or ANDROID_SDK_ROOT), since an APK may carry only v2/v3 signatures.
# Needs Java (keytool, java) on PATH. Prints fingerprints only; certificates are public.
set -euo pipefail

aab=${1:?AAB path}; apk=${2:?APK path}; want=${3:?expected SHA-256}
# fingerprints as lowercase hex without colons or spaces, one per line
norm() { tr -d ': \r\t' | tr 'A-F' 'a-f' | sed '/^$/d'; }
want=$(printf '%s' "$want" | norm)
[[ "$want" =~ ^[0-9a-f]{64}$ ]] || { echo "::error::The expected fingerprint is not a SHA-256 value."; exit 1; }
for f in "$aab" "$apk"; do [ -s "$f" ] || { echo "::error::$f is missing or empty."; exit 1; }; done

# AAB: every "SHA256:" line keytool prints (one per signer certificate) must be the expected key.
aab_fps=$(keytool -printcert -jarfile "$aab" | sed -n 's/^[[:space:]]*SHA256:[[:space:]]*//p' | norm)
[ -n "$aab_fps" ] || { echo "::error::$aab is not signed (keytool found no certificate)."; exit 1; }

# APK: apksigner verifies every signature scheme, then lists the signer certificates' digests.
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
[ -n "$sdk" ] || { echo "::error::Neither ANDROID_HOME nor ANDROID_SDK_ROOT is set."; exit 1; }
if command -v cygpath >/dev/null 2>&1; then sdk=$(cygpath -u "$sdk"); fi
bt=$( (ls -d "$sdk"/build-tools/*/ 2>/dev/null || true) | sort -V | tail -1)
[ -n "$bt" ] && [ -f "$bt/lib/apksigner.jar" ] || { echo "::error::No apksigner in $sdk/build-tools."; exit 1; }
jar="$bt/lib/apksigner.jar"
if command -v cygpath >/dev/null 2>&1; then jar=$(cygpath -w "$jar"); fi
if ! out=$(java -jar "$jar" verify --print-certs "$apk" 2>&1); then
  printf '%s\n' "$out" >&2
  echo "::error::$apk: apksigner verification failed."
  exit 1
fi
apk_fps=$(printf '%s\n' "$out" | sed -nE 's/^(V[0-9.]+ )?Signer.*certificate SHA-256 digest:[[:space:]]*//p' | norm)
if [ -z "$apk_fps" ]; then
  printf '%s\n' "$out" >&2
  echo "::error::$apk: apksigner listed no signer."
  exit 1
fi

bad=0
while read -r fp; do
  if [ "$fp" = "$want" ]; then
    echo "AAB signer: $fp (expected key)"
  else
    echo "::error::AAB signer $fp is not the expected key $want"
    bad=1
  fi
done <<<"$aab_fps"
while read -r fp; do
  if [ "$fp" = "$want" ]; then
    echo "APK signer: $fp (expected key)"
  else
    echo "::error::APK signer $fp is not the expected key $want"
    bad=1
  fi
done <<<"$apk_fps"
exit "$bad"
