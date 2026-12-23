// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'study_data.dart';

/// Shown where study data failed to load. When the data just hasn't been
/// downloaded, offers the download and calls [onInstalled] once it is done;
/// for any other error shows [message].
class StudyDataErrorView extends StatefulWidget {
  const StudyDataErrorView({
    super.key,
    required this.error,
    required this.message,
    required this.onInstalled,
    this.store,
  });

  final Object? error;
  final String message;
  final VoidCallback onInstalled;

  /// Where to download to; the app's own store when null.
  final StudyDataStore? store;

  @override
  State<StudyDataErrorView> createState() => _StudyDataErrorViewState();
}

class _StudyDataErrorViewState extends State<StudyDataErrorView> {
  bool _working = false;
  bool _failed = false;

  Future<void> _download(StudyDataNotInstalled missing) async {
    setState(() {
      _working = true;
      _failed = false;
    });
    try {
      await (widget.store ?? StudyDataStore.instance).downloadAll(
        missing.files,
      );
      if (!mounted) return;
      widget.onInstalled();
    } on Object catch (e) {
      debugPrint('Study data download failed: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    if (error is! StudyDataNotInstalled) {
      return Center(child: Text(widget.message));
    }
    final theme = Theme.of(context);
    final names = error.files.map((f) => f.title).toList();
    final what = names.length == 1
        ? names.single
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_download_outlined,
              size: 48,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              '$what ${names.length == 1 ? 'is' : 'are'} a free download '
              '(${error.sizeLabel}). Once downloaded, it works offline.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('download-study-data'),
              onPressed: _working ? null : () => _download(error),
              icon: const Icon(Icons.download),
              label: Text(_working ? 'Downloading...' : 'Download'),
            ),
            if (_failed) ...[
              const SizedBox(height: 12),
              Text(
                'Could not download. Check your connection and try again.',
                style: TextStyle(color: theme.colorScheme.error),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
