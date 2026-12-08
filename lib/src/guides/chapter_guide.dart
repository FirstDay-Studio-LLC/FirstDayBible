// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import '../bible/books.dart';
import '../bible/reference.dart';

/// Value of the `format` field of a guide pack file.
const String guidePackFormat = 'fdguide1';

/// Largest guide pack file accepted, in characters.
const int maxGuidePackLength = 4 * 1024 * 1024;

/// Most chapters one pack may cover (the whole Bible has 1,189).
const int maxGuideChapters = 1300;

/// Longest summary or explanation, in characters.
const int maxGuideTextLength = 4000;

/// Longest question or answer choice, in characters.
const int maxQuizLineLength = 400;

/// Most questions for one chapter.
const int maxQuizQuestions = 20;

/// Whether guide packs that have not been reviewed may be shown.
///
/// Summaries and quizzes are written for the app and must be reviewed by a
/// person before they ship. Unreviewed packs are only shown in builds made
/// with `--dart-define=FIRSTDAY_DRAFT_GUIDES=true`, which are never
/// released.
const bool showDraftGuides = bool.fromEnvironment('FIRSTDAY_DRAFT_GUIDES');

final RegExp _packId = RegExp(r'^[a-z0-9][a-z0-9-]{0,39}$');
final RegExp _chapterKey = RegExp(r'^([0-9A-Z]{3})\.([0-9]{1,3})$');

/// Thrown when a guide pack file is not valid.
class GuidePackFormatException implements Exception {
  GuidePackFormatException(this.message);

  final String message;

  @override
  String toString() => 'GuidePackFormatException: $message';
}

/// One multiple-choice question about a chapter.
class QuizQuestion {
  QuizQuestion({
    required this.question,
    required List<String> choices,
    required this.answer,
    this.explanation,
  }) : choices = List.unmodifiable(choices) {
    if (choices.length < 2 || choices.length > 6) {
      throw ArgumentError.value(choices.length, 'choices');
    }
    if (answer < 0 || answer >= choices.length) {
      throw ArgumentError.value(answer, 'answer');
    }
  }

  final String question;

  /// Two to six possible answers.
  final List<String> choices;

  /// Index of the right answer in [choices].
  final int answer;

  /// Shown after answering, such as the verse that gives the answer.
  final String? explanation;
}

/// A summary and quiz for one chapter.
class ChapterGuide {
  ChapterGuide({
    required this.book,
    required this.chapter,
    this.summary,
    List<QuizQuestion> quiz = const [],
  }) : quiz = List.unmodifiable(quiz);

  final BibleBook book;
  final int chapter;
  final String? summary;
  final List<QuizQuestion> quiz;

  /// Key such as `GEN.1`.
  String get key => '${book.code}.$chapter';

  String get label => '${book.name} $chapter';
}

/// A set of chapter guides, such as summaries and quizzes for the whole
/// New Testament.
///
/// Packs are JSON files:
///
/// ```json
/// {
///   "format": "fdguide1",
///   "id": "nt-guides",
///   "title": "New Testament summaries and quizzes",
///   "reviewed": true,
///   "chapters": {
///     "MAT.1": {
///       "summary": "...",
///       "quiz": [
///         {"q": "...", "choices": ["...", "..."], "answer": 0,
///          "explain": "..."}
///       ]
///     }
///   }
/// }
/// ```
///
/// `reviewed` must be true for a pack to be shown in released builds.
class GuidePack {
  GuidePack({
    required this.id,
    required this.title,
    required this.reviewed,
    required Map<String, ChapterGuide> chapters,
  }) : chapters = Map.unmodifiable(chapters) {
    if (!_packId.hasMatch(id)) throw ArgumentError.value(id, 'id');
  }

  final String id;
  final String title;

  /// Whether a person has checked every summary and question.
  final bool reviewed;

  /// Guides by chapter key, such as `GEN.1`.
  final Map<String, ChapterGuide> chapters;

  /// Parses a pack file. Throws [GuidePackFormatException] if it is not
  /// valid; nothing in it is trusted.
  static GuidePack parse(String text) {
    if (text.length > maxGuidePackLength) {
      throw GuidePackFormatException('file is too large');
    }
    final Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException {
      throw GuidePackFormatException('not JSON');
    }
    if (root is! Map<String, Object?>) {
      throw GuidePackFormatException('not a guide pack');
    }
    if (root['format'] != guidePackFormat) {
      throw GuidePackFormatException('unknown format');
    }
    final id = root['id'];
    if (id is! String || !_packId.hasMatch(id)) {
      throw GuidePackFormatException('bad id');
    }
    final title = _text(root['title'], maxQuizLineLength, 'title');
    final reviewed = root['reviewed'];
    if (reviewed is! bool) {
      throw GuidePackFormatException('missing "reviewed"');
    }
    final rawChapters = root['chapters'];
    if (rawChapters is! Map<String, Object?>) {
      throw GuidePackFormatException('missing "chapters"');
    }
    if (rawChapters.length > maxGuideChapters) {
      throw GuidePackFormatException('too many chapters');
    }
    final chapters = <String, ChapterGuide>{};
    for (final MapEntry(:key, :value) in rawChapters.entries) {
      final guide = _parseChapter(key, value);
      chapters[guide.key] = guide;
    }
    return GuidePack(
      id: id,
      title: title,
      reviewed: reviewed,
      chapters: chapters,
    );
  }

  static ChapterGuide _parseChapter(String key, Object? value) {
    final match = _chapterKey.firstMatch(key);
    final book = match == null ? null : bookByCode(match.group(1)!);
    final chapter = match == null ? 0 : int.parse(match.group(2)!);
    if (book == null || chapter < 1 || chapter > book.chapterCount) {
      throw GuidePackFormatException('bad chapter "$key"');
    }
    if (value is! Map<String, Object?>) {
      throw GuidePackFormatException('$key: not an object');
    }
    final rawSummary = value['summary'];
    final summary = rawSummary == null
        ? null
        : _text(rawSummary, maxGuideTextLength, '$key summary');
    final rawQuiz = value['quiz'] ?? const <Object?>[];
    if (rawQuiz is! List<Object?> || rawQuiz.length > maxQuizQuestions) {
      throw GuidePackFormatException('$key: bad quiz');
    }
    final quiz = [
      for (final (i, q) in rawQuiz.indexed) _parseQuestion('$key quiz $i', q),
    ];
    if (summary == null && quiz.isEmpty) {
      throw GuidePackFormatException('$key: empty');
    }
    return ChapterGuide(
      book: book,
      chapter: chapter,
      summary: summary,
      quiz: quiz,
    );
  }

  static QuizQuestion _parseQuestion(String where, Object? value) {
    if (value is! Map<String, Object?>) {
      throw GuidePackFormatException('$where: not an object');
    }
    final question = _text(value['q'], maxQuizLineLength, where);
    final rawChoices = value['choices'];
    if (rawChoices is! List<Object?> ||
        rawChoices.length < 2 ||
        rawChoices.length > 6) {
      throw GuidePackFormatException('$where: needs 2 to 6 choices');
    }
    final choices = [
      for (final c in rawChoices) _text(c, maxQuizLineLength, where),
    ];
    final answer = value['answer'];
    if (answer is! int || answer < 0 || answer >= choices.length) {
      throw GuidePackFormatException('$where: bad answer');
    }
    final rawExplain = value['explain'];
    return QuizQuestion(
      question: question,
      choices: choices,
      answer: answer,
      explanation: rawExplain == null
          ? null
          : _text(rawExplain, maxGuideTextLength, where),
    );
  }

  static String _text(Object? value, int max, String where) {
    if (value is! String) throw GuidePackFormatException('$where: not text');
    final text = value.trim();
    if (text.isEmpty || text.length > max) {
      throw GuidePackFormatException('$where: empty or too long');
    }
    return text;
  }
}

/// The guide packs the app can show, looked up by chapter.
class GuideLibrary {
  /// Keeps only the packs that may be shown: reviewed packs, plus
  /// unreviewed ones when [includeDrafts] is true.
  GuideLibrary(
    Iterable<GuidePack> packs, {
    bool includeDrafts = showDraftGuides,
  }) : packs = List.unmodifiable([
         for (final p in packs)
           if (p.reviewed || includeDrafts) p,
       ]);

  /// A library with nothing in it.
  GuideLibrary.empty() : packs = const [];

  final List<GuidePack> packs;

  bool get isEmpty => packs.isEmpty;

  /// The guides for every chapter that [passage] covers, in order, from the
  /// first pack that has each chapter.
  List<ChapterGuide> forPassage(Passage passage) {
    if (packs.isEmpty) return const [];
    final result = <ChapterGuide>[];
    for (final key in chapterKeys(passage)) {
      for (final pack in packs) {
        if (pack.chapters[key] case final guide?) {
          result.add(guide);
          break;
        }
      }
    }
    return result;
  }
}

/// Keys (`GEN.1`) of the chapters a passage covers. A range that crosses
/// into another book covers the rest of the first book and the start of the
/// last one.
List<String> chapterKeys(Passage passage) {
  final end = passage.end;
  if (passage.isWholeChapter || end == null) {
    return ['${passage.book.code}.${passage.chapter}'];
  }
  if (end.book.code == passage.book.code) {
    return [
      for (var c = passage.chapter; c <= end.chapter; c++)
        '${passage.book.code}.$c',
    ];
  }
  return [
    for (var c = passage.chapter; c <= passage.book.chapterCount; c++)
      '${passage.book.code}.$c',
    for (var c = 1; c <= end.chapter; c++) '${end.book.code}.$c',
  ];
}
