// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:isolate';
import 'dart:math' show max, min;
import 'dart:typed_data';

import '../annotations/label.dart';
import '../annotations/study_pad.dart';
import '../annotations/verse_mark.dart';
import '../bible/reference.dart';
import '../memorize/memory_text.dart';
import '../memorize/memory_verses.dart';
import '../plans/bundled_plans.dart';
import '../plans/plan_progress.dart';
import '../plans/reading_plan.dart';
import 'backup.dart';
import 'kjv_ordinals.dart';
import 'sqlite_reader.dart';
import 'zip_file_reader.dart';
import 'zip_reader.dart';

/// Maximum verses expanded into individual marks for one ranged bookmark.
const int _maxVersesPerBookmark = 50;

/// Maximum verses expanded for one ranged memorization target.
const int _maxVersesPerMemoryTarget = 20;

/// Shown when a ZIP file is not a backup archive the app can read. These
/// messages reach the reader, so they never name another app.
const String unknownBackupArchiveMessage =
    'This file is not a backup FirstDay Bible can import.';

/// Shown when a backup archive uses a layout the app does not support.
const String unsupportedBackupArchiveMessage =
    'This backup uses a format FirstDay Bible does not support yet.';

/// Backup kind stored in an AndBible archive manifest.
enum AndBibleBackupKind { database, modules }

/// Inspects an AndBible ZIP archive's manifest and returns whether it is a
/// database backup (`.abdb`) or a modules backup (`.abmd`). Throws
/// [FormatException] if missing or unrecognized.
AndBibleBackupKind detectAndBibleBackupKind(Uint8List bytes) =>
    _kindFromManifest(
      ZipReader(bytes).readEntry('AndBibleBackupManifest.json'),
    );

/// Like [detectAndBibleBackupKind] for an archive on disk at [path], reading
/// only its manifest. Synchronous: run it on a background isolate.
AndBibleBackupKind detectAndBibleBackupKindInFile(String path) {
  final ZipFileReader zip;
  try {
    zip = ZipFileReader.open(path);
  } on FormatException {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  try {
    return _kindFromManifest(
      zip.readSmall('AndBibleBackupManifest.json', maxBytes: 64 * 1024),
    );
  } finally {
    zip.close();
  }
}

/// Runs [detectAndBibleBackupKindInFile] on a background isolate.
Future<AndBibleBackupKind> detectAndBibleBackupKindInFileInBackground(
  String path,
) => Isolate.run(() => detectAndBibleBackupKindInFile(path));

AndBibleBackupKind _kindFromManifest(Uint8List? manifestBytes) {
  if (manifestBytes == null) {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  final Object? manifestJson;
  try {
    manifestJson = jsonDecode(utf8.decode(manifestBytes));
  } on FormatException {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  if (manifestJson is! Map<String, Object?>) {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  final manifestVersion = manifestJson['manifestVersion'];
  if (manifestVersion != 1) {
    throw const FormatException(unsupportedBackupArchiveMessage);
  }
  return switch (manifestJson['backupType']) {
    'DB_BACKUP' => AndBibleBackupKind.database,
    'MODULE_BACKUP' => AndBibleBackupKind.modules,
    _ => throw const FormatException(unsupportedBackupArchiveMessage),
  };
}

/// Result of reading an AndBible database backup (`.abdb`).
class AndBibleImportReport {
  AndBibleImportReport({
    required this.backup,
    this.andBibleVersion,
    Iterable<String> notices = const [],
  }) : notices = List.unmodifiable(notices);

  /// The converted data ready to preview and merge or replace.
  final Backup backup;

  /// The AndBible version code reported in the backup manifest, if present.
  final int? andBibleVersion;

  /// Items or sections that could not be imported (or were trimmed).
  final List<String> notices;

  bool get hasNotices => notices.isNotEmpty;
}

/// Reads an AndBible database backup archive (`.abdb` / `.abdb.zip`) and
/// converts its bookmarks, highlights, labels, notes, StudyPads, memory
/// verses and supported reading plan progress into a [Backup], plus a report
/// of anything that could not be brought over.
///
/// Refuses unknown layouts and `.abmd` module backups with a clear
/// [FormatException].
AndBibleImportReport readAndBibleBackup(Uint8List bytes, {DateTime? now}) {
  final timestamp = (now ?? DateTime.now()).toUtc();
  final zip = ZipReader(bytes);
  final manifestBytes = zip.readEntry('AndBibleBackupManifest.json');
  if (manifestBytes == null) {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  final Object? manifestJson;
  try {
    manifestJson = jsonDecode(utf8.decode(manifestBytes));
  } on FormatException {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  if (manifestJson is! Map<String, Object?>) {
    throw const FormatException(unknownBackupArchiveMessage);
  }
  final backupType = manifestJson['backupType'];
  if (backupType == 'MODULE_BACKUP') {
    throw const FormatException(
      'This is a modules backup. Import it from Backup and restore to install '
      'its modules.',
    );
  }
  final manifestVersion = manifestJson['manifestVersion'];
  if (backupType != 'DB_BACKUP' || manifestVersion != 1) {
    throw const FormatException(unsupportedBackupArchiveMessage);
  }
  final versionRaw = manifestJson['andBibleVersion'];
  final andBibleVersion = versionRaw is int ? versionRaw : null;

  final notices = <String>[];
  final marks = <VerseRef, VerseMark>{};
  final labels = <Label>[];
  final pads = <StudyPad>[];
  final memory = <VerseRef, MemoryVerse>{};
  final plans = <PlanProgress>[];
  final readingDates = <DateTime>[];

  final bookmarksDbBytes = zip.readEntry('db/bookmarks.sqlite3');
  if (bookmarksDbBytes != null) {
    _importBookmarksDb(
      SqliteReader(bookmarksDbBytes),
      timestamp: timestamp,
      marks: marks,
      labels: labels,
      pads: pads,
      notices: notices,
    );
  }

  final progressDbBytes = zip.readEntry('db/progress.sqlite3');
  if (progressDbBytes != null) {
    _importProgressDb(
      SqliteReader(progressDbBytes),
      memory: memory,
      readingDates: readingDates,
      notices: notices,
    );
  }

  final plansDbBytes = zip.readEntry('db/readingplans.sqlite3');
  if (plansDbBytes != null) {
    _importReadingPlansDb(
      SqliteReader(plansDbBytes),
      plans: plans,
      notices: notices,
    );
  }

  final myDocsBytes = zip.readEntry('db/mydocuments.sqlite3');
  if (myDocsBytes != null) {
    final db = SqliteReader(myDocsBytes);
    if (db.hasTable('MyDocumentPage')) {
      final count = db.readTable('MyDocumentPage').length;
      if (count > 0) {
        final plural = count == 1 ? 'page' : 'pages';
        notices.add(
          '$count custom document $plural (My Documents) are not supported '
          'in FirstDay Bible 1.0 and were skipped.',
        );
      }
    }
  }

  final contains = manifestJson['contains'];
  if (contains is List<Object?>) {
    final ignored = <String>[];
    if (contains.contains('WORKSPACES')) ignored.add('workspaces');
    if (contains.contains('AI_SETTINGS')) ignored.add('AI settings');
    if (contains.contains('REPOSITORIES')) ignored.add('SWORD repositories');
    if (ignored.isNotEmpty) {
      notices.add('Not imported: ${ignored.join(', ')}.');
    }
  }

  return AndBibleImportReport(
    backup: Backup(
      created: timestamp,
      marks: marks,
      labels: labels,
      pads: pads,
      memory: memory.values,
      plans: plans,
      readingDates: readingDates,
    ),
    andBibleVersion: andBibleVersion,
    notices: notices,
  );
}

class _RawLabel {
  const _RawLabel({
    required this.key,
    required this.name,
    required this.color,
    required this.type,
  });

  final String key;
  final String name;
  final int color;
  final String? type;

  bool get isSystem => name.startsWith('__');
  bool get isHighlight => type == 'HIGHLIGHT';
  bool get isExample => type == 'EXAMPLE';
}

class _PadItem {
  const _PadItem(this.order, this.entry);

  final int order;
  final PadEntry entry;
}

void _importBookmarksDb(
  SqliteReader db, {
  required DateTime timestamp,
  required Map<VerseRef, VerseMark> marks,
  required List<Label> labels,
  required List<StudyPad> pads,
  required List<String> notices,
}) {
  _requireColumns(db, 'Label', const ['id', 'name', 'color']);
  _requireColumns(db, 'BibleBookmark', const [
    'id',
    'kjvOrdinalStart',
    'kjvOrdinalEnd',
    'createdAt',
  ]);

  final rawLabels = <String, _RawLabel>{};
  for (final row in db.readTable('Label')) {
    final key = _idKey(row['id']);
    final name = row['name'];
    final color = row['color'];
    if (key == null || name is! String) continue;
    rawLabels[key] = _RawLabel(
      key: key,
      name: name,
      color: color is int ? color : 0,
      type: row['type'] as String?,
    );
  }

  // Notes keyed by bookmarkId.
  final notesByBookmark = <String, String>{};
  if (db.hasTable('BibleBookmarkNotes')) {
    _requireColumns(db, 'BibleBookmarkNotes', const ['bookmarkId', 'notes']);
    for (final row in db.readTable('BibleBookmarkNotes')) {
      final key = _idKey(row['bookmarkId']);
      final rawNotes = row['notes'];
      if (key == null || rawNotes is! String || rawNotes.trim().isEmpty) {
        continue;
      }
      final contentType = row['contentType'] as String?;
      final text = contentType?.toUpperCase() == 'HTML'
          ? stripSimpleHtml(rawNotes)
          : rawNotes.trim();
      if (text.isNotEmpty) notesByBookmark[key] = text;
    }
  }

  // Bookmark-to-label links and StudyPad ordering.
  final linksByBookmark = <String, List<({String labelKey, int order})>>{};
  final linksByLabel = <String, List<({String bookmarkKey, int order})>>{};
  final usedLabelKeys = <String>{};
  if (db.hasTable('BibleBookmarkToLabel')) {
    _requireColumns(db, 'BibleBookmarkToLabel', const [
      'bookmarkId',
      'labelId',
      'orderNumber',
    ]);
    for (final row in db.readTable('BibleBookmarkToLabel')) {
      final bKey = _idKey(row['bookmarkId']);
      final lKey = _idKey(row['labelId']);
      final order = row['orderNumber'];
      if (bKey == null || lKey == null) continue;
      final orderNum = order is int ? order : -1;
      (linksByBookmark[bKey] ??= []).add((labelKey: lKey, order: orderNum));
      (linksByLabel[lKey] ??= []).add((bookmarkKey: bKey, order: orderNum));
      usedLabelKeys.add(lKey);
    }
  }

  // StudyPad text entries.
  final textByEntryId = <String, String>{};
  if (db.hasTable('StudyPadTextEntryText')) {
    _requireColumns(db, 'StudyPadTextEntryText', const [
      'studyPadTextEntryId',
      'text',
    ]);
    for (final row in db.readTable('StudyPadTextEntryText')) {
      final key = _idKey(row['studyPadTextEntryId']);
      final text = row['text'];
      if (key == null || text is! String) continue;
      textByEntryId[key] = text;
    }
  }

  final padTextsByLabel =
      <String, List<({String entryKey, int order, String text})>>{};
  if (db.hasTable('StudyPadTextEntry')) {
    _requireColumns(db, 'StudyPadTextEntry', const [
      'id',
      'labelId',
      'orderNumber',
    ]);
    for (final row in db.readTable('StudyPadTextEntry')) {
      final eKey = _idKey(row['id']);
      final lKey = _idKey(row['labelId']);
      final order = row['orderNumber'];
      if (eKey == null || lKey == null) continue;
      final rawText = textByEntryId[eKey];
      if (rawText == null) continue;
      final contentType = row['contentType'] as String?;
      final text = contentType?.toUpperCase() == 'HTML'
          ? stripSimpleHtml(rawText)
          : rawText.trim();
      if (text.isEmpty) continue;
      (padTextsByLabel[lKey] ??= []).add((
        entryKey: eKey,
        order: order is int ? order : 0,
        text: text,
      ));
      usedLabelKeys.add(lKey);
    }
  }

  // Mark primary labels referenced by bookmarks as used.
  final bookmarkRows = db.readTable('BibleBookmark');
  for (final row in bookmarkRows) {
    final primary = _idKey(row['primaryLabelId']);
    if (primary != null) usedLabelKeys.add(primary);
  }

  // Build FirstDay labels (skipping __* system labels and unused EXAMPLE ones).
  final labelIdByKey = <String, String>{};
  final labelIdByLowerName = <String, String>{};
  final takenLabelIds = <String>{};
  var droppedLabels = 0;

  for (final raw in rawLabels.values) {
    if (raw.isSystem) continue;
    if (raw.isExample && !usedLabelKeys.contains(raw.key)) continue;
    final cleanName = cleanLabelName(raw.name);
    if (cleanName.isEmpty) continue;
    final lower = cleanName.toLowerCase();
    final existingId = labelIdByLowerName[lower];
    if (existingId != null) {
      labelIdByKey[raw.key] = existingId;
      continue;
    }
    if (labels.length >= maxLabelCount) {
      droppedLabels++;
      continue;
    }
    final id = _safeId('ab', raw.key, takenLabelIds);
    takenLabelIds.add(id);
    labelIdByKey[raw.key] = id;
    labelIdByLowerName[lower] = id;
    labels.add(Label(id: id, name: cleanName));
  }
  if (droppedLabels > 0) {
    notices.add(
      '$droppedLabels label${droppedLabels == 1 ? '' : 's'} exceeded the '
      '$maxLabelCount-label limit and could not be imported.',
    );
  }

  // Import Bible bookmarks.
  final bookmarkRanges = <String, ({VerseRef start, VerseRef end})>{};
  var skippedBookmarks = 0;
  var trimmedRanges = 0;

  for (final row in bookmarkRows) {
    final bKey = _idKey(row['id']);
    final rawStart = row['kjvOrdinalStart'];
    final rawEnd = row['kjvOrdinalEnd'];
    if (bKey == null || rawStart is! int || rawEnd is! int) {
      skippedBookmarks++;
      continue;
    }
    final ordStart = rawStart <= rawEnd ? rawStart : rawEnd;
    final ordEnd = rawStart <= rawEnd ? rawEnd : rawStart;
    final startRef = kjvOrdinalToVerseRef(ordStart);
    final endRef = kjvOrdinalToVerseRef(ordEnd) ?? startRef;
    if (startRef == null || endRef == null) {
      skippedBookmarks++;
      continue;
    }
    bookmarkRanges[bKey] = (start: startRef, end: endRef);

    final created = _fromMillis(row['createdAt'], timestamp);
    final updated = _fromMillis(row['lastUpdatedOn'], created);
    final primaryKey = _idKey(row['primaryLabelId']);
    final primaryLabel = primaryKey != null ? rawLabels[primaryKey] : null;
    final HighlightColor? highlight;
    if (primaryLabel != null &&
        !primaryLabel.isSystem &&
        (primaryLabel.isHighlight || (primaryLabel.color & 0x00FFFFFF) != 0)) {
      highlight = nearestHighlightColor(primaryLabel.color);
    } else {
      highlight = null;
    }

    final markLabelIds = <String>{};
    if (primaryKey != null) {
      final mapped = labelIdByKey[primaryKey];
      if (mapped != null) markLabelIds.add(mapped);
    }
    final links = linksByBookmark[bKey];
    if (links != null) {
      for (final link in links) {
        final mapped = labelIdByKey[link.labelKey];
        if (mapped != null) markLabelIds.add(mapped);
      }
    }

    final note = notesByBookmark[bKey] ?? '';
    final refs = <VerseRef>[];
    for (var ord = ordStart; ord <= min(ordEnd, lastKjvOrdinal); ord++) {
      final ref = kjvOrdinalToVerseRef(ord);
      if (ref == null) continue;
      if (refs.isNotEmpty && refs.last == ref) continue;
      if (refs.length >= _maxVersesPerBookmark) {
        trimmedRanges++;
        break;
      }
      refs.add(ref);
    }

    for (var i = 0; i < refs.length; i++) {
      final ref = refs[i];
      final verseNote = i == 0 ? note : '';
      final incoming = VerseMark(
        ref: ref,
        bookmarked: true,
        highlight: highlight,
        note: verseNote,
        labels: markLabelIds,
        created: created,
        updated: updated,
      );
      final existing = marks[ref];
      if (existing == null) {
        marks[ref] = incoming;
      } else {
        final combinedNote = existing.hasNote && verseNote.isNotEmpty
            ? '${existing.note}\n\n$verseNote'
            : (verseNote.isNotEmpty ? verseNote : existing.note);
        marks[ref] = VerseMark(
          ref: ref,
          bookmarked: existing.bookmarked || incoming.bookmarked,
          highlight: incoming.updated.isAfter(existing.updated)
              ? (incoming.highlight ?? existing.highlight)
              : (existing.highlight ?? incoming.highlight),
          note: combinedNote,
          labels: {...existing.labels, ...incoming.labels},
          created: incoming.created.isBefore(existing.created)
              ? incoming.created
              : existing.created,
          updated: incoming.updated.isAfter(existing.updated)
              ? incoming.updated
              : existing.updated,
        );
      }
    }
  }

  if (skippedBookmarks > 0) {
    notices.add(
      '$skippedBookmarks Bible bookmark${skippedBookmarks == 1 ? '' : 's'} '
      'had references outside the 66-book KJV canon and could not be imported.',
    );
  }
  if (trimmedRanges > 0) {
    notices.add(
      '$trimmedRanges long bookmark range${trimmedRanges == 1 ? '' : 's'} '
      'were trimmed to $_maxVersesPerBookmark verses each.',
    );
  }

  // Build StudyPads for labels with text entries or ordered StudyPad links.
  final takenPadIds = <String>{};
  var droppedPads = 0;
  for (final raw in rawLabels.values) {
    if (raw.isSystem) continue;
    final textItems = padTextsByLabel[raw.key] ?? const [];
    final linkItems = linksByLabel[raw.key] ?? const [];
    final hasOrderedLinks = linkItems.any((l) => l.order >= 0);
    if (textItems.isEmpty && !hasOrderedLinks) continue;

    final title = cleanPadTitle(raw.name);
    if (title.isEmpty) continue;
    if (pads.length >= maxPadCount) {
      droppedPads++;
      continue;
    }

    final padItems = <_PadItem>[];
    final takenEntryIds = <String>{};
    for (final t in textItems) {
      final eid = _safeId('t', t.entryKey, takenEntryIds);
      takenEntryIds.add(eid);
      padItems.add(_PadItem(t.order, PadText(eid, t.text)));
    }
    for (final l in linkItems) {
      final range = bookmarkRanges[l.bookmarkKey];
      if (range == null) continue;
      final eid = _safeId('v', l.bookmarkKey, takenEntryIds);
      takenEntryIds.add(eid);
      padItems.add(
        _PadItem(
          l.order < 0 ? 1 << 30 : l.order,
          PadVerses(
            eid,
            range.start,
            range.end == range.start ? null : range.end,
          ),
        ),
      );
    }
    if (padItems.isEmpty) continue;
    padItems.sort((a, b) => a.order.compareTo(b.order));
    final padId = _safeId('sp', raw.key, takenPadIds);
    takenPadIds.add(padId);
    pads.add(
      StudyPad(
        id: padId,
        title: title,
        entries: [for (final item in padItems.take(maxPadEntries)) item.entry],
        created: timestamp,
        // AndBible doesn't say when it was changed. Dated long ago, so
        // importing it again never replaces a pad edited here since.
        updated: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      ),
    );
  }
  if (droppedPads > 0) {
    notices.add(
      '$droppedPads StudyPad${droppedPads == 1 ? '' : 's'} exceeded the '
      '$maxPadCount-pad limit and could not be imported.',
    );
  }

  // Report non-Bible bookmarks (commentaries, dictionaries, general books).
  if (db.hasTable('GenericBookmark')) {
    final genericCount = db.readTable('GenericBookmark').length;
    if (genericCount > 0) {
      final plural = genericCount == 1 ? 'bookmark' : 'bookmarks';
      notices.add(
        '$genericCount non-Bible $plural (commentaries or books) could not be '
        'imported.',
      );
    }
  }
}

void _importProgressDb(
  SqliteReader db, {
  required Map<VerseRef, MemoryVerse> memory,
  required List<DateTime> readingDates,
  required List<String> notices,
}) {
  var skippedMemory = 0;
  if (db.hasTable('MemorizedVerse')) {
    _requireColumns(db, 'MemorizedVerse', const ['kjvOrdinal', 'memorizedAt']);
    for (final row in db.readTable('MemorizedVerse')) {
      final ord = row['kjvOrdinal'];
      if (ord is! int) continue;
      final ref = kjvOrdinalToVerseRef(ord);
      if (ref == null) {
        skippedMemory++;
        continue;
      }
      final millis = row['memorizedAt'];
      final practiced = millis is int && millis > 0
          ? dateOnly(DateTime.fromMillisecondsSinceEpoch(millis))
          : null;
      memory[ref] = MemoryVerse(
        ref,
        level: MemoryLevel.blank,
        practiceCount: 1,
        lastPracticed: practiced,
      );
    }
  }

  if (db.hasTable('MemorizationTarget')) {
    _requireColumns(db, 'MemorizationTarget', const [
      'kjvOrdinalStart',
      'kjvOrdinalEnd',
    ]);
    for (final row in db.readTable('MemorizationTarget')) {
      final rawStart = row['kjvOrdinalStart'];
      final rawEnd = row['kjvOrdinalEnd'];
      if (rawStart is! int || rawEnd is! int) continue;
      final start = rawStart <= rawEnd ? rawStart : rawEnd;
      final end = rawStart <= rawEnd ? rawEnd : rawStart;
      var added = 0;
      for (var ord = max(start, 0); ord <= min(end, lastKjvOrdinal); ord++) {
        if (added >= _maxVersesPerMemoryTarget) break;
        final ref = kjvOrdinalToVerseRef(ord);
        if (ref == null) continue;
        memory.putIfAbsent(ref, () => MemoryVerse(ref));
        added++;
      }
    }
  }

  if (skippedMemory > 0) {
    notices.add(
      '$skippedMemory memorized verse${skippedMemory == 1 ? '' : 's'} outside '
      'the 66-book KJV canon could not be imported.',
    );
  }

  if (db.hasTable('ChapterReadHistory')) {
    _requireColumns(db, 'ChapterReadHistory', const ['readAt']);
    for (final row in db.readTable('ChapterReadHistory')) {
      final millis = row['readAt'];
      if (millis is int && millis > 0) {
        readingDates.add(dateOnly(DateTime.fromMillisecondsSinceEpoch(millis)));
      }
    }
  }
}

void _importReadingPlansDb(
  SqliteReader db, {
  required List<PlanProgress> plans,
  required List<String> notices,
}) {
  if (!db.hasTable('ReadingPlan')) return;
  _requireColumns(db, 'ReadingPlan', const ['planCode', 'planStartDate']);

  final statusByPlan = <String, Map<int, Set<int>>>{};
  if (db.hasTable('ReadingPlanStatus')) {
    _requireColumns(db, 'ReadingPlanStatus', const [
      'planCode',
      'planDay',
      'readingStatus',
    ]);
    for (final row in db.readTable('ReadingPlanStatus')) {
      final code = row['planCode'];
      final day = row['planDay'];
      final status = row['readingStatus'];
      if (code is! String || day is! int || day < 1 || day > maxPlanDays) {
        continue;
      }
      final passages = _parseReadingStatus(status);
      if (passages.isEmpty) continue;
      ((statusByPlan[code] ??= {})[day - 1] ??= <int>{}).addAll(passages);
    }
  }

  final seenPlanIds = <String>{};
  for (final row in db.readTable('ReadingPlan')) {
    final code = row['planCode'];
    final startMillis = row['planStartDate'];
    if (code is! String || code.trim().isEmpty) continue;
    final mappedId = _mapReadingPlanId(code);
    if (mappedId == null) {
      notices.add(
        "Reading plan '$code' is not in FirstDay Bible and was skipped.",
      );
      continue;
    }
    if (!seenPlanIds.add(mappedId)) continue;
    final startDate = startMillis is int && startMillis > 0
        ? dateOnly(DateTime.fromMillisecondsSinceEpoch(startMillis))
        : dateOnly(DateTime.now());
    plans.add(
      PlanProgress(
        planId: mappedId,
        startDate: startDate,
        done: statusByPlan[code] ?? const {},
      ),
    );
  }
}

/// Maps an AndBible reading plan code to one of FirstDay Bible's bundled plans,
/// or returns null if FirstDay Bible does not include that plan.
String? _mapReadingPlanId(String planCode) {
  final normalized = planCode.trim().toLowerCase().replaceAll('_', '-');
  switch (normalized) {
    case 'canonical-365':
    case 'y1-canonical':
    case 'y1-bible-canonical':
    case 'bible-in-a-year':
      return BundledPlan.canonical365.id;
    case 'new-testament-90':
    case 'nt-90':
    case 'nt90':
      return BundledPlan.newTestament90.id;
    case 'old-testament-180':
    case 'ot-180':
    case 'ot180':
      return BundledPlan.oldTestament180.id;
    case 'gospels-30':
    case 'gospels30':
      return BundledPlan.gospels30.id;
    default:
      return null;
  }
}

/// Parses AndBible's `readingStatus` text into 0-based passage indices marked
/// as read for that day.
Set<int> _parseReadingStatus(Object? raw) {
  if (raw is! String || raw.trim().isEmpty) return const {};
  final text = raw.trim();
  try {
    final decoded = jsonDecode(text);
    if (decoded is List<Object?>) {
      final result = <int>{};
      for (var i = 0; i < decoded.length && i < maxReadingsPerDay; i++) {
        final item = decoded[i];
        if (item == true || item == 1) {
          result.add(i);
        } else if (item is Map<String, Object?> && item['isRead'] == true) {
          result.add(i);
        }
      }
      return result;
    }
    if (decoded is Map<String, Object?>) {
      final list = decoded['chapterReadArray'] ?? decoded['read'];
      if (list is List<Object?>) {
        return {
          for (var i = 0; i < list.length && i < maxReadingsPerDay; i++)
            if (list[i] == true || list[i] == 1) i,
        };
      }
    }
  } on FormatException {
    // Fall through to simple delimited/bitmask formats.
  }
  final result = <int>{};
  final parts = text.split(',');
  for (var i = 0; i < parts.length && i < maxReadingsPerDay; i++) {
    final token = parts[i].trim().toLowerCase();
    if (token == 'true' || token == '1') result.add(i);
  }
  return result;
}

/// Maps a 32-bit ARGB color integer to the closest [HighlightColor] by hue
/// (so saturated Android highlight colors map intuitively onto pastel tints).
HighlightColor nearestHighlightColor(int argb) {
  final r = ((argb >> 16) & 0xFF) / 255.0;
  final g = ((argb >> 8) & 0xFF) / 255.0;
  final b = (argb & 0xFF) / 255.0;
  final maxC = r >= g && r >= b ? r : (g >= b ? g : b);
  final minC = r <= g && r <= b ? r : (g <= b ? g : b);
  final delta = maxC - minC;
  if (delta < 0.05) return HighlightColor.yellow;
  final double rawHue;
  if (maxC == r) {
    rawHue = 60.0 * ((g - b) / delta % 6);
  } else if (maxC == g) {
    rawHue = 60.0 * ((b - r) / delta + 2);
  } else {
    rawHue = 60.0 * ((r - g) / delta + 4);
  }
  final hue = (rawHue + 360.0) % 360.0;
  const targets = [
    (HighlightColor.yellow, 55.0),
    (HighlightColor.green, 130.0),
    (HighlightColor.blue, 210.0),
    (HighlightColor.pink, 330.0),
    (HighlightColor.orange, 30.0),
  ];
  var best = HighlightColor.yellow;
  var bestDiff = 360.0;
  for (final (choice, targetHue) in targets) {
    final diff = (hue - targetHue).abs();
    final circular = diff > 180.0 ? 360.0 - diff : diff;
    if (circular < bestDiff) {
      bestDiff = circular;
      best = choice;
    }
  }
  return best;
}

/// Strips basic HTML tags from AndBible notes/StudyPad entries into clean plain
/// text.
String stripSimpleHtml(String html) {
  var text = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|li|h[1-6])>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

void _requireColumns(
  SqliteReader db,
  String table,
  List<String> requiredColumns,
) {
  final cols = db.tableColumns(table);
  if (cols == null) {
    throw FormatException('Unsupported backup database layout: missing $table');
  }
  final set = cols.toSet();
  for (final col in requiredColumns) {
    if (!set.contains(col)) {
      throw FormatException(
        'Unsupported backup database layout: missing $table.$col',
      );
    }
  }
}

String? _idKey(Object? value) {
  if (value is Uint8List && value.isNotEmpty) {
    final buf = StringBuffer();
    for (final b in value) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }
  if (value is String && value.isNotEmpty) return value;
  return null;
}

String _safeId(String prefix, String key, Set<String> taken) {
  final clean = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final maxBody = 24 - prefix.length;
  final stem = clean.isEmpty
      ? '0'
      : (clean.length > maxBody ? clean.substring(0, maxBody) : clean);
  var candidate = '$prefix$stem';
  if (isLabelId(candidate) && !taken.contains(candidate)) return candidate;
  final shortStem = stem.length > maxBody - 4
      ? stem.substring(0, maxBody - 4)
      : stem;
  var n = 1;
  do {
    candidate = '$prefix$shortStem${n.toRadixString(36)}';
    n++;
  } while (taken.contains(candidate) || !isLabelId(candidate));
  return candidate;
}

DateTime _fromMillis(Object? value, DateTime fallback) {
  if (value is int && value > 0) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }
  return fallback;
}
