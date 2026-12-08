// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/books.dart';
import '../bible/reference.dart';

/// First line of a reading plan file.
const String planFileMagic = '#FDPLAN1';

/// Largest plan file accepted, in characters. Plan files may later come from
/// outside the app (a church's plan), so they are size-limited.
const int maxPlanFileLength = 512 * 1024;

/// Most days a plan may have (a little over three years).
const int maxPlanDays = 1200;

/// Most passages one day may list.
const int maxReadingsPerDay = 40;

final RegExp _planId = RegExp(r'^[a-z0-9][a-z0-9-]{0,39}$');
final RegExp _chapterRange = RegExp(
  r'^([0-9A-Z]{3})\.([0-9]{1,3})-([0-9]{1,3})$',
);

/// A reading plan: a name, a description and the passages for each day.
///
/// Plans are stored in a small text format, one record per line with tab
/// separated fields:
///
/// ```text
/// #FDPLAN1<TAB><id><TAB><name>
/// #description<TAB><one line of text>
/// D<TAB><passage> <passage> ...
/// ```
///
/// Each `D` line is one day. A passage is a deep-link passage code such as
/// `PSA.23` or `JHN.3.16-18`, or a run of whole chapters such as `GEN.1-3`.
class ReadingPlan {
  ReadingPlan({
    required this.id,
    required this.name,
    required this.description,
    required List<List<Passage>> days,
  }) : days = List.unmodifiable([
         for (final day in days) List<Passage>.unmodifiable(day),
       ]) {
    if (!_planId.hasMatch(id)) throw ArgumentError.value(id, 'id');
    if (days.isEmpty || days.length > maxPlanDays) {
      throw ArgumentError.value(days.length, 'days');
    }
  }

  /// Short stable id, such as `canonical-365`. Progress is saved by id.
  final String id;

  final String name;

  final String description;

  /// The passages of each day; day 1 is `days[0]`.
  final List<List<Passage>> days;

  int get length => days.length;

  /// Number of whole chapters, counting a verse range as part of its
  /// chapter only once per day.
  int get chapterCount {
    var count = 0;
    for (final day in days) {
      final seen = <String>{};
      for (final p in day) {
        if (p.isWholeChapter) {
          count++;
        } else if (seen.add('${p.book.code}.${p.chapter}')) {
          count++;
        }
      }
    }
    return count;
  }

  /// Parses a plan file. Throws [FormatException] if it is malformed or too
  /// large.
  static ReadingPlan parse(String source) {
    if (source.length > maxPlanFileLength) {
      throw const FormatException('Reading plan file is too large');
    }
    final lines = source.split('\n');
    final header = lines.first.trimRight().split('\t');
    if (header.length != 3 || header[0] != planFileMagic) {
      throw const FormatException('Not a FirstDay reading plan file');
    }
    final id = header[1];
    final name = header[2].trim();
    if (!_planId.hasMatch(id) || name.isEmpty || name.length > 80) {
      throw const FormatException('Bad reading plan id or name');
    }
    var description = '';
    final days = <List<Passage>>[];
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i].trimRight();
      if (line.isEmpty) continue;
      final tab = line.indexOf('\t');
      if (tab < 0) throw FormatException('Bad line', line, i);
      final kind = line.substring(0, tab);
      final rest = line.substring(tab + 1);
      switch (kind) {
        case '#description':
          if (rest.length > 1000) {
            throw FormatException('Description is too long', null, i);
          }
          description = rest.trim();
        case 'D':
          if (days.length >= maxPlanDays) {
            throw FormatException('Too many days', null, i);
          }
          days.add(_parseDay(rest, i));
        default:
          // Unknown `#key` lines are kept for newer versions of the format.
          if (!kind.startsWith('#')) throw FormatException('Bad line', line, i);
      }
    }
    if (days.isEmpty) throw const FormatException('Reading plan has no days');
    return ReadingPlan(
      id: id,
      name: name,
      description: description,
      days: days,
    );
  }

  static List<Passage> _parseDay(String text, int line) {
    final tokens = text.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) throw FormatException('Empty day', null, line);
    final readings = <Passage>[];
    for (final token in tokens) {
      final range = _chapterRange.firstMatch(token);
      if (range != null) {
        final book = bookByCode(range.group(1)!);
        final first = int.parse(range.group(2)!);
        final last = int.parse(range.group(3)!);
        if (book == null ||
            first < 1 ||
            last <= first ||
            last > book.chapterCount) {
          throw FormatException('Bad chapter range', token, line);
        }
        for (var c = first; c <= last; c++) {
          readings.add(Passage.chapter(book, c));
        }
      } else {
        final passage = Passage.tryParse(token);
        if (passage == null) throw FormatException('Bad passage', token, line);
        readings.add(passage);
      }
      if (readings.length > maxReadingsPerDay) {
        throw FormatException('Too many passages in one day', null, line);
      }
    }
    return readings;
  }

  /// Writes the plan in the format read by [parse], joining runs of whole
  /// chapters (`GEN.1-3`).
  String toText() {
    final out = StringBuffer()
      ..writeln('$planFileMagic\t$id\t$name')
      ..writeln('#description\t$description');
    for (final day in days) {
      out.writeln('D\t${_compact(day).join(' ')}');
    }
    return out.toString();
  }

  static List<String> _compact(List<Passage> day) {
    final tokens = <String>[];
    var i = 0;
    while (i < day.length) {
      final p = day[i];
      var j = i;
      if (p.isWholeChapter) {
        while (j + 1 < day.length &&
            day[j + 1].isWholeChapter &&
            day[j + 1].book.code == p.book.code &&
            day[j + 1].chapter == day[j].chapter + 1) {
          j++;
        }
      }
      tokens.add(
        j == i ? p.code : '${p.book.code}.${p.chapter}-${day[j].chapter}',
      );
      i = j + 1;
    }
    return tokens;
  }
}

/// A short label for one day's readings, such as `Genesis 1-3, Matthew 1`
/// or `Psalms 119:1-88`.
String describeReadings(List<Passage> day) {
  final parts = <String>[];
  var i = 0;
  while (i < day.length) {
    final p = day[i];
    var j = i;
    if (p.isWholeChapter) {
      while (j + 1 < day.length &&
          day[j + 1].isWholeChapter &&
          day[j + 1].book.code == p.book.code &&
          day[j + 1].chapter == day[j].chapter + 1) {
        j++;
      }
    }
    if (j == i) {
      parts.add(p.label);
    } else {
      parts.add('${p.book.name} ${p.chapter}-${day[j].chapter}');
    }
    i = j + 1;
  }
  return parts.join(', ');
}
