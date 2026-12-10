// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show MethodChannel;

import 'backup.dart';
import 'google_drive_config.dart';
import 'pkce.dart';

/// Raised when Google Drive authorization is rejected, invalid or expired.
class GoogleDriveAuthException implements Exception {
  const GoogleDriveAuthException(this.message, {this.reauthRequired = false});

  final String message;

  /// True when the stored refresh token was revoked and must be reconnected.
  final bool reauthRequired;

  @override
  String toString() => message;
}

/// Raised when a Google Drive HTTP request fails.
class GoogleDriveException implements Exception {
  const GoogleDriveException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Metadata returned after finding or uploading a backup file on Google Drive.
class DriveBackupMetadata {
  const DriveBackupMetadata({required this.fileId, required this.modifiedTime});

  final String fileId;
  final DateTime modifiedTime;
}

/// Native platform bridge for launching the system OAuth browser session and
/// storing the refresh token in hardware-backed secure storage (Android
/// KeyStore AES-GCM / iOS Keychain).
abstract interface class GoogleDriveAuthBridge {
  /// Opens the system browser / ASWebAuthenticationSession to [authUrl] and
  /// returns the callback URI matching [callbackScheme], or null if cancelled.
  Future<String?> authorize({
    required String authUrl,
    required String callbackScheme,
  });

  /// Reads the stored refresh token, or null if not connected.
  Future<String?> readRefreshToken();

  /// Stores [token] securely on this device.
  Future<void> writeRefreshToken(String token);

  /// Deletes any stored refresh token from this device.
  Future<void> deleteRefreshToken();
}

/// Platform channel implementation backed by `MainActivity.kt` and
/// `AppDelegate.swift`.
class DeviceGoogleDriveAuthBridge implements GoogleDriveAuthBridge {
  const DeviceGoogleDriveAuthBridge();

  static const MethodChannel _channel = MethodChannel(
    'app.firstdaystudio.bible/google_drive_auth',
  );

  @override
  Future<String?> authorize({
    required String authUrl,
    required String callbackScheme,
  }) => _channel.invokeMethod<String>('authorize', {
    'authUrl': authUrl,
    'callbackScheme': callbackScheme,
  });

  @override
  Future<String?> readRefreshToken() =>
      _channel.invokeMethod<String>('readRefreshToken');

  @override
  Future<void> writeRefreshToken(String token) =>
      _channel.invokeMethod<void>('writeRefreshToken', {'token': token});

  @override
  Future<void> deleteRefreshToken() =>
      _channel.invokeMethod<void>('deleteRefreshToken');
}

/// One HTTP response read by [DriveHttpClient].
class DriveHttpResponse {
  const DriveHttpResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

/// Minimal HTTPS client interface so all OAuth and Drive REST calls are tested
/// offline without hitting Google servers.
abstract interface class DriveHttpClient {
  Future<DriveHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, String> headers = const {},
    String? body,
  });
}

/// Production HTTPS client backed by `dart:io`'s [HttpClient] with strict
/// timeouts and response-size caps.
class IoDriveHttpClient implements DriveHttpClient {
  const IoDriveHttpClient({this.timeout = const Duration(seconds: 20)});

  final Duration timeout;

  @override
  Future<DriveHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      for (final entry in headers.entries) {
        request.headers.set(entry.key, entry.value);
      }
      if (body != null) {
        final bytes = utf8.encode(body);
        request.headers.set(HttpHeaders.contentLengthHeader, bytes.length);
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final chunks = <int>[];
      await for (final chunk in response.timeout(timeout)) {
        if (chunks.length + chunk.length > maxBackupFileLength) {
          throw const FormatException('Backup file is too large');
        }
        chunks.addAll(chunk);
      }
      return DriveHttpResponse(response.statusCode, utf8.decode(chunks));
    } finally {
      client.close(force: true);
    }
  }
}

/// Talks to Google's OAuth 2.0 (PKCE) and Drive REST v3 APIs using only the
/// `drive.file` scope.
class GoogleDriveClient {
  GoogleDriveClient({
    required this.config,
    GoogleDriveAuthBridge? auth,
    DriveHttpClient? http,
    DateTime Function()? clock,
    Random? random,
  }) : _auth = auth ?? const DeviceGoogleDriveAuthBridge(),
       _http = http ?? const IoDriveHttpClient(),
       _clock = clock ?? DateTime.now,
       _random = random;

  final GoogleDriveConfig config;
  final GoogleDriveAuthBridge _auth;
  final DriveHttpClient _http;
  final DateTime Function() _clock;
  final Random? _random;

  String? _accessToken;
  DateTime? _accessTokenExpiry;

  bool get isConfigured => config.isConfigured;

  /// True when a refresh token is stored securely on this device.
  Future<bool> hasStoredSession() async {
    final token = await _auth.readRefreshToken();
    return token != null && token.isNotEmpty;
  }

  /// Runs interactive OAuth 2.0 + PKCE sign-in and stores the refresh token.
  /// Returns false if the reader cancelled sign-in.
  Future<bool> connect() async {
    if (!config.isConfigured) {
      throw const GoogleDriveAuthException(
        'Google Drive backup is not configured in this build.',
      );
    }
    final pkce = PkcePair.generate(_random);
    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': config.clientId,
      'redirect_uri': config.redirectUri,
      'response_type': 'code',
      'scope': googleDriveFileScope,
      'code_challenge': pkce.challenge,
      'code_challenge_method': 'S256',
      'state': pkce.state,
      'access_type': 'offline',
      'prompt': 'consent',
    });

    final callback = await _auth.authorize(
      authUrl: authUri.toString(),
      callbackScheme: config.callbackScheme!,
    );
    if (callback == null || callback.isEmpty) return false;

    final callbackUri = Uri.tryParse(callback);
    if (callbackUri == null) {
      throw const GoogleDriveAuthException('Invalid Google sign-in response.');
    }
    final error = callbackUri.queryParameters['error'];
    if (error == 'access_denied') return false;
    if (error != null && error.isNotEmpty) {
      throw GoogleDriveAuthException('Google sign-in failed ($error).');
    }
    if (callbackUri.queryParameters['state'] != pkce.state) {
      throw const GoogleDriveAuthException(
        'Google sign-in state check failed.',
      );
    }
    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw const GoogleDriveAuthException(
        'Google sign-in did not return an authorization code.',
      );
    }

    final response = await _http.send(
      method: 'POST',
      uri: Uri.https('oauth2.googleapis.com', '/token'),
      headers: const {
        'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
      },
      body: Uri(
        queryParameters: {
          'code': code,
          'client_id': config.clientId,
          'redirect_uri': config.redirectUri,
          'grant_type': 'authorization_code',
          'code_verifier': pkce.verifier,
        },
      ).query,
    );
    if (response.statusCode != 200) {
      throw GoogleDriveAuthException(
        'Could not finish Google sign-in (HTTP ${response.statusCode}).',
      );
    }
    final json = _decodeJsonMap(response.body);
    final accessToken = json['access_token'];
    final refreshToken = json['refresh_token'];
    final expiresIn = json['expires_in'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Google sign-in returned no access token.',
      );
    }
    if (refreshToken is! String || refreshToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Google did not grant offline backup access. Try connecting again.',
      );
    }
    _cacheAccessToken(accessToken, expiresIn is int ? expiresIn : 3600);
    await _auth.writeRefreshToken(refreshToken);
    return true;
  }

  /// Revokes the stored token (best effort) and removes it from this device.
  Future<void> disconnect() async {
    final token = await _auth.readRefreshToken() ?? _accessToken;
    _accessToken = null;
    _accessTokenExpiry = null;
    await _auth.deleteRefreshToken();
    if (token == null || token.isEmpty) return;
    try {
      await _http.send(
        method: 'POST',
        uri: Uri.https('oauth2.googleapis.com', '/revoke'),
        headers: const {
          'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
        },
        body: Uri(queryParameters: {'token': token}).query,
      );
    } on Object {
      // Best-effort revocation; local token is already deleted.
    }
  }

  /// Uploads [jsonContent] to the single FirstDay Bible backup file on Drive,
  /// updating [existingFileId] (or an existing app-created file) in place.
  Future<DriveBackupMetadata> uploadBackup(
    String jsonContent, {
    String? existingFileId,
  }) async {
    var fileId = existingFileId;
    if (fileId != null && fileId.isNotEmpty) {
      final updated = await _patchMedia(fileId, jsonContent);
      if (updated != null) return updated;
    }

    final found = await findLatestBackup();
    if (found != null) {
      fileId = found.fileId;
      final updated = await _patchMedia(fileId, jsonContent);
      if (updated != null) return updated;
    }

    return _createMultipartBackup(jsonContent);
  }

  /// Finds the most recently modified FirstDay Bible backup file in Drive, or
  /// returns null if none exists yet.
  Future<DriveBackupMetadata?> findLatestBackup() async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': "name = '$googleDriveBackupFileName' and trashed = false",
      'spaces': 'drive',
      'fields': 'files(id,modifiedTime)',
      'orderBy': 'modifiedTime desc',
      'pageSize': '1',
    });
    final response = await _authorizedSend(method: 'GET', uri: uri);
    if (response.statusCode != 200) {
      throw GoogleDriveException(
        'Could not check Google Drive backups (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    final json = _decodeJsonMap(response.body);
    final files = json['files'];
    if (files is! List<Object?> || files.isEmpty) return null;
    final first = files.first;
    if (first is! Map<String, Object?>) return null;
    final id = first['id'];
    if (id is! String || id.isEmpty) return null;
    final modifiedRaw = first['modifiedTime'];
    final modified = modifiedRaw is String
        ? (DateTime.tryParse(modifiedRaw)?.toUtc() ?? _clock().toUtc())
        : _clock().toUtc();
    return DriveBackupMetadata(fileId: id, modifiedTime: modified);
  }

  /// Downloads the latest backup JSON from Google Drive, or returns null if no
  /// backup file exists yet.
  Future<String?> downloadLatestBackup({String? preferredFileId}) async {
    var fileId = preferredFileId;
    if (fileId != null && fileId.isNotEmpty) {
      final text = await _downloadMedia(fileId);
      if (text != null) return text;
    }
    final found = await findLatestBackup();
    if (found == null) return null;
    return _downloadMedia(found.fileId);
  }

  Future<DriveBackupMetadata?> _patchMedia(
    String fileId,
    String jsonContent,
  ) async {
    final uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files/$fileId',
      {'uploadType': 'media', 'fields': 'id,modifiedTime'},
    );
    final response = await _authorizedSend(
      method: 'PATCH',
      uri: uri,
      headers: const {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonContent,
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw GoogleDriveException(
        'Could not update Google Drive backup (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return _parseFileMetadata(response.body, fallbackId: fileId);
  }

  Future<DriveBackupMetadata> _createMultipartBackup(String jsonContent) async {
    const boundary = 'firstday_bible_drive_backup_boundary';
    final metaJson = jsonEncode({
      'name': googleDriveBackupFileName,
      'mimeType': 'application/json',
    });
    final multipartBody =
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metaJson\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$jsonContent\r\n'
        '--$boundary--';
    final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
      'uploadType': 'multipart',
      'fields': 'id,modifiedTime',
    });
    final response = await _authorizedSend(
      method: 'POST',
      uri: uri,
      headers: const {'Content-Type': 'multipart/related; boundary=$boundary'},
      body: multipartBody,
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw GoogleDriveException(
        'Could not upload Google Drive backup (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return _parseFileMetadata(response.body);
  }

  Future<String?> _downloadMedia(String fileId) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$fileId', {
      'alt': 'media',
    });
    final response = await _authorizedSend(method: 'GET', uri: uri);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw GoogleDriveException(
        'Could not download Google Drive backup (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return response.body;
  }

  Future<DriveHttpResponse> _authorizedSend({
    required String method,
    required Uri uri,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    var token = await _ensureAccessToken();
    var response = await _http.send(
      method: method,
      uri: uri,
      headers: {...headers, 'Authorization': 'Bearer $token'},
      body: body,
    );
    if (response.statusCode == 401) {
      token = await _ensureAccessToken(forceRefresh: true);
      response = await _http.send(
        method: method,
        uri: uri,
        headers: {...headers, 'Authorization': 'Bearer $token'},
        body: body,
      );
    }
    return response;
  }

  Future<String> _ensureAccessToken({bool forceRefresh = false}) async {
    final now = _clock().toUtc();
    if (!forceRefresh &&
        _accessToken != null &&
        _accessTokenExpiry != null &&
        now.isBefore(_accessTokenExpiry!)) {
      return _accessToken!;
    }
    final refreshToken = await _auth.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Google Drive is not connected.',
        reauthRequired: true,
      );
    }
    final response = await _http.send(
      method: 'POST',
      uri: Uri.https('oauth2.googleapis.com', '/token'),
      headers: const {
        'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
      },
      body: Uri(
        queryParameters: {
          'refresh_token': refreshToken,
          'client_id': config.clientId,
          'grant_type': 'refresh_token',
        },
      ).query,
    );
    if (response.statusCode != 200) {
      final errorCode = _tryExtractError(response.body);
      if (errorCode == 'invalid_grant') {
        _accessToken = null;
        _accessTokenExpiry = null;
        await _auth.deleteRefreshToken();
        throw const GoogleDriveAuthException(
          'Google Drive access expired. Connect again to resume backups.',
          reauthRequired: true,
        );
      }
      throw GoogleDriveException(
        'Could not refresh Google Drive sign-in (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    final json = _decodeJsonMap(response.body);
    final accessToken = json['access_token'];
    final expiresIn = json['expires_in'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw const GoogleDriveException(
        'Google token refresh returned no access token.',
      );
    }
    _cacheAccessToken(accessToken, expiresIn is int ? expiresIn : 3600);
    return accessToken;
  }

  void _cacheAccessToken(String token, int expiresInSeconds) {
    final safeSeconds = expiresInSeconds > 90 ? expiresInSeconds - 60 : 30;
    _accessToken = token;
    _accessTokenExpiry = _clock().toUtc().add(Duration(seconds: safeSeconds));
  }

  DriveBackupMetadata _parseFileMetadata(String body, {String? fallbackId}) {
    final json = _decodeJsonMap(body);
    final id = json['id'];
    final resolvedId = id is String && id.isNotEmpty ? id : fallbackId;
    if (resolvedId == null || resolvedId.isEmpty) {
      throw const GoogleDriveException('Google Drive response had no file id.');
    }
    final modifiedRaw = json['modifiedTime'];
    final modified = modifiedRaw is String
        ? (DateTime.tryParse(modifiedRaw)?.toUtc() ?? _clock().toUtc())
        : _clock().toUtc();
    return DriveBackupMetadata(fileId: resolvedId, modifiedTime: modified);
  }

  static Map<String, Object?> _decodeJsonMap(String body) {
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, Object?>) return parsed;
    } on FormatException {
      // Fall through to generic exception.
    }
    throw const GoogleDriveException('Unexpected response from Google Drive.');
  }

  static String? _tryExtractError(String body) {
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, Object?> && parsed['error'] is String) {
        return parsed['error']! as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
