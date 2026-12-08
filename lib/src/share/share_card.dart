// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'share_content.dart';

/// Width of the card in logical pixels. It is drawn at [shareImageScale],
/// so the image is 1080 pixels wide.
const double shareCardWidth = 360;

/// How many image pixels each logical pixel of the card becomes.
const double shareImageScale = 3;

/// The colors a share image can use.
enum ShareCardStyle {
  accent('Accent'),
  light('Light'),
  dark('Dark');

  const ShareCardStyle(this.label);

  final String label;

  /// Background and text color for this style, using [scheme] for the
  /// accent style.
  (Color background, Color foreground) colors(
    ColorScheme scheme,
  ) => switch (this) {
    ShareCardStyle.accent => (scheme.primary, scheme.onPrimary),
    ShareCardStyle.light => (const Color(0xFFFAF7F0), const Color(0xFF1F1F1F)),
    ShareCardStyle.dark => (const Color(0xFF1C1C1E), const Color(0xFFF2F2F2)),
  };
}

/// The picture that is shared: the verses or the day's reading, with the
/// app's name at the bottom. It has a fixed width so every image looks the
/// same on every phone.
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.content, required this.style});

  final ShareContent content;
  final ShareCardStyle style;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = style.colors(
      Theme.of(context).colorScheme,
    );
    final muted = foreground.withValues(alpha: 0.75);
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: shareCardWidth,
        color: background,
        padding: const EdgeInsets.fromLTRB(28, 32, 28, 20),
        child: DefaultTextStyle(
          style: TextStyle(color: foreground, fontSize: 16, height: 1.4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...switch (content) {
                VerseShare c => _verse(c, muted),
                DayShare c => _day(c, muted),
              },
              const SizedBox(height: 28),
              Text(
                'FirstDay Bible',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _verse(VerseShare c, Color muted) {
    final length = c.text.length;
    final size = length < 160
        ? 24.0
        : length < 400
        ? 20.0
        : length < 800
        ? 17.0
        : 15.0;
    return [
      Text(
        c.text,
        key: const ValueKey('share-card-text'),
        style: TextStyle(fontSize: size, height: 1.45, fontFamily: 'serif'),
      ),
      const SizedBox(height: 20),
      Text(
        '${c.reference} · ${c.translation}',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ];
  }

  List<Widget> _day(DayShare c, Color muted) => [
    Text(
      "Today's reading",
      style: TextStyle(color: muted, fontSize: 14, letterSpacing: 0.6),
    ),
    const SizedBox(height: 6),
    Text(
      c.planName,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
    ),
    Text(
      ['Day ${c.day} of ${c.days}', ?c.date].join(' · '),
      style: TextStyle(color: muted, fontSize: 14),
    ),
    const SizedBox(height: 20),
    for (final passage in c.passages)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          passage,
          style: const TextStyle(fontSize: 20, fontFamily: 'serif'),
        ),
      ),
  ];
}
