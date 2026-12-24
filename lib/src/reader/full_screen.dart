// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Whether the reader shows only the Bible text, with the app's bars and
/// the phone's status bar hidden.
class FullScreen extends ChangeNotifier {
  bool _on = false;
  bool _covered = false;

  bool get isOn => _on;

  void toggle() => _set(!_on);

  void leave() => _set(false);

  void _set(bool on) {
    if (on == _on) return;
    _on = on;
    _apply();
    notifyListeners();
  }

  /// Set while another page covers the reader: the phone's bars come back
  /// for that page, and hide again when the reader returns.
  set covered(bool value) {
    if (value == _covered) return;
    _covered = value;
    if (_on) _apply();
  }

  void _apply() => unawaited(
    SystemChrome.setEnabledSystemUIMode(
      _on && !_covered ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    ),
  );

  @override
  void dispose() {
    if (_on) {
      _on = false;
      _apply();
    }
    super.dispose();
  }
}

/// Calls [onDoubleTap] when the Bible text under it is tapped twice. Single
/// taps still reach the verse, word or button they were made on; buttons in
/// a [NoDoubleTap] ignore double taps, so they can be tapped quickly.
class DoubleTapText extends StatelessWidget {
  const DoubleTapText({
    super.key,
    required this.onDoubleTap,
    required this.child,
  });

  /// Null turns double taps off, so single taps act without a wait.
  final VoidCallback? onDoubleTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    // Screen readers use a double tap to press what is selected.
    excludeFromSemantics: true,
    gestures: {
      if (onDoubleTap != null)
        _TextDoubleTap: GestureRecognizerFactoryWithHandlers<_TextDoubleTap>(
          _TextDoubleTap.new,
          (recognizer) => recognizer.onDoubleTap = onDoubleTap,
        ),
    },
    child: child,
  );
}

/// Leaves taps on [child] out of the [DoubleTapText] around it.
class NoDoubleTap extends StatelessWidget {
  const NoDoubleTap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MetaData(metaData: _noDoubleTap, child: child);
}

const Object _noDoubleTap = 'no double tap';

class _TextDoubleTap extends DoubleTapGestureRecognizer {
  @override
  bool isPointerAllowed(PointerDownEvent event) {
    if (!super.isPointerAllowed(event)) return false;
    final hits = HitTestResult();
    GestureBinding.instance.hitTestInView(hits, event.position, event.viewId);
    return !hits.path.any(
      (hit) => switch (hit.target) {
        RenderMetaData(:final metaData) => metaData == _noDoubleTap,
        _ => false,
      },
    );
  }
}
