// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';

/// Describes a made-up module: a Bible, or with [commentary] a commentary.
SwordConf fakeConf(
  String id, {
  bool commentary = false,
  String? versification,
}) => SwordConf(
  id: id,
  sourceRepo: 'Test',
  fields: {
    'moddrv': commentary ? 'RawCom' : 'RawText',
    'datapath': './modules/x/${id.toLowerCase()}/',
    'description': 'Made-up $id',
    'distributionlicense': 'CC0',
    'sourcetype': 'OSIS',
    'lang': 'en',
    'versification': ?versification,
  },
);

/// The files of a module that has [verses], by code such as `JHN.3.16`.
/// [extra] says how many verses its numbering has before one that the KJV's
/// doesn't.
Map<String, Uint8List> fakeModuleFiles(
  Map<String, String> verses, {
  int Function(VerseRef ref)? extra,
}) {
  final matthew = verseRefToKjvOrdinal(VerseRef(bookByCode('MAT')!, 1, 1))! - 4;
  final files = <String, Uint8List>{};
  for (final testament in ['ot', 'nt']) {
    final slots = <int, List<int>>{};
    for (final MapEntry(:key, :value) in verses.entries) {
      final [code, chapter, verse] = key.split('.');
      final ref = VerseRef(
        bookByCode(code)!,
        int.parse(chapter),
        int.parse(verse),
      );
      final isNew = ref.book.testament == Testament.newTestament;
      if (isNew != (testament == 'nt')) continue;
      final at = verseRefToKjvOrdinal(ref)! - (isNew ? matthew : 0);
      slots[at + (extra?.call(ref) ?? 0)] = utf8.encode(value);
    }
    if (slots.isEmpty) continue;
    final last = slots.keys.reduce((a, b) => a > b ? a : b);
    final index = ByteData((last + 1) * 6);
    final data = BytesBuilder();
    for (final MapEntry(key: at, value: bytes) in slots.entries) {
      index
        ..setUint32(at * 6, data.length, Endian.little)
        ..setUint16(at * 6 + 4, bytes.length, Endian.little);
      data.add(bytes);
    }
    files[testament] = data.takeBytes();
    files['$testament.vss'] = index.buffer.asUint8List();
  }
  return files;
}
