// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import 'annotations.dart';
import 'label.dart';

/// Asks for a label name. Returns the name, or null when cancelled.
Future<String?> askLabelName(
  BuildContext context, {
  required String title,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _LabelNameDialog(title: title, initial: initial),
);

/// Makes a new label from a name the reader types. Returns it, or null when
/// cancelled or no label could be made.
Future<Label?> createLabelWithDialog(
  BuildContext context,
  Annotations annotations,
) async {
  final name = await askLabelName(context, title: 'New label');
  if (name == null || !context.mounted) return null;
  final label = annotations.createLabel(name);
  if (label == null && cleanLabelName(name).isNotEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('You have the most labels allowed.')),
    );
  }
  return label;
}

class _LabelNameDialog extends StatefulWidget {
  const _LabelNameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_LabelNameDialog> createState() => _LabelNameDialogState();
}

class _LabelNameDialogState extends State<_LabelNameDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_text.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('label-name-field'),
        controller: _text,
        autofocus: true,
        maxLength: maxLabelNameLength,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Label name'),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

/// Lists labels, to add, rename and delete them.
class LabelsPage extends StatelessWidget {
  const LabelsPage({super.key, required this.annotations});

  final Annotations annotations;

  Future<void> _rename(BuildContext context, Label label) async {
    final name = await askLabelName(
      context,
      title: 'Rename label',
      initial: label.name,
    );
    if (name == null || !context.mounted) return;
    if (!annotations.renameLabel(label.id, name) &&
        cleanLabelName(name).isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Another label has that name.')),
      );
    }
  }

  Future<void> _delete(BuildContext context, Label label) async {
    final uses = annotations.labelUseCount(label.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Delete "${label.name}"?'),
        content: Text(
          uses == 0
              ? 'No verses have this label.'
              : 'It will be taken off ${uses == 1 ? '1 verse' : '$uses verses'}. '
                    'Bookmarks, highlights and notes stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok ?? false) annotations.deleteLabel(label.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Labels')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('label-add'),
        onPressed: () => createLabelWithDialog(context, annotations),
        icon: const Icon(Icons.add),
        label: const Text('New label'),
      ),
      body: ListenableBuilder(
        listenable: annotations,
        builder: (context, _) {
          final labels = annotations.labels;
          if (labels.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No labels yet. Labels group verses, such as "Promises" '
                  'or "Prayer". Add one here or when you tap a verse.',
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final label in labels)
                ListTile(
                  leading: const Icon(Icons.label_outline),
                  title: Text(label.name),
                  subtitle: Text(_verseCount(annotations, label)),
                  onTap: () => _rename(context, label),
                  trailing: IconButton(
                    tooltip: 'Delete label',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(context, label),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

String _verseCount(Annotations annotations, Label label) {
  final n = annotations.labelUseCount(label.id);
  return n == 1 ? '1 verse' : '$n verses';
}
