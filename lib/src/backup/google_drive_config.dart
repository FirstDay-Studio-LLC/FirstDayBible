// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;

/// Least-privilege Google Drive scope: FirstDay Bible can only see and update
/// backup files it created itself, never any other file in the reader's Drive.
const String googleDriveFileScope =
    'https://www.googleapis.com/auth/drive.file';

/// File name kept in the reader's Google Drive for automatic backups.
const String googleDriveBackupFileName = 'firstday-bible-backup.fdbak.json';

/// Build-time OAuth 2.0 public client IDs injected via `--dart-define`.
/// Native mobile apps use PKCE without any client secret; no credentials are
/// stored in the repository.
const String _androidClientId = String.fromEnvironment(
  'GOOGLE_DRIVE_CLIENT_ID_ANDROID',
);
const String _iosClientId = String.fromEnvironment(
  'GOOGLE_DRIVE_CLIENT_ID_IOS',
);
const String _androidRedirectOverride = String.fromEnvironment(
  'GOOGLE_DRIVE_REDIRECT_URI_ANDROID',
);

/// Public OAuth configuration for connecting to Google Drive on this platform.
class GoogleDriveConfig {
  const GoogleDriveConfig({required this.clientId, required this.redirectUri});

  /// Reads the platform's client ID from compile-time `--dart-define` values.
  factory GoogleDriveConfig.fromEnvironment([TargetPlatform? platform]) {
    final target = platform ?? defaultTargetPlatform;
    switch (target) {
      case TargetPlatform.iOS:
        final id = _iosClientId.trim();
        final scheme = reversedClientIdScheme(id);
        return GoogleDriveConfig(
          clientId: id,
          redirectUri: scheme == null ? '' : '$scheme:/oauth2redirect',
        );
      case TargetPlatform.android:
        final id = _androidClientId.trim();
        final override = _androidRedirectOverride.trim();
        final scheme = reversedClientIdScheme(id);
        return GoogleDriveConfig(
          clientId: id,
          redirectUri: override.isNotEmpty
              ? override
              : (scheme == null ? '' : '$scheme:/oauth2redirect'),
        );
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return const GoogleDriveConfig(clientId: '', redirectUri: '');
    }
  }

  /// Public OAuth 2.0 installed-app client ID (never a secret).
  final String clientId;

  /// Custom-scheme redirect URI registered for this OAuth client.
  final String redirectUri;

  /// Whether Google Drive backup is configured in this build.
  bool get isConfigured =>
      clientId.isNotEmpty && redirectUri.isNotEmpty && callbackScheme != null;

  /// Custom URL scheme portion of [redirectUri] (before `:`).
  String? get callbackScheme {
    final colon = redirectUri.indexOf(':');
    if (colon <= 0) return null;
    return redirectUri.substring(0, colon);
  }
}

/// Converts a Google OAuth client ID such as
/// `12345-abc.apps.googleusercontent.com` to its reversed-DNS custom scheme
/// `com.googleusercontent.apps.12345-abc`, or returns null if malformed.
String? reversedClientIdScheme(String clientId) {
  const suffix = '.apps.googleusercontent.com';
  final clean = clientId.trim();
  if (!clean.endsWith(suffix) || clean.length <= suffix.length) return null;
  final prefix = clean.substring(0, clean.length - suffix.length);
  if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(prefix)) return null;
  return 'com.googleusercontent.apps.$prefix';
}
