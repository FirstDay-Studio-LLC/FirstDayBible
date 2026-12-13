// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'zip_reader.dart' show isSafeZipEntryName;

/// Largest archive file [ZipFileReader] opens: big enough for AndBible module
/// backups of 250 MB and more, while still refusing absurd files.
const int maxZipFileBytes = 512 * 1024 * 1024;

/// Largest uncompressed size of one entry [ZipFileReader] extracts.
const int maxZipFileEntryBytes = 512 * 1024 * 1024;

/// Largest number of entries in one archive read from disk.
const int maxZipFileEntries = 20000;

/// Largest central directory read into memory.
const int _maxCentralDirectoryBytes = 16 * 1024 * 1024;

const int _chunkBytes = 64 * 1024;

/// Metadata for one file inside a ZIP archive on disk.
class ZipFileEntry {
  const ZipFileEntry({
    required this.name,
    required this.method,
    required this.crc32,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
  });

  final String name;
  final int method;
  final int crc32;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
}

/// Reads a PKZIP archive straight from a file, so archives of hundreds of
/// megabytes never have to fit in memory. Entries are inflated in 64 KB
/// chunks, checked against their declared size and CRC-32, and written to
/// disk as they are read.
///
/// Supports STORED (0) and DEFLATE (8) entries. Refuses ZIP64, encrypted
/// entries, duplicate names and unsafe paths (absolute paths, `..`,
/// backslashes, drive letters). All methods are synchronous: run them inside
/// an isolate (`Isolate.run`) to keep the interface responsive.
class ZipFileReader {
  ZipFileReader._(this._file, this.length, this._entries, this._dataLimit);

  /// Opens and indexes [path]. Throws [FormatException] for files that are not
  /// ZIP archives or break the limits above.
  factory ZipFileReader.open(
    String path, {
    int maxBytes = maxZipFileBytes,
    int maxEntries = maxZipFileEntries,
  }) {
    final file = File(path).openSync();
    try {
      final length = file.lengthSync();
      if (length > maxBytes) {
        throw const FormatException('Archive is too large');
      }
      if (length < 22) throw const FormatException('Not a ZIP archive');
      final tailLength = length < 65557 ? length : 65557;
      final tailStart = length - tailLength;
      final tail = _readAt(file, tailStart, tailLength);
      final tailData = ByteData.sublistView(tail);
      var eocd = -1;
      for (var i = tail.length - 22; i >= 0; i--) {
        if (tailData.getUint32(i, Endian.little) == 0x06054b50) {
          eocd = i;
          break;
        }
      }
      if (eocd < 0) throw const FormatException('Not a ZIP archive');
      final entryCount = tailData.getUint16(eocd + 10, Endian.little);
      final cdSize = tailData.getUint32(eocd + 12, Endian.little);
      final cdOffset = tailData.getUint32(eocd + 16, Endian.little);
      if (entryCount == 0xFFFF ||
          cdSize == 0xFFFFFFFF ||
          cdOffset == 0xFFFFFFFF) {
        throw const FormatException('ZIP64 archives are not supported');
      }
      if (entryCount > maxEntries) {
        throw const FormatException('Archive has too many entries');
      }
      final eocdAbsolute = tailStart + eocd;
      if (cdSize > _maxCentralDirectoryBytes ||
          cdOffset + cdSize > eocdAbsolute) {
        throw const FormatException('Corrupt ZIP archive');
      }
      final cd = _readAt(file, cdOffset, cdSize);
      final entries = _parseCentralDirectory(cd, entryCount, cdOffset);
      return ZipFileReader._(file, length, entries, cdOffset);
    } on Object {
      file.closeSync();
      rethrow;
    }
  }

  final RandomAccessFile _file;

  /// Size of the archive file in bytes.
  final int length;
  final Map<String, ZipFileEntry> _entries;
  final int _dataLimit;

  /// Every file entry path in the archive (folders left out), in order.
  Iterable<String> get names => _entries.keys;

  /// Entry metadata for [name], or null if missing.
  ZipFileEntry? entry(String name) => _entries[name];

  /// Closes the underlying file.
  void close() => _file.closeSync();

  /// Reads a small entry (a manifest or `.conf`) into memory, or null when
  /// [name] is missing. Throws [FormatException] if it is bigger than
  /// [maxBytes] or damaged.
  Uint8List? readSmall(String name, {int maxBytes = 1024 * 1024}) {
    final item = _entries[name];
    if (item == null) return null;
    if (item.uncompressedSize > maxBytes) {
      throw const FormatException('Archive entry is too large');
    }
    final out = BytesBuilder(copy: false);
    _inflate(item, maxBytes, out.add);
    return out.takeBytes();
  }

  /// Streams entry [name] into a new file at [destinationPath], creating its
  /// folder. Returns the number of bytes written. Deletes the partial file and
  /// throws [FormatException] when the entry is missing, larger than
  /// [maxBytes], or fails its size or CRC-32 check.
  int extractTo(
    String name,
    String destinationPath, {
    int maxBytes = maxZipFileEntryBytes,
  }) {
    final item = _entries[name];
    if (item == null) throw FormatException('Archive entry missing: $name');
    final target = File(destinationPath);
    target.parent.createSync(recursive: true);
    final out = target.openSync(mode: FileMode.writeOnly);
    var ok = false;
    try {
      final written = _inflate(item, maxBytes, out.writeFromSync);
      out.flushSync();
      ok = true;
      return written;
    } finally {
      out.closeSync();
      if (!ok && target.existsSync()) target.deleteSync();
    }
  }

  int _inflate(ZipFileEntry item, int maxBytes, void Function(List<int>) emit) {
    if (item.uncompressedSize > maxBytes) {
      throw const FormatException('Archive entry is too large');
    }
    final header = _readAt(_file, item.localHeaderOffset, 30);
    final h = ByteData.sublistView(header);
    if (h.getUint32(0, Endian.little) != 0x04034b50) {
      throw const FormatException('Corrupt ZIP archive');
    }
    final dataStart =
        item.localHeaderOffset +
        30 +
        h.getUint16(26, Endian.little) +
        h.getUint16(28, Endian.little);
    if (dataStart + item.compressedSize > _dataLimit) {
      throw const FormatException('Corrupt ZIP archive');
    }

    var crc = 0xFFFFFFFF;
    var count = 0;
    void take(List<int> chunk) {
      count += chunk.length;
      if (count > item.uncompressedSize || count > maxBytes) {
        throw const FormatException('Archive entry is larger than declared');
      }
      crc = _crc32Update(crc, chunk);
      emit(chunk);
    }

    final ByteConversionSink? inflater = switch (item.method) {
      0 => null,
      8 => ZLibDecoder(raw: true).startChunkedConversion(_CallbackSink(take)),
      _ => throw const FormatException('Unsupported ZIP compression method'),
    };
    _file.setPositionSync(dataStart);
    var remaining = item.compressedSize;
    while (remaining > 0) {
      final want = remaining < _chunkBytes ? remaining : _chunkBytes;
      final chunk = _file.readSync(want);
      if (chunk.length != want) {
        throw const FormatException('Corrupt ZIP archive');
      }
      remaining -= want;
      if (inflater == null) {
        take(chunk);
      } else {
        inflater.add(chunk);
      }
    }
    inflater?.close();
    if (count != item.uncompressedSize) {
      throw const FormatException('Archive entry size does not match');
    }
    if ((crc ^ 0xFFFFFFFF) != item.crc32) {
      throw const FormatException('Archive entry is damaged (CRC mismatch)');
    }
    return count;
  }

  static Map<String, ZipFileEntry> _parseCentralDirectory(
    Uint8List cd,
    int entryCount,
    int cdOffset,
  ) {
    final data = ByteData.sublistView(cd);
    final entries = <String, ZipFileEntry>{};
    var pos = 0;
    for (var i = 0; i < entryCount; i++) {
      if (pos + 46 > cd.length ||
          data.getUint32(pos, Endian.little) != 0x02014b50) {
        throw const FormatException('Corrupt ZIP archive');
      }
      final flags = data.getUint16(pos + 8, Endian.little);
      final method = data.getUint16(pos + 10, Endian.little);
      final crc = data.getUint32(pos + 16, Endian.little);
      final compressed = data.getUint32(pos + 20, Endian.little);
      final uncompressed = data.getUint32(pos + 24, Endian.little);
      final nameLen = data.getUint16(pos + 28, Endian.little);
      final extraLen = data.getUint16(pos + 30, Endian.little);
      final commentLen = data.getUint16(pos + 32, Endian.little);
      final localOffset = data.getUint32(pos + 42, Endian.little);
      final next = pos + 46 + nameLen + extraLen + commentLen;
      if (next > cd.length) throw const FormatException('Corrupt ZIP archive');
      if (compressed == 0xFFFFFFFF ||
          uncompressed == 0xFFFFFFFF ||
          localOffset == 0xFFFFFFFF) {
        throw const FormatException('ZIP64 archives are not supported');
      }
      if (flags & 0x1 != 0) {
        throw const FormatException('Encrypted ZIP entries are not supported');
      }
      final name = utf8.decode(
        cd.sublist(pos + 46, pos + 46 + nameLen),
        allowMalformed: false,
      );
      pos = next;
      if (!isSafeZipEntryName(name)) {
        throw FormatException('Unsafe path in archive: $name');
      }
      if (name.endsWith('/')) continue;
      if (localOffset + 30 > cdOffset) {
        throw const FormatException('Corrupt ZIP archive');
      }
      if (entries.containsKey(name)) {
        throw FormatException('Duplicate entry in archive: $name');
      }
      entries[name] = ZipFileEntry(
        name: name,
        method: method,
        crc32: crc,
        compressedSize: compressed,
        uncompressedSize: uncompressed,
        localHeaderOffset: localOffset,
      );
    }
    return entries;
  }

  static Uint8List _readAt(RandomAccessFile file, int offset, int length) {
    file.setPositionSync(offset);
    final bytes = file.readSync(length);
    if (bytes.length != length) {
      throw const FormatException('Corrupt ZIP archive');
    }
    return bytes;
  }
}

class _CallbackSink implements Sink<List<int>> {
  _CallbackSink(this._onData);

  final void Function(List<int>) _onData;

  @override
  void add(List<int> data) => _onData(data);

  @override
  void close() {}
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
}, growable: false);

int _crc32Update(int crc, List<int> bytes) {
  var c = crc;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >>> 8);
  }
  return c;
}

/// CRC-32 (IEEE) of [bytes], as stored in ZIP headers. Pass the CRC of the
/// bytes before them as [seed] to continue a running CRC.
int zipCrc32(List<int> bytes, {int seed = 0}) =>
    _crc32Update(seed ^ 0xFFFFFFFF, bytes) ^ 0xFFFFFFFF;
