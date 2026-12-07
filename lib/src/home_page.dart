// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'reader/reader_controller.dart';
import 'reader/reader_page.dart';

/// The top-level destinations of the app.
enum HomeSection {
  read('Read', Icons.menu_book_outlined, Icons.menu_book),
  today('Today', Icons.today_outlined, Icons.today),
  study('Study', Icons.school_outlined, Icons.school),
  more('More', Icons.more_horiz_outlined, Icons.more_horiz);

  const HomeSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The home screen: one page per [HomeSection] with a navigation bar.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.bibleLoader});

  /// Loads Bible text. Tests pass a small fake; the app uses the bundled
  /// files.
  final BibleLoader? bibleLoader;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeSection _section = HomeSection.read;
  late final ReaderController _reader = ReaderController(
    loader: widget.bibleLoader,
  );

  @override
  void dispose() {
    _reader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: switch (_section) {
        HomeSection.read => ReaderPage(controller: _reader),
        _ => Scaffold(
          appBar: AppBar(title: Text(_section.label)),
          body: _ComingSoon(section: _section),
        ),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _section.index,
        onDestinationSelected: (index) =>
            setState(() => _section = HomeSection.values[index]),
        destinations: [
          for (final section in HomeSection.values)
            NavigationDestination(
              icon: Icon(section.icon),
              selectedIcon: Icon(section.selectedIcon),
              label: section.label,
            ),
        ],
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.section});

  final HomeSection section;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(section.selectedIcon, size: 48),
            const SizedBox(height: 16),
            Text(appTitle, style: textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              '${section.label} is coming soon.',
              style: textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
