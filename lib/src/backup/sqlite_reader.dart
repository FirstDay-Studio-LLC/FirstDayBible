// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

/// Schema metadata for one table discovered from `sqlite_master`.
class SqliteTableSchema {
  const SqliteTableSchema({
    required this.name,
    required this.rootPage,
    required this.columns,
    this.rowIdColumnIndex,
  });

  final String name;
  final int rootPage;
  final List<String> columns;
  final int? rowIdColumnIndex;
}

/// Pure-Dart read-only SQLite 3 database file reader.
///
/// Implements the public-domain SQLite 3 file format (B-tree interior/leaf
/// table pages, overflow page chains, varints, record payloads and
/// `sqlite_master` DDL column parsing) so backup databases can be inspected
/// without native SQLite bindings.
class SqliteReader {
  SqliteReader(this._bytes) : _data = ByteData.sublistView(_bytes) {
    _parseHeader();
    _loadSchema();
  }

  static const String _magic = 'SQLite format 3\x00';

  final Uint8List _bytes;
  final ByteData _data;
  late final int _pageSize;
  late final int _usableSize;
  late final int _textEncoding;
  late final int _pageCount;
  late final int userVersion;

  final Map<String, SqliteTableSchema> _tables = {};

  /// Names of every table in this database.
  Iterable<String> get tableNames => _tables.keys;

  /// Whether a table named [name] exists in `sqlite_master`.
  bool hasTable(String name) => _tables.containsKey(name);

  /// Parsed column names for [name], or null if the table doesn't exist.
  List<String>? tableColumns(String name) => _tables[name]?.columns;

  /// Reads every row of [tableName] as column-name maps. Returns an empty list
  /// if the table does not exist.
  List<Map<String, Object?>> readTable(String tableName) {
    final schema = _tables[tableName];
    if (schema == null || schema.rootPage <= 0) return const [];
    final rows = <Map<String, Object?>>[];
    final visited = <int>{};
    _walkTablePage(schema.rootPage, visited, (rowId, values) {
      final map = <String, Object?>{};
      for (var i = 0; i < schema.columns.length; i++) {
        Object? value = i < values.length ? values[i] : null;
        if (value == null && schema.rowIdColumnIndex == i) {
          value = rowId;
        }
        map[schema.columns[i]] = value;
      }
      rows.add(map);
    });
    return rows;
  }

  void _parseHeader() {
    if (_bytes.length < 100) {
      throw const FormatException('Not a SQLite 3 database');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (_bytes[i] != _magic.codeUnitAt(i)) {
        throw const FormatException('Not a SQLite 3 database');
      }
    }
    final rawPageSize = _data.getUint16(16, Endian.big);
    final pageSize = rawPageSize == 1 ? 65536 : rawPageSize;
    if (pageSize < 512 ||
        pageSize > 65536 ||
        (pageSize & (pageSize - 1)) != 0) {
      throw const FormatException('Invalid SQLite page size');
    }
    final reserved = _bytes[20];
    if (reserved >= pageSize - 35) {
      throw const FormatException('Invalid SQLite reserved page size');
    }
    _pageSize = pageSize;
    _usableSize = pageSize - reserved;
    _textEncoding = _data.getUint32(56, Endian.big);
    userVersion = _data.getUint32(60, Endian.big);
    _pageCount = _bytes.length ~/ _pageSize;
    if (_pageCount < 1) {
      throw const FormatException('Truncated SQLite database');
    }
  }

  void _loadSchema() {
    final visited = <int>{};
    _walkTablePage(1, visited, (_, values) {
      if (values.length < 5) return;
      final type = values[0];
      final name = values[1];
      final rootPage = values[3];
      final sql = values[4];
      if (type != 'table' ||
          name is! String ||
          rootPage is! int ||
          sql is! String) {
        return;
      }
      final parsed = parseCreateTableColumns(sql);
      _tables[name] = SqliteTableSchema(
        name: name,
        rootPage: rootPage,
        columns: parsed.columns,
        rowIdColumnIndex: parsed.rowIdColumnIndex,
      );
    });
  }

  void _walkTablePage(
    int pageNumber,
    Set<int> visited,
    void Function(int rowId, List<Object?> values) onRow,
  ) {
    if (pageNumber < 1 || pageNumber > _pageCount) {
      throw const FormatException('SQLite page number out of bounds');
    }
    if (!visited.add(pageNumber)) {
      throw const FormatException('Cycle detected in SQLite B-tree');
    }
    final pageStart = (pageNumber - 1) * _pageSize;
    final headerStart = pageNumber == 1 ? pageStart + 100 : pageStart;
    final pageType = _bytes[headerStart];
    final cellCount = _data.getUint16(headerStart + 3, Endian.big);

    if (pageType == 0x05) {
      // Interior table B-tree page.
      final rightMostChild = _data.getUint32(headerStart + 8, Endian.big);
      final ptrStart = headerStart + 12;
      for (var i = 0; i < cellCount; i++) {
        final cellOffset =
            pageStart + _data.getUint16(ptrStart + i * 2, Endian.big);
        final leftChild = _data.getUint32(cellOffset, Endian.big);
        _walkTablePage(leftChild, visited, onRow);
      }
      _walkTablePage(rightMostChild, visited, onRow);
      return;
    }

    if (pageType != 0x0d) {
      // Not a table leaf page (e.g. empty or index page); skip cleanly.
      return;
    }

    // Leaf table B-tree page.
    final ptrStart = headerStart + 8;
    for (var i = 0; i < cellCount; i++) {
      final cellOffset =
          pageStart + _data.getUint16(ptrStart + i * 2, Endian.big);
      var cursor = cellOffset;
      final payloadInfo = _readVarint(_bytes, cursor);
      final payloadSize = payloadInfo.value;
      cursor = payloadInfo.next;
      final rowIdInfo = _readVarint(_bytes, cursor);
      final rowId = rowIdInfo.value;
      cursor = rowIdInfo.next;

      final payload = _readPayload(cursor, payloadSize);
      onRow(rowId, _decodeRecord(payload));
    }
  }

  Uint8List _readPayload(int startOffset, int payloadSize) {
    if (payloadSize < 0) {
      throw const FormatException('Invalid SQLite payload size');
    }
    final x = _usableSize - 35;
    if (payloadSize <= x) {
      final end = startOffset + payloadSize;
      if (end > _bytes.length) {
        throw const FormatException('Truncated SQLite cell payload');
      }
      return Uint8List.sublistView(_bytes, startOffset, end);
    }

    final m = ((_usableSize - 12) * 32 ~/ 255) - 23;
    final k = m + ((payloadSize - m) % (_usableSize - 4));
    final localSize = k <= x ? k : m;
    if (startOffset + localSize + 4 > _bytes.length) {
      throw const FormatException('Truncated SQLite overflow pointer');
    }
    final out = Uint8List(payloadSize);
    out.setRange(0, localSize, _bytes, startOffset);
    var written = localSize;
    var overflowPage = _data.getUint32(startOffset + localSize, Endian.big);
    final seenOverflow = <int>{};
    final chunkMax = _usableSize - 4;
    while (written < payloadSize && overflowPage != 0) {
      if (overflowPage < 1 ||
          overflowPage > _pageCount ||
          !seenOverflow.add(overflowPage)) {
        throw const FormatException('Corrupt SQLite overflow page chain');
      }
      final pageStart = (overflowPage - 1) * _pageSize;
      final nextPage = _data.getUint32(pageStart, Endian.big);
      final remaining = payloadSize - written;
      final toCopy = remaining < chunkMax ? remaining : chunkMax;
      out.setRange(written, written + toCopy, _bytes, pageStart + 4);
      written += toCopy;
      overflowPage = nextPage;
    }
    if (written != payloadSize) {
      throw const FormatException('Incomplete SQLite overflow payload');
    }
    return out;
  }

  List<Object?> _decodeRecord(Uint8List payload) {
    if (payload.isEmpty) return const [];
    final headerInfo = _readVarint(payload, 0);
    final headerEnd = headerInfo.value;
    if (headerEnd < 1 || headerEnd > payload.length) {
      throw const FormatException('Corrupt SQLite record header');
    }
    final serialTypes = <int>[];
    var hPos = headerInfo.next;
    while (hPos < headerEnd) {
      final st = _readVarint(payload, hPos);
      serialTypes.add(st.value);
      hPos = st.next;
    }

    final view = ByteData.sublistView(payload);
    final values = <Object?>[];
    var bPos = headerEnd;
    void requireBytes(int count) {
      if (bPos + count > payload.length) {
        throw const FormatException('Truncated SQLite record');
      }
    }

    for (final st in serialTypes) {
      switch (st) {
        case 0:
          values.add(null);
        case 1:
          requireBytes(1);
          values.add(_readSignedInt(payload, bPos, 1));
          bPos += 1;
        case 2:
          requireBytes(2);
          values.add(_readSignedInt(payload, bPos, 2));
          bPos += 2;
        case 3:
          requireBytes(3);
          values.add(_readSignedInt(payload, bPos, 3));
          bPos += 3;
        case 4:
          requireBytes(4);
          values.add(_readSignedInt(payload, bPos, 4));
          bPos += 4;
        case 5:
          requireBytes(6);
          values.add(_readSignedInt(payload, bPos, 6));
          bPos += 6;
        case 6:
          requireBytes(8);
          values.add(view.getInt64(bPos, Endian.big));
          bPos += 8;
        case 7:
          requireBytes(8);
          values.add(view.getFloat64(bPos, Endian.big));
          bPos += 8;
        case 8:
          values.add(0);
        case 9:
          values.add(1);
        case 10:
        case 11:
          values.add(null);
        default:
          if (st >= 12 && st.isEven) {
            final len = (st - 12) ~/ 2;
            requireBytes(len);
            values.add(Uint8List.fromList(payload.sublist(bPos, bPos + len)));
            bPos += len;
          } else if (st >= 13 && st.isOdd) {
            final len = (st - 13) ~/ 2;
            requireBytes(len);
            final slice = Uint8List.sublistView(payload, bPos, bPos + len);
            values.add(_decodeText(slice));
            bPos += len;
          } else {
            throw const FormatException('Unsupported SQLite serial type');
          }
      }
    }
    return values;
  }

  String _decodeText(Uint8List slice) {
    if (_textEncoding == 2 || _textEncoding == 3) {
      final endian = _textEncoding == 2 ? Endian.little : Endian.big;
      final view = ByteData.sublistView(slice);
      final units = <int>[];
      for (var i = 0; i + 1 < slice.length; i += 2) {
        units.add(view.getUint16(i, endian));
      }
      return String.fromCharCodes(units);
    }
    return utf8.decode(slice, allowMalformed: true);
  }

  static int _readSignedInt(Uint8List bytes, int offset, int length) {
    var value = bytes[offset];
    if ((value & 0x80) != 0) value -= 256;
    for (var i = 1; i < length; i++) {
      value = (value << 8) | bytes[offset + i];
    }
    return value;
  }

  static ({int value, int next}) _readVarint(Uint8List bytes, int offset) {
    var value = 0;
    var pos = offset;
    for (var i = 0; i < 8; i++) {
      if (pos >= bytes.length) {
        throw const FormatException('Truncated SQLite varint');
      }
      final b = bytes[pos++];
      value = (value << 7) | (b & 0x7f);
      if ((b & 0x80) == 0) return (value: value, next: pos);
    }
    if (pos >= bytes.length) {
      throw const FormatException('Truncated SQLite varint');
    }
    value = (value << 8) | bytes[pos++];
    return (value: value, next: pos);
  }
}

/// Extracts ordered column names (and any `INTEGER PRIMARY KEY` rowid alias)
/// from a SQLite `CREATE TABLE` DDL statement.
({List<String> columns, int? rowIdColumnIndex}) parseCreateTableColumns(
  String sql,
) {
  final open = sql.indexOf('(');
  final close = sql.lastIndexOf(')');
  if (open < 0 || close <= open) {
    return (columns: const [], rowIdColumnIndex: null);
  }
  final body = sql.substring(open + 1, close);
  final parts = _splitTopLevelComma(body);
  final columns = <String>[];
  int? rowIdIndex;
  for (final raw in parts) {
    final part = raw.trim();
    if (part.isEmpty) continue;
    final parsed = _extractLeadingIdentifier(part);
    if (parsed == null) continue;
    if (!parsed.quoted &&
        _tableConstraintKeywords.contains(parsed.name.toUpperCase())) {
      continue;
    }
    final rest = part.substring(parsed.endIndex).toUpperCase();
    final idx = columns.length;
    columns.add(parsed.name);
    if (rowIdIndex == null &&
        RegExp(r'\bINTEGER\b').hasMatch(rest) &&
        RegExp(r'\bPRIMARY\s+KEY\b').hasMatch(rest)) {
      rowIdIndex = idx;
    }
  }
  return (columns: columns, rowIdColumnIndex: rowIdIndex);
}

const Set<String> _tableConstraintKeywords = {
  'PRIMARY',
  'FOREIGN',
  'UNIQUE',
  'CHECK',
  'CONSTRAINT',
};

List<String> _splitTopLevelComma(String text) {
  final result = <String>[];
  var depth = 0;
  String? quote;
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quote != null) {
      if (ch == quote || (quote == '[' && ch == ']')) {
        quote = null;
      }
      continue;
    }
    if (ch == "'" || ch == '"' || ch == '`' || ch == '[') {
      quote = ch;
    } else if (ch == '(') {
      depth++;
    } else if (ch == ')') {
      if (depth > 0) depth--;
    } else if (ch == ',' && depth == 0) {
      result.add(text.substring(start, i));
      start = i + 1;
    }
  }
  result.add(text.substring(start));
  return result;
}

({String name, bool quoted, int endIndex})? _extractLeadingIdentifier(
  String text,
) {
  if (text.isEmpty) return null;
  final first = text[0];
  if (first == '`' || first == '"' || first == '[') {
    final closing = first == '[' ? ']' : first;
    final end = text.indexOf(closing, 1);
    if (end < 0) return null;
    return (name: text.substring(1, end), quoted: true, endIndex: end + 1);
  }
  final m = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*').firstMatch(text);
  if (m == null) return null;
  return (name: m[0]!, quoted: false, endIndex: m.end);
}
