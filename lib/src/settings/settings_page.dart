// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../ai/ai_account.dart';
import '../ai/ai_settings_page.dart';
import '../reminder/daily_reminder.dart';
import '../study/lexicon_format.dart' show StrongsDictionary;
import '../study/strongs_inline.dart' show StrongsDisplay;
import 'app_settings.dart';
import 'text_options.dart';

/// Appearance settings (light/dark, accent colour and Bible text size) and
/// the daily reading reminder.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.reminder,
    this.ai,
  });

  final AppSettings settings;
  final DailyReminder reminder;

  /// The reader's own AI; null leaves it out.
  final AiAccount? ai;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final theme = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const _Header('Theme'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  key: const ValueKey('theme-mode'),
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Phone'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (s) => settings.themeMode = s.single,
                ),
              ),
              SwitchListTile(
                key: const ValueKey('black-background'),
                title: const Text('Absolute black background'),
                subtitle: const Text('Used whenever the app is dark'),
                value: settings.blackBackground,
                onChanged: (v) => settings.blackBackground = v,
              ),
              const _Header('Accent color'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final choice in AccentChoice.values)
                      _AccentSwatch(
                        choice: choice,
                        selected: choice == settings.accent,
                        onTap: () => settings.accent = choice,
                      ),
                  ],
                ),
              ),
              const _Header('Text size'),
              Row(
                children: [
                  const SizedBox(width: 16),
                  const Icon(Icons.text_decrease),
                  Expanded(
                    child: Slider(
                      key: const ValueKey('text-size'),
                      value: settings.textSize,
                      min: minTextSize,
                      max: maxTextSize,
                      divisions: (maxTextSize - minTextSize).toInt(),
                      label: settings.textSize.toInt().toString(),
                      onChanged: (v) => settings.textSize = v,
                    ),
                  ),
                  const Icon(Icons.text_increase),
                  const SizedBox(width: 16),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Text(
                  'This is how the Bible text will look.',
                  key: const ValueKey('text-size-preview'),
                  style: settings.readingStyle.apply(
                    theme.textTheme.bodyLarge!.copyWith(
                      fontSize: settings.textSize,
                    ),
                  ),
                ),
              ),
              ListTile(
                key: const ValueKey('text-options-tile'),
                leading: const Icon(Icons.format_size),
                title: const Text('All text options'),
                subtitle: const Text(
                  'Spacing, typeface, margins, verse numbers and more',
                ),
                onTap: () => showTextOptions(context, settings),
              ),
              const _Header('Choosing a passage'),
              SwitchListTile(
                key: const ValueKey('pick-verse'),
                title: const Text('Choose a verse too'),
                subtitle: const Text(
                  'After the book and chapter, pick the verse to jump to',
                ),
                value: settings.pickVerse,
                onChanged: (v) => settings.pickVerse = v,
              ),
              SwitchListTile(
                key: const ValueKey('swipe-chapters'),
                title: const Text('Swipe to change chapter'),
                subtitle: const Text(
                  'Swipe left for the next chapter, right for the previous',
                ),
                value: settings.swipeChapters,
                onChanged: (v) => settings.swipeChapters = v,
              ),
              ListTile(
                title: const Text('Book order'),
                subtitle: SegmentedButton<bool>(
                  key: const ValueKey('book-order'),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.east),
                      label: Text('Across'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.south),
                      label: Text('Down'),
                    ),
                  ],
                  selected: {settings.booksDownColumns},
                  onSelectionChanged: (v) =>
                      settings.booksDownColumns = v.first,
                ),
              ),
              const _Header("Strong's numbers"),
              ListTile(
                title: const Text('Show in the text, in Bibles that have them'),
                subtitle: SegmentedButton<StrongsDisplay>(
                  key: const ValueKey('strongs-display'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: StrongsDisplay.numbers,
                      label: Text('Numbers'),
                    ),
                    ButtonSegment(
                      value: StrongsDisplay.words,
                      label: Text('Underline'),
                    ),
                    ButtonSegment(
                      value: StrongsDisplay.off,
                      label: Text('Off'),
                    ),
                  ],
                  selected: {settings.strongsDisplay},
                  onSelectionChanged: (v) => settings.strongsDisplay = v.single,
                ),
              ),
              for (final d in StrongsDictionary.values)
                ListTile(
                  key: ValueKey('strongs-dictionary-${d.name}'),
                  title: Text(d.label),
                  subtitle: Text(d.description),
                  trailing: settings.strongsDictionary == d
                      ? const Icon(Icons.check)
                      : null,
                  selected: settings.strongsDictionary == d,
                  onTap: () => settings.strongsDictionary = d,
                ),
              if (ai case final ai?) ...[
                const _Header('AI'),
                ListTile(
                  key: const ValueKey('ai-tile'),
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('Your own AI'),
                  subtitle: const Text('Bring Claude, Gemini or ChatGPT'),
                  onTap: () => AiSettingsPage.open(context, ai),
                ),
              ],
              const _Header('Daily reminder'),
              ReminderSettings(reminder: reminder),
            ],
          );
        },
      ),
    );
  }
}

/// Turns the daily reading reminder on or off and sets its time.
class ReminderSettings extends StatelessWidget {
  const ReminderSettings({super.key, required this.reminder});

  final DailyReminder reminder;

  Future<void> _toggle(BuildContext context, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await reminder.setEnabled(on);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are turned off for FirstDay Bible. Allow them in '
            "the phone's settings to get a daily reminder.",
          ),
        ),
      );
    }
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: reminder.time.hour,
        minute: reminder.time.minute,
      ),
      helpText: 'Remind me at',
    );
    if (picked == null) return;
    await reminder.setTime(ReminderTime(picked.hour, picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: reminder,
      builder: (context, _) {
        final time = TimeOfDay(
          hour: reminder.time.hour,
          minute: reminder.time.minute,
        ).format(context);
        return Column(
          children: [
            SwitchListTile(
              key: const ValueKey('reminder-switch'),
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Remind me to read each day'),
              subtitle: const Text(
                'A notification from the phone itself. Nothing is sent '
                'over the internet.',
              ),
              value: reminder.enabled,
              onChanged: (on) => _toggle(context, on),
            ),
            ListTile(
              key: const ValueKey('reminder-time'),
              leading: const Icon(Icons.schedule),
              enabled: reminder.enabled,
              title: const Text('Time'),
              trailing: Text(time),
              onTap: () => _pickTime(context),
            ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.choice,
    required this.selected,
    required this.onTap,
  });

  final AccentChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: '${choice.label} accent',
      excludeSemantics: true,
      child: Tooltip(
        message: choice.label,
        child: InkWell(
          key: ValueKey('accent-${choice.name}'),
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: choice.color,
              shape: BoxShape.circle,
              border: selected ? Border.all(color: outline, width: 3) : null,
            ),
            child: selected
                ? const Icon(Icons.check, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}
