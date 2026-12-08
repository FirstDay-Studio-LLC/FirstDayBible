// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'copyrights_page.dart';
import 'library.dart';

/// The document library: every Bible, dictionary and add-on the app has,
/// filtered by language and type and searchable by name. Installed ones
/// are ticked. Downloading more documents comes with SWORD module support.
class DownloadDocumentsPage extends StatefulWidget {
  const DownloadDocumentsPage({super.key, this.documents = bundledDocuments});

  final List<LibraryDocument> documents;

  @override
  State<DownloadDocumentsPage> createState() => _DownloadDocumentsPageState();
}

class _DownloadDocumentsPageState extends State<DownloadDocumentsPage> {
  DocumentLanguage? _language = DocumentLanguage.english;
  DocumentType? _type;
  bool _searching = false;
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<LibraryDocument> get _shown {
    final list = [
      for (final d in widget.documents)
        if ((_language == null || d.language == _language) &&
            (_type == null || d.type == _type) &&
            d.matches(_query.text))
          d,
    ];
    // Recommended first; otherwise keep the library's order.
    return [
      ...list.where((d) => d.recommended),
      ...list.where((d) => !d.recommended),
    ];
  }

  Future<void> _pickLanguage() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => _ChoiceSheet(
        key: const ValueKey('language-sheet'),
        allLabel: 'All languages',
        allIcon: Icons.language,
        selected: _language?.index,
        options: [
          for (final l in DocumentLanguage.values) (l.label, Icons.language),
        ],
      ),
    );
    if (choice == null) return;
    setState(
      () => _language = choice < 0 ? null : DocumentLanguage.values[choice],
    );
  }

  Future<void> _pickType() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => _ChoiceSheet(
        key: const ValueKey('type-sheet'),
        allLabel: 'All types',
        allIcon: Icons.select_all,
        selected: _type?.index,
        options: [for (final t in DocumentType.values) (t.label, t.icon)],
      ),
    );
    if (choice == null) return;
    setState(() => _type = choice < 0 ? null : DocumentType.values[choice]);
  }

  void _showDetails(LibraryDocument doc) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) {
          final theme = Theme.of(context);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(doc.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '${doc.type.label} · ${doc.language.label} · '
                  '${doc.publisher}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text('Licence: ${doc.licence}'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      doc.installed ? Icons.check_circle : Icons.download,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(doc.installed ? 'Installed' : 'Not installed'),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CopyrightDetailPage(document: doc),
                        ),
                      ),
                      child: const Text('Copyright'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = _shown;
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                key: const ValueKey('documents-search'),
                controller: _query,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search documents',
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : const Text('Download Documents'),
        actions: [
          IconButton(
            key: const ValueKey('documents-search-button'),
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query.clear();
            }),
          ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterButton(
                  key: const ValueKey('language-filter'),
                  icon: Icons.language,
                  label: _language?.label ?? 'All languages',
                  onPressed: _pickLanguage,
                ),
                _FilterButton(
                  key: const ValueKey('type-filter'),
                  label: _type?.label ?? 'All types',
                  onPressed: _pickType,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              shown.length == 1 ? '1 document' : '${shown.length} documents',
              key: const ValueKey('documents-count'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final doc in shown)
            ListTile(
              key: ValueKey('document-${doc.id}'),
              leading: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(doc.type.icon),
                  if (doc.recommended)
                    Positioned(
                      right: -6,
                      bottom: -4,
                      child: Icon(
                        Icons.star,
                        size: 14,
                        color: Colors.amber.shade600,
                        semanticLabel: 'recommended',
                      ),
                    ),
                ],
              ),
              title: Text(
                doc.title.startsWith(doc.abbreviation)
                    ? doc.title
                    : '${doc.abbreviation} ${doc.title}',
              ),
              subtitle: Text.rich(
                TextSpan(
                  children: [
                    if (doc.recommended)
                      const TextSpan(
                        text: 'Recommended! · ',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    TextSpan(text: '${doc.language.label} · ${doc.publisher}'),
                  ],
                ),
              ),
              trailing: doc.installed
                  ? Icon(
                      Icons.check,
                      semanticLabel: 'installed',
                      color: theme.colorScheme.primary,
                    )
                  : const Icon(Icons.download_outlined),
              onTap: () => _showDetails(doc),
            ),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No documents match.')),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card.outlined(
              key: const ValueKey('downloads-coming'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.cloud_download_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Everything above comes with the app and works '
                        'offline. Downloading more Bibles, commentaries and '
                        'dictionaries from online module libraries is coming '
                        'in version 1.1. Only documents whose licence allows '
                        'it will be offered.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
        Text(label),
        const Icon(Icons.arrow_drop_down),
      ],
    ),
  );
}

/// A list of choices with an "All" row first; pops with the chosen index,
/// or -1 for All.
class _ChoiceSheet extends StatelessWidget {
  const _ChoiceSheet({
    super.key,
    required this.allLabel,
    required this.allIcon,
    required this.selected,
    required this.options,
  });

  final String allLabel;
  final IconData allIcon;
  final int? selected;
  final List<(String, IconData)> options;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          leading: Icon(allIcon),
          title: Text(allLabel),
          trailing: selected == null ? const Icon(Icons.check) : null,
          onTap: () => Navigator.of(context).pop(-1),
        ),
        for (final (i, (label, icon)) in options.indexed)
          ListTile(
            leading: Icon(icon),
            title: Text(label),
            trailing: selected == i ? const Icon(Icons.check) : null,
            onTap: () => Navigator.of(context).pop(i),
          ),
      ],
    ),
  );
}
