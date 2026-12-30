// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import '../sword/tar_reader.dart' show DecodedTooLarge, decodeBounded;

/// Maximum number of entries allowed in a single ZIP archive.
const int maxZipEntries = 4096;

/// Maximum uncompressed bytes allowed for a single ZIP entry.
const int maxZipEntryBytes = 48 * 1024 * 1024;

/// Maximum total uncompressed bytes read across all entries of one ZIP.
const int maxZipTotalBytes = 64 * 1024 * 1024;

/// Metadata for one file inside a ZIP archive.
class ZipEntry {
  const ZipEntry({
    required this.name,
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
  });

  final String name;
  final int method;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
}

/// Read-only PKZIP reader supporting STORED (0) and DEFLATE (8) entries,
/// including streaming archives with data descriptors.
///
/// Validates entry paths and bounds uncompressed sizes to guard against path
/// traversal and zip bombs.
class ZipReader {
  ZipReader(
    this._bytes, {
    this.maxEntryBytes = maxZipEntryBytes,
    this.maxTotalBytes = maxZipTotalBytes,
  }) : _data = ByteData.sublistView(_bytes) {
    _parseCentralDirectory();
  }

  static const int _eocdSignature = 0x06054b50;
  static const int _cdSignature = 0x02014b50;
  static const int _localSignature = 0x04034b50;

  final Uint8List _bytes;
  final ByteData _data;
  final int maxEntryBytes;
  final int maxTotalBytes;
  final Map<String, ZipEntry> _entries = {};
  int _totalReadBytes = 0;

  /// Every entry path in the archive, in archive order.
  Iterable<String> get names => _entries.keys;

  /// Whether the archive contains an entry named [name].
  bool contains(String name) => _entries.containsKey(name);

  /// Entry metadata for [name], or null if missing.
  ZipEntry? entry(String name) => _entries[name];

  /// Inflates and returns the bytes of [name], or null if not present.
  Uint8List? readEntry(String name) {
    final item = _entries[name];
    if (item == null) return null;
    if (item.uncompressedSize > maxEntryBytes) {
      throw const FormatException('Backup archive entry is too large');
    }
    final offset = item.localHeaderOffset;
    if (offset < 0 || offset + 30 > _bytes.length) {
      throw const FormatException('Corrupt ZIP archive');
    }
    if (_u32(offset) != _localSignature) {
      throw const FormatException('Corrupt ZIP archive');
    }
    final localNameLen = _u16(offset + 26);
    final localExtraLen = _u16(offset + 28);
    final dataStart = offset + 30 + localNameLen + localExtraLen;
    final dataEnd = dataStart + item.compressedSize;
    if (dataStart < 0 || dataEnd > _bytes.length || dataEnd < dataStart) {
      throw const FormatException('Corrupt ZIP archive');
    }
    final raw = Uint8List.sublistView(_bytes, dataStart, dataEnd);
    final Uint8List result;
    switch (item.method) {
      case 0:
        if (raw.length > maxEntryBytes) {
          throw const FormatException('Backup archive entry is too large');
        }
        result = Uint8List.fromList(raw);
      case 8:
        try {
          result = decodeBounded(ZLibDecoder(raw: true), raw, maxEntryBytes);
        } on DecodedTooLarge {
          throw const FormatException('Backup archive entry is too large');
        } on FormatException {
          rethrow;
        } on Object {
          throw const FormatException('Could not decompress backup archive');
        }
      default:
        throw const FormatException('Unsupported ZIP compression method');
    }
    if (_totalReadBytes + result.length > maxTotalBytes) {
      throw const FormatException('Backup archive is too large');
    }
    _totalReadBytes += result.length;
    return result;
  }

  void _parseCentralDirectory() {
    if (_bytes.length < 22) {
      throw const FormatException('Not a ZIP archive');
    }
    final minStart = _bytes.length > 22 + 65535
        ? _bytes.length - 22 - 65535
        : 0;
    var eocd = -1;
    for (var i = _bytes.length - 22; i >= minStart; i--) {
      if (_u32(i) == _eocdSignature && i + 22 + _u16(i + 20) == _bytes.length) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) {
      throw const FormatException('Not a ZIP archive');
    }
    final entryCount = _u16(eocd + 10);
    final cdSize = _u32(eocd + 12);
    final cdOffset = _u32(eocd + 16);
    if (entryCount > maxZipEntries) {
      throw const FormatException('Backup archive has too many entries');
    }
    if (cdOffset + cdSize > eocd) {
      throw const FormatException('Corrupt ZIP archive');
    }
    var pos = cdOffset;
    final cdEnd = cdOffset + cdSize;
    for (var i = 0; i < entryCount; i++) {
      if (pos + 46 > cdEnd || _u32(pos) != _cdSignature) {
        throw const FormatException('Corrupt ZIP archive');
      }
      final method = _u16(pos + 10);
      final compressedSize = _u32(pos + 20);
      final uncompressedSize = _u32(pos + 24);
      final nameLen = _u16(pos + 28);
      final extraLen = _u16(pos + 30);
      final commentLen = _u16(pos + 32);
      final localHeaderOffset = _u32(pos + 42);
      final nameEnd = pos + 46 + nameLen;
      final nextPos = nameEnd + extraLen + commentLen;
      if (nextPos > cdEnd) {
        throw const FormatException('Corrupt ZIP archive');
      }
      final name = utf8.decode(
        Uint8List.sublistView(_bytes, pos + 46, nameEnd),
        allowMalformed: true,
      );
      if (!_isSafeEntryName(name)) {
        throw const FormatException('Invalid path inside backup archive');
      }
      if (!name.endsWith('/')) {
        _entries[name] = ZipEntry(
          name: name,
          method: method,
          compressedSize: compressedSize,
          uncompressedSize: uncompressedSize,
          localHeaderOffset: localHeaderOffset,
        );
      }
      pos = nextPos;
    }
  }

  static bool _isSafeEntryName(String name) => isSafeZipEntryName(name);

  int _u16(int offset) => _data.getUint16(offset, Endian.little);
  int _u32(int offset) => _data.getUint32(offset, Endian.little);
}

/// Whether [name] is a safe relative path for a ZIP entry: not absolute, no
/// backslashes or NUL bytes, and no `..` segment.
bool isSafeZipEntryName(String name) {
  if (name.isEmpty ||
      name.startsWith('/') ||
      name.contains('\\') ||
      name.contains('\x00') ||
      RegExp(r'^[A-Za-z]:').hasMatch(name)) {
    return false;
  }
  for (final segment in name.split('/')) {
    if (segment == '..') return false;
  }
  return true;
}
