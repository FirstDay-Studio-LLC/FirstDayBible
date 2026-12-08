// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:flutter/foundation.dart';

/// Longest label name kept, in characters.
const int maxLabelNameLength = 60;

/// Most labels kept. Extra labels in a saved file are ignored.
const int maxLabelCount = 500;

/// Most labels on one verse.
const int maxLabelsPerVerse = 50;

final RegExp _labelId = RegExp(r'^[a-z0-9]{1,24}$');

/// Whether [id] has the form of a label id.
bool isLabelId(Object? id) => id is String && _labelId.hasMatch(id);

/// Trims a label name, folds runs of white space and cuts it to
/// [maxLabelNameLength].
String cleanLabelName(String name) {
  final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  return clean.length > maxLabelNameLength
      ? clean.substring(0, maxLabelNameLength).trimRight()
      : clean;
}

/// A label the reader made, such as "Promises" or "Prayer", to group
/// verses. Verses refer to labels by [id], so a label can be renamed
/// without touching them.
@immutable
class Label {
  Label({required this.id, required String name})
    : assert(isLabelId(id)),
      name = cleanLabelName(name);

  final String id;
  final String name;

  Label renamed(String name) => Label(id: id, name: name);

  Map<String, Object> toJson() => {'id': id, 'name': name};

  /// Reads a saved label, or returns null if [json] isn't a valid one.
  static Label? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! String || !isLabelId(id) || name is! String) return null;
    final label = Label(id: id, name: name);
    return label.name.isEmpty ? null : label;
  }

  @override
  bool operator ==(Object other) =>
      other is Label && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Label($id, $name)';
}

/// Sorts labels by name, ignoring case.
int compareLabels(Label a, Label b) {
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}
