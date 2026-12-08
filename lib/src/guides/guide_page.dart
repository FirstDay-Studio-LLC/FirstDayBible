// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'chapter_guide.dart';
import 'place_map.dart';
import 'timeline_view.dart';

/// Summaries, quizzes, a map and a timeline for the chapters of one reading.
class ChapterGuidePage extends StatefulWidget {
  const ChapterGuidePage({
    super.key,
    required this.title,
    required this.guides,
  });

  /// Such as the passage label, `Genesis 1`.
  final String title;

  final List<ChapterGuide> guides;

  @override
  State<ChapterGuidePage> createState() => _ChapterGuidePageState();
}

class _ChapterGuidePageState extends State<ChapterGuidePage> {
  /// Chosen answer by question, keyed `chapterKey/index`.
  final Map<String, int> _chosen = {};

  int get _questionCount =>
      widget.guides.fold(0, (sum, g) => sum + g.quiz.length);

  int get _rightCount {
    var right = 0;
    for (final g in widget.guides) {
      for (final (i, q) in g.quiz.indexed) {
        if (_chosen['${g.key}/$i'] == q.answer) right++;
      }
    }
    return right;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = _questionCount;
    final answered = _chosen.length;
    final places = [
      for (final g in widget.guides)
        for (final p in g.places) (guide: g, place: p),
    ];
    final events = [for (final g in widget.guides) ...g.events];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final guide in widget.guides) ...[
            if (widget.guides.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(guide.label, style: textTheme.titleLarge),
              ),
            if (guide.summary case final summary?) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text('Summary', style: textTheme.titleMedium),
              ),
              Text(
                summary,
                key: ValueKey('summary-${guide.key}'),
                style: textTheme.bodyLarge,
              ),
            ],
            if (guide.quiz.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text('Quiz', style: textTheme.titleMedium),
              ),
            for (final (i, q) in guide.quiz.indexed)
              _QuestionCard(
                key: ValueKey('question-${guide.key}-$i'),
                number: i + 1,
                question: q,
                chosen: _chosen['${guide.key}/$i'],
                onChoose: (choice) =>
                    setState(() => _chosen['${guide.key}/$i'] = choice),
              ),
          ],
          if (total > 0) ...[
            const SizedBox(height: 12),
            Text(
              answered < total
                  ? 'Answered $answered of $total'
                  : 'You got $_rightCount of $total right.',
              key: const ValueKey('quiz-score'),
              style: textTheme.titleSmall,
            ),
            if (answered > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('quiz-reset'),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                  onPressed: () => setState(_chosen.clear),
                ),
              ),
          ],
          if (places.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Text('Map', style: textTheme.titleMedium),
            ),
            PlaceMap(
              key: const ValueKey('guide-map'),
              places: [for (final p in places) p.place],
            ),
            for (final (i, p) in places.indexed)
              ListTile(
                key: ValueKey('place-$i'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.place_outlined),
                title: Text(p.place.name),
                subtitle: p.place.verse == null
                    ? null
                    : Text('${p.guide.label}:${p.place.verse}'),
              ),
          ],
          if (events.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Text('Timeline', style: textTheme.titleMedium),
            ),
            TimelineView(key: const ValueKey('guide-timeline'), events: events),
          ],
        ],
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    super.key,
    required this.number,
    required this.question,
    required this.chosen,
    required this.onChoose,
  });

  final int number;
  final QuizQuestion question;
  final int? chosen;
  final ValueChanged<int> onChoose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final answered = chosen != null;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$number. ${question.question}', style: textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final (i, choice) in question.choices.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: OutlinedButton.icon(
                  key: ValueKey('choice-$i'),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    disabledForegroundColor: scheme.onSurface,
                    disabledBackgroundColor: i == question.answer
                        ? scheme.primaryContainer
                        : i == chosen
                        ? scheme.errorContainer
                        : null,
                  ),
                  icon: Icon(
                    !answered
                        ? Icons.radio_button_unchecked
                        : i == question.answer
                        ? Icons.check_circle
                        : i == chosen
                        ? Icons.cancel
                        : Icons.radio_button_unchecked,
                    semanticLabel: !answered
                        ? null
                        : i == question.answer
                        ? 'Right answer'
                        : i == chosen
                        ? 'Your answer, wrong'
                        : null,
                  ),
                  label: Text(choice),
                  onPressed: answered ? null : () => onChoose(i),
                ),
              ),
            if (answered) ...[
              const SizedBox(height: 6),
              Text(
                chosen == question.answer ? 'Right!' : 'Not quite.',
                style: textTheme.labelLarge,
              ),
              if (question.explanation case final explanation?)
                Text(explanation),
            ],
          ],
        ),
      ),
    );
  }
}
