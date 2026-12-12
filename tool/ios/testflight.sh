#!/bin/bash
# Archives FirstDay Bible for iOS, signs it for the App Store and uploads it to App Store Connect (TestFlight).
# Run by the "iOS TestFlight" workflow (.github/workflows/ios-testflight.yml) on a GitHub-hosted Mac:
#   bash tool/ios/testflight.sh <outDir>
# Adapted from FirstDaySites' .github/scripts/ios-testflight.sh (same team, same secret names, same API client).
# Needs (GitHub Actions secrets as environment variables, never on the command line or in the log):
#   IOS_DIST_P12, P12_PASSWORD               the Apple Distribution certificate and key (.p12 in base64) and its password
#   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8    an App Store Connect team API key (App Manager or Admin)
# BUILD_NAME  the version App Store Connect shows (CFBundleShortVersionString); default 1.0, the store version.
# UPLOAD=0 archives and signs without uploading.
# UNSIGNED=1 needs no secrets: it only proves the Release archive builds (code signing off) and uploads nothing.
# CHECK_ONLY=1 only checks the shape of the App Store Connect key secrets (never prints them) and stops.
# The certificate goes into a throwaway keychain that only this script uses and deletes at the end, whatever happens.
# The build number is the UTC time (yymmddHHMM), so every upload is newer than the last.
set -euo pipefail
OUTDIR="${1:?output folder}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEAM=9NP8R76CN3
BUNDLE=app.firstdaystudio.bible; NAME="FirstDay Bible"
BUILD_NAME="${BUILD_NAME:-1.0}"
[[ "$BUILD_NAME" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "BUILD_NAME must look like 1.0 or 1.0.1" >&2; exit 1; }
mkdir -p "$OUTDIR"; OUTDIR="$(cd "$OUTDIR" && pwd)"
BUILD=$(date -u +%y%m%d%H%M)

umask 077
WORK="$(mktemp -d "${RUNNER_TEMP:-/tmp}/fdbios.XXXXXX")"
ARCHIVE="$WORK/Runner.xcarchive"
APPPATH="$ARCHIVE/Products/Applications/Runner.app"
trap 'rm -rf "$WORK"' EXIT

# FLUTTER_BUILD_NAME is also passed to xcodebuild: Flutter turns "1.0" into "1.0.0", and the build must match the
# store version exactly.
# Flutter writes ios/Flutter/Generated.xcconfig (version, build number, release mode) and runs pod install.
configure() {
  local args=(--config-only --release --no-codesign --build-name "$BUILD_NAME" --build-number "$BUILD")
  if [ -n "${GOOGLE_DRIVE_CLIENT_ID_IOS:-}" ]; then
    args+=("--dart-define=GOOGLE_DRIVE_CLIENT_ID_IOS=$GOOGLE_DRIVE_CLIENT_ID_IOS")
  fi
  (cd "$ROOT" && flutter build ios "${args[@]}") \
    > "$OUTDIR/flutter-config.log" 2>&1 || { tail -40 "$OUTDIR/flutter-config.log" >&2; exit 1; }
}
check_app() {
  local got v
  got=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APPPATH/Info.plist")
  [ "$got" = "$BUNDLE" ] || { echo "bundle id is $got, expected $BUNDLE" >&2; exit 1; }
  v=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APPPATH/Info.plist")
  [ "$v" = "$BUILD_NAME" ] || { echo "version is $v, expected $BUILD_NAME" >&2; exit 1; }
}

if [ "${UNSIGNED:-0}" = 1 ]; then
  configure
  xcodebuild archive -workspace "$ROOT/ios/Runner.xcworkspace" -scheme Runner -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" FLUTTER_BUILD_NAME="$BUILD_NAME" \
    > "$OUTDIR/archive.log" 2>&1 || { grep -E "error:|\*\* ARCHIVE" "$OUTDIR/archive.log" | head -40 >&2; exit 1; }
  check_app
  echo "archived $NAME $BUILD_NAME ($BUILD) for iOS, unsigned (Release build check only; nothing uploaded)"
  exit 0
fi

: "${IOS_DIST_P12:?IOS_DIST_P12 is not set}" "${P12_PASSWORD:?P12_PASSWORD is not set}"
: "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_P8:?}"
clean() { local v; v=$(printf '%s' "$2" | LC_ALL=C tr -cd "$3")
  [ "${#v}" = "${#2}" ] || echo "warning: $1 had $(( ${#2} - ${#v} )) stray character(s) (removed); save the secret again without them" >&2
  printf '%s' "$v"; }
ASC_KEY_ID=$(clean ASC_KEY_ID "$ASC_KEY_ID" 'A-Z0-9'); ASC_ISSUER_ID=$(clean ASC_ISSUER_ID "$ASC_ISSUER_ID" '0-9a-fA-F-')
[[ "$ASC_KEY_ID" =~ ^[A-Z0-9]{10}$ ]] || { echo "ASC_KEY_ID is not a 10-character Key ID (it has ${#ASC_KEY_ID} characters)" >&2; exit 1; }
UUID_RE='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
[[ "$ASC_ISSUER_ID" =~ $UUID_RE ]] || { echo "ASC_ISSUER_ID is not the Issuer ID (a 36-character UUID; it has ${#ASC_ISSUER_ID} characters)" >&2; exit 1; }
grep -q 'BEGIN PRIVATE KEY' <<<"$ASC_KEY_P8" || { echo "ASC_KEY_P8 is not the contents of the .p8 file" >&2; exit 1; }
if [ "${CHECK_ONLY:-0}" = 1 ]; then echo "the App Store Connect key secrets have the right shape"; exit 0; fi

KC="$WORK/signing.keychain-db"; KCPW="$(openssl rand -hex 24)"
PROFILES_DIRS=("$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles")
OLD_KCS=()
while IFS= read -r k; do k="${k#"${k%%[![:space:]]*}"}"; k="${k%\"}"; OLD_KCS+=("${k#\"}"); done < <(security list-keychains -d user)
PUUID=""
cleanup() {
  security list-keychains -d user -s ${OLD_KCS[@]+"${OLD_KCS[@]}"} >/dev/null 2>&1 || true
  security delete-keychain "$KC" >/dev/null 2>&1 || true
  if [ -n "$PUUID" ]; then for d in "${PROFILES_DIRS[@]}"; do rm -f "$d/$PUUID.mobileprovision"; done; fi
  rm -rf "$WORK"
}
trap cleanup EXIT
printf '%s' "$ASC_KEY_P8" > "$WORK/key.p8"
export ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8_FILE="$WORK/key.p8"
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$WORK/key.p8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

# 1. throwaway keychain with the Apple Distribution certificate (plus Apple's WWDR G3 intermediate)
security create-keychain -p "$KCPW" "$KC"
security set-keychain-settings -lut 7200 "$KC"
security unlock-keychain -p "$KCPW" "$KC"
printf '%s' "$IOS_DIST_P12" | base64 --decode > "$WORK/dist.p12"
security import "$WORK/dist.p12" -k "$KC" -P "$P12_PASSWORD" -f pkcs12 -T /usr/bin/codesign >/dev/null
rm -f "$WORK/dist.p12"
curl -fsSL --retry 3 -o "$WORK/wwdrg3.cer" https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer
security import "$WORK/wwdrg3.cer" -k "$KC" >/dev/null 2>&1 || true
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KCPW" "$KC" >/dev/null
security list-keychains -d user -s "$KC" ${OLD_KCS[@]+"${OLD_KCS[@]}"}
CN=$(security find-identity -v -p codesigning "$KC" | sed -n "s/.*\"\(Apple Distribution: .*($TEAM)\)\".*/\1/p" | head -1)
[ -n "$CN" ] || { echo "no valid 'Apple Distribution ... ($TEAM)' identity in IOS_DIST_P12" >&2; exit 1; }
SERIAL=$(security find-certificate -c "$CN" -p "$KC" | openssl x509 -noout -serial | cut -d= -f2)
echo "identity: $CN"

# 2. App Store Connect: bundle ID, app record (made by the owner on the website) and App Store profile
ASC="$ROOT/tool/ios/asc.mjs"
node "$ASC" bundle "$BUNDLE" "$NAME" >/dev/null
APPID=$(node "$ASC" app "$BUNDLE")
PUUID=$(node "$ASC" profile "$BUNDLE" "$SERIAL" "$WORK/app.mobileprovision")
[[ "$PUUID" =~ ^[0-9A-Fa-f-]{36}$ ]] || { echo "no provisioning profile" >&2; exit 1; }
for d in "${PROFILES_DIRS[@]}"; do mkdir -p "$d"; cp "$WORK/app.mobileprovision" "$d/$PUUID.mobileprovision"; done
echo "profile: $PUUID; App Store Connect app: $APPID"

# 3. archive (Release, signed for the App Store). Manual signing goes on the Runner app target only (in this
# checkout's copy of the project, never committed), so Swift packages and other targets stay unsigned.
configure
PBX="$ROOT/ios/Runner.xcodeproj/project.pbxproj"
LINE='PRODUCT_BUNDLE_IDENTIFIER = app.firstdaystudio.bible;'
[ "$(grep -c "$LINE" "$PBX")" -ge 1 ] || { echo "Runner target not found in project.pbxproj" >&2; exit 1; }
perl -0pi -e "s/(\\t+)\Q$LINE\E/\$1$LINE\n\$1CODE_SIGN_STYLE = Manual;\n\$1DEVELOPMENT_TEAM = $TEAM;\n\$1PROVISIONING_PROFILE_SPECIFIER = \"$PUUID\";\n\$1\"CODE_SIGN_IDENTITY[sdk=iphoneos*]\" = \"Apple Distribution\";/g" "$PBX"
xcodebuild archive -workspace "$ROOT/ios/Runner.xcworkspace" -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  OTHER_CODE_SIGN_FLAGS="--keychain $KC" FLUTTER_BUILD_NAME="$BUILD_NAME" > "$OUTDIR/archive.log" 2>&1 \
  || { grep -E "error:|\*\* ARCHIVE" "$OUTDIR/archive.log" | head -40 >&2; exit 1; }
codesign --verify --deep --strict "$APPPATH"
grep -q "Authority=Apple Distribution: .*($TEAM)" <<<"$(codesign -dvv "$APPPATH" 2>&1)" || { echo "not signed for distribution" >&2; exit 1; }
check_app
echo "archived $NAME $BUILD_NAME ($BUILD)"

# 4. export for App Store Connect, uploading it unless UPLOAD=0 or the app record does not exist yet
DEST="upload"
if [ "${UPLOAD:-1}" != 1 ]; then DEST="export"; fi
if [ "$APPID" = none ]; then
  DEST="export"
  echo "::warning::No App Store Connect app for $BUNDLE yet: create it (My Apps > + > New App, bundle ID $BUNDLE), then run this again."
fi
cat > "$WORK/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DEST</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key><dict><key>$BUNDLE</key><string>$PUUID</string></dict>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$WORK/export.plist" -exportPath "$OUTDIR/export" "${AUTH[@]}" \
  > "$OUTDIR/export.log" 2>&1 || { grep -E "error|Error|\*\* EXPORT" "$OUTDIR/export.log" | head -40 >&2; exit 1; }
grep -E "\*\* EXPORT|Upload succeeded|Uploaded" "$OUTDIR/export.log" | tail -3 || true
if [ "$DEST" = upload ]; then
  echo "uploaded $NAME $BUILD_NAME ($BUILD) to App Store Connect: it shows in TestFlight after Apple's processing (usually 5-30 minutes)"
fi
if [ "$APPID" = none ] && [ "${UPLOAD:-1}" = 1 ]; then
  echo "::error::Not uploaded: App Store Connect has no app for $BUNDLE yet (signing and export worked)."; exit 2
fi
