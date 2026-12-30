// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/foundation.dart';

import '../annotations/study_pad.dart' show isPadId;
import '../annotations/verse_mark.dart' show parseVerseCode;
import '../bible/bundled_bibles.dart';
import '../bible/reference.dart';

/// Longest raw link string parsed. Longer strings are rejected immediately so
/// untrusted input is cheap to check.
const int maxDeepLinkLength = 512;

/// Public web host for shareable Bible links.
const String deepLinkWebHost = 'firstdaysites.com';

/// Custom URL scheme for in-app links (`firstdaybible://bible/...`).
const String deepLinkAppScheme = 'firstdaybible';

const Set<String> _allowedWebHosts = {
  'firstdaysites.com',
  'www.firstdaysites.com',
};

final RegExp _churchSlug = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');

/// A validated deep link into FirstDay Bible.
///
/// Supported forms:
/// - `https://firstdaysites.com/bible/<BOOK>.<chapter>[.<verse>[-<end>]]?t=<translation>&church=<slug>`
/// - `https://firstdaysites.com/bible/pad/<id>`
/// - `https://firstdaysites.com/bible/note/<BOOK>.<chapter>.<verse>`
/// - `firstdaybible://bible/...` (same paths and query parameters)
/// - `/bible/...` (path-only route delivered by Flutter deep linking)
@immutable
sealed class DeepLink {
  const DeepLink({this.church});

  /// Optional FirstDay Sites church slug (`&church=<slug>`), validated and
  /// kept for church theme and reading plan features.
  final String? church;

  /// The path under `/bible/`, without a leading slash.
  String get _biblePath;

  /// Query parameters for this link, or empty if none.
  Map<String, String> get _queryParameters => {'church': ?church};

  /// Shareable web URL (`https://firstdaysites.com/bible/...`).
  Uri toWebUri() {
    final query = _queryParameters;
    return Uri(
      scheme: 'https',
      host: deepLinkWebHost,
      path: '/bible/$_biblePath',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  /// In-app URL (`firstdaybible://bible/...`).
  Uri toAppUri() {
    final query = _queryParameters;
    return Uri(
      scheme: deepLinkAppScheme,
      host: 'bible',
      path: '/$_biblePath',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  /// Parses a raw link string, or returns null if it is not a recognized
  /// FirstDay Bible deep link.
  static DeepLink? tryParse(String? input) {
    if (input == null) return null;
    final trimmed = input.trim();
    if (trimmed.isEmpty || trimmed.length > maxDeepLinkLength) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    return tryParseUri(uri);
  }

  /// Parses a [Uri], or returns null if it is not a recognized FirstDay Bible
  /// deep link.
  static DeepLink? tryParseUri(Uri uri) {
    try {
      return _parseUri(uri);
    } on FormatException {
      // Percent-encoding that isn't text, such as `%FF`, is only noticed when
      // the path or query is read.
      return null;
    }
  }

  static DeepLink? _parseUri(Uri uri) {
    if (uri.toString().length > maxDeepLinkLength) return null;
    if (uri.userInfo.isNotEmpty) return null;

    final List<String> segments;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') {
      if (!_allowedWebHosts.contains(uri.host.toLowerCase())) return null;
      if (uri.hasPort && uri.port != 443) return null;
      final parts = _nonEmptySegments(uri.pathSegments);
      if (parts.length < 2 || parts.first.toLowerCase() != 'bible') return null;
      segments = parts.sublist(1);
    } else if (scheme == deepLinkAppScheme) {
      if (uri.hasPort) return null;
      final host = uri.host.toLowerCase();
      final parts = _nonEmptySegments(uri.pathSegments);
      if (host == 'bible') {
        if (parts.isEmpty) return null;
        segments = parts;
      } else if (host.isEmpty &&
          parts.length >= 2 &&
          parts.first.toLowerCase() == 'bible') {
        segments = parts.sublist(1);
      } else {
        return null;
      }
    } else if (scheme.isEmpty && uri.host.isEmpty && !uri.hasPort) {
      final parts = _nonEmptySegments(uri.pathSegments);
      if (parts.length < 2 || parts.first.toLowerCase() != 'bible') return null;
      segments = parts.sublist(1);
    } else {
      return null;
    }

    final church = _parseChurch(uri.queryParameters['church']);
    final head = segments.first.toLowerCase();

    if (head == 'pad') {
      if (segments.length != 2) return null;
      final id = segments[1].trim();
      if (!isPadId(id)) return null;
      return PadDeepLink(id, church: church);
    }

    if (head == 'note') {
      if (segments.length != 2) return null;
      final verse = parseVerseCode(segments[1].trim().toUpperCase());
      if (verse == null) return null;
      return NoteDeepLink(verse, church: church);
    }

    if (segments.length != 1) return null;
    final passage = Passage.tryParse(segments.single);
    if (passage == null) return null;
    final translation = _parseTranslation(uri.queryParameters['t']);
    return PassageDeepLink(passage, translation: translation, church: church);
  }
}

/// Opens a chapter, verse, or verse range in the reader.
final class PassageDeepLink extends DeepLink {
  const PassageDeepLink(this.passage, {this.translation, super.church});

  final Passage passage;

  /// Optional bundled translation requested via `?t=<translation>`.
  final BundledBible? translation;

  @override
  String get _biblePath => passage.code;

  @override
  Map<String, String> get _queryParameters => {
    't': ?translation?.abbreviation,
    ...super._queryParameters,
  };

  @override
  bool operator ==(Object other) =>
      other is PassageDeepLink &&
      other.passage.code == passage.code &&
      other.translation == translation &&
      other.church == church;

  @override
  int get hashCode => Object.hash(passage.code, translation, church);
}

/// Opens a study pad by its local id (`/bible/pad/<id>`).
final class PadDeepLink extends DeepLink {
  const PadDeepLink(this.padId, {super.church});

  final String padId;

  @override
  String get _biblePath => 'pad/$padId';

  @override
  bool operator ==(Object other) =>
      other is PadDeepLink && other.padId == padId && other.church == church;

  @override
  int get hashCode => Object.hash(padId, church);
}

/// Opens the verse and note sheet for a verse (`/bible/note/<BOOK>.<ch>.<v>`).
final class NoteDeepLink extends DeepLink {
  const NoteDeepLink(this.verse, {super.church});

  final VerseRef verse;

  @override
  String get _biblePath => 'note/${verse.code}';

  @override
  bool operator ==(Object other) =>
      other is NoteDeepLink && other.verse == verse && other.church == church;

  @override
  int get hashCode => Object.hash(verse, church);
}

/// Notifies [HomePage] whenever a deep link arrives at startup or while open.
class DeepLinkController extends ChangeNotifier {
  DeepLink? _pending;

  /// The next link waiting to be opened, or null.
  DeepLink? get pending => _pending;

  /// Queues [link] to be opened.
  void dispatch(DeepLink link) {
    _pending = link;
    notifyListeners();
  }

  /// Takes and clears the waiting link, or returns null if none is waiting.
  DeepLink? take() {
    final link = _pending;
    _pending = null;
    return link;
  }
}

List<String> _nonEmptySegments(List<String> segments) => [
  for (final s in segments)
    if (s.isNotEmpty) s,
];

BundledBible? _parseTranslation(String? raw) {
  if (raw == null) return null;
  final upper = raw.trim().toUpperCase();
  for (final b in BundledBible.values) {
    if (b.abbreviation == upper) return b;
  }
  return null;
}

String? _parseChurch(String? raw) {
  if (raw == null) return null;
  final slug = raw.trim().toLowerCase();
  return _churchSlug.hasMatch(slug) ? slug : null;
}
