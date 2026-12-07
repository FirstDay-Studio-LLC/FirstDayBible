// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';

/// Appearance settings: light/dark, accent colour and Bible text size.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings});

  final AppSettings settings;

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
                  style: theme.textTheme.bodyLarge!.copyWith(
                    fontSize: settings.textSize,
                    height: 1.6,
                  ),
                ),
              ),
            ],
          );
        },
      ),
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
