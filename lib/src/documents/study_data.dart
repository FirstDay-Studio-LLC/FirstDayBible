// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.
//
// Study data that is either built into the app or downloaded when the reader
// asks for it: the word-by-word Greek and Hebrew texts, the Greek and Hebrew
// dictionaries and the English Bible dictionaries.
//
// Only [bundledStudyData] ships inside the app (see the assets list in
// pubspec.yaml). The rest is published as assets of the `study-data` GitHub
// release of this public repository by .github/workflows/study-data.yml, so
// downloads cost nothing to host. Each file's release name carries the start
// of its SHA-256, and the app checks the whole checksum before keeping it, so
// an older app version always gets exactly the file it was built for.

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../sword/sword_repository.dart' show swordHttpsGet;

/// The GitHub release that holds the downloadable study data.
const String studyDataReleaseTag = 'study-data';

/// Where release assets of this repository are downloaded from.
const String studyDataBaseUrl =
    'https://github.com/FirstDay-Studio-LLC/FirstDayBible/releases/download/'
    '$studyDataReleaseTag';

/// One file of study data.
enum StudyData {
  greekNt(
    documentId: 'TAGNT',
    title: 'Greek New Testament, word by word',
    assetPath: 'assets/interlinear/greek-nt.fdi.gz',
    sha256: 'c70f19a57d364f1f1a9142a0619f8d7e5c237acc21204c973470fdd7c4e09c8b',
    bytes: 1518549,
  ),
  hebrewOt(
    documentId: 'TAHOT',
    title: 'Hebrew Old Testament, word by word',
    assetPath: 'assets/interlinear/hebrew-ot.fdi.gz',
    sha256: '1993caec4324afc8f49494f1703c9a64311919cf4f0ac42160801a7a7a5817ee',
    bytes: 4825872,
  ),
  briefGreek(
    documentId: 'TBESG',
    title: "STEPBible's Greek dictionary",
    assetPath: 'assets/lexicon/greek.fdl.gz',
    sha256: 'be8b6cbb7794ff902388a13abd6881efddd2feababb8ca37736465c5f4690592',
    bytes: 1035775,
  ),
  briefHebrew(
    documentId: 'TBESH',
    title: "STEPBible's Hebrew dictionary",
    assetPath: 'assets/lexicon/hebrew.fdl.gz',
    sha256: '15bcd258df4be25bbc1cdd964720a1c370bc4fe14ac61cb937b17e177b3ca140',
    bytes: 692160,
  ),
  strongsGreek(
    documentId: 'StrongsGreek',
    title: "Strong's Greek dictionary",
    assetPath: 'assets/lexicon/strongs-greek.fdl.gz',
    sha256: 'f97df933b0c2a5d842f6921bf90a4872d158d57a888c4f9733e52e062b84a816',
    bytes: 317556,
  ),
  strongsHebrew(
    documentId: 'StrongsHebrew',
    title: "Strong's Hebrew dictionary",
    assetPath: 'assets/lexicon/strongs-hebrew.fdl.gz',
    sha256: 'f28974849cb48cacb35e74fa61c15e37fcff83a375dcfa65beedf9a36b390190',
    bytes: 500481,
  ),
  easton(
    documentId: 'easton',
    title: "Easton's Bible Dictionary",
    assetPath: 'assets/dictionary/easton.fdd.gz',
    sha256: '27496b12c637c409bcc1a4ca86411c48c4eed2fa292ed89a6b866469405feca6',
    bytes: 1117036,
  ),
  smith(
    documentId: 'smith',
    title: "Smith's Bible Dictionary",
    assetPath: 'assets/dictionary/smith.fdd.gz',
    sha256: '495464fc71c996f4a8a3e91a1088906408c05ffeb061f3eaa81b74c94c9cc656',
    bytes: 1144248,
  );

  const StudyData({
    required this.documentId,
    required this.title,
    required this.assetPath,
    required this.sha256,
    required this.bytes,
  });

  /// The [LibraryDocument] id this file belongs to.
  final String documentId;

  /// Name shown when offering the download.
  final String title;

  /// Path of the file in this repository, and in the app when bundled.
  final String assetPath;

  /// SHA-256 of the file, checked after every download.
  final String sha256;

  /// Size of the file in bytes.
  final int bytes;

  /// Whether the file ships inside the app.
  bool get bundled => bundledStudyData.contains(this);

  /// The file name, such as `greek-nt.fdi.gz`.
  String get fileName => assetPath.split('/').last;

  /// The release asset name: the file name with the first 12 characters of
  /// its checksum before the extensions, such as `greek-nt-c70f19a57d36.fdi.gz`.
  String get releaseName {
    final dot = fileName.indexOf('.');
    return '${fileName.substring(0, dot)}-${sha256.substring(0, 12)}'
        '${fileName.substring(dot)}';
  }

  /// Where the file is downloaded from.
  Uri get downloadUri => Uri.parse('$studyDataBaseUrl/$releaseName');

  /// Size for people, such as `1.5 MB`.
  String get sizeLabel => '${(bytes / 1000000).toStringAsFixed(1)} MB';

  /// The file at [path] in the app's assets, if it is study data.
  static StudyData? forAsset(String path) {
    for (final d in values) {
      if (d.assetPath == path) return d;
    }
    return null;
  }

  /// The file for a library document id, if it is study data.
  static StudyData? forDocument(String id) {
    for (final d in values) {
      if (d.documentId == id) return d;
    }
    return null;
  }
}

/// The study data built into the app: one Greek and one Hebrew dictionary.
/// Keep in step with the assets list in pubspec.yaml (a test checks).
const Set<StudyData> bundledStudyData = {
  StudyData.briefGreek,
  StudyData.briefHebrew,
};

/// Thrown when study data is needed but has not been downloaded.
class StudyDataNotInstalled implements Exception {
  const StudyDataNotInstalled(this.files);

  /// What to download.
  final List<StudyData> files;

  /// Total size of [files] for people.
  String get sizeLabel =>
      '${(files.fold<int>(0, (n, f) => n + f.bytes) / 1000000).toStringAsFixed(1)} MB';

  @override
  String toString() =>
      'Not downloaded: ${files.map((f) => f.documentId).join(', ')}';
}

/// Thrown when a download does not match its checksum.
class StudyDataChecksumMismatch implements Exception {
  const StudyDataChecksumMismatch(this.file);

  final StudyData file;

  @override
  String toString() => '${file.releaseName} did not match its checksum';
}

/// Fetches a URL's bytes. Tests pass a fake.
typedef StudyDataHttpGet = Future<Uint8List> Function(Uri uri);

/// Keeps downloaded study data in the app's support folder.
class StudyDataStore extends ChangeNotifier {
  StudyDataStore({
    Future<Directory> Function()? directory,
    StudyDataHttpGet? httpGet,
  }) : _directory = directory ?? _defaultDirectory,
       _httpGet = httpGet ?? swordHttpsGet;

  /// The store the app uses.
  static StudyDataStore instance = StudyDataStore();

  final Future<Directory> Function() _directory;
  final StudyDataHttpGet _httpGet;
  final Set<StudyData> _installed = {};
  final Map<StudyData, Future<void>> _downloads = {};
  Future<void>? _scan;

  static Future<Directory> _defaultDirectory() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/study-data');

  /// Named with the checksum, so an update of the app that brings newer data
  /// doesn't go on using the older file.
  Future<File> _file(StudyData data) async =>
      File('${(await _directory()).path}/${data.releaseName}');

  /// Finds [data] saved by an earlier version of the app: kept if it is the
  /// same data, deleted if it is out of date.
  Future<void> _adoptOlder(StudyData data, File file) async {
    final folder = file.parent;
    if (!folder.existsSync()) return;
    final dot = data.fileName.indexOf('.');
    final stem = data.fileName.substring(0, dot);
    final ending = data.fileName.substring(dot);
    final older = RegExp(
      '^${RegExp.escape(stem)}(-[0-9a-f]{12})?${RegExp.escape(ending)}\$',
    );
    for (final old in folder.listSync().whereType<File>()) {
      if (old.path == file.path || !older.hasMatch(old.uri.pathSegments.last)) {
        continue;
      }
      try {
        if (!file.existsSync() && await _sha256(old.path) == data.sha256) {
          old.renameSync(file.path);
        } else {
          old.deleteSync();
        }
      } on FileSystemException {
        // Tried again next time.
      }
    }
  }

  static Future<String> _sha256(String path) => Isolate.run(
    () => sha256.convert(File(path).readAsBytesSync()).toString(),
  );

  /// Finds the files downloaded before. Safe to call more than once.
  Future<void> load() => _scan ??= _load();

  Future<void> _load() async {
    for (final d in StudyData.values) {
      if (d.bundled) continue;
      final file = await _file(d);
      await _adoptOlder(d, file);
      if (file.existsSync()) _installed.add(d);
    }
    notifyListeners();
  }

  /// Whether [data] can be read now: bundled or downloaded.
  bool isInstalled(StudyData data) => data.bundled || _installed.contains(data);

  /// Whether [data] is being downloaded.
  bool isDownloading(StudyData data) => _downloads.containsKey(data);

  /// Downloads [data], checks its checksum and keeps it.
  Future<void> download(StudyData data) {
    if (isInstalled(data)) return Future.value();
    return _downloads.putIfAbsent(data, () async {
      notifyListeners();
      try {
        final bytes = await _httpGet(data.downloadUri);
        if (sha256.convert(bytes).toString() != data.sha256) {
          throw StudyDataChecksumMismatch(data);
        }
        final file = await _file(data);
        await file.parent.create(recursive: true);
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(file.path);
        _installed.add(data);
      } finally {
        unawaited(_downloads.remove(data));
        notifyListeners();
      }
    });
  }

  /// Downloads every file in [files], one after another. Each one is tried
  /// even if an earlier one fails; the first error is thrown at the end.
  Future<void> downloadAll(Iterable<StudyData> files) async {
    (Object, StackTrace)? firstError;
    for (final f in files) {
      try {
        await download(f);
      } on Object catch (e, stack) {
        firstError ??= (e, stack);
      }
    }
    if (firstError case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// Deletes a downloaded file. Bundled files can't be removed.
  Future<void> remove(StudyData data) async {
    if (data.bundled) return;
    final file = await _file(data);
    if (file.existsSync()) await file.delete();
    _installed.remove(data);
    notifyListeners();
  }

  /// Reads a downloaded file, or throws [StudyDataNotInstalled].
  Future<Uint8List> read(StudyData data) async {
    await load();
    final file = await _file(data);
    if (!file.existsSync()) {
      _installed.remove(data);
      throw StudyDataNotInstalled([data]);
    }
    return file.readAsBytes();
  }
}

/// Reads [assetPath]: from [bundle] when given (tests) or when the file
/// ships with the app, otherwise from the downloaded study data.
Future<Uint8List> loadStudyData(String assetPath, {AssetBundle? bundle}) async {
  final data = StudyData.forAsset(assetPath);
  if (bundle != null || data == null || data.bundled) {
    final bytes = await (bundle ?? rootBundle).load(assetPath);
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  }
  return StudyDataStore.instance.read(data);
}
