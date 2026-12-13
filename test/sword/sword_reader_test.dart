// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';

import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:firstday_bible/src/sword/sword_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SwordReader clean-room binary readers', () {
    test('reads synthetic zText OT and NT verses into BibleText', () {
      const conf = SwordConf(
        id: 'SynZ',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zText',
          'datapath': './modules/texts/ztext/synz/',
          'description': 'Synthetic zText Bible',
          'distributionlicense': 'Public Domain',
        },
      );

      final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
      final mat11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[39], 1, 1))!;
      final ntStart = mat11 - 4;

      final otFiles = _buildCompressedTestament(
        prefix: 'ot',
        slotCount: ntStart + 1,
        slotTexts: {
          gen11:
              '<title>Creation</title>First synthetic OT verse.<note>fn</note>',
        },
      );
      final ntFiles = _buildCompressedTestament(
        prefix: 'nt',
        slotCount: 16,
        slotTexts: {mat11 - ntStart: '<p>First synthetic NT verse.</p>'},
      );

      final bible = SwordReader.readBible(conf, {...otFiles, ...ntFiles});
      expect(bible.abbreviation, 'SynZ');
      expect(bible.name, 'Synthetic zText Bible');

      final genItems = bible.chapter(bibleBooks[0], 1);
      expect(genItems.whereType<Heading>().single.text, 'Creation');
      expect(
        genItems.whereType<Verse>().single.text,
        'First synthetic OT verse.',
      );

      final matVerses = bible.verses(bibleBooks[39], 1).toList();
      expect(matVerses.single.text, 'First synthetic NT verse.');
    });

    test('reads synthetic RawText and zCom commentary modules', () {
      const rawConf = SwordConf(
        id: 'SynRaw',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'RawText',
          'datapath': './modules/texts/rawtext/synraw/',
          'description': 'Synthetic Raw Bible',
          'distributionlicense': 'CC0',
        },
      );
      final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
      final rawFiles = _buildRawTestament(
        prefix: 'ot',
        slotCount: gen11 + 2,
        slotTexts: {gen11: 'Raw genesis opener &amp; test.'},
      );
      final rawBible = SwordReader.readBible(rawConf, rawFiles);
      expect(
        rawBible.verses(bibleBooks[0], 1).single.text,
        'Raw genesis opener & test.',
      );

      const comConf = SwordConf(
        id: 'SynCom',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zCom',
          'datapath': './modules/comments/zcom/syncom/',
          'description': 'Synthetic Notes',
          'distributionlicense': 'CC BY 4.0',
        },
      );
      final jhnBook = bookByCode('JHN')!;
      final jhn316 = VerseRef(jhnBook, 3, 16);
      final jhnOrd = verseRefToKjvOrdinal(jhn316)!;
      final mat11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[39], 1, 1))!;
      final ntStart = mat11 - 4;

      final comFiles = _buildCompressedTestament(
        prefix: 'nt',
        slotCount: (jhnOrd - ntStart) + 2,
        slotTexts: {
          jhnOrd - ntStart: '<b>Comment:</b> Synthetic explanation on 3:16.',
        },
      );
      final commentary = SwordReader.readCommentary(comConf, comFiles);
      expect(
        commentary.noteForVerse(jhn316),
        'Comment: Synthetic explanation on 3:16.',
      );
    });

    test('reads RawLD and zLD dictionary modules and rejects bad blocks', () {
      const rawLdConf = SwordConf(
        id: 'SynRawLD',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'RawLD',
          'datapath': './modules/lexdict/rawld/synld/',
          'description': 'Synthetic Raw Dict',
          'distributionlicense': 'Public Domain',
        },
      );
      final datBytes = utf8.encode('ALPHA\nFirst entry text.');
      final idxBytes = ByteData(6)
        ..setUint32(0, 0, Endian.little)
        ..setUint16(4, datBytes.length, Endian.little);
      final rawDict = SwordReader.readDictionary(rawLdConf, {
        'synld.idx': idxBytes.buffer.asUint8List(),
        'synld.dat': Uint8List.fromList(datBytes),
      });
      expect(rawDict.entries.single.term, 'ALPHA');
      expect(rawDict.entries.single.plainText, 'First entry text.');

      const zLdConf = SwordConf(
        id: 'SynZLD',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zLD',
          'datapath': './modules/lexdict/zld/synzld/',
          'description': 'Synthetic Compressed Dict',
          'distributionlicense': 'Public Domain',
        },
      );
      final zFiles = _buildCompressedLd({'BETA': '<p>Second entry prose.</p>'});
      final zDict = SwordReader.readDictionary(zLdConf, zFiles);
      expect(zDict.entries.single.term, 'BETA');
      expect(zDict.entries.single.plainText, 'Second entry prose.');
    });
  });
}

Map<String, Uint8List> _buildCompressedTestament({
  required String prefix,
  required int slotCount,
  required Map<int, String> slotTexts,
}) {
  final rawBlock = BytesBuilder(copy: false);
  final bzv = ByteData(slotCount * 10);

  for (final e in slotTexts.entries) {
    final start = rawBlock.length;
    final bytes = utf8.encode(e.value);
    rawBlock.add(bytes);
    final base = e.key * 10;
    bzv
      ..setUint32(base, 0, Endian.little)
      ..setUint32(base + 4, start, Endian.little)
      ..setUint16(base + 8, bytes.length, Endian.little);
  }

  final uncompressed = rawBlock.takeBytes();
  final compressed = Uint8List.fromList(ZLibEncoder().convert(uncompressed));
  final bzs = ByteData(12)
    ..setUint32(0, 0, Endian.little)
    ..setUint32(4, compressed.length, Endian.little)
    ..setUint32(8, uncompressed.length, Endian.little);

  return {
    '$prefix.bzs': bzs.buffer.asUint8List(),
    '$prefix.bzv': bzv.buffer.asUint8List(),
    '$prefix.bzz': compressed,
  };
}

Map<String, Uint8List> _buildRawTestament({
  required String prefix,
  required int slotCount,
  required Map<int, String> slotTexts,
}) {
  final dat = BytesBuilder(copy: false);
  final vss = ByteData(slotCount * 6);
  for (final e in slotTexts.entries) {
    final start = dat.length;
    final bytes = utf8.encode(e.value);
    dat.add(bytes);
    final base = e.key * 6;
    vss
      ..setUint32(base, start, Endian.little)
      ..setUint16(base + 4, bytes.length, Endian.little);
  }
  return {'$prefix.vss': vss.buffer.asUint8List(), prefix: dat.takeBytes()};
}

Map<String, Uint8List> _buildCompressedLd(Map<String, String> entries) {
  final bodyBuf = BytesBuilder(copy: false);
  final table = ByteData(4 + entries.length * 8);
  table.setUint32(0, entries.length, Endian.little);

  var i = 0;
  final bodyOffsets = <(int, int)>[];
  final bodyStartBase = 4 + entries.length * 8;
  for (final e in entries.entries) {
    final b = utf8.encode(e.value);
    final start = bodyStartBase + bodyBuf.length;
    bodyBuf.add(b);
    table
      ..setUint32(4 + i * 8, start, Endian.little)
      ..setUint32(8 + i * 8, b.length, Endian.little);
    bodyOffsets.add((0, i));
    i++;
  }

  final rawBlock = Uint8List.fromList([
    ...table.buffer.asUint8List(),
    ...bodyBuf.takeBytes(),
  ]);
  final compressed = Uint8List.fromList(ZLibEncoder().convert(rawBlock));
  final zdx = ByteData(8)
    ..setUint32(0, 0, Endian.little)
    ..setUint32(4, compressed.length, Endian.little);

  final datBuf = BytesBuilder(copy: false);
  final idx = ByteData(entries.length * 8);
  var k = 0;
  for (final e in entries.entries) {
    final offset = datBuf.length;
    final keyBytes = utf8.encode(e.key);
    final ptr = ByteData(8)
      ..setUint32(0, bodyOffsets[k].$1, Endian.little)
      ..setUint32(4, bodyOffsets[k].$2, Endian.little);
    datBuf
      ..add(keyBytes)
      ..addByte(10)
      ..add(ptr.buffer.asUint8List());
    idx
      ..setUint32(k * 8, offset, Endian.little)
      ..setUint32(k * 8 + 4, keyBytes.length + 9, Endian.little);
    k++;
  }

  return {
    'dict.idx': idx.buffer.asUint8List(),
    'dict.dat': datBuf.takeBytes(),
    'dict.zdx': zdx.buffer.asUint8List(),
    'dict.zdt': compressed,
  };
}
