// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show Directory, File, HttpClient;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:path_provider/path_provider.dart';

import '../backup/zip_reader.dart';
import '../bible/bible_text.dart';
import '../study/dictionary_format.dart';
import 'sword_conf.dart';
import 'sword_reader.dart';
import 'tar_reader.dart';

/// Maximum bytes downloaded for one SWORD repository index or zipped module.
const int maxSwordDownloadBytes = 64 * 1024 * 1024;

/// Transport function used by [SwordRepositoryClient]. Tests inject a fake.
typedef SwordHttpGet = Future<Uint8List> Function(Uri uri);

/// Descriptor for a SWORD repository hosting `mods.d.tar.gz` and
/// `packages/rawzip/<ModuleId>.zip`.
class SwordRepositorySource {
  const SwordRepositorySource({required this.name, required this.baseUrl});

  final String name;
  final String baseUrl;

  Uri get catalogueUri => _join('mods.d.tar.gz');

  Uri packageUri(String moduleId) => _join('packages/rawzip/$moduleId.zip');

  Uri _join(String suffix) {
    var trimmed = baseUrl;
    if (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final uri = Uri.parse('$trimmed/$suffix');
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw FormatException('SWORD repositories must use HTTPS: $baseUrl');
    }
    return uri;
  }
}

/// Public SWORD module repositories offered by default. Only modules whose
/// `.conf` passes [SwordLicencePolicy] are installable.
const List<SwordRepositorySource> defaultSwordRepositories = [
  SwordRepositorySource(
    name: 'CrossWire Main',
    baseUrl: 'https://www.crosswire.org/ftpmirror/pub/sword/raw',
  ),
  SwordRepositorySource(
    name: 'eBible.org',
    baseUrl: 'https://ebible.org/sword',
  ),
];

/// Entry returned from browsing one or more [SwordRepositorySource]s.
class SwordCatalogEntry {
  const SwordCatalogEntry({required this.conf, required this.source});

  final SwordConf conf;
  final SwordRepositorySource source;

  SwordLicenceDecision get decision => conf.licenceDecision;
}

/// Downloads SWORD module catalogues and packages over HTTPS.
class SwordRepositoryClient {
  SwordRepositoryClient({
    List<SwordRepositorySource>? sources,
    SwordHttpGet? httpGet,
  }) : sources = sources ?? defaultSwordRepositories,
       _httpGet = httpGet ?? _defaultHttpGet;

  final List<SwordRepositorySource> sources;
  final SwordHttpGet _httpGet;

  /// Fetches `mods.d.tar.gz` from [sources] and returns allowed public-domain
  /// or open-licensed modules sorted alphabetically by title.
  Future<List<SwordCatalogEntry>> fetchCatalog({
    bool includeRestricted = false,
  }) async {
    final seen = <String, SwordCatalogEntry>{};
    Object? lastError;
    var anySucceeded = false;

    for (final source in sources) {
      try {
        final tarGz = await _httpGet(source.catalogueUri);
        final tar = TarReader.parseGzip(tarGz);
        anySucceeded = true;
        for (final file in tar.entries.entries) {
          if (!file.key.toLowerCase().endsWith('.conf')) continue;
          try {
            final repo = source.name;
            final conf = SwordConf.parseBytes(file.value, sourceRepo: repo);
            if (!includeRestricted && !conf.licenceDecision.allowed) continue;
            final entry = SwordCatalogEntry(conf: conf, source: source);
            seen.putIfAbsent(conf.id, () => entry);
          } on FormatException {
            // Skip malformed .conf entries without breaking the catalog.
          }
        }
      } on Object catch (e) {
        lastError = e;
      }
    }

    if (!anySucceeded && lastError != null) {
      throw FormatException('Could not download SWORD catalogue: $lastError');
    }

    final list = seen.values.toList();
    list.sort((a, b) {
      final left = a.conf.title.toLowerCase();
      final right = b.conf.title.toLowerCase();
      return left.compareTo(right);
    });
    return list;
  }

  /// Downloads and unpacks one [entry] into `conf` + relative module files,
  /// refusing anything disallowed by [SwordLicencePolicy].
  Future<Map<String, Uint8List>> downloadModuleFiles(
    SwordCatalogEntry entry,
  ) async {
    final decision = entry.conf.licenceDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    final zipBytes = await _httpGet(entry.source.packageUri(entry.conf.id));
    final zip = ZipReader(zipBytes);
    final prefix = entry.conf.normalizedDataPrefix;
    final files = <String, Uint8List>{};

    for (final name in zip.names) {
      final clean = name.replaceAll('\\', '/');
      if (clean.toLowerCase().startsWith('mods.d/')) continue;
      final underPrefix =
          prefix.isEmpty || clean == prefix || clean.startsWith('$prefix/');
      if (!underPrefix && !clean.toLowerCase().startsWith('modules/')) {
        continue;
      }
      final data = zip.readEntry(name);
      if (data != null && data.isNotEmpty) {
        files[clean] = data;
      }
    }
    if (files.isEmpty) {
      final id = entry.conf.id;
      throw FormatException('No module files found in archive for $id.');
    }
    return files;
  }
}

Future<Uint8List> _defaultHttpGet(Uri uri) async {
  if (uri.scheme != 'https') {
    throw FormatException('Only HTTPS requests are allowed: $uri');
  }
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await client.getUrl(uri);
    final res = await req.close();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw FormatException('HTTP ${res.statusCode} fetching $uri');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in res) {
      if (builder.length + chunk.length > maxSwordDownloadBytes) {
        throw const FormatException('Downloaded SWORD module is too large');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  } finally {
    client.close(force: true);
  }
}

/// Abstract persistence interface for installed SWORD modules so UI and unit
/// tests can share one contract without disk I/O in tests.
abstract class SwordModuleStore extends ChangeNotifier {
  SwordModuleStore();

  final Map<String, SwordConf> _modules = {};
  bool _loaded = false;

  bool get isLoaded => _loaded;

  List<SwordConf> get installedModules {
    final list = _modules.values.toList();
    list.sort((a, b) {
      final left = a.title.toLowerCase();
      final right = b.title.toLowerCase();
      return left.compareTo(right);
    });
    return List<SwordConf>.unmodifiable(list);
  }

  List<SwordConf> get installedBibles => [
    for (final m in installedModules)
      if (m.type == SwordModuleType.bible) m,
  ];

  List<SwordConf> get installedCommentaries => [
    for (final m in installedModules)
      if (m.type == SwordModuleType.commentary) m,
  ];

  List<SwordConf> get installedDictionaries => [
    for (final m in installedModules)
      if (m.type == SwordModuleType.dictionary) m,
  ];

  SwordConf? moduleById(String id) => _modules[id];

  bool isInstalled(String id) => _modules.containsKey(id);

  /// Loads persisted module metadata into memory.
  Future<void> load();

  /// Reads raw data files belonging to an installed [id].
  Future<Map<String, Uint8List>> readModuleFiles(String id);

  /// Saves raw module files to backing storage.
  Future<void> writeModule(SwordConf conf, Map<String, Uint8List> files);

  /// Deletes module [id] from backing storage.
  Future<void> deleteModule(String id);

  /// Validates, installs, and notifies listeners for a single SWORD module.
  Future<void> installFromFiles(
    SwordConf conf,
    Map<String, Uint8List> files,
  ) async {
    final decision = conf.licenceDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    await writeModule(conf, files);
    _modules[conf.id] = conf;
    notifyListeners();
  }

  /// Removes installed module [id].
  Future<void> remove(String id) async {
    if (!_modules.containsKey(id)) return;
    await deleteModule(id);
    _modules.remove(id);
    notifyListeners();
  }

  /// Parses and returns an installed SWORD Bible module.
  Future<BibleText> loadBible(String id) async {
    final conf = _requireModule(id, SwordModuleType.bible);
    final files = await readModuleFiles(id);
    return SwordReader.readBible(conf, files);
  }

  /// Parses and returns an installed SWORD commentary module.
  Future<SwordCommentary> loadCommentary(String id) async {
    final conf = _requireModule(id, SwordModuleType.commentary);
    final files = await readModuleFiles(id);
    return SwordReader.readCommentary(conf, files);
  }

  /// Parses and returns an installed SWORD dictionary module.
  Future<BibleDictionary> loadDictionary(String id) async {
    final conf = _requireModule(id, SwordModuleType.dictionary);
    final files = await readModuleFiles(id);
    return SwordReader.readDictionary(conf, files);
  }

  SwordConf _requireModule(String id, SwordModuleType expected) {
    final conf = _modules[id];
    if (conf == null) {
      throw FormatException('SWORD module $id is not installed');
    }
    if (conf.type != expected) {
      throw FormatException('Module $id is not a ${expected.name}');
    }
    return conf;
  }

  void _setLoaded(Iterable<SwordConf> modules) {
    _modules.clear();
    _modules.addEntries([for (final m in modules) MapEntry(m.id, m)]);
    _loaded = true;
    notifyListeners();
  }
}

/// In-memory [SwordModuleStore] for widget and unit tests.
class MemorySwordModuleStore extends SwordModuleStore {
  MemorySwordModuleStore();

  final Map<String, Map<String, Uint8List>> _data = {};

  @override
  Future<void> load() async {
    _loaded = true;
    notifyListeners();
  }

  @override
  Future<Map<String, Uint8List>> readModuleFiles(String id) async {
    return _data[id] ?? const {};
  }

  @override
  Future<void> writeModule(SwordConf conf, Map<String, Uint8List> files) async {
    final copy = <String, Uint8List>{};
    for (final e in files.entries) {
      copy[e.key] = Uint8List.fromList(e.value);
    }
    _data[conf.id] = copy;
  }

  @override
  Future<void> deleteModule(String id) async {
    _data.remove(id);
  }
}

/// Disk-backed [SwordModuleStore] inside the app's support directory.
class DeviceSwordModuleStore extends SwordModuleStore {
  DeviceSwordModuleStore(this.rootDirectory);

  final Directory rootDirectory;

  static final RegExp _safeId = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

  /// Opens `<appSupport>/sword_modules`. Falls back to memory if unavailable.
  static Future<SwordModuleStore> openDefault() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final root = Directory('${dir.path}/sword_modules');
      final store = DeviceSwordModuleStore(root);
      await store.load();
      return store;
    } on Object {
      final mem = MemorySwordModuleStore();
      await mem.load();
      return mem;
    }
  }

  @override
  Future<void> load() async {
    if (!rootDirectory.existsSync()) {
      _setLoaded(const []);
      return;
    }
    final loaded = <SwordConf>[];
    for (final entity in rootDirectory.listSync()) {
      if (entity is! Directory) continue;
      final confFile = File('${entity.path}/module.conf');
      if (!confFile.existsSync()) continue;
      try {
        final bytes = await confFile.readAsBytes();
        final conf = SwordConf.parseBytes(bytes);
        loaded.add(conf);
      } on Object {
        // Ignore damaged local module descriptors.
      }
    }
    _setLoaded(loaded);
  }

  @override
  Future<Map<String, Uint8List>> readModuleFiles(String id) async {
    final dir = _moduleDir(id);
    if (!dir.existsSync()) return const {};
    final out = <String, Uint8List>{};
    final prefixLen = dir.path.length + 1;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File) continue;
      final rel = entity.path.substring(prefixLen).replaceAll('\\', '/');
      if (rel == 'module.conf') continue;
      out[rel] = await entity.readAsBytes();
    }
    return out;
  }

  @override
  Future<void> writeModule(SwordConf conf, Map<String, Uint8List> files) async {
    final dir = _moduleDir(conf.id);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final confFile = File('${dir.path}/module.conf');
    final text = conf.toConfString();
    await confFile.writeAsString(text, encoding: utf8, flush: true);
    for (final entry in files.entries) {
      final rel = _sanitizeRelativePath(entry.key);
      if (rel == null || rel == 'module.conf') continue;
      final target = File('${dir.path}/$rel');
      target.parent.createSync(recursive: true);
      await target.writeAsBytes(entry.value, flush: true);
    }
  }

  @override
  Future<void> deleteModule(String id) async {
    final dir = _moduleDir(id);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }

  Directory _moduleDir(String id) {
    if (!_safeId.hasMatch(id)) {
      throw FormatException('Invalid SWORD module id: $id');
    }
    return Directory('${rootDirectory.path}/$id');
  }

  static String? _sanitizeRelativePath(String path) {
    final normalized = path.replaceAll('\\', '/');
    final parts = normalized.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    for (final p in parts) {
      if (p == '.' || p == '..') return null;
    }
    return parts.join('/');
  }
}
