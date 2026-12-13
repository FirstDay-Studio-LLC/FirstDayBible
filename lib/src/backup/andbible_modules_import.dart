// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../sword/sword_conf.dart';
import 'andbible_import.dart'
    show unknownBackupArchiveMessage, unsupportedBackupArchiveMessage;
import 'zip_file_reader.dart';
import 'zip_reader.dart';

/// One SWORD module FirstDay Bible can read, found in an AndBible `.abmd`
/// archive and ready to install as the reader's own copy
/// ([SwordConf.personalCopy]), whatever its distribution licence.
///
/// An archive read into memory carries the module's [files]. An archive read
/// from disk ([readAndBibleModulesBackupFile]) carries [archiveEntries]
/// instead: module-relative path to archive entry name, extracted straight to
/// disk when installed so large modules never sit in memory.
class AndBibleModuleCandidate {
  const AndBibleModuleCandidate({
    required this.conf,
    this.files = const {},
    this.archiveEntries = const {},
    this.unpackedBytes = 0,
  });

  final SwordConf conf;
  final Map<String, Uint8List> files;
  final Map<String, String> archiveEntries;

  /// Uncompressed size of the module's data files in bytes.
  final int unpackedBytes;
}

/// One module from an AndBible `.abmd` archive that was skipped (with reason
/// and licence info for the import report).
class AndBibleModuleSkip {
  const AndBibleModuleSkip({
    required this.moduleId,
    required this.title,
    required this.licence,
    required this.reason,
  });

  final String moduleId;
  final String title;
  final String licence;
  final String reason;
}

/// Result of reading an AndBible modules backup archive (`.abmd`).
class AndBibleModulesReport {
  AndBibleModulesReport({
    this.andBibleVersion,
    Iterable<AndBibleModuleCandidate> installable = const [],
    Iterable<AndBibleModuleSkip> skipped = const [],
    Iterable<String> notices = const [],
  }) : installable = List<AndBibleModuleCandidate>.unmodifiable(installable),
       skipped = List<AndBibleModuleSkip>.unmodifiable(skipped),
       notices = List<String>.unmodifiable(notices);

  final int? andBibleVersion;
  final List<AndBibleModuleCandidate> installable;
  final List<AndBibleModuleSkip> skipped;
  final List<String> notices;
}

/// Reads an AndBible modules backup archive (`.abmd` / `.abmd.zip`) held in
/// memory, parses every `mods.d/*.conf` descriptor, keeps every module in a
/// format FirstDay Bible can read as the reader's own copy, and lists locked
/// or unsupported ones in [AndBibleModulesReport.skipped].
AndBibleModulesReport readAndBibleModulesBackup(Uint8List bytes) {
  final zip = ZipReader(bytes);
  return _readModules(
    names: zip.names,
    readSmall: zip.readEntry,
    sizeOf: (name) => zip.readEntry(name)?.length ?? 0,
    loadFiles: (entries) => {
      for (final e in entries.entries)
        if (zip.readEntry(e.value) case final data? when data.isNotEmpty)
          e.key: data,
    },
  );
}

/// Reads an AndBible modules backup archive straight from the file at [path]
/// without loading it into memory, for archives of hundreds of megabytes.
/// Synchronous: call [readAndBibleModulesBackupFileInBackground] from the UI.
AndBibleModulesReport readAndBibleModulesBackupFile(String path) {
  final zip = ZipFileReader.open(path);
  try {
    return _readModules(
      names: zip.names,
      readSmall: (name) => zip.readSmall(name, maxBytes: maxSwordConfBytes),
      sizeOf: (name) => zip.entry(name)?.uncompressedSize ?? 0,
      loadFiles: null,
    );
  } finally {
    zip.close();
  }
}

/// Runs [readAndBibleModulesBackupFile] on a background isolate.
Future<AndBibleModulesReport> readAndBibleModulesBackupFileInBackground(
  String path,
) => Isolate.run(() => readAndBibleModulesBackupFile(path));

AndBibleModulesReport _readModules({
  required Iterable<String> names,
  required Uint8List? Function(String name) readSmall,
  required int Function(String name) sizeOf,
  required Map<String, Uint8List> Function(Map<String, String> entries)?
  loadFiles,
}) {
  final manifestBytes = readSmall('AndBibleBackupManifest.json');
  if (manifestBytes == null) {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  final Object? manifestJson;
  try {
    manifestJson = jsonDecode(utf8.decode(manifestBytes));
  } on FormatException {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  if (manifestJson is! Map<String, Object?>) {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  if (manifestJson['backupType'] != 'MODULE_BACKUP' ||
      manifestJson['manifestVersion'] != 1) {
    throw const FormatException(unsupportedBackupArchiveMessage);
  }
  final versionRaw = manifestJson['andBibleVersion'];
  final andBibleVersion = versionRaw is int ? versionRaw : null;

  final installable = <AndBibleModuleCandidate>[];
  final skipped = <AndBibleModuleSkip>[];
  final notices = <String>[];
  final allNames = names.toList(growable: false);
  final seenIds = <String>{};

  for (final name in allNames) {
    final normalized = name.replaceAll('\\', '/');
    if (!normalized.toLowerCase().startsWith('mods.d/') ||
        !normalized.toLowerCase().endsWith('.conf')) {
      continue;
    }
    final SwordConf conf;
    try {
      final confBytes = readSmall(name);
      if (confBytes == null) continue;
      conf = SwordConf.parseBytes(
        confBytes,
        sourceRepo: 'Imported backup',
      ).asPersonalCopy();
    } on FormatException catch (e) {
      notices.add('Skipped invalid descriptor $normalized: ${e.message}');
      continue;
    }
    if (!seenIds.add(conf.id)) {
      notices.add('Skipped duplicate descriptor for ${conf.id}.');
      continue;
    }

    // The reader's own copy: only the format matters, not the licence.
    final decision = SwordLicencePolicy.evaluatePersonalCopy(conf);
    if (!decision.allowed) {
      skipped.add(
        AndBibleModuleSkip(
          moduleId: conf.id,
          title: conf.title,
          licence: decision.shortLabel,
          reason: decision.reason,
        ),
      );
      continue;
    }

    final prefix = conf.normalizedDataPrefix;
    if (prefix.isEmpty) {
      skipped.add(
        AndBibleModuleSkip(
          moduleId: conf.id,
          title: conf.title,
          licence: decision.shortLabel,
          reason: 'Missing DataPath in module descriptor.',
        ),
      );
      continue;
    }

    final entries = <String, String>{};
    var unpacked = 0;
    for (final entryName in allNames) {
      final rel = entryName.replaceAll('\\', '/');
      if (!conf.ownsDataPath(rel)) continue;
      final size = sizeOf(entryName);
      if (size <= 0) continue;
      entries[rel] = entryName;
      unpacked += size;
    }

    if (entries.isEmpty) {
      skipped.add(
        AndBibleModuleSkip(
          moduleId: conf.id,
          title: conf.title,
          licence: decision.shortLabel,
          reason: 'Module data files missing from backup archive.',
        ),
      );
      continue;
    }

    installable.add(
      loadFiles == null
          ? AndBibleModuleCandidate(
              conf: conf,
              archiveEntries: entries,
              unpackedBytes: unpacked,
            )
          : AndBibleModuleCandidate(
              conf: conf,
              files: loadFiles(entries),
              unpackedBytes: unpacked,
            ),
    );
  }

  return AndBibleModulesReport(
    andBibleVersion: andBibleVersion,
    installable: installable,
    skipped: skipped,
    notices: notices,
  );
}
