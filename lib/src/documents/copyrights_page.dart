// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import '../sword/sword_repository.dart';
import 'library.dart';

/// Lists every Bible and resource in the app with its copyright and
/// licence; tapping one shows the full notice.
class CopyrightsPage extends StatelessWidget {
  const CopyrightsPage({
    super.key,
    this.documents = bundledDocuments,
    this.swordStore,
  });

  final List<LibraryDocument> documents;
  final SwordModuleStore? swordStore;

  @override
  Widget build(BuildContext context) {
    final store = swordStore;
    if (store == null) return _buildContent(context, documents);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => _buildContent(context, [
        ...documents,
        for (final mod in store.installedModules)
          mod.toLibraryDocument(installed: true),
      ]),
    );
  }

  Widget _buildContent(BuildContext context, List<LibraryDocument> items) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Copyrights')),
      body: ListView(
        key: const ValueKey('copyrights-list'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text(
              'Every Bible and study resource in FirstDay Bible is in the '
              'public domain or shared under an open licence. Each one is '
              'listed here with who made it and the terms it is used under. '
              'Tap one to see its full notice.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          const Divider(height: 1),
          for (final doc in items) ...[
            ListTile(
              key: ValueKey('copyright-${doc.id}'),
              title: Text(
                '${doc.abbreviation} - ${doc.title}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(doc.licence),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CopyrightDetailPage(document: doc),
                ),
              ),
            ),
            const Divider(height: 1),
          ],
          ListTile(
            key: const ValueKey('copyright-app'),
            title: const Text(
              'FirstDay Bible app',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('GPL-3.0-or-later'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CopyrightDetailPage(document: _app),
              ),
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

const LibraryDocument _app = LibraryDocument(
  id: 'app',
  abbreviation: 'App',
  title: 'FirstDay Bible',
  type: DocumentType.addOn,
  language: DocumentLanguage.english,
  publisher: 'FirstDay Studio LLC',
  licence: 'GPL-3.0-or-later',
  copyright:
      'Copyright (C) 2026 FirstDay Studio LLC.\n\n'
      'FirstDay Bible is free software: you can redistribute it and/or '
      'modify it under the terms of the GNU General Public License as '
      'published by the Free Software Foundation, either version 3 of the '
      'License, or (at your option) any later version.\n\n'
      'It is distributed in the hope that it will be useful, but WITHOUT ANY '
      'WARRANTY; without even the implied warranty of MERCHANTABILITY or '
      'FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License '
      'for more details: https://www.gnu.org/licenses/gpl-3.0.html\n\n'
      'The Bibles and study resources keep their own licences, listed on the '
      'Copyrights page.',
  source: 'https://github.com/FirstDay-Studio-LLC/FirstDayBible',
);

/// The full copyright notice of one document.
class CopyrightDetailPage extends StatelessWidget {
  const CopyrightDetailPage({super.key, required this.document});

  final LibraryDocument document;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: Text(document.abbreviation)),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(document.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(document.publisher, style: muted),
            const SizedBox(height: 16),
            Text('Licence', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(document.licence, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text('Copyright', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(document.copyright, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text('Source', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(document.source, style: muted),
          ],
        ),
      ),
    );
  }
}
