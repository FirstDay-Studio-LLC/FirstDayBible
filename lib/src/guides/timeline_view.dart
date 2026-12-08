// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chapter_guide.dart';

/// The years the timeline bar shows at least: Abraham to the end of the
/// New Testament. It widens to fit events outside this span.
const int timelineStartYear = -2200;
const int timelineEndYear = 100;

/// [events] in date order, without repeats (the same title and year).
List<GuideEvent> sortedTimelineEvents(Iterable<GuideEvent> events) {
  final seen = <String>{};
  final unique = [
    for (final e in events)
      if (seen.add('${e.year}|${e.title}')) e,
  ];
  // List.sort is not stable; keep the reading's order for equal years.
  final indexed = unique.indexed.toList()
    ..sort((a, b) {
      final byYear = a.$2.year.compareTo(b.$2.year);
      return byYear != 0 ? byYear : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in indexed) e];
}

/// Where [year] falls between [start] and [end], from 0 to 1. Counts the
/// missing year 0, so 1 BC and AD 1 are one year apart.
double timelineFraction(int year, int start, int end) {
  int linear(int y) => y < 0 ? y + 1 : y;
  final s = linear(start);
  final span = linear(end) - s;
  if (span <= 0) return 0;
  return ((linear(year) - s) / span).clamp(0.0, 1.0);
}

/// The events of a reading on a bar of Bible history, then listed in date
/// order.
class TimelineView extends StatelessWidget {
  const TimelineView({super.key, required this.events});

  final List<GuideEvent> events;

  @override
  Widget build(BuildContext context) {
    final sorted = sortedTimelineEvents(events);
    if (sorted.isEmpty) return const SizedBox.shrink();
    final start = math.min(timelineStartYear, sorted.first.year);
    final end = math.max(timelineEndYear, sorted.last.year);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 44,
            child: CustomPaint(
              painter: _TimelinePainter(
                years: [for (final e in sorted) e.year],
                start: start,
                end: end,
                barColor: scheme.surfaceContainerHighest,
                markColor: scheme.primary,
                textStyle: textTheme.labelSmall!.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        for (final (i, e) in sorted.indexed)
          ListTile(
            key: ValueKey('event-$i'),
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 84,
              child: Text(e.yearLabel, style: textTheme.labelLarge),
            ),
            title: Text(e.title),
            subtitle: e.text == null ? null : Text(e.text!),
          ),
      ],
    );
  }
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.years,
    required this.start,
    required this.end,
    required this.barColor,
    required this.markColor,
    required this.textStyle,
  });

  final List<int> years;
  final int start;
  final int end;
  final Color barColor;
  final Color markColor;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    const barTop = 6.0;
    const barHeight = 12.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Offset(0, barTop) & Size(size.width, barHeight),
        const Radius.circular(6),
      ),
      Paint()..color = barColor,
    );
    // Ticks every 500 years (1000 on a long bar), labelled 2000 BC ... AD 1.
    final step = end - start > 3000 ? 1000 : 500;
    final tick = Paint()..color = textStyle.color ?? markColor;
    for (var y = (start ~/ step) * step; y <= end; y += step) {
      final year = y == 0 ? 1 : y;
      if (year < start) continue;
      final x = timelineFraction(year, start, end) * size.width;
      canvas.drawLine(
        Offset(x, barTop + barHeight),
        Offset(x, barTop + barHeight + 4),
        tick,
      );
      final label = TextPainter(
        text: TextSpan(text: formatTimelineYear(year), style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final left = (x - label.width / 2).clamp(0.0, size.width - label.width);
      label.paint(canvas, Offset(left, barTop + barHeight + 5));
    }
    final mark = Paint()..color = markColor;
    for (final y in years) {
      final x = timelineFraction(y, start, end) * size.width;
      canvas.drawCircle(Offset(x, barTop + barHeight / 2), 5, mark);
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter old) =>
      old.years.length != years.length ||
      !Iterable<int>.generate(years.length)
          .every((i) => old.years[i] == years[i]) ||
      old.start != start ||
      old.end != end ||
      old.barColor != barColor ||
      old.markColor != markColor ||
      old.textStyle != textStyle;
}
