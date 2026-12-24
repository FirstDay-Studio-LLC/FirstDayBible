// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// The privacy policy on the website; shown as text that can be copied.
const String privacyPolicyUrl = 'https://firstdaystudio.app/privacy/';

/// What the app does with the reader's data, in plain words. App stores ask
/// for the privacy policy inside the app as well as on its listing.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  static const _sections = [
    (
      'FirstDay Bible collects no data',
      'There are no ads, no accounts, and no analytics or tracking.',
    ),
    (
      'What stays on your device',
      'Your notes, highlights, bookmarks, reading plans, progress and '
          'settings are stored only on this device. FirstDay Studio never '
          'receives them. The motion sensor is read only while Tilt to '
          'scroll is on, and nothing from it is kept.',
    ),
    (
      'When the app goes online',
      'When you browse or download Bibles and study books, or ask your own '
          'AI. The lists '
          'come from firstdaystudio.app, crosswire.org and ebible.org, and '
          'the downloads from crosswire.org, ebible.org and github.com. Like '
          'any web request, these show your internet address to that '
          'website, but carry no notes or other information about you.',
    ),
    (
      'Your own AI',
      'FirstDay Bible has no AI of its own, and sends nothing to one unless '
          'you connect your own Claude, Gemini or ChatGPT and ask it '
          'something. Then your question, the verse, the verses around it and '
          'the earlier questions and answers on that page go straight from '
          'this device to Anthropic, Google or OpenAI, under your account '
          'with them and their privacy policy. FirstDay Studio never sees '
          'them. Your key is kept in the secure storage of this device and '
          'left out of backups.',
    ),
    (
      'Backups and sharing',
      'A backup, a verse or a picture goes only where you send it.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final (title, body) in _sections) ...[
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(body, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 20),
            ],
            Text('Full privacy policy', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(privacyPolicyUrl, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
