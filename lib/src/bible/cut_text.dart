// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

/// The first [max] UTF-16 units of [text], or one less where the cut would
/// split an emoji: half of one can't be drawn or saved.
String cutText(String text, int max) {
  if (text.length <= max) return text;
  final last = text.codeUnitAt(max - 1);
  return text.substring(0, last >= 0xD800 && last <= 0xDBFF ? max - 1 : max);
}
