# Release preparation and store publishing

FirstDay Bible releases are built exclusively on GitHub-hosted runners (`ubuntu-latest` for Android, `macos-latest` for iOS) with all GitHub Actions pinned by full commit SHA and zero secrets checked into git.

## Version source of truth

- App semantic version lives in `pubspec.yaml` (`version: X.Y.Z+B`).
- Human-readable release notes live in [CHANGELOG.md](../CHANGELOG.md) under `## [X.Y.Z] - YYYY-MM-DD`.

## Required GitHub Actions configuration

### Secrets (sensitive, organization level)

All of these live in the FirstDay-Studio-LLC organization secrets (Settings → Secrets and variables → Actions at org level, all repositories), not in this repository. Do not add app-specific copies.

| Secret | Used by | Purpose |
|---|---|---|
| `IOS_DIST_P12` | `ios-testflight.yml` | Base64-encoded Apple Distribution PKCS12 certificate |
| `P12_PASSWORD` | `ios-testflight.yml` | Password protecting `IOS_DIST_P12` |
| `ASC_KEY_ID` | `ios-testflight.yml`, `ios-store-shots.yml` | App Store Connect API Key ID |
| `ASC_ISSUER_ID` | `ios-testflight.yml`, `ios-store-shots.yml` | App Store Connect Issuer UUID |
| `ASC_KEY_P8` | `ios-testflight.yml`, `ios-store-shots.yml` | App Store Connect API `.p8` private key |
| `ANDROID_UPLOAD_KEYSTORE_BASE64` | `android-release.yml` | Base64-encoded Android upload PKCS12 keystore |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | `android-release.yml` | Password for the Android keystore |
| `ANDROID_UPLOAD_KEY_ALIAS` | `android-release.yml` | Upload key alias inside the Android keystore |
| `ANDROID_UPLOAD_KEY_PASSWORD` | `android-release.yml` | Password for the Android upload key |
| `PLAY_SERVICE_ACCOUNT_JSON` | `android-release.yml` | Google Play service account JSON (internal testing track only) |

### Repository variables (public)

| Variable | Used by | Purpose |
|---|---|---|
| `ANDROID_UPLOAD_KEY_SHA256` | `android-release.yml` | Optional expected upload certificate SHA-256 fingerprint verified before and after building |

## Running releases

### Android (`.github/workflows/android-release.yml`)

1. Ensure the four `ANDROID_UPLOAD_*` secrets are set in the **organization** settings (**Settings → Secrets and variables → Actions** for FirstDay-Studio-LLC).
2. Optionally set `PLAY_SERVICE_ACCOUNT_JSON` (secret).
3. Run **Actions → Android release → Run workflow** on `main`:
   - Leave `tag` blank for an internal test upload only, or set `tag` (for example `v1.0.0`, matching `pubspec.yaml` and `CHANGELOG.md`) to create/attach `FirstDayBible-android-X.Y.Z.aab` and `.apk` to a GitHub Release.
   - `play` defaults to `internal` (`draft` status while the app is before first Store launch; skips cleanly if `PLAY_SERVICE_ACCOUNT_JSON` is not set). Production promotion stays manual in Google Play Console.

### Google Play listing (`.github/workflows/play-listing.yml`)

The listing's texts, contact details and feature graphic are in `tool/android/store/`. Run **Actions → Google Play listing → Run workflow** on `main` with `upload` on to take new phone and tablet screenshots and replace the listing in Google Play. It never changes a release.

### iOS (`.github/workflows/ios-testflight.yml` and `ios-store-shots.yml`)

1. Run **Actions → iOS TestFlight → Run workflow** on `main` (default `version: 1.0`, matching the App Store Connect listing) to archive, sign, and upload to TestFlight.
2. Run **Actions → iOS App Store screenshots → Run workflow** on `main` (`upload: true`) when refreshed simulator screenshots need to be uploaded to App Store Connect.

## Deep links readiness note

- Custom-scheme links (`firstdaybible://bible/...`) work out of the box on both Android and iOS.
- Android App Links (`https://firstdaysites.com/bible/...`) are configured in `AndroidManifest.xml`; live domain verification requires `https://firstdaysites.com/.well-known/assetlinks.json` (and `apple-app-site-association` plus the Associated Domains entitlement on iOS once hosted).
