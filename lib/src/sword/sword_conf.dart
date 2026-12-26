// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import '../documents/library.dart';

/// Maximum byte size accepted for a single SWORD `.conf` file.
const int maxSwordConfBytes = 256 * 1024;

/// High-level content family inferred from a module's `ModDrv`.
enum SwordModuleType { bible, commentary, dictionary, unsupported }

/// Result of checking whether a SWORD module's format and licence allow it to
/// be offered and installed inside FirstDay Bible.
class SwordLicenceDecision {
  const SwordLicenceDecision({
    required this.allowed,
    required this.shortLabel,
    this.reason = '',
  });

  final bool allowed;
  final String shortLabel;
  final String reason;
}

/// Evaluates whether a SWORD module may be listed and installed based solely on
/// public-domain or open-distribution licences, without encrypted keys.
class SwordLicencePolicy {
  const SwordLicencePolicy._();

  static const Map<String, String> _openLicences = {
    'public domain': 'Public domain',
    'cc0': 'CC0 1.0',
    'cc0 1.0': 'CC0 1.0',
    'cc by': 'CC BY',
    'cc-by': 'CC BY',
    'cc by 3.0': 'CC BY 3.0',
    'cc by 4.0': 'CC BY 4.0',
    'cc by-sa': 'CC BY-SA',
    'cc-by-sa': 'CC BY-SA',
    'cc by-sa 3.0': 'CC BY-SA 3.0',
    'cc by-sa 4.0': 'CC BY-SA 4.0',
    'gpl': 'GPL',
    'gplv2': 'GPLv2',
    'gplv3': 'GPLv3',
    'gpl-2.0': 'GPL-2.0',
    'gpl-3.0': 'GPL-3.0',
    'gpl-3.0-or-later': 'GPL-3.0-or-later',
    'lgpl': 'LGPL',
    'mit': 'MIT',
    'bsd': 'BSD',
    'bsd-2-clause': 'BSD-2-Clause',
    'bsd-3-clause': 'BSD-3-Clause',
    'unlicense': 'Unlicense',
    'freely distributable': 'Freely distributable',
  };

  /// Checks cipher key, driver support, and distribution licence.
  static SwordLicenceDecision evaluate(SwordConf conf) {
    final format = evaluateFormat(conf);
    if (format != null) return format;
    final raw = conf.distributionLicense.trim();
    if (raw.isEmpty) {
      return const SwordLicenceDecision(
        allowed: false,
        shortLabel: 'Unspecified licence',
        reason: 'DistributionLicense is missing.',
      );
    }
    final lower = _normalizeLicence(raw);
    if (lower.contains('crosswire') ||
        lower.contains('permission') ||
        lower.contains('copyrighted') ||
        lower.contains('non-commercial') ||
        lower.contains('noncommercial') ||
        lower.contains('by-nc') ||
        lower.contains('by-nd')) {
      return SwordLicenceDecision(
        allowed: false,
        shortLabel: raw,
        reason: 'Restricted distribution licence ($raw).',
      );
    }
    final matched = _openLicences[lower];
    if (matched != null) {
      return SwordLicenceDecision(allowed: true, shortLabel: matched);
    }
    if (lower.startsWith('public domain')) {
      return const SwordLicenceDecision(
        allowed: true,
        shortLabel: 'Public domain',
      );
    }
    return SwordLicenceDecision(
      allowed: false,
      shortLabel: raw,
      reason: 'Only public-domain and open licences are supported ($raw).',
    );
  }

  /// The reason FirstDay Bible cannot read [conf] at all, whatever its
  /// licence, or null when it can: locked (enciphered) modules and module
  /// drivers it has no reader for.
  static SwordLicenceDecision? evaluateFormat(SwordConf conf) {
    if (conf.isEncrypted) {
      return const SwordLicenceDecision(
        allowed: false,
        shortLabel: 'Locked',
        reason:
            'This module is locked by its publisher, and FirstDay Bible '
            'cannot unlock it yet.',
      );
    }
    if (conf.type == SwordModuleType.unsupported) {
      return SwordLicenceDecision(
        allowed: false,
        shortLabel: conf.driver.isEmpty ? 'Unsupported' : conf.driver,
        reason:
            'FirstDay Bible cannot read this kind of module yet '
            '(${conf.driver.isEmpty ? 'unknown type' : conf.driver}).',
      );
    }
    // Read as the King James numbering, other systems would show text under
    // the wrong verses.
    if (conf.type != SwordModuleType.dictionary &&
        !_readableVersifications.contains(
          conf.versification.trim().toLowerCase(),
        )) {
      return SwordLicenceDecision(
        allowed: false,
        shortLabel: 'Other verse numbers',
        reason:
            'This module numbers its verses another way '
            '(${conf.versification.trim()}), which FirstDay Bible cannot '
            'read yet.',
      );
    }
    final compression = conf['compresstype'].trim();
    if (conf.isCompressedDriver &&
        compression.isNotEmpty &&
        compression.toLowerCase() != 'zip') {
      return SwordLicenceDecision(
        allowed: false,
        shortLabel: 'Unsupported',
        reason:
            'This module is compressed in a way FirstDay Bible cannot read '
            'yet ($compression).',
      );
    }
    return null;
  }

  /// Verse numbering systems the module reader places correctly. `kjva` is
  /// `kjv` with the Apocrypha after Malachi, which is left out.
  static const Set<String> _readableVersifications = {
    '',
    'kjv',
    'kjva',
    'nrsv',
  };

  /// Whether a module from the reader's own backup can be installed for
  /// their personal use on this device. Only the format matters: the reader
  /// already holds the module, so its distribution licence does not apply.
  static SwordLicenceDecision evaluatePersonalCopy(SwordConf conf) =>
      evaluateFormat(conf) ??
      const SwordLicenceDecision(allowed: true, shortLabel: personalCopyLabel);

  /// Label shown for modules installed from the reader's own backup.
  static const String personalCopyLabel = 'Your copy';

  static String _normalizeLicence(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[;.,]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      // "Creative Commons: BY-SA 4.0" reads as "cc by-sa 4.0".
      .replaceFirst(RegExp(r'^creative commons:?\s*'), 'cc ');
}

/// Parsed metadata from a SWORD `mods.d/<module>.conf` descriptor.
class SwordConf {
  const SwordConf({
    required this.id,
    required this.fields,
    required this.sourceRepo,
    this.personalCopy = false,
  });

  /// True for a module installed from the reader's own backup, for their
  /// personal use on this device. Such modules are checked only for a format
  /// FirstDay Bible can read ([SwordLicencePolicy.evaluatePersonalCopy]),
  /// never offered for download. Never read from a `.conf` file: the module
  /// store keeps it in a marker file beside the descriptor, so a downloaded
  /// descriptor cannot claim it.
  final bool personalCopy;

  /// This descriptor marked as the reader's own copy ([personalCopy]).
  SwordConf asPersonalCopy() => SwordConf(
    id: id,
    fields: fields,
    sourceRepo: sourceRepo,
    personalCopy: true,
  );

  /// Module identifier from `[SectionName]`.
  final String id;

  /// Lowercase key to trimmed value map.
  final Map<String, String> fields;

  /// Optional repository label or base URL where this descriptor came from.
  final String sourceRepo;

  String operator [](String key) => fields[key.toLowerCase()] ?? '';

  String get title {
    final desc = this['description'];
    return desc.isNotEmpty ? desc : id;
  }

  String get driver => this['moddrv'];

  String get dataPath => this['datapath'];

  String get languageCode {
    final lang = this['lang'].trim().toLowerCase();
    return lang.isEmpty ? 'en' : lang;
  }

  String get version => this['version'];

  String get distributionLicense => this['distributionlicense'];

  String get copyright => this['copyright'];

  String get shortCopyright => this['shortcopyright'];

  String get about => this['about'];

  String get sourceType => this['sourcetype'];

  String get compressType => this['compresstype'];

  String get blockType => this['blocktype'];

  String get versification => this['versification'];

  String get cipherKey => this['cipherkey'];

  /// True when the module is enciphered. A `CipherKey` line marks a locked
  /// module even when it is empty (locked, with no unlock key entered).
  bool get isEncrypted => fields.containsKey('cipherkey');

  bool get isFourByteIndex => driver.toLowerCase().endsWith('4');

  bool get isCompressedDriver {
    final d = driver.toLowerCase();
    return d.startsWith('z');
  }

  SwordModuleType get type {
    switch (driver.toLowerCase()) {
      case 'ztext':
      case 'ztext4':
      case 'rawtext':
      case 'rawtext4':
        return SwordModuleType.bible;
      case 'zcom':
      case 'zcom4':
      case 'rawcom':
      case 'rawcom4':
        return SwordModuleType.commentary;
      case 'rawld':
      case 'rawld4':
      case 'zld':
        return SwordModuleType.dictionary;
      default:
        return SwordModuleType.unsupported;
    }
  }

  /// Whether this module may be listed, downloaded and installed from a
  /// module source: public-domain and open licences only.
  SwordLicenceDecision get licenceDecision => SwordLicencePolicy.evaluate(this);

  /// Whether this installed module may be read: [licenceDecision] for
  /// downloaded modules, only the format for the reader's own copies.
  SwordLicenceDecision get useDecision => personalCopy
      ? SwordLicencePolicy.evaluatePersonalCopy(this)
      : licenceDecision;

  /// Normalized `modules/...` relative prefix implied by `DataPath`.
  String get normalizedDataPrefix {
    var p = dataPath.trim().replaceAll('\\', '/');
    while (p.startsWith('./')) {
      p = p.substring(2);
    }
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    if (p.endsWith('/')) p = p.substring(0, p.length - 1);
    return p;
  }

  /// True when module-relative path [rel] is one of this module's data
  /// files: under the `DataPath` folder for Bibles and commentaries, or named
  /// from the `DataPath` stem for dictionaries (`.../dict` holds `dict.idx`,
  /// `dict.dat` and so on).
  bool ownsDataPath(String rel) {
    final prefix = normalizedDataPrefix;
    if (prefix.isEmpty) return false;
    if (rel == prefix || rel.startsWith('$prefix/')) return true;
    return type == SwordModuleType.dictionary && rel.startsWith('$prefix.');
  }

  /// Full licence notice shown before installing and in the Copyrights page.
  String get noticeText {
    final parts = <String>[
      if (about.isNotEmpty) about,
      if (copyright.isNotEmpty) 'Copyright: $copyright',
      if (shortCopyright.isNotEmpty && shortCopyright != copyright)
        shortCopyright,
      if (distributionLicense.isNotEmpty) 'Licence: $distributionLicense',
      if (version.isNotEmpty) 'Version: $version',
    ];
    return parts.isEmpty ? title : parts.join('\n\n');
  }

  /// The library type this module is listed and filtered under.
  DocumentType get documentType => switch (type) {
    SwordModuleType.bible => DocumentType.bible,
    SwordModuleType.commentary => DocumentType.commentary,
    SwordModuleType.dictionary => DocumentType.dictionary,
    SwordModuleType.unsupported => DocumentType.addOn,
  };

  /// Converts this descriptor into a [LibraryDocument] entry for UI lists.
  LibraryDocument toLibraryDocument({
    required bool installed,
    bool recommended = false,
  }) {
    final lang = DocumentLanguage.fromCode(languageCode);
    final decision = useDecision;
    return LibraryDocument(
      id: id,
      abbreviation: id,
      title: title,
      type: documentType,
      language: lang,
      publisher: sourceRepo.isEmpty ? 'SWORD module' : sourceRepo,
      licence: decision.shortLabel,
      copyright: noticeText,
      source: sourceRepo.isEmpty ? 'SWORD module ($driver)' : sourceRepo,
      installed: installed,
      recommended: recommended,
    );
  }

  /// Encodes this descriptor cleanly back into canonical `.conf` text.
  String toConfString() {
    final buf = StringBuffer()..writeln('[$id]');
    final keys = fields.keys.toList()..sort();
    for (final k in keys) {
      final value = fields[k]!.replaceAll('\n', '\\\n');
      buf.writeln('$k=$value');
    }
    return buf.toString();
  }

  /// Parses `.conf` bytes into a [SwordConf]. Throws [FormatException] when
  /// missing a `[Section]` header or invalid.
  static SwordConf parseBytes(Uint8List bytes, {String sourceRepo = ''}) {
    if (bytes.length > maxSwordConfBytes) {
      throw const FormatException('SWORD .conf file is too large');
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    return parse(text, sourceRepo: sourceRepo);
  }

  /// Parses `.conf` text into a [SwordConf].
  static SwordConf parse(String text, {String sourceRepo = ''}) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    String? section;
    final fields = <String, String>{};
    String? currentKey;
    final valueBuf = StringBuffer();
    var continuing = false;

    void flushField() {
      if (currentKey == null) return;
      final existing = fields[currentKey];
      final val = _cleanConfText(valueBuf.toString());
      fields[currentKey!] = existing == null || existing.isEmpty
          ? val
          : '$existing\n$val';
      currentKey = null;
      valueBuf.clear();
      continuing = false;
    }

    for (final rawLine in lines) {
      if (continuing && currentKey != null) {
        if (rawLine.endsWith(r'\')) {
          valueBuf
            ..writeln()
            ..write(rawLine.substring(0, rawLine.length - 1));
          continue;
        }
        valueBuf
          ..writeln()
          ..write(rawLine);
        flushField();
        continue;
      }

      final trimmed = rawLine.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      if (section == null && trimmed.startsWith('[') && trimmed.endsWith(']')) {
        final name = trimmed.substring(1, trimmed.length - 1).trim();
        if (name.isEmpty) {
          throw const FormatException('Empty SWORD module section header');
        }
        section = name;
        continue;
      }
      if (section == null) continue;
      final eq = rawLine.indexOf('=');
      if (eq <= 0) continue;
      flushField();
      currentKey = rawLine.substring(0, eq).trim().toLowerCase();
      final rhs = rawLine.substring(eq + 1);
      if (rhs.endsWith(r'\')) {
        valueBuf.write(rhs.substring(0, rhs.length - 1));
        continuing = true;
      } else {
        valueBuf.write(rhs.trimLeft());
        flushField();
      }
    }
    flushField();
    if (section == null) {
      throw const FormatException('Missing [Module] header in .conf');
    }
    return SwordConf(
      id: section,
      fields: Map<String, String>.unmodifiable(fields),
      sourceRepo: sourceRepo,
    );
  }

  static String _cleanConfText(String input) => input
      .replaceAll(r'\pard', '')
      .replaceAll(r'\par', '\n')
      .replaceAll(RegExp(r'\\qc|\\ql|\\qr|\\fi-?\d+|\\li\d+'), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
