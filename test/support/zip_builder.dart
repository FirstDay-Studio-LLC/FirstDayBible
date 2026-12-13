// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/zip_file_reader.dart' show zipCrc32;

/// Writes a STORED (uncompressed) ZIP archive entry by entry, straight to a
/// file, so tests can build archives of hundreds of megabytes without
/// holding them in memory. Names are written exactly as given, so tests can
/// also build hostile archives.
class StoredZipWriter {
  StoredZipWriter(String path)
    : _out = File(path).openSync(mode: FileMode.write);

  final RandomAccessFile _out;
  final List<({String name, int crc, int size, int offset, int flags})>
  _entries = [];

  /// Adds an entry holding [bytes].
  void add(String name, List<int> bytes, {int flags = 0}) =>
      addChunks(name, [bytes], flags: flags);

  /// Adds an entry made of [chunks], written one after another.
  void addChunks(String name, Iterable<List<int>> chunks, {int flags = 0}) {
    final nameBytes = utf8.encode(name);
    final offset = _out.positionSync();
    _out.writeFromSync(_localHeader(nameBytes, 0, 0, flags));
    var crc = 0;
    var size = 0;
    for (final chunk in chunks) {
      crc = zipCrc32(chunk, seed: crc);
      size += chunk.length;
      _out.writeFromSync(chunk);
    }
    final end = _out.positionSync();
    _out.setPositionSync(offset);
    _out.writeFromSync(_localHeader(nameBytes, crc, size, flags));
    _out.setPositionSync(end);
    _entries.add((
      name: name,
      crc: crc,
      size: size,
      offset: offset,
      flags: flags,
    ));
  }

  /// Writes the central directory and closes the file.
  void close() {
    final cdStart = _out.positionSync();
    for (final e in _entries) {
      final name = utf8.encode(e.name);
      final h = ByteData(46)
        ..setUint32(0, 0x02014b50, Endian.little)
        ..setUint16(4, 20, Endian.little)
        ..setUint16(6, 20, Endian.little)
        ..setUint16(8, e.flags, Endian.little)
        ..setUint32(16, e.crc, Endian.little)
        ..setUint32(20, e.size, Endian.little)
        ..setUint32(24, e.size, Endian.little)
        ..setUint16(28, name.length, Endian.little)
        ..setUint32(42, e.offset, Endian.little);
      _out
        ..writeFromSync(h.buffer.asUint8List())
        ..writeFromSync(name);
    }
    final cdSize = _out.positionSync() - cdStart;
    final eocd = ByteData(22)
      ..setUint32(0, 0x06054b50, Endian.little)
      ..setUint16(8, _entries.length, Endian.little)
      ..setUint16(10, _entries.length, Endian.little)
      ..setUint32(12, cdSize, Endian.little)
      ..setUint32(16, cdStart, Endian.little);
    _out
      ..writeFromSync(eocd.buffer.asUint8List())
      ..closeSync();
  }

  static Uint8List _localHeader(List<int> name, int crc, int size, int flags) {
    final h = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, flags, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, size, Endian.little)
      ..setUint32(22, size, Endian.little)
      ..setUint16(26, name.length, Endian.little);
    return Uint8List.fromList([...h.buffer.asUint8List(), ...name]);
  }
}
