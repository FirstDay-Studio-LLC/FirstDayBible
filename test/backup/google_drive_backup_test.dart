// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:math';

import 'package:firstday_bible/src/annotations/annotations.dart';
import 'package:firstday_bible/src/backup/backup.dart';
import 'package:firstday_bible/src/backup/backup_service.dart';
import 'package:firstday_bible/src/backup/google_drive_backup.dart';
import 'package:firstday_bible/src/backup/google_drive_client.dart';
import 'package:firstday_bible/src/backup/google_drive_config.dart';
import 'package:firstday_bible/src/backup/pkce.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/memorize/memory_verses.dart';
import 'package:firstday_bible/src/plans/plan_progress.dart';
import 'package:firstday_bible/src/reminder/daily_reminder.dart';
import 'package:firstday_bible/src/settings/app_settings.dart';
import 'package:firstday_bible/src/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthBridge implements GoogleDriveAuthBridge {
  String? storedToken;
  String? lastAuthUrl;
  String? lastCallbackScheme;
  String? Function(Uri authUri)? onAuthorize;

  @override
  Future<String?> authorize({
    required String authUrl,
    required String callbackScheme,
  }) async {
    lastAuthUrl = authUrl;
    lastCallbackScheme = callbackScheme;
    final uri = Uri.parse(authUrl);
    if (onAuthorize != null) return onAuthorize!(uri);
    final state = uri.queryParameters['state'];
    return '$callbackScheme:/oauth2redirect?code=test-auth-code&state=$state';
  }

  @override
  Future<String?> readRefreshToken() async => storedToken;

  @override
  Future<void> writeRefreshToken(String token) async => storedToken = token;

  @override
  Future<void> deleteRefreshToken() async => storedToken = null;
}

class _RecordedRequest {
  const _RecordedRequest(this.method, this.uri, this.headers, this.body);

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
}

class _FakeDriveHttp implements DriveHttpClient {
  final List<_RecordedRequest> requests = [];
  String? storedContent;
  String? storedFileId;
  bool failNextWith401 = false;
  bool failRefreshInvalidGrant = false;
  bool failPatchWith404Once = false;
  bool failRevoke = false;
  int uploadCount = 0;

  @override
  Future<DriveHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    requests.add(_RecordedRequest(method, uri, headers, body));

    if (uri.host == 'oauth2.googleapis.com' && uri.path == '/token') {
      final params = Uri.splitQueryString(body ?? '');
      if (params['grant_type'] == 'authorization_code') {
        return DriveHttpResponse(
          200,
          jsonEncode({
            'access_token': 'access-1',
            'refresh_token': 'refresh-1',
            'expires_in': 3600,
          }),
        );
      }
      if (params['grant_type'] == 'refresh_token') {
        if (failRefreshInvalidGrant) {
          return DriveHttpResponse(400, jsonEncode({'error': 'invalid_grant'}));
        }
        return DriveHttpResponse(
          200,
          jsonEncode({'access_token': 'access-refreshed', 'expires_in': 3600}),
        );
      }
    }

    if (uri.host == 'oauth2.googleapis.com' && uri.path == '/revoke') {
      return DriveHttpResponse(failRevoke ? 500 : 200, '');
    }

    if (failNextWith401) {
      failNextWith401 = false;
      return const DriveHttpResponse(401, '{"error":"unauthorized"}');
    }

    if (uri.host == 'www.googleapis.com' && uri.path == '/drive/v3/files') {
      final files = storedFileId == null
          ? const <Object>[]
          : [
              {'id': storedFileId, 'modifiedTime': '2026-12-10T18:00:00Z'},
            ];
      return DriveHttpResponse(200, jsonEncode({'files': files}));
    }

    if (uri.host == 'www.googleapis.com' &&
        uri.path == '/upload/drive/v3/files' &&
        method == 'POST') {
      uploadCount++;
      storedFileId = 'drive-file-$uploadCount';
      final parts = (body ?? '').split('\r\n\r\n');
      storedContent = parts.length >= 3
          ? parts[2].split('\r\n--').first
          : (body ?? '');
      return DriveHttpResponse(
        200,
        jsonEncode({
          'id': storedFileId,
          'modifiedTime': '2026-12-10T18:00:00Z',
        }),
      );
    }

    if (uri.host == 'www.googleapis.com' &&
        uri.path.startsWith('/upload/drive/v3/files/') &&
        method == 'PATCH') {
      if (failPatchWith404Once) {
        failPatchWith404Once = false;
        storedFileId = null;
        return const DriveHttpResponse(404, '{"error":"not found"}');
      }
      uploadCount++;
      storedContent = body;
      return DriveHttpResponse(
        200,
        jsonEncode({
          'id': storedFileId ?? 'drive-file-1',
          'modifiedTime': '2026-12-10T18:05:00Z',
        }),
      );
    }

    if (uri.host == 'www.googleapis.com' &&
        uri.path.startsWith('/drive/v3/files/') &&
        uri.queryParameters['alt'] == 'media') {
      if (storedContent == null) return const DriveHttpResponse(404, '');
      return DriveHttpResponse(200, storedContent!);
    }

    return const DriveHttpResponse(404, 'not found');
  }
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

const GoogleDriveConfig _testConfig = GoogleDriveConfig(
  clientId: '12345-test.apps.googleusercontent.com',
  redirectUri: 'com.googleusercontent.apps.12345-test:/oauth2redirect',
);

final VerseRef _gen11 = VerseRef(bookByCode('GEN')!, 1, 1);
final VerseRef _john316 = VerseRef(bookByCode('JHN')!, 3, 16);

void main() {
  group('PKCE and SHA-256', () {
    test('sha256 matches NIST test vectors', () {
      expect(
        _hex(sha256(const [])),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        _hex(sha256(utf8.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        _hex(
          sha256(
            utf8.encode(
              'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
            ),
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('PkcePair generates URL-safe verifier, S256 challenge and state', () {
      final pair = PkcePair.generate(Random(42));
      expect(pair.verifier, hasLength(43));
      expect(pair.verifier, isNot(contains('=')));
      expect(pair.challenge, hasLength(43));
      expect(pair.state, isNotEmpty);
      final expectedChallenge = base64Url
          .encode(sha256(ascii.encode(pair.verifier)))
          .replaceAll('=', '');
      expect(pair.challenge, expectedChallenge);
    });
  });

  group('GoogleDriveConfig', () {
    test('derives reversed client ID scheme and validates configuration', () {
      expect(
        reversedClientIdScheme('12345-abc.apps.googleusercontent.com'),
        'com.googleusercontent.apps.12345-abc',
      );
      expect(reversedClientIdScheme('not-a-google-id'), isNull);
      expect(_testConfig.isConfigured, isTrue);
      expect(
        _testConfig.callbackScheme,
        'com.googleusercontent.apps.12345-test',
      );
      expect(
        const GoogleDriveConfig(clientId: '', redirectUri: '').isConfigured,
        isFalse,
      );
    });
  });

  group('GoogleDriveClient', () {
    test('connects with PKCE, uploads, updates and downloads', () async {
      final auth = _FakeAuthBridge();
      final http = _FakeDriveHttp();
      final client = GoogleDriveClient(
        config: _testConfig,
        auth: auth,
        http: http,
        random: Random(7),
      );

      expect(await client.hasStoredSession(), isFalse);
      expect(await client.connect(), isTrue);
      expect(auth.storedToken, 'refresh-1');
      final authUri = Uri.parse(auth.lastAuthUrl!);
      expect(authUri.queryParameters['scope'], googleDriveFileScope);
      expect(authUri.queryParameters['code_challenge_method'], 'S256');
      expect(authUri.queryParameters['access_type'], 'offline');

      // First upload creates file via multipart POST.
      final meta1 = await client.uploadBackup('{"v":1}');
      expect(meta1.fileId, 'drive-file-1');
      expect(http.storedContent, '{"v":1}');

      // Second upload updates existing file via PATCH.
      final meta2 = await client.uploadBackup(
        '{"v":2}',
        existingFileId: meta1.fileId,
      );
      expect(meta2.fileId, 'drive-file-1');
      expect(http.storedContent, '{"v":2}');

      // 404 on PATCH falls back to creating a fresh file.
      http.failPatchWith404Once = true;
      final meta3 = await client.uploadBackup(
        '{"v":3}',
        existingFileId: meta2.fileId,
      );
      expect(meta3.fileId, 'drive-file-3');
      expect(http.storedContent, '{"v":3}');

      // 401 automatically refreshes access token and retries download.
      http.failNextWith401 = true;
      final downloaded = await client.downloadLatestBackup(
        preferredFileId: meta3.fileId,
      );
      expect(downloaded, '{"v":3}');

      // Disconnect revokes token and clears local secure storage.
      await client.disconnect();
      expect(auth.storedToken, isNull);
      expect(await client.hasStoredSession(), isFalse);
    });

    test('rejects OAuth callback with mismatched state', () async {
      final auth = _FakeAuthBridge()
        ..onAuthorize = (_) =>
            'com.googleusercontent.apps.12345-test:/oauth2redirect'
            '?code=abc&state=wrong';
      final client = GoogleDriveClient(
        config: _testConfig,
        auth: auth,
        http: _FakeDriveHttp(),
      );
      await expectLater(
        client.connect(),
        throwsA(isA<GoogleDriveAuthException>()),
      );
    });

    test('handles cancelled sign-in cleanly', () async {
      final auth = _FakeAuthBridge()..onAuthorize = (_) => null;
      final client = GoogleDriveClient(
        config: _testConfig,
        auth: auth,
        http: _FakeDriveHttp(),
      );
      expect(await client.connect(), isFalse);
      expect(auth.storedToken, isNull);
    });

    test('clears stored token on invalid_grant refresh failure', () async {
      final auth = _FakeAuthBridge()..storedToken = 'revoked-token';
      final http = _FakeDriveHttp()..failRefreshInvalidGrant = true;
      final client = GoogleDriveClient(
        config: _testConfig,
        auth: auth,
        http: http,
      );
      await expectLater(
        client.findLatestBackup(),
        throwsA(
          isA<GoogleDriveAuthException>().having(
            (e) => e.reauthRequired,
            'reauthRequired',
            isTrue,
          ),
        ),
      );
      expect(auth.storedToken, isNull);
    });
  });

  group('GoogleDriveBackup controller', () {
    test('connects, debounces edits, syncs daily and restores', () async {
      var now = DateTime.utc(2026, 12, 10, 12);
      final store = MemorySettingsStore();
      final settings = AppSettings(store);
      final annotations = Annotations(
        MemoryAnnotationStore(),
        clock: () => now,
      );
      await annotations.load();
      final memory = MemoryVerses(store, clock: () => now);
      final plans = PlanProgressStore(store, clock: () => now);
      final reminder = DailyReminder(store, MemoryReminderScheduler());
      final service = BackupService(
        store: store,
        settings: settings,
        annotations: annotations,
        memory: memory,
        plans: plans,
        reminder: reminder,
        clock: () => now,
      );
      final auth = _FakeAuthBridge();
      final http = _FakeDriveHttp();
      final client = GoogleDriveClient(
        config: _testConfig,
        auth: auth,
        http: http,
        clock: () => now,
      );
      final drive = GoogleDriveBackup(
        client: client,
        store: store,
        annotations: annotations,
        memory: memory,
        plans: plans,
        settings: settings,
        snapshotBuilder: service.exportSnapshot,
        debounce: const Duration(milliseconds: 20),
        clock: () => now,
      );
      addTearDown(drive.dispose);

      expect(await drive.connect(), isTrue);
      expect(drive.isConnected, isTrue);
      expect(drive.autoBackupEnabled, isTrue);
      expect(http.uploadCount, 1);

      // Multiple rapid edits coalesce into one debounced upload.
      annotations
        ..setBookmarked(_gen11, bookmarked: true)
        ..setNote(_john316, 'Auto-backed up note');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(http.uploadCount, 2);

      // Download parses the uploaded snapshot cleanly.
      final downloaded = await drive.downloadBackup();
      expect(downloaded, isNotNull);
      expect(downloaded!.marks[_john316]?.note, 'Auto-backed up note');

      // Pausing auto-backup stops automatic uploads.
      await drive.setAutoBackupEnabled(false);
      annotations.setBookmarked(_john316, bookmarked: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(http.uploadCount, 2);

      // Re-enabling triggers sync because data changed while paused.
      await drive.setAutoBackupEnabled(true);
      expect(http.uploadCount, 3);

      // Within 24h and clean -> syncIfDue is a no-op.
      await drive.syncIfDue();
      expect(http.uploadCount, 3);

      // After 24h -> syncIfDue runs daily backup.
      now = now.add(const Duration(hours: 25));
      await drive.syncIfDue();
      expect(http.uploadCount, 4);

      await drive.disconnect();
      expect(drive.isConnected, isFalse);
      expect(store.values[SettingKeys.driveBackupEnabled], 0);
    });
  });
}
