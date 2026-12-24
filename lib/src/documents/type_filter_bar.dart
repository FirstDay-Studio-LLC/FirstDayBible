// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

import 'library.dart';

/// A row of chips that filters a module list by type: All, Bibles,
/// Commentaries and so on, each with how many there are.
class TypeFilterBar extends StatelessWidget {
  const TypeFilterBar({
    super.key,
    required this.counts,
    required this.selected,
    required this.onSelected,
    this.always = const {},
  });

  /// How many modules there are of each type. Types with none are left out.
  final Map<DocumentType, int> counts;

  /// Types that keep their chip even when there are none.
  final Set<DocumentType> always;

  /// The type being shown; null for all of them.
  final DocumentType? selected;
  final ValueChanged<DocumentType?> onSelected;

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold(0, (sum, n) => sum + n);
    return Padding(
      key: const ValueKey('type-filter'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      // Wraps, so every type is in sight on a phone.
      child: Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            key: const ValueKey('type-all'),
            label: Text('All ($total)'),
            selected: selected == null,
            onSelected: (_) => onSelected(null),
          ),
          for (final type in DocumentType.values)
            if ((counts[type] ?? 0) > 0 ||
                always.contains(type) ||
                type == selected)
              ChoiceChip(
                key: ValueKey('type-${type.name}'),
                label: Text('${type.plural} (${counts[type] ?? 0})'),
                selected: selected == type,
                // Tapping the chosen type again goes back to all of them.
                onSelected: (on) => onSelected(on ? type : null),
              ),
        ],
      ),
    );
  }
}

/// Counts [types] for a [TypeFilterBar].
Map<DocumentType, int> countTypes(Iterable<DocumentType> types) {
  final counts = <DocumentType, int>{};
  for (final type in types) {
    counts[type] = (counts[type] ?? 0) + 1;
  }
  return counts;
}
