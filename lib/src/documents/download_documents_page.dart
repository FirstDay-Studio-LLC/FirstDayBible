// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../sword/sword_conf.dart';
import '../sword/sword_repository.dart';
import 'copyrights_page.dart';
import 'installed_modules_page.dart';
import 'library.dart';
import 'study_data.dart';
import 'type_filter_bar.dart';

typedef _DownloadItem = ({
  LibraryDocument doc,
  SwordCatalogEntry? catalogEntry,
  SwordConf? installedConf,
});

/// The document library: every Bible, dictionary and add-on the app has,
/// filtered by language and type and searchable by name. Installed ones
/// are ticked. Public-domain and open-licensed SWORD modules can be browsed
/// and installed from online repositories.
class DownloadDocumentsPage extends StatefulWidget {
  const DownloadDocumentsPage({
    super.key,
    this.documents = bundledDocuments,
    this.swordStore,
    this.repository,
    this.initialType,
    this.studyData,
  });

  final List<LibraryDocument> documents;
  final SwordModuleStore? swordStore;
  final SwordRepositoryClient? repository;
  final DocumentType? initialType;

  /// Downloaded study data; the app's own store when null.
  final StudyDataStore? studyData;

  @override
  State<DownloadDocumentsPage> createState() => _DownloadDocumentsPageState();
}

class _DownloadDocumentsPageState extends State<DownloadDocumentsPage> {
  DocumentLanguage? _language = DocumentLanguage.english;
  late DocumentType? _type = widget.initialType;
  bool _searching = false;
  bool _loadingCatalog = false;
  String? _catalogError;
  List<SwordCatalogEntry>? _catalog;

  /// True while [_catalog] holds only the FirstDay website's module list.
  bool _catalogIsList = false;

  late final SwordRepositoryClient _repository =
      widget.repository ?? SwordRepositoryClient.standard();
  final TextEditingController _query = TextEditingController();

  late final StudyDataStore _studyData =
      widget.studyData ?? StudyDataStore.instance;

  @override
  void initState() {
    super.initState();
    widget.swordStore?.addListener(_onStoreChanged);
    _studyData.addListener(_onStoreChanged);
    unawaited(_studyData.load());
  }

  /// Downloaded study data for [doc] that can be uninstalled.
  StudyData? _removableStudyData(LibraryDocument doc) {
    final data = StudyData.forDocument(doc.id);
    if (data == null || data.bundled || !_studyData.isInstalled(data)) {
      return null;
    }
    return data;
  }

  /// Whether [doc] comes with the app, so it can't be uninstalled.
  bool _isBuiltIn(LibraryDocument doc) =>
      _isInstalled(doc) &&
      widget.swordStore?.moduleById(doc.id) == null &&
      _removableStudyData(doc) == null;

  Future<void> _uninstallStudyData(LibraryDocument doc, StudyData data) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await askToUninstall(context, doc.abbreviation, doc.title)) return;
    try {
      await _studyData.remove(data);
      messenger.showSnackBar(
        SnackBar(content: Text('Uninstalled ${doc.title}.')),
      );
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not uninstall ${doc.title}.')),
      );
    }
  }

  /// Whether [doc] is on this device: study data that is bundled or
  /// downloaded, an installed module, or a document that comes with the app.
  bool _isInstalled(LibraryDocument doc) {
    final data = StudyData.forDocument(doc.id);
    if (data != null) return _studyData.isInstalled(data);
    // A document that comes with the app is installed even when no module
    // of that id is.
    return (widget.swordStore?.isInstalled(doc.id) ?? false) || doc.installed;
  }

  @override
  void dispose() {
    widget.swordStore?.removeListener(_onStoreChanged);
    _studyData.removeListener(_onStoreChanged);
    _query.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  List<_DownloadItem> get _allEntries {
    final store = widget.swordStore;
    final seenIds = <String>{for (final d in widget.documents) d.id};
    final items = <_DownloadItem>[
      for (final d in widget.documents)
        (doc: d, catalogEntry: null, installedConf: null),
    ];

    if (store != null) {
      for (final conf in store.installedModules) {
        if (!seenIds.add(conf.id)) continue;
        items.add((
          doc: conf.toLibraryDocument(installed: true),
          catalogEntry: null,
          installedConf: conf,
        ));
      }
    }

    if (_catalog case final catalog?) {
      for (final entry in catalog) {
        if (!seenIds.add(entry.conf.id)) continue;
        final isInst = store?.isInstalled(entry.conf.id) ?? false;
        items.add((
          doc: entry.conf.toLibraryDocument(
            installed: isInst,
            recommended: entry.recommended,
          ),
          catalogEntry: entry,
          installedConf: null,
        ));
      }
    }
    return items;
  }

  /// Everything that fits the language and search, whatever its type.
  List<_DownloadItem> get _matching => [
    for (final item in _allEntries)
      // Modules on the device are listed whatever language is picked, so
      // an imported module can always be found and uninstalled.
      if ((_language == null ||
              item.doc.language == _language ||
              (widget.swordStore?.isInstalled(item.doc.id) ?? false)) &&
          item.doc.matches(_query.text))
        item,
  ];

  List<_DownloadItem> _shownOf(List<_DownloadItem> matching) {
    final list = [
      for (final item in matching)
        if (_type == null || item.doc.type == _type) item,
    ];
    return [
      ...list.where((d) => d.doc.recommended),
      ...list.where((d) => !d.doc.recommended),
    ];
  }

  /// Shown when nothing fits the filters. Commentaries and more Bibles are
  /// only listed once the online library is loaded, so point to it.
  String get _emptyText {
    final canBrowse =
        widget.swordStore != null &&
        _catalog == null &&
        (_type == DocumentType.bible ||
            _type == DocumentType.commentary ||
            _type == DocumentType.dictionary);
    return canBrowse
        ? 'No ${_type!.plural.toLowerCase()} match on this device. Tap '
              '"Browse online modules" below to find some to download.'
        : 'No documents match.';
  }

  /// Loads the FirstDay module list, or with [everything] (or when the list
  /// can't be reached) the full CrossWire and eBible.org catalogues too.
  Future<void> _browseOnline({bool everything = false}) async {
    setState(() {
      _loadingCatalog = true;
      _catalogError = null;
    });
    try {
      final repo = _repository;
      var list = const <SwordCatalogEntry>[];
      if (repo.hasModuleList) {
        try {
          list = await repo.fetchModuleList();
        } on Object {
          // Fall back to the repositories below.
        }
      }
      final fromListOnly = list.isNotEmpty && !everything;
      final catalog = fromListOnly
          ? list
          : [
              ...list,
              for (final e in await repo.fetchCatalog())
                if (!list.any((l) => l.conf.id == e.conf.id)) e,
            ];
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _catalogIsList = fromListOnly;
        if (catalog.isEmpty) {
          _catalogError = 'No open-licensed SWORD modules were listed.';
        }
      });
    } on Object {
      if (!mounted) return;
      setState(
        () => _catalogError =
            'The library could not be loaded. Check the internet connection '
            'and try again.',
      );
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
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

  Future<void> _installSwordModule({
    required SwordModuleStore store,
    required SwordCatalogEntry entry,
    required LibraryDocument doc,
    required BuildContext sheetContext,
    required ScaffoldMessengerState messenger,
    required VoidCallback onFailure,
  }) async {
    try {
      final module = await _repository.downloadModule(entry);
      await store.installFromFiles(module.conf, module.files);
      if (sheetContext.mounted) Navigator.of(sheetContext).pop();
      messenger.showSnackBar(SnackBar(content: Text('Installed ${doc.id}.')));
    } on Object {
      onFailure();
      messenger.showSnackBar(
        SnackBar(content: Text('Could not install ${doc.id}.')),
      );
    }
  }

  /// Runs [remove] from the details sheet and closes it, saying so when it
  /// didn't work.
  Future<void> _uninstall(
    Future<void> Function() remove, {
    required String title,
    required BuildContext sheetContext,
    required ScaffoldMessengerState messenger,
  }) async {
    try {
      await remove();
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not uninstall $title.')),
      );
    }
    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
  }

  void _showDetails(LibraryDocument doc, {SwordCatalogEntry? catalogEntry}) {
    final store = widget.swordStore;
    final messenger = ScaffoldMessenger.of(context);
    var working = false;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final theme = Theme.of(sheetContext);
            final isInstalled = _isInstalled(doc);
            final studyData = StudyData.forDocument(doc.id);
            return SingleChildScrollView(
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
                  if (_isBuiltIn(doc)) ...[
                    const SizedBox(height: 8),
                    Text(
                      "Comes with the app, so it can't be uninstalled.",
                      key: const ValueKey('built-in-note'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isInstalled ? Icons.check_circle : Icons.download,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                !isInstalled
                                    ? 'Not installed'
                                    : _isBuiltIn(doc)
                                    ? 'Built in'
                                    : 'Installed',
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.of(sheetContext).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      CopyrightDetailPage(document: doc),
                                ),
                              ),
                              child: const Text('Copyright'),
                            ),
                            if (studyData != null && !isInstalled)
                              FilledButton(
                                key: ValueKey('download-${doc.id}'),
                                onPressed: working
                                    ? null
                                    : () async {
                                        setSheetState(() => working = true);
                                        try {
                                          await _studyData.download(studyData);
                                          if (sheetContext.mounted) {
                                            Navigator.of(sheetContext).pop();
                                          }
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Downloaded ${doc.title}.',
                                              ),
                                            ),
                                          );
                                        } on Object {
                                          if (sheetContext.mounted) {
                                            setSheetState(
                                              () => working = false,
                                            );
                                          }
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Could not download ${doc.title}.',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                child: Text(
                                  working
                                      ? 'Downloading...'
                                      : 'Download (${studyData.sizeLabel})',
                                ),
                              ),
                            if (studyData != null &&
                                isInstalled &&
                                !studyData.bundled)
                              TextButton(
                                key: ValueKey('remove-${doc.id}'),
                                onPressed: working
                                    ? null
                                    : () async {
                                        setSheetState(() => working = true);
                                        await _uninstall(
                                          () => _studyData.remove(studyData),
                                          title: doc.title,
                                          sheetContext: sheetContext,
                                          messenger: messenger,
                                        );
                                      },
                                child: const Text('Uninstall'),
                              ),
                            if (store != null &&
                                !isInstalled &&
                                catalogEntry != null)
                              FilledButton(
                                key: ValueKey('install-sword-${doc.id}'),
                                onPressed: working
                                    ? null
                                    : () async {
                                        setSheetState(() => working = true);
                                        await _installSwordModule(
                                          store: store,
                                          entry: catalogEntry,
                                          doc: doc,
                                          sheetContext: sheetContext,
                                          messenger: messenger,
                                          onFailure: () {
                                            if (sheetContext.mounted) {
                                              setSheetState(
                                                () => working = false,
                                              );
                                            }
                                          },
                                        );
                                      },
                                child: Text(
                                  working ? 'Installing...' : 'Install',
                                ),
                              ),
                            if (store != null && store.isInstalled(doc.id))
                              TextButton(
                                key: ValueKey('remove-sword-${doc.id}'),
                                onPressed: working
                                    ? null
                                    : () async {
                                        setSheetState(() => working = true);
                                        await _uninstall(
                                          () => store.remove(doc.id),
                                          title: doc.title,
                                          sheetContext: sheetContext,
                                          messenger: messenger,
                                        );
                                      },
                                child: const Text('Uninstall'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matching = _matching;
    final shown = _shownOf(matching);
    final String footerText;
    if (widget.swordStore == null) {
      footerText = 'Everything above comes with the app and works offline.';
    } else {
      footerText =
          'Download more Bibles, commentaries and dictionaries from the '
          'FirstDay list, or from the CrossWire and eBible.org SWORD '
          'libraries. Only open and public-domain modules are listed.';
    }
    final String browseLabel;
    if (_loadingCatalog) {
      browseLabel = 'Loading library...';
    } else if (_catalog == null) {
      browseLabel = 'Browse online modules';
    } else {
      browseLabel = 'Refresh library';
    }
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
            : const Text('Manage Modules'),
        actions: [
          if (widget.swordStore case final store?)
            IconButton(
              key: const ValueKey('installed-modules-button'),
              tooltip: 'Installed modules',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => InstalledModulesPage(swordStore: store),
                ),
              ),
            ),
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
              ],
            ),
          ),
          const SizedBox(height: 4),
          TypeFilterBar(
            counts: countTypes(matching.map((item) => item.doc.type)),
            // Shown even when empty: there are more to download.
            always: const {
              DocumentType.bible,
              DocumentType.commentary,
              DocumentType.dictionary,
              DocumentType.study,
            },
            selected: _type,
            onSelected: (type) => setState(() => _type = type),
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
          for (final item in shown)
            ListTile(
              key: ValueKey('document-${item.doc.id}'),
              leading: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(item.doc.type.icon),
                  if (item.doc.recommended)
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
                item.doc.title.startsWith(item.doc.abbreviation)
                    ? item.doc.title
                    : '${item.doc.abbreviation} ${item.doc.title}',
              ),
              subtitle: Text.rich(
                TextSpan(
                  children: [
                    if (item.doc.recommended)
                      const TextSpan(
                        text: 'Recommended! · ',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    TextSpan(
                      text:
                          '${item.doc.language.label} · ${item.doc.publisher}',
                    ),
                  ],
                ),
              ),
              trailing: widget.swordStore?.moduleById(item.doc.id) != null
                  ? IconButton(
                      key: ValueKey('uninstall-${item.doc.id}'),
                      tooltip: 'Uninstall ${item.doc.id}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => unawaited(
                        confirmAndUninstallModule(
                          context,
                          widget.swordStore!,
                          widget.swordStore!.moduleById(item.doc.id)!,
                        ),
                      ),
                    )
                  : _removableStudyData(item.doc) != null
                  ? IconButton(
                      key: ValueKey('uninstall-${item.doc.id}'),
                      tooltip: 'Uninstall ${item.doc.title}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => unawaited(
                        _uninstallStudyData(
                          item.doc,
                          _removableStudyData(item.doc)!,
                        ),
                      ),
                    )
                  : _isInstalled(item.doc)
                  ? Tooltip(
                      message: 'Comes with the app',
                      child: Icon(
                        Icons.lock_outline,
                        key: ValueKey('built-in-${item.doc.id}'),
                        semanticLabel: 'built in',
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  : const Icon(Icons.download_outlined),
              onTap: () =>
                  _showDetails(item.doc, catalogEntry: item.catalogEntry),
            ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _emptyText,
                key: const ValueKey('no-documents'),
                textAlign: TextAlign.center,
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card.outlined(
              key: const ValueKey('downloads-coming'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.cloud_download_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            footerText,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    if (widget.swordStore != null) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        key: const ValueKey('browse-sword-button'),
                        onPressed: _loadingCatalog ? null : _browseOnline,
                        icon: const Icon(Icons.cloud_download_outlined),
                        label: Text(browseLabel),
                      ),
                      if (_catalogIsList && !_loadingCatalog) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          key: const ValueKey('browse-all-sword-button'),
                          onPressed: () => _browseOnline(everything: true),
                          child: const Text(
                            'Show everything from CrossWire and eBible.org',
                          ),
                        ),
                      ],
                      if (_catalogError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _catalogError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                    ],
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
        Flexible(child: Text(label)),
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
