// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show HttpClient, HttpHeaders;
import 'dart:typed_data';

import '../plans/reading_plan.dart';
import '../sword/sword_repository.dart' show downloadPatience;
import 'church_connection.dart';

/// Maximum bytes read from a single FirstDay Sites API response.
const int maxChurchResponseBytes = 2 * 1024 * 1024;

/// Transport callback used by [ChurchClient]. Tests pass a stub.
typedef ChurchHttpGet = Future<Uint8List> Function(Uri uri);

/// Snapshot returned by `GET <base>/app/api/v1/home`.
class ChurchHomeResult {
  const ChurchHomeResult({
    required this.name,
    required this.themeColorHex,
    required this.membersOnly,
    required this.sermonsEnabled,
    required this.sermons,
  });

  final String name;
  final String themeColorHex;
  final bool membersOnly;
  final bool sermonsEnabled;
  final List<ChurchSermon> sermons;
}

/// Paginated response returned by `GET <base>/app/api/v1/sermons`.
class ChurchSermonsPage {
  const ChurchSermonsPage({
    required this.sermons,
    required this.hasMore,
    required this.nextOffset,
  });

  final List<ChurchSermon> sermons;
  final bool hasMore;
  final int nextOffset;
}

/// Pure-Dart HTTPS client for FirstDay Sites church home, sermons, and
/// `#FDPLAN1` reading plans.
class ChurchClient {
  ChurchClient({ChurchHttpGet? httpGet}) : _httpGet = httpGet ?? _defaultGet;

  final ChurchHttpGet _httpGet;

  /// Fetches church identity, module flags, and recent sermons from `/home`.
  Future<ChurchHomeResult> fetchHome(String baseUrl) async {
    final uri = _endpoint(baseUrl, '/app/api/v1/home');
    final json = await _getJson(uri);
    final churchObj = json['church'];
    if (churchObj is! Map<String, Object?>) {
      throw const FormatException('Not a FirstDay Sites church response');
    }
    final nameRaw = churchObj['name'];
    final name = nameRaw is String && nameRaw.trim().isNotEmpty
        ? nameRaw.trim()
        : uri.host;
    final colorRaw = churchObj['color'];
    final color = colorRaw is String ? colorRaw : '';
    final membersOnly = churchObj['members_only'] == true;
    final modulesObj = json['modules'];
    final sermonsEnabled = modulesObj is Map<String, Object?>
        ? modulesObj['sermons'] == true
        : true;
    final sermons = _parseSermonsList(json['sermons']);

    return ChurchHomeResult(
      name: name,
      themeColorHex: color,
      membersOnly: membersOnly,
      sermonsEnabled: sermonsEnabled,
      sermons: sermons,
    );
  }

  /// Searches or pages published sermons from `/app/api/v1/sermons`.
  Future<ChurchSermonsPage> fetchSermons(
    String baseUrl, {
    String query = '',
    int offset = 0,
  }) async {
    final uri = _endpoint(
      baseUrl,
      '/app/api/v1/sermons',
      queryParameters: {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (offset > 0) 'offset': '$offset',
      },
    );
    final json = await _getJson(uri);
    final sermons = _parseSermonsList(json['sermons']);
    final hasMore = json['more'] == true;
    final next = json['next'];
    return ChurchSermonsPage(
      sermons: sermons,
      hasMore: hasMore,
      nextOffset: next is int ? next : offset + sermons.length,
    );
  }

  /// Downloads raw UTF-8 source text of a church `#FDPLAN1` reading plan after
  /// verifying it parses cleanly.
  Future<String> fetchReadingPlanSource(Uri url) async {
    if (url.scheme.toLowerCase() != 'https' || url.host.isEmpty) {
      throw FormatException('Only HTTPS plan links are allowed: $url');
    }
    final bytes = await _httpGet(url);
    if (bytes.length > maxPlanFileLength * 2) {
      throw const FormatException('Reading plan file is too large');
    }
    final text = utf8.decode(bytes);
    ReadingPlan.parse(text);
    return text;
  }

  Future<Map<String, Object?>> _getJson(Uri uri) async {
    final bytes = await _httpGet(uri);
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException('Church server returned invalid JSON');
    }
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Church server returned unexpected data');
    }
    if (decoded['error'] == 'sign_in') {
      throw const FormatException(
        'This church requires signing in on its website before viewing.',
      );
    }
    return decoded;
  }

  static Uri _endpoint(
    String baseUrl,
    String suffix, {
    Map<String, String>? queryParameters,
  }) {
    final parsed = Uri.parse(baseUrl);
    if (parsed.scheme.toLowerCase() != 'https' || parsed.host.isEmpty) {
      throw FormatException('Church URL must use HTTPS: $baseUrl');
    }
    final basePath = parsed.path.endsWith('/')
        ? parsed.path.substring(0, parsed.path.length - 1)
        : parsed.path;
    return parsed.replace(
      path: '$basePath$suffix',
      queryParameters: queryParameters == null || queryParameters.isEmpty
          ? null
          : queryParameters,
    );
  }

  static List<ChurchSermon> _parseSermonsList(Object? raw) {
    if (raw is! List<Object?>) return const [];
    final out = <ChurchSermon>[];
    for (final item in raw) {
      if (item is Map<String, Object?>) {
        out.add(ChurchSermon.fromJson(item));
      }
    }
    return out;
  }
}

/// Gets [uri] over HTTPS, following redirects only when they stay on HTTPS.
Future<Uint8List> _defaultGet(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    var current = uri;
    for (var hop = 0; ; hop++) {
      if (current.scheme.toLowerCase() != 'https' || current.host.isEmpty) {
        throw FormatException('Only HTTPS requests are allowed: $current');
      }
      final req = await client.getUrl(current);
      req.followRedirects = false;
      req.headers.set('Accept', 'application/json, text/plain');
      final res = await req.close().timeout(downloadPatience);
      final location = res.headers.value(HttpHeaders.locationHeader);
      if (res.statusCode >= 300 && res.statusCode < 400 && location != null) {
        if (hop >= _maxRedirects) {
          throw FormatException('Too many redirects fetching $uri');
        }
        await res.timeout(downloadPatience).drain<void>();
        current = current.resolve(location);
        continue;
      }
      if (res.statusCode == 401) {
        throw const FormatException(
          'This church is members-only; sign in through the church website.',
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw FormatException('Church server returned HTTP ${res.statusCode}');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(downloadPatience)) {
        if (builder.length + chunk.length > maxChurchResponseBytes) {
          throw const FormatException('Church server response was too large');
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    }
  } finally {
    client.close(force: true);
  }
}

const int _maxRedirects = 5;
