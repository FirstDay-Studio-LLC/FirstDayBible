// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import '../bible/bundled_bibles.dart';
import '../sword/sword_conf.dart';

/// Selection returned from the Bible picker.
class BiblePickerChoice {
  const BiblePickerChoice.bundled(BundledBible bible)
    : bundled = bible,
      sword = null;
  const BiblePickerChoice.sword(SwordConf conf) : bundled = null, sword = conf;

  final BundledBible? bundled;
  final SwordConf? sword;
}
