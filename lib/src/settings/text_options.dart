// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../reader/reading_style.dart';
import '../study/strongs_inline.dart' show StrongsDisplay;
import 'app_settings.dart';

/// Opens every choice about how the Bible text looks in a sheet that leaves
/// the top of the text in view, so each change can be seen at once.
Future<void> showTextOptions(BuildContext context, AppSettings settings) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      // The text behind stays bright enough to judge.
      barrierColor: Colors.black26,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      builder: (_) => SafeArea(child: TextOptions(settings: settings)),
    );

/// The choices in [showTextOptions].
class TextOptions extends StatelessWidget {
  const TextOptions({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final theme = Theme.of(context);
      final style = settings.readingStyle;
      void set(ReadingStyle value) => settings.readingStyle = value;

      Widget slider(
        String key,
        String label,
        String value,
        Slider Function(Key key) build,
      ) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$label: $value', style: theme.textTheme.bodyLarge),
            build(ValueKey(key)),
          ],
        ),
      );

      Widget choice<T extends Object>(
        String key,
        String label,
        List<(T, String)> options,
        T selected,
        ValueChanged<T> onPick,
      ) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 6),
            SegmentedButton<T>(
              key: ValueKey(key),
              showSelectedIcon: false,
              segments: [
                for (final (value, text) in options)
                  ButtonSegment(value: value, label: Text(text)),
              ],
              selected: {selected},
              onSelectionChanged: (s) => onPick(s.single),
            ),
          ],
        ),
      );

      Widget toggle(
        String key,
        String label,
        String? detail,
        bool value,
        ValueChanged<bool> onChanged,
      ) => SwitchListTile(
        key: ValueKey(key),
        title: Text(label),
        subtitle: detail == null ? null : Text(detail),
        value: value,
        onChanged: onChanged,
      );

      return ListView(
        key: const ValueKey('text-options'),
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Text options',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  key: const ValueKey('text-options-reset'),
                  onPressed: () {
                    settings.textSize = defaultTextSize;
                    set(const ReadingStyle());
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
          ),
          slider(
            'options-text-size',
            'Text size',
            '${settings.textSize.toInt()}',
            (key) => Slider(
              key: key,
              value: settings.textSize,
              min: minTextSize,
              max: maxTextSize,
              divisions: (maxTextSize - minTextSize).toInt(),
              onChanged: (v) => settings.textSize = v,
            ),
          ),
          slider(
            'options-spacing',
            'Line spacing',
            style.spacing.toStringAsFixed(1),
            (key) => Slider(
              key: key,
              value: style.spacing,
              min: ReadingStyle.minSpacing,
              max: ReadingStyle.maxSpacing,
              divisions: 12,
              onChanged: (v) =>
                  set(style.copyWith(spacing: (v * 10).round() / 10)),
            ),
          ),
          choice(
            'options-typeface',
            'Typeface',
            const [(false, 'Standard'), (true, 'Book')],
            style.serif,
            (v) => set(style.copyWith(serif: v)),
          ),
          choice(
            'options-margin',
            'Margins',
            [for (final m in TextMargin.values) (m, m.label)],
            style.margin,
            (v) => set(style.copyWith(margin: v)),
          ),
          choice(
            'options-strongs',
            "Strong's numbers",
            const [
              (StrongsDisplay.numbers, 'Numbers'),
              (StrongsDisplay.words, 'Underline'),
              (StrongsDisplay.off, 'Off'),
            ],
            settings.strongsDisplay,
            (v) => settings.strongsDisplay = v,
          ),
          toggle(
            'options-justify',
            'Straight right edge',
            null,
            style.justify,
            (v) => set(style.copyWith(justify: v)),
          ),
          toggle(
            'options-numbers',
            'Verse numbers',
            null,
            style.verseNumbers,
            (v) => set(style.copyWith(verseNumbers: v)),
          ),
          toggle(
            'options-lines',
            'Each verse on its own line',
            null,
            style.versePerLine,
            (v) => set(style.copyWith(versePerLine: v)),
          ),
          toggle(
            'options-headings',
            'Section headings',
            null,
            style.headings,
            (v) => set(style.copyWith(headings: v)),
          ),
          toggle(
            'options-notes',
            'Footnotes and cross references',
            'In downloaded and imported Bibles that have them',
            style.notes,
            (v) => set(style.copyWith(notes: v)),
          ),
        ],
      );
    },
  );
}
