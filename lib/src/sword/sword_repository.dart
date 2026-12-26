// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show Directory, File, HttpClient, HttpHeaders, HttpStatus;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:path_provider/path_provider.dart';

import '../backup/zip_file_reader.dart';
import '../backup/zip_reader.dart';
import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../study/dictionary_format.dart';
import 'sword_conf.dart';
import 'sword_reader.dart';
import 'tar_reader.dart';

/// Maximum bytes downloaded for one SWORD repository index or zipped module.
const int maxSwordDownloadBytes = 64 * 1024 * 1024;

/// Most redirects followed for one download. Every hop must stay on HTTPS.
const int maxSwordRedirects = 3;

/// Transport function used by [SwordRepositoryClient]. Tests inject a fake.
typedef SwordHttpGet = Future<Uint8List> Function(Uri uri);

/// Transport for the FirstDay module list, which needs a request header.
typedef SwordListHttpGet = Future<Uint8List> Function(
  Uri uri,
  Map<String, String> headers,
);

/// Descriptor for a SWORD repository hosting `mods.d.tar.gz` and zipped
/// module packages.
class SwordRepositorySource {
  const SwordRepositorySource({
    required this.name,
    required this.baseUrl,
    this.packageBaseUrl,
  });

  final String name;

  /// Folder holding `mods.d.tar.gz`.
  final String baseUrl;

  /// Folder holding `<ModuleId>.zip` packages. Defaults to
  /// `<baseUrl>/packages/rawzip`.
  final String? packageBaseUrl;

  Uri get catalogueUri => _join(baseUrl, 'mods.d.tar.gz');

  Uri packageUri(String moduleId) {
    if (!SwordModuleList.validId.hasMatch(moduleId)) {
      throw FormatException('Invalid SWORD module id: $moduleId');
    }
    return packageBaseUrl == null
        ? _join(baseUrl, 'packages/rawzip/$moduleId.zip')
        : _join(packageBaseUrl!, '$moduleId.zip');
  }

  static Uri _join(String base, String suffix) {
    var trimmed = base;
    if (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final uri = Uri.parse('$trimmed/$suffix');
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw FormatException('SWORD repositories must use HTTPS: $base');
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
    packageBaseUrl:
        'https://www.crosswire.org/ftpmirror/pub/sword/packages/rawzip',
  ),
  SwordRepositorySource(
    name: 'eBible.org',
    baseUrl: 'https://ebible.org/sword',
    packageBaseUrl: 'https://ebible.org/sword/zip',
  ),
];

/// The FirstDay website's list of open-licensed SWORD modules. The website
/// answers only requests that carry [SwordModuleList.requestHeaders], which
/// FirstDay Bible sends, so the list is not a public web page.
final Uri defaultSwordModuleListUri = Uri.parse(
  'https://firstdaystudio.app/wp-json/firstday/v1/bible-modules',
);

/// Entry returned from browsing the module list or a [SwordRepositorySource].
class SwordCatalogEntry {
  const SwordCatalogEntry({
    required this.conf,
    required this.source,
    this.packageUri,
    this.sha256,
    this.packageBytes,
    this.recommended = false,
  });

  final SwordConf conf;
  final SwordRepositorySource source;

  /// Exact package address, when the module list gave one.
  final Uri? packageUri;

  /// Lower-case hex SHA-256 the downloaded package must match, if known.
  final String? sha256;

  /// Exact size the downloaded package must have, if known.
  final int? packageBytes;

  /// Shown first: picked for FirstDay Bible readers.
  final bool recommended;

  SwordLicenceDecision get decision => conf.licenceDecision;
}

/// Reads the FirstDay website's SWORD module list (JSON).
class SwordModuleList {
  const SwordModuleList._();

  /// Header that the website requires before it answers.
  static const Map<String, String> requestHeaders = {
    'X-FirstDay-Bible': 'sword-modules/1',
    'Accept': 'application/json',
  };

  /// Largest list accepted.
  static const int maxListBytes = 1024 * 1024;

  /// Hosts a listed package may come from.
  static const Set<String> allowedPackageHosts = {
    'www.crosswire.org',
    'crosswire.org',
    'ebible.org',
    'firstdaystudio.app',
  };

  static final RegExp validId = RegExp(r'^[A-Za-z0-9._-]{1,64}$');
  static final RegExp _sha256 = RegExp(r'^[0-9a-f]{64}$');

  /// The conf keys the list may carry, so a list can't set others (such as
  /// a CipherKey) on an installed module.
  static const Set<String> _confKeys = {
    'description',
    'lang',
    'moddrv',
    'datapath',
    'distributionlicense',
    'version',
    'copyright',
    'shortcopyright',
    'about',
    'versification',
    'sourcetype',
    'compresstype',
    'blocktype',
    'encoding',
  };

  /// Parses [bytes] into catalogue entries. Entries that are malformed, use
  /// an unexpected host, or fail [SwordLicencePolicy] are left out. Throws
  /// [FormatException] if the list itself is not a FirstDay module list.
  static List<SwordCatalogEntry> parse(Uint8List bytes) {
    if (bytes.length > maxListBytes) {
      throw const FormatException('Module list is too large');
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException('Module list could not be read');
    }
    if (json is! Map<String, Object?> ||
        json['format'] != 'firstday-bible-sword-modules' ||
        json['version'] != 1 ||
        json['modules'] is! List) {
      throw const FormatException('Module list could not be read');
    }
    final entries = <SwordCatalogEntry>[];
    final seen = <String>{};
    for (final raw in json['modules']! as List) {
      final entry = _entry(raw);
      if (entry == null || !seen.add(entry.conf.id)) continue;
      entries.add(entry);
    }
    return entries;
  }

  static SwordCatalogEntry? _entry(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'];
    final package = raw['package'];
    final sha = raw['sha256'];
    final size = raw['bytes'];
    final confRaw = raw['conf'];
    if (id is! String || !validId.hasMatch(id)) return null;
    if (package is! String || sha is! String || !_sha256.hasMatch(sha)) {
      return null;
    }
    if (size is! int || size <= 0 || size > maxSwordDownloadBytes) return null;
    if (confRaw is! Map<String, Object?>) return null;
    final Uri uri;
    try {
      uri = Uri.parse(package);
    } on FormatException {
      return null;
    }
    if (uri.scheme != 'https' ||
        !allowedPackageHosts.contains(uri.host) ||
        uri.hasPort && uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.last != '$id.zip') {
      return null;
    }
    final fields = <String, String>{};
    for (final e in confRaw.entries) {
      final key = e.key.toLowerCase();
      final value = e.value;
      if (_confKeys.contains(key) && value is String && value.length < 8192) {
        fields[key] = value.trim();
      }
    }
    final source = raw['source'];
    final sourceName = source is String && source.length <= 64
        ? source
        : 'FirstDay list';
    final conf = SwordConf(id: id, fields: fields, sourceRepo: sourceName);
    if (!conf.licenceDecision.allowed) return null;
    return SwordCatalogEntry(
      conf: conf,
      source: SwordRepositorySource(
        name: sourceName,
        baseUrl: '${uri.scheme}://${uri.host}',
      ),
      packageUri: uri,
      sha256: sha,
      packageBytes: size,
      recommended: raw['recommended'] == true,
    );
  }
}

/// Downloads SWORD module catalogues and packages over HTTPS.
class SwordRepositoryClient {
  SwordRepositoryClient({
    List<SwordRepositorySource>? sources,
    SwordHttpGet? httpGet,
    this.moduleListUri,
    SwordListHttpGet? listHttpGet,
  }) : sources = sources ?? defaultSwordRepositories,
       _httpGet = httpGet ?? _defaultHttpGet,
       _listHttpGet = listHttpGet ?? _defaultListHttpGet;

  /// The client the app uses: the FirstDay module list first, with CrossWire
  /// and eBible.org for everything else.
  factory SwordRepositoryClient.standard() =>
      SwordRepositoryClient(moduleListUri: defaultSwordModuleListUri);

  final List<SwordRepositorySource> sources;

  /// FirstDay website module list, or null to browse [sources] only.
  final Uri? moduleListUri;
  final SwordHttpGet _httpGet;
  final SwordListHttpGet _listHttpGet;

  /// Whether [fetchModuleList] has a list to fetch.
  bool get hasModuleList => moduleListUri != null;

  /// Fetches the FirstDay website's module list: open-licensed modules with
  /// fixed package addresses and checksums, picked ones first.
  Future<List<SwordCatalogEntry>> fetchModuleList() async {
    final uri = moduleListUri;
    if (uri == null) return const [];
    if (uri.scheme != 'https') {
      throw const FormatException('The module list must use HTTPS');
    }
    final bytes = await _listHttpGet(uri, SwordModuleList.requestHeaders);
    final list = SwordModuleList.parse(bytes);
    list.sort((a, b) {
      if (a.recommended != b.recommended) return a.recommended ? -1 : 1;
      return a.conf.title.toLowerCase().compareTo(b.conf.title.toLowerCase());
    });
    return list;
  }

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
            if (!SwordModuleList.validId.hasMatch(conf.id)) continue;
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

  /// Downloads and unpacks one [entry] into relative module files, refusing
  /// anything disallowed by [SwordLicencePolicy].
  Future<Map<String, Uint8List>> downloadModuleFiles(
    SwordCatalogEntry entry,
  ) async => (await downloadModule(entry)).files;

  /// Downloads and unpacks one [entry], returning the descriptor to install
  /// with and the module's relative files. A module-list entry must match its
  /// listed size and SHA-256, and its package must carry the same module's
  /// descriptor, which is checked against [SwordLicencePolicy] again and
  /// installed in place of the list's copy.
  Future<({SwordConf conf, Map<String, Uint8List> files})> downloadModule(
    SwordCatalogEntry entry,
  ) async {
    final decision = entry.conf.licenceDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    final id = entry.conf.id;
    final zipBytes = await _httpGet(
      entry.packageUri ?? entry.source.packageUri(id),
    );
    if (entry.packageBytes case final expected?
        when zipBytes.length != expected) {
      throw FormatException('$id changed at its source (size differs).');
    }
    if (entry.sha256 case final expected?
        when crypto.sha256.convert(zipBytes).toString() != expected) {
      throw FormatException('$id changed at its source (checksum differs).');
    }
    final zip = ZipReader(zipBytes);
    var conf = entry.conf;
    if (entry.packageUri != null) {
      // Install with the package's own descriptor, checked again here.
      final confName = zip.names.firstWhere(
        (n) =>
            n.replaceAll('\\', '/').toLowerCase() ==
            'mods.d/${id.toLowerCase()}.conf',
        orElse: () => '',
      );
      final confBytes = confName.isEmpty ? null : zip.readEntry(confName);
      if (confBytes == null) {
        throw FormatException('$id package has no module descriptor.');
      }
      conf = SwordConf.parseBytes(confBytes, sourceRepo: entry.conf.sourceRepo);
      if (conf.id != id) {
        throw FormatException('$id package holds a different module.');
      }
      final again = conf.licenceDecision;
      if (!again.allowed) throw FormatException(again.reason);
    }
    final prefix = conf.normalizedDataPrefix;
    final files = <String, Uint8List>{};

    for (final name in zip.names) {
      final clean = name.replaceAll('\\', '/');
      if (clean.toLowerCase().startsWith('mods.d/')) continue;
      final belongs = prefix.isEmpty
          ? clean.toLowerCase().startsWith('modules/')
          : conf.ownsDataPath(clean);
      if (!belongs) continue;
      final data = zip.readEntry(name);
      if (data != null && data.isNotEmpty) {
        files[clean] = data;
      }
    }
    if (files.isEmpty) {
      throw FormatException('No module files found in archive for $id.');
    }
    return (conf: conf, files: files);
  }
}

Future<Uint8List> _defaultHttpGet(Uri uri) => swordHttpsGet(uri);

Future<Uint8List> _defaultListHttpGet(Uri uri, Map<String, String> headers) =>
    swordHttpsGet(
      uri,
      headers: headers,
      maxBytes: SwordModuleList.maxListBytes,
    );

/// How long a download may go without anything arriving before it fails.
const Duration downloadPatience = Duration(seconds: 45);

/// Downloads [uri] over HTTPS with at most [maxBytes], following up to
/// [maxSwordRedirects] redirects only when they stay on HTTPS.
Future<Uint8List> swordHttpsGet(
  Uri uri, {
  Map<String, String> headers = const {},
  int maxBytes = maxSwordDownloadBytes,
}) async {
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 20);
  try {
    var current = uri;
    for (var hop = 0; ; hop++) {
      if (current.scheme != 'https' || current.host.isEmpty) {
        throw FormatException('Only HTTPS requests are allowed: $current');
      }
      final req = await client.getUrl(current);
      req.followRedirects = false;
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(downloadPatience);
      if (res.isRedirect ||
          res.statusCode == HttpStatus.movedPermanently ||
          res.statusCode == HttpStatus.found ||
          res.statusCode == HttpStatus.seeOther ||
          res.statusCode == HttpStatus.temporaryRedirect ||
          res.statusCode == HttpStatus.permanentRedirect) {
        await res.timeout(downloadPatience).drain<void>();
        final location = res.headers.value(HttpHeaders.locationHeader);
        if (location == null || hop >= maxSwordRedirects) {
          throw FormatException('Too many redirects fetching $uri');
        }
        current = current.resolve(location);
        continue;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw FormatException('HTTP ${res.statusCode} fetching $current');
      }
      if (res.contentLength > maxBytes) {
        throw const FormatException('Download is too large');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(downloadPatience)) {
        if (builder.length + chunk.length > maxBytes) {
          throw const FormatException('Download is too large');
        }
        builder.add(chunk);
      }
      return builder.takeBytes();
    }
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

  final Map<String, int> _installs = {};

  /// Goes up each time module [id] is installed, so a copy kept in memory can
  /// tell that it is out of date.
  int installCount(String id) => _installs[id] ?? 0;

  void _installed(SwordConf conf) {
    _modules[conf.id] = conf;
    _installs[conf.id] = installCount(conf.id) + 1;
    notifyListeners();
  }

  SwordConf? moduleById(String id) => _modules[id];

  bool isInstalled(String id) => _modules.containsKey(id);

  /// Folders of modules whose description can no longer be read (such as an
  /// import that was cut short). They take space but can't be opened, so they
  /// are listed only to be uninstalled.
  List<String> get unreadableModules => const [];

  /// Deletes the unreadable module folder [name].
  Future<void> removeUnreadable(String name) async {}

  /// Loads persisted module metadata into memory.
  Future<void> load();

  /// Reads raw data files belonging to an installed [id].
  Future<Map<String, Uint8List>> readModuleFiles(String id);

  /// Saves raw module files to backing storage.
  Future<void> writeModule(SwordConf conf, Map<String, Uint8List> files);

  /// Deletes module [id] from backing storage.
  Future<void> deleteModule(String id);

  /// Saves a module whose files are still inside the ZIP archive at
  /// [archivePath]. [entries] maps each module-relative file path to its
  /// archive entry name.
  Future<void> writeModuleFromArchive(
    SwordConf conf,
    String archivePath,
    Map<String, String> entries,
  );

  /// Validates, installs, and notifies listeners for a single SWORD module.
  Future<void> installFromFiles(
    SwordConf conf,
    Map<String, Uint8List> files,
  ) async {
    final decision = conf.useDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    await writeModule(conf, files);
    _installed(conf);
  }

  /// Like [installFromFiles], for a module whose files are still inside the
  /// ZIP archive at [archivePath] (an AndBible modules backup of hundreds of
  /// megabytes). Each entry is extracted straight to storage, checked against
  /// its CRC-32, without holding the module in memory.
  Future<void> installFromArchive(
    SwordConf conf,
    String archivePath,
    Map<String, String> entries,
  ) async {
    final decision = conf.useDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    if (entries.isEmpty) {
      throw FormatException('No module files found for ${conf.id}.');
    }
    await writeModuleFromArchive(conf, archivePath, entries);
    _installed(conf);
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
    return parse(id, (files) => SwordReader.readBible(conf, files));
  }

  /// Reads one chapter of an installed SWORD Bible module, without the rest.
  Future<BibleText> loadBibleChapter(
    String id,
    BibleBook book,
    int chapter,
  ) async {
    final conf = _requireModule(id, SwordModuleType.bible);
    return parse(
      id,
      (files) => SwordReader.readBible(conf, files, only: (book, chapter)),
    );
  }

  /// Reads one chapter's notes in an installed SWORD commentary module.
  Future<SwordCommentary> loadCommentaryChapter(
    String id,
    BibleBook book,
    int chapter,
  ) async {
    final conf = _requireModule(id, SwordModuleType.commentary);
    return parse(
      id,
      (files) => SwordReader.readCommentary(conf, files, only: (book, chapter)),
    );
  }

  /// Reads the files of module [id] and gives them to [work], the slow part
  /// of opening a module.
  Future<T> parse<T>(
    String id,
    T Function(Map<String, Uint8List> files) work,
  ) async => work(await readModuleFiles(id));

  /// Parses and returns an installed SWORD commentary module.
  Future<SwordCommentary> loadCommentary(String id) async {
    final conf = _requireModule(id, SwordModuleType.commentary);
    return parse(id, (files) => SwordReader.readCommentary(conf, files));
  }

  /// Parses and returns an installed SWORD dictionary module.
  Future<BibleDictionary> loadDictionary(String id) async {
    final conf = _requireModule(id, SwordModuleType.dictionary);
    return parse(id, (files) => SwordReader.readDictionary(conf, files));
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
  Future<void> writeModuleFromArchive(
    SwordConf conf,
    String archivePath,
    Map<String, String> entries,
  ) async {
    final zip = ZipFileReader.open(archivePath);
    try {
      final files = <String, Uint8List>{
        for (final e in entries.entries)
          e.key: zip.readSmall(e.value, maxBytes: maxZipFileEntryBytes)!,
      };
      await writeModule(conf, files);
    } finally {
      zip.close();
    }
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

  final List<String> _unreadable = [];

  /// Reads and parses away from the screen, which would freeze for a second
  /// or more. The files are read there too, so they aren't copied across.
  @override
  Future<T> parse<T>(
    String id,
    T Function(Map<String, Uint8List> files) work,
  ) => _parseInBackground(_moduleDir(id).path, work);

  static Future<T> _parseInBackground<T>(
    String path,
    T Function(Map<String, Uint8List> files) work,
  ) => Isolate.run(() => work(_readFiles(path)));

  @override
  List<String> get unreadableModules => List.unmodifiable(_unreadable);

  @override
  Future<void> removeUnreadable(String name) async {
    if (!_unreadable.contains(name)) return;
    final dir = _moduleDir(name);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    _unreadable.remove(name);
    notifyListeners();
  }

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
    final unreadable = <String>[];
    for (final entity in rootDirectory.listSync()) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (name.startsWith('.')) {
        // Left over from an install that was interrupted.
        if (name.startsWith(_incomingPrefix)) {
          try {
            entity.deleteSync(recursive: true);
          } on Object {
            // Try again next time.
          }
        }
        continue;
      }
      final confFile = File('${entity.path}/module.conf');
      try {
        final bytes = await confFile.readAsBytes();
        final conf = SwordConf.parseBytes(bytes);
        final personal = File('${entity.path}/$_personalCopyMarker');
        loaded.add(personal.existsSync() ? conf.asPersonalCopy() : conf);
      } on Object {
        // A damaged or missing description: listed so it can be uninstalled.
        if (_safeId.hasMatch(name)) unreadable.add(name);
      }
    }
    _unreadable
      ..clear()
      ..addAll(unreadable..sort());
    _setLoaded(loaded);
  }

  @override
  Future<Map<String, Uint8List>> readModuleFiles(String id) async =>
      _readFiles(_moduleDir(id).path);

  static Map<String, Uint8List> _readFiles(String path) {
    final dir = Directory(path);
    if (!dir.existsSync()) return const {};
    final out = <String, Uint8List>{};
    final prefixLen = dir.path.length + 1;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File) continue;
      final rel = entity.path.substring(prefixLen).replaceAll('\\', '/');
      if (rel == 'module.conf' || rel == _personalCopyMarker) continue;
      out[rel] = entity.readAsBytesSync();
    }
    return out;
  }

  @override
  Future<void> writeModule(SwordConf conf, Map<String, Uint8List> files) async {
    final dir = _moduleDir(conf.id);
    // Written beside the module and moved into place once it is whole, so
    // running out of space or closing the app never leaves half a module.
    final staging = Directory(
      '${rootDirectory.path}/$_incomingPrefix${conf.id}',
    );
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    staging.createSync(recursive: true);
    try {
      for (final entry in files.entries) {
        final rel = _sanitizeRelativePath(entry.key);
        if (rel == null || _isReservedName(rel)) continue;
        final target = File('${staging.path}/$rel');
        target.parent.createSync(recursive: true);
        await target.writeAsBytes(entry.value, flush: true);
      }
      await File('${staging.path}/module.conf')
          .writeAsString(conf.toConfString(), encoding: utf8, flush: true);
      if (conf.personalCopy) {
        File('${staging.path}/$_personalCopyMarker').writeAsStringSync('');
      }
    } on Object {
      if (staging.existsSync()) staging.deleteSync(recursive: true);
      rethrow;
    }
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    staging.renameSync(dir.path);
  }

  @override
  Future<void> writeModuleFromArchive(
    SwordConf conf,
    String archivePath,
    Map<String, String> entries,
  ) async {
    final dir = _moduleDir(conf.id);
    final staging = Directory(
      '${rootDirectory.path}/$_incomingPrefix${conf.id}',
    );
    final plan = <String, String>{};
    for (final e in entries.entries) {
      final rel = _sanitizeRelativePath(e.key);
      if (rel == null || _isReservedName(rel)) continue;
      plan[rel] = e.value;
    }
    if (plan.isEmpty) {
      throw FormatException('No module files found for ${conf.id}.');
    }
    final stagingPath = staging.path;
    final confText = conf.toConfString();
    await _extractModuleInBackground(
      archivePath,
      stagingPath,
      plan,
      confText,
      personalCopy: conf.personalCopy,
    );
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    staging.renameSync(dir.path);
  }

  // A separate function so the isolate's closure captures only these four
  // values, never the store and its listeners.
  static Future<void> _extractModuleInBackground(
    String archivePath,
    String stagingPath,
    Map<String, String> plan,
    String confText, {
    required bool personalCopy,
  }) => Isolate.run(
    () => _extractModule(
      archivePath,
      stagingPath,
      plan,
      confText,
      personalCopy: personalCopy,
    ),
  );

  static void _extractModule(
    String archivePath,
    String stagingPath,
    Map<String, String> plan,
    String confText, {
    required bool personalCopy,
  }) {
    final staging = Directory(stagingPath);
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    staging.createSync(recursive: true);
    final zip = ZipFileReader.open(archivePath);
    try {
      for (final e in plan.entries) {
        zip.extractTo(e.value, '$stagingPath/${e.key}');
      }
      File('$stagingPath/module.conf')
          .writeAsStringSync(confText, encoding: utf8, flush: true);
      if (personalCopy) {
        File('$stagingPath/$_personalCopyMarker').writeAsStringSync('');
      }
    } on Object {
      if (staging.existsSync()) staging.deleteSync(recursive: true);
      rethrow;
    } finally {
      zip.close();
    }
  }

  static const String _incomingPrefix = '.incoming-';

  /// Empty file beside `module.conf` marking a module installed from the
  /// reader's own backup ([SwordConf.personalCopy]).
  static const String _personalCopyMarker = 'personal-copy';

  static bool _isReservedName(String rel) =>
      rel == 'module.conf' || rel == _personalCopyMarker;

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
