// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

/// Maximum decompressed tar stream accepted by [TarReader].
const int maxTarBytes = 16 * 1024 * 1024;

/// Maximum entry count allowed inside a single tar archive.
const int maxTarEntries = 4096;

/// Thrown by [decodeBounded] when there is more data than allowed.
class DecodedTooLarge extends FormatException {
  const DecodedTooLarge() : super('Compressed data is too large');
}

/// Decompresses [bytes], stopping with [DecodedTooLarge] as soon as more
/// than [maxBytes] have come out, so damaged or hostile data can't use up the
/// phone's memory first.
Uint8List decodeBounded(
  Converter<List<int>, List<int>> decoder,
  Uint8List bytes,
  int maxBytes,
) {
  final sink = _BoundedSink(maxBytes);
  decoder.startChunkedConversion(sink)
    ..add(bytes)
    ..close();
  return sink.out.takeBytes();
}

class _BoundedSink implements Sink<List<int>> {
  _BoundedSink(this.maxBytes);

  final int maxBytes;
  final BytesBuilder out = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    if (out.length + data.length > maxBytes) throw const DecodedTooLarge();
    out.add(data);
  }

  @override
  void close() {}
}

/// One extracted regular file entry from a tar archive.
class TarEntry {
  const TarEntry({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Clean-room POSIX ustar tar / `.tar.gz` reader for reading `mods.d.tar.gz`
/// module catalogues without extra dependencies.
class TarReader {
  TarReader._(this.entries);

  /// Regular files indexed by normalized relative path.
  final Map<String, Uint8List> entries;

  /// Gunzips [gzipBytes] (enforcing [maxBytes]) and parses the tar stream.
  static TarReader parseGzip(
    Uint8List gzipBytes, {
    int maxBytes = maxTarBytes,
  }) {
    final Uint8List decoded;
    try {
      decoded = decodeBounded(gzip.decoder, gzipBytes, maxBytes);
    } on DecodedTooLarge {
      throw const FormatException('SWORD catalogue archive is too large');
    } on Object {
      throw const FormatException('Corrupt .tar.gz archive');
    }
    return parseTar(decoded, maxBytes: maxBytes);
  }

  /// Parses an uncompressed tar byte buffer.
  static TarReader parseTar(Uint8List bytes, {int maxBytes = maxTarBytes}) {
    if (bytes.length > maxBytes) {
      throw const FormatException('Tar archive is too large');
    }
    final entries = <String, Uint8List>{};
    var offset = 0;
    String? pendingLongName;

    while (offset + 512 <= bytes.length) {
      if (_isZeroBlock(bytes, offset)) break;

      final rawName = _readCString(bytes, offset, 100);
      final prefix = _readCString(bytes, offset + 345, 155);
      final size = _parseOctal(bytes, offset + 124, 12);
      final typeFlag = bytes[offset + 156];
      offset += 512;

      if (size < 0 || offset + size > bytes.length) {
        throw const FormatException('Corrupt tar entry size');
      }

      final payload = Uint8List.sublistView(bytes, offset, offset + size);
      final padded = ((size + 511) ~/ 512) * 512;
      if (offset + padded > bytes.length) {
        throw const FormatException('Truncated tar archive');
      }
      offset += padded;

      // GNU tar long-name extension ('L').
      if (typeFlag == 0x4C) {
        pendingLongName = _trimTrailingZeros(
          utf8.decode(payload, allowMalformed: true),
        );
        continue;
      }

      final combined =
          pendingLongName ?? (prefix.isEmpty ? rawName : '$prefix/$rawName');
      pendingLongName = null;

      // Skip directories (0x35), Pax headers ('x'/'g'), and non-file types.
      if (typeFlag != 0 && typeFlag != 0x30) continue;

      final normalized = _normalizePath(combined);
      if (normalized == null) continue;
      if (entries.length >= maxTarEntries) {
        throw const FormatException('Too many files in tar archive');
      }
      entries[normalized] = Uint8List.fromList(payload);
    }

    return TarReader._(Map<String, Uint8List>.unmodifiable(entries));
  }

  static bool _isZeroBlock(Uint8List bytes, int offset) {
    for (var i = 0; i < 512; i++) {
      if (bytes[offset + i] != 0) return false;
    }
    return true;
  }

  static String _readCString(Uint8List bytes, int start, int length) {
    var end = start;
    final limit = start + length;
    while (end < limit && bytes[end] != 0) {
      end++;
    }
    return utf8.decode(
      Uint8List.sublistView(bytes, start, end),
      allowMalformed: true,
    );
  }

  static int _parseOctal(Uint8List bytes, int start, int length) {
    final text = _readCString(bytes, start, length).trim();
    if (text.isEmpty) return 0;
    final parsed = int.tryParse(text, radix: 8);
    if (parsed == null || parsed < 0) return -1;
    return parsed;
  }

  static String _trimTrailingZeros(String s) {
    var end = s.length;
    while (end > 0 && s.codeUnitAt(end - 1) == 0) {
      end--;
    }
    return s.substring(0, end);
  }

  static String? _normalizePath(String raw) {
    var clean = raw.replaceAll('\\', '/').trim();
    while (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    if (clean.isEmpty || clean.startsWith('/')) return null;
    final parts = clean.split('/');
    for (final p in parts) {
      if (p.isEmpty || p == '.' || p == '..') return null;
    }
    return parts.join('/');
  }
}
