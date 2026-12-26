// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import '../backup/kjv_ordinals.dart';
import '../bible/bible_text.dart';
import '../bible/books.dart';
import '../bible/reference.dart';
import '../study/dictionary_format.dart';
import 'sword_conf.dart';
import 'sword_markup.dart';
import 'tar_reader.dart' show decodeBounded;

/// Maximum decompressed block size accepted when inflating a SWORD block so
/// damaged inputs cannot exhaust memory.
const int maxSwordBlockBytes = 8 * 1024 * 1024;

/// Maximum dictionary or lexicon entries loaded from one SWORD dictionary.
const int maxSwordDictionaryEntries = 100000;

/// Parsed SWORD commentary keyed by verse and by chapter (`BOOK.ch`).
class SwordCommentary {
  const SwordCommentary({
    required this.id,
    required this.title,
    required this.licence,
    required this.copyright,
    required this.verseNotes,
    required this.chapterNotes,
  });

  final String id;
  final String title;
  final String licence;
  final String copyright;
  final Map<VerseRef, String> verseNotes;
  final Map<String, String> chapterNotes;

  /// Commentary note for [ref], or null if this module has none.
  String? noteForVerse(VerseRef ref) => verseNotes[ref];

  /// The note on [ref], or the last one before it in the chapter, since one
  /// note often covers several verses.
  ({int verse, String note})? noteCovering(VerseRef ref) {
    for (var v = ref.verse; v > 0; v--) {
      final note = verseNotes[VerseRef(ref.book, ref.chapter, v)];
      if (note != null && note.isNotEmpty) return (verse: v, note: note);
    }
    return null;
  }

  /// Chapter introduction/overview note for [book] [chapter], if any.
  String? noteForChapter(BibleBook book, int chapter) =>
      chapterNotes['${book.code}.$chapter'];
}

/// Clean-room binary reader for SWORD Bibles (`zText`, `zText4`, `RawText`,
/// `RawText4`), Commentaries (`zCom`, `zCom4`, `RawCom`, `RawCom4`), and
/// Lexicons/Dictionaries (`RawLD`, `RawLD4`, `zLD`).
class SwordReader {
  const SwordReader._();

  /// Reads a SWORD Bible module into [BibleText].
  ///
  /// With [only], just that chapter is read, which is much quicker.
  static BibleText readBible(
    SwordConf conf,
    Map<String, Uint8List> files, {
    (BibleBook, int)? only,
  }) {
    if (conf.type != SwordModuleType.bible) {
      throw FormatException(
        'Module ${conf.id} is not a Bible (${conf.driver})',
      );
    }
    final decision = conf.useDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    final slots = _readTestamentTextSlots(conf, files, only);
    final chapters = <String, List<List<ChapterItem>>>{};
    var strongs = false;

    for (final book in bibleBooks) {
      final list = List<List<ChapterItem>>.generate(
        book.chapterCount,
        (_) => <ChapterItem>[],
      );
      var any = false;
      for (var c = 1; c <= book.chapterCount; c++) {
        final rawVerses = slots[book.index][c];
        // The break after one verse belongs to the start of the next.
        var carried = '';
        var first = true;
        for (final entry in rawVerses) {
          final extracted = SwordMarkup.extractVerse(entry.text);
          if (entry.verse == 0) {
            for (final h in extracted.headings) {
              list[c - 1].add(Heading(h));
              any = true;
            }
            continue;
          }
          for (final h in extracted.headings) {
            list[c - 1].add(Heading(h));
            first = true;
          }
          final lead = SwordMarkup.leadingBreak(extracted.text);
          final rest = extracted.text.substring(lead.length);
          if (rest.isEmpty) {
            carried = _joinBreaks(carried, lead);
            continue;
          }
          final trail = SwordMarkup.trailingBreak(rest);
          final opening = _joinBreaks(carried, lead);
          final text =
              // A chapter or section starts on a new line anyway.
              (first && opening.length < 2 ? '' : opening) +
              rest.substring(0, rest.length - trail.length);
          carried = trail;
          first = false;
          strongs = strongs || SwordMarkup.hasStrongs(entry.text);
          list[c - 1].add(
            SwordMarkup.hasExtras(entry.text)
                ? SwordVerse('${entry.verse}', text, entry.text)
                : Verse('${entry.verse}', text),
          );
          any = true;
        }
      }
      if (any) chapters[book.code] = list;
    }

    if (chapters.isEmpty && only == null) {
      throw FormatException(
        'Bible module ${conf.id} contained no readable text',
      );
    }

    return BibleText.fromChapters(
      abbreviation: conf.id,
      name: conf.title,
      meta: {
        'licence': decision.shortLabel,
        if (conf.copyright.isNotEmpty) 'copyright': conf.copyright,
        'driver': conf.driver,
        if (strongs) BibleText.strongsMeta: 'yes',
      },
      chapters: chapters,
    );
  }

  /// One break for the end of a verse and the start of the next.
  static String _joinBreaks(String end, String start) {
    if (end.isEmpty) return start;
    if (start.isEmpty) return end;
    return end.startsWith(paragraphBreak)
        ? paragraphBreak + start.substring(1)
        : start;
  }

  /// Reads a SWORD Commentary module into [SwordCommentary]; with [only],
  /// just the notes on that chapter.
  static SwordCommentary readCommentary(
    SwordConf conf,
    Map<String, Uint8List> files, {
    (BibleBook, int)? only,
  }) {
    if (conf.type != SwordModuleType.commentary) {
      throw FormatException(
        'Module ${conf.id} is not a commentary (${conf.driver})',
      );
    }
    final decision = conf.useDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }
    final slots = _readTestamentTextSlots(conf, files, only);
    final verseNotes = <VerseRef, String>{};
    final chapterNotes = <String, String>{};

    for (final book in bibleBooks) {
      for (var c = 1; c <= book.chapterCount; c++) {
        for (final entry in slots[book.index][c]) {
          final clean = SwordMarkup.extractProse(entry.text);
          if (clean.isEmpty) continue;
          if (entry.verse == 0) {
            chapterNotes['${book.code}.$c'] = clean;
          } else {
            verseNotes[VerseRef(book, c, entry.verse)] = clean;
          }
        }
      }
    }

    return SwordCommentary(
      id: conf.id,
      title: conf.title,
      licence: decision.shortLabel,
      copyright: conf.noticeText,
      verseNotes: Map<VerseRef, String>.unmodifiable(verseNotes),
      chapterNotes: Map<String, String>.unmodifiable(chapterNotes),
    );
  }

  /// Reads a SWORD `RawLD`, `RawLD4`, or `zLD` dictionary/lexicon module.
  static BibleDictionary readDictionary(
    SwordConf conf,
    Map<String, Uint8List> files,
  ) {
    if (conf.type != SwordModuleType.dictionary) {
      throw FormatException(
        'Module ${conf.id} is not a dictionary (${conf.driver})',
      );
    }
    final decision = conf.useDecision;
    if (!decision.allowed) {
      throw FormatException(decision.reason);
    }

    final driver = conf.driver.toLowerCase();
    final rawEntries = switch (driver) {
      'rawld' => _readRawLdEntries(files, entryBytes: 6, isUtf8: _isUtf8(conf)),
      'rawld4' => _readRawLdEntries(
        files,
        entryBytes: 8,
        isUtf8: _isUtf8(conf),
      ),
      'zld' => _readCompressedLdEntries(files, isUtf8: _isUtf8(conf)),
      _ => throw FormatException(
        'Unsupported dictionary driver: ${conf.driver}',
      ),
    };

    final entries = <DictionaryEntry>[];
    for (final pair in rawEntries) {
      final term = SwordMarkup.extractProse(pair.key).trim();
      final body = SwordMarkup.extractProse(pair.body).trim();
      if (term.isEmpty || body.isEmpty) continue;
      entries.add(DictionaryEntry(term, _escapeDictionaryBody(body)));
    }
    if (entries.isEmpty) {
      throw FormatException(
        'Dictionary module ${conf.id} had no readable entries',
      );
    }

    return BibleDictionary.fromEntries(
      id: conf.id,
      meta: {
        'title': conf.title,
        'licence': decision.shortLabel,
        'credit': conf.noticeText,
        if (conf.sourceRepo.isNotEmpty) 'source': conf.sourceRepo,
      },
      entries: entries,
    );
  }

  /// Escapes backslashes and braces so [DictionaryEntry] stores plain prose
  /// safely using `#FDDICT1` escaping rules.
  static String _escapeDictionaryBody(String prose) =>
      prose.replaceAll('\\', r'\\').replaceAll('{', '(').replaceAll('}', ')');

  static bool _isUtf8(SwordConf conf) {
    final enc = conf['encoding'].trim().toLowerCase();
    return enc.isEmpty || enc == 'utf-8' || enc == 'utf8';
  }

  static List<List<List<_SlotText>>> _readTestamentTextSlots(
    SwordConf conf,
    Map<String, Uint8List> files,
    (BibleBook, int)? only,
  ) {
    final byLower = _indexByLowerBasename(files);
    final result = List<List<List<_SlotText>>>.generate(
      bibleBooks.length,
      (i) => List<List<_SlotText>>.generate(
        bibleBooks[i].chapterCount + 1,
        (_) => <_SlotText>[],
      ),
    );

    final isUtf8 = _isUtf8(conf);
    final isCompressed = conf.isCompressedDriver;
    final fourByte = conf.isFourByteIndex;
    final otSlots = _kjvTestamentOrdinals(isNt: false);
    final ntSlots = _kjvTestamentOrdinals(isNt: true);
    if (conf.versification.toLowerCase() == 'nrsv') _addNrsvVerses(ntSlots);
    if (only case (final book, final chapter)) {
      for (final slots in [otSlots, ntSlots]) {
        for (var i = 0; i < slots.length; i++) {
          final s = slots[i];
          if (s?.bookIndex != book.index || s?.chapter != chapter) {
            slots[i] = null;
          }
        }
      }
    }

    if (isCompressed) {
      _populateCompressedTestament(
        prefix: 'ot',
        files: byLower,
        slots: otSlots,
        fourByte: fourByte,
        isUtf8: isUtf8,
        out: result,
      );
      _populateCompressedTestament(
        prefix: 'nt',
        files: byLower,
        slots: ntSlots,
        fourByte: fourByte,
        isUtf8: isUtf8,
        out: result,
      );
    } else {
      _populateRawTestament(
        prefix: 'ot',
        files: byLower,
        slots: otSlots,
        fourByte: fourByte,
        isUtf8: isUtf8,
        out: result,
      );
      _populateRawTestament(
        prefix: 'nt',
        files: byLower,
        slots: ntSlots,
        fourByte: fourByte,
        isUtf8: isUtf8,
        out: result,
      );
    }

    return result;
  }

  static void _populateRawTestament({
    required String prefix,
    required Map<String, Uint8List> files,
    required List<_SlotCoord?> slots,
    required bool fourByte,
    required bool isUtf8,
    required List<List<List<_SlotText>>> out,
  }) {
    final vss = _findWithPrefix(files, prefix, '.vss');
    final dat = files[prefix];
    if (vss == null || dat == null) return;

    final recordBytes = fourByte ? 8 : 6;
    final count = vss.length ~/ recordBytes;
    final view = ByteData.sublistView(vss);
    final limit = count < slots.length ? count : slots.length;

    for (var i = 0; i < limit; i++) {
      final coord = slots[i];
      if (coord == null) continue;
      final base = i * recordBytes;
      final offset = view.getUint32(base, Endian.little);
      final length = fourByte
          ? view.getUint32(base + 4, Endian.little)
          : view.getUint16(base + 4, Endian.little);
      if (length <= 0 || offset + length > dat.length) continue;
      final text = _decodeText(
        Uint8List.sublistView(dat, offset, offset + length),
        isUtf8: isUtf8,
      );
      if (text.isNotEmpty) {
        out[coord.bookIndex][coord.chapter].add(_SlotText(coord.verse, text));
      }
    }
  }

  static void _populateCompressedTestament({
    required String prefix,
    required Map<String, Uint8List> files,
    required List<_SlotCoord?> slots,
    required bool fourByte,
    required bool isUtf8,
    required List<List<List<_SlotText>>> out,
  }) {
    // The first letter says what one block holds: a book, chapter or verse.
    final kind = ['b', 'c', 'v'].firstWhere(
      (k) => _findWithPrefix(files, prefix, '.${k}zs') != null,
      orElse: () => 'b',
    );
    final bzs = _findWithPrefix(files, prefix, '.${kind}zs');
    final bzv = _findWithPrefix(files, prefix, '.${kind}zv');
    final bzz = _findWithPrefix(files, prefix, '.${kind}zz');
    if (bzs == null || bzv == null || bzz == null) return;

    final blockCount = bzs.length ~/ 12;
    final bzsData = ByteData.sublistView(bzs);
    final blocks = <Uint8List?>[];
    for (var b = 0; b < blockCount; b++) {
      final base = b * 12;
      final compOffset = bzsData.getUint32(base, Endian.little);
      final compSize = bzsData.getUint32(base + 4, Endian.little);
      final uncompSize = bzsData.getUint32(base + 8, Endian.little);
      if (compSize == 0 ||
          compOffset + compSize > bzz.length ||
          uncompSize > maxSwordBlockBytes) {
        blocks.add(null);
        continue;
      }
      final raw = Uint8List.sublistView(bzz, compOffset, compOffset + compSize);
      blocks.add(raw);
    }

    final inflatedCache = <int, Uint8List>{};
    Uint8List? inflateBlock(int blockIndex) {
      if (blockIndex < 0 || blockIndex >= blocks.length) return null;
      final cached = inflatedCache[blockIndex];
      if (cached != null) return cached;
      final raw = blocks[blockIndex];
      if (raw == null) return null;
      try {
        final buf = decodeBounded(ZLibDecoder(), raw, maxSwordBlockBytes);
        inflatedCache[blockIndex] = buf;
        return buf;
      } on Object {
        return null;
      }
    }

    final recordBytes = fourByte ? 12 : 10;
    final bzvCount = bzv.length ~/ recordBytes;
    final bzvData = ByteData.sublistView(bzv);
    final limit = bzvCount < slots.length ? bzvCount : slots.length;

    for (var i = 0; i < limit; i++) {
      final coord = slots[i];
      if (coord == null) continue;
      final base = i * recordBytes;
      final blockNum = bzvData.getUint32(base, Endian.little);
      final start = bzvData.getUint32(base + 4, Endian.little);
      final length = fourByte
          ? bzvData.getUint32(base + 8, Endian.little)
          : bzvData.getUint16(base + 8, Endian.little);
      if (length <= 0) continue;
      final block = inflateBlock(blockNum);
      if (block == null || start + length > block.length) continue;
      final text = _decodeText(
        Uint8List.sublistView(block, start, start + length),
        isUtf8: isUtf8,
      );
      if (text.isNotEmpty) {
        out[coord.bookIndex][coord.chapter].add(_SlotText(coord.verse, text));
      }
    }
  }

  static List<({String key, String body})> _readRawLdEntries(
    Map<String, Uint8List> files, {
    required int entryBytes,
    required bool isUtf8,
  }) {
    final idx = _findByExtension(files, '.idx');
    final dat = _findByExtension(files, '.dat');
    if (idx == null || dat == null) return const [];
    final count = (idx.length ~/ entryBytes).clamp(
      0,
      maxSwordDictionaryEntries,
    );
    final view = ByteData.sublistView(idx);
    final results = <({String key, String body})>[];

    for (var i = 0; i < count; i++) {
      final base = i * entryBytes;
      final offset = view.getUint32(base, Endian.little);
      final length = entryBytes == 8
          ? view.getUint32(base + 4, Endian.little)
          : view.getUint16(base + 4, Endian.little);
      if (length <= 0 || offset + length > dat.length) continue;
      final text = _decodeText(
        Uint8List.sublistView(dat, offset, offset + length),
        isUtf8: isUtf8,
      );
      final split = text.indexOf('\n');
      if (split <= 0) continue;
      final key = text.substring(0, split).replaceAll('\r', '').trim();
      final body = text.substring(split + 1).trim();
      if (key.isNotEmpty && body.isNotEmpty) {
        results.add((key: key, body: body));
      }
    }
    return results;
  }

  static List<({String key, String body})> _readCompressedLdEntries(
    Map<String, Uint8List> files, {
    required bool isUtf8,
  }) {
    final idx = _findByExtension(files, '.idx');
    final dat = _findByExtension(files, '.dat');
    final zdx = _findByExtension(files, '.zdx');
    final zdt = _findByExtension(files, '.zdt');
    if (idx == null || dat == null || zdx == null || zdt == null) {
      return const [];
    }
    final zdxCount = zdx.length ~/ 8;
    final zdxView = ByteData.sublistView(zdx);
    final inflatedCache = <int, Uint8List>{};

    Uint8List? inflateBlock(int blockNum) {
      if (blockNum < 0 || blockNum >= zdxCount) return null;
      final cached = inflatedCache[blockNum];
      if (cached != null) return cached;
      final base = blockNum * 8;
      final compOffset = zdxView.getUint32(base, Endian.little);
      final compSize = zdxView.getUint32(base + 4, Endian.little);
      if (compSize == 0 || compOffset + compSize > zdt.length) return null;
      try {
        final raw = Uint8List.sublistView(
          zdt,
          compOffset,
          compOffset + compSize,
        );
        final buf = decodeBounded(ZLibDecoder(), raw, maxSwordBlockBytes);
        inflatedCache[blockNum] = buf;
        return buf;
      } on Object {
        return null;
      }
    }

    final idxCount = (idx.length ~/ 8).clamp(0, maxSwordDictionaryEntries);
    final idxView = ByteData.sublistView(idx);
    final results = <({String key, String body})>[];

    for (var i = 0; i < idxCount; i++) {
      final base = i * 8;
      final offset = idxView.getUint32(base, Endian.little);
      final length = idxView.getUint32(base + 4, Endian.little);
      if (length <= 9 || offset + length > dat.length) continue;
      final slice = Uint8List.sublistView(dat, offset, offset + length);
      // Key text is separated from the 8-byte zdx block pointer by '\n' or 0.
      var sep = -1;
      for (var j = 0; j < slice.length - 8; j++) {
        if (slice[j] == 0 || slice[j] == 10) {
          sep = j;
          break;
        }
      }
      if (sep <= 0) continue;
      final key = _decodeText(
        Uint8List.sublistView(slice, 0, sep),
        isUtf8: isUtf8,
      ).trim();
      final ptrOffset = slice.length - 8;
      final ptrView = ByteData.sublistView(slice, ptrOffset, slice.length);
      final blockNum = ptrView.getUint32(0, Endian.little);
      final entryIndex = ptrView.getUint32(4, Endian.little);
      final block = inflateBlock(blockNum);
      if (block == null || block.length < 4) continue;
      final blockView = ByteData.sublistView(block);
      final entryCount = blockView.getUint32(0, Endian.little);
      if (entryIndex >= entryCount || 4 + entryCount * 8 > block.length) {
        continue;
      }
      final eBase = 4 + entryIndex * 8;
      final eStart = blockView.getUint32(eBase, Endian.little);
      final eLen = blockView.getUint32(eBase + 4, Endian.little);
      if (eLen <= 0 || eStart + eLen > block.length) continue;
      final body = _decodeText(
        Uint8List.sublistView(block, eStart, eStart + eLen),
        isUtf8: isUtf8,
      ).trim();
      if (key.isNotEmpty && body.isNotEmpty) {
        results.add((key: key, body: body));
      }
    }
    return results;
  }

  static String _decodeText(Uint8List bytes, {required bool isUtf8}) {
    var end = bytes.length;
    while (end > 0 && bytes[end - 1] == 0) {
      end--;
    }
    final slice = end == bytes.length
        ? bytes
        : Uint8List.sublistView(bytes, 0, end);
    if (!isUtf8) return latin1.decode(slice, allowInvalid: true);
    try {
      return utf8.decode(slice);
    } on FormatException {
      return latin1.decode(slice, allowInvalid: true);
    }
  }

  static Map<String, Uint8List> _indexByLowerBasename(
    Map<String, Uint8List> files,
  ) {
    final map = <String, Uint8List>{};
    for (final e in files.entries) {
      final slash = e.key.replaceAll('\\', '/').split('/').last.toLowerCase();
      map[slash] = e.value;
    }
    return map;
  }

  static Uint8List? _findWithPrefix(
    Map<String, Uint8List> byLower,
    String prefix,
    String suffix,
  ) {
    final direct = byLower['$prefix$suffix'];
    if (direct != null) return direct;
    for (final e in byLower.entries) {
      if (e.key.endsWith(suffix) && e.key.contains(prefix)) return e.value;
    }
    return null;
  }

  static Uint8List? _findByExtension(Map<String, Uint8List> files, String ext) {
    final lowerExt = ext.toLowerCase();
    for (final e in files.entries) {
      if (e.key.toLowerCase().endsWith(lowerExt)) return e.value;
    }
    return null;
  }
}

class _SlotCoord {
  const _SlotCoord(this.bookIndex, this.chapter, this.verse);

  final int bookIndex;
  final int chapter;
  final int verse;
}

class _SlotText {
  const _SlotText(this.verse, this.text);

  final int verse;
  final String text;
}

/// Builds canonical KJV slot tables (`slot 0..N`) for OT (`isNt: false`) or NT
/// (`isNt: true`) using `kjvOrdinalToVerseRef` from `kjv_ordinals.dart`.
List<_SlotCoord?> _kjvTestamentOrdinals({required bool isNt}) {
  final firstBook = isNt ? 39 : 0;
  final lastBook = isNt ? bibleBooks.length - 1 : 38;
  final startOrdinal = isNt
      ? verseRefToKjvOrdinal(VerseRef(bibleBooks[39], 1, 1))! - 4
      : 0;
  final endOrdinal = verseRefToKjvOrdinal(
    VerseRef(
      bibleBooks[lastBook],
      bibleBooks[lastBook].chapterCount,
      _lastVerseCount(lastBook),
    ),
  )!;

  final slots = List<_SlotCoord?>.filled(
    endOrdinal - startOrdinal + 1,
    null,
    growable: true,
  );

  // Track chapter intro slots (chapter 1..N verse 0) vs numbered verses.
  for (var b = firstBook; b <= lastBook; b++) {
    final book = bibleBooks[b];
    for (var c = 1; c <= book.chapterCount; c++) {
      final firstVerseOrd = verseRefToKjvOrdinal(VerseRef(book, c, 1));
      if (firstVerseOrd == null) continue;
      final introSlot = (firstVerseOrd - 1) - startOrdinal;
      if (introSlot >= 0 && introSlot < slots.length) {
        slots[introSlot] = _SlotCoord(b, c, 0);
      }
      for (var v = 1; v <= maxVerseNumber; v++) {
        final ord = verseRefToKjvOrdinal(VerseRef(book, c, v));
        if (ord == null) break;
        final idx = ord - startOrdinal;
        if (idx >= 0 && idx < slots.length) {
          slots[idx] = _SlotCoord(b, c, v);
        }
      }
    }
  }
  return slots;
}

/// The NRSV numbering used by some modules (such as newer English ones) is
/// the KJV's with two more verses: 3 John 15 and Revelation 12:18. Without
/// them every verse after each one would be read one place too early.
void _addNrsvVerses(List<_SlotCoord?> ntSlots) {
  for (final (code, chapter, last) in [('3JN', 1, 14), ('REV', 12, 17)]) {
    final book = bookByCode(code)!.index;
    final at = ntSlots.indexWhere(
      (s) =>
          s != null &&
          s.bookIndex == book &&
          s.chapter == chapter &&
          s.verse == last,
    );
    ntSlots.insert(at + 1, _SlotCoord(book, chapter, last + 1));
  }
}

int _lastVerseCount(int bookIndex) {
  final book = bibleBooks[bookIndex];
  var v = 1;
  for (;;) {
    final next = VerseRef(book, book.chapterCount, v + 1);
    if (verseRefToKjvOrdinal(next) == null) break;
    v++;
  }
  return v;
}
