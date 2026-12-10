# Google Drive automatic backup setup

FirstDay Bible supports optional automatic backups to the reader's own Google Drive using OAuth 2.0 with PKCE (RFC 7636) and the least-privilege `https://www.googleapis.com/auth/drive.file` scope. The app can only see and update the single backup file it created (`firstday-bible-backup.fdbak.json`), never any other file in the reader's Drive.

Because FirstDay Bible is an open-source mobile app using PKCE, **no client secret is used or stored**—only public OAuth Client IDs passed at build time via `--dart-define`. Builds without those defines still work normally and show a note pointing to the manual file picker.

## 1. Google Cloud Console setup

1. Create or open a Google Cloud project for FirstDay Studio LLC.
2. Enable the **Google Drive API** under *APIs & Services → Library*.
3. Configure the **OAuth consent screen** (*External*):
   - Add the non-sensitive scope `https://www.googleapis.com/auth/drive.file`.
   - Set app name (`FirstDay Bible`), support email, and privacy policy URL.
4. Create two **OAuth 2.0 Client IDs** under *APIs & Services → Credentials*:
   - **iOS client**:
     - Bundle ID: `app.firstdaystudio.bible`
     - Copy the generated client ID (e.g. `123456-abc.apps.googleusercontent.com`).
     - Its redirect URI is automatically `com.googleusercontent.apps.123456-abc:/oauth2redirect` (handled via `ASWebAuthenticationSession`; no `Info.plist` edit needed).
   - **Android client**:
     - Package name: `app.firstdaystudio.bible`
     - SHA-1 signing certificate fingerprint (from your release keystore / Play App Signing).
     - Enable **Custom URI scheme** on the Android client.
     - Copy the generated client ID (e.g. `123456-def.apps.googleusercontent.com`).

## 2. Building with Google Drive enabled

Pass the public client IDs at release build time (for example from GitHub Actions repository variables/secrets):

**iOS:**
```bash
flutter build ipa \
  --dart-define=GOOGLE_DRIVE_CLIENT_ID_IOS=123456-abc.apps.googleusercontent.com
```

**Android:**
```bash
flutter build appbundle \
  --dart-define=GOOGLE_DRIVE_CLIENT_ID_ANDROID=123456-def.apps.googleusercontent.com \
  --android-project-arg=googleDriveRedirectScheme=com.googleusercontent.apps.123456-def
```

## 3. Token security

- **iOS:** Refresh tokens are stored in the iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
- **Android:** Refresh tokens are encrypted with an `AndroidKeyStore` AES-256-GCM key before being stored in private app preferences (`android:allowBackup="false"`).
- Disconnecting in **Backup and restore** revokes the token with Google and deletes it from the device.
