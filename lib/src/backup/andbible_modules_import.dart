// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import '../sword/sword_conf.dart';
import 'zip_reader.dart';

/// One open-licensed SWORD module extracted from an AndBible `.abmd` archive
/// ready to install into FirstDay Bible.
class AndBibleModuleCandidate {
  const AndBibleModuleCandidate({required this.conf, required this.files});

  final SwordConf conf;
  final Map<String, Uint8List> files;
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

/// Reads an AndBible modules backup archive (`.abmd` / `.abmd.zip`), parses
/// every `mods.d/*.conf` descriptor, keeps only public-domain / open-licensed
/// supported modules, and lists restricted or unsupported ones in [skipped].
AndBibleModulesReport readAndBibleModulesBackup(Uint8List bytes) {
  final zip = ZipReader(bytes);
  final manifestBytes = zip.readEntry('AndBibleBackupManifest.json');
  if (manifestBytes == null) {
    throw const FormatException('Not an AndBible modules backup file');
  }
  final Object? manifestJson;
  try {
    manifestJson = jsonDecode(utf8.decode(manifestBytes));
  } on FormatException {
    throw const FormatException('Not an AndBible modules backup file');
  }
  if (manifestJson is! Map<String, Object?>) {
    throw const FormatException('Not an AndBible modules backup file');
  }
  if (manifestJson['backupType'] != 'MODULE_BACKUP' ||
      manifestJson['manifestVersion'] != 1) {
    throw const FormatException('Unsupported AndBible modules backup format');
  }
  final versionRaw = manifestJson['andBibleVersion'];
  final andBibleVersion = versionRaw is int ? versionRaw : null;

  final installable = <AndBibleModuleCandidate>[];
  final skipped = <AndBibleModuleSkip>[];
  final notices = <String>[];

  for (final name in zip.names) {
    final normalized = name.replaceAll('\\', '/');
    if (!normalized.toLowerCase().startsWith('mods.d/') ||
        !normalized.toLowerCase().endsWith('.conf')) {
      continue;
    }
    final confBytes = zip.readEntry(name);
    if (confBytes == null) continue;

    final SwordConf conf;
    try {
      conf = SwordConf.parseBytes(confBytes, sourceRepo: 'AndBible backup');
    } on FormatException catch (e) {
      notices.add('Skipped invalid descriptor $normalized: ${e.message}');
      continue;
    }

    final decision = conf.licenceDecision;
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

    final files = <String, Uint8List>{};
    for (final entryName in zip.names) {
      final rel = entryName.replaceAll('\\', '/');
      if (rel != prefix && !rel.startsWith('$prefix/')) continue;
      final data = zip.readEntry(entryName);
      if (data != null && data.isNotEmpty) files[rel] = data;
    }

    if (files.isEmpty) {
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

    installable.add(AndBibleModuleCandidate(conf: conf, files: files));
  }

  return AndBibleModulesReport(
    andBibleVersion: andBibleVersion,
    installable: installable,
    skipped: skipped,
    notices: notices,
  );
}
