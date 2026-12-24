// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Which way gravity pulls on the phone, along its own three axes.
typedef Gravity = ({double x, double y, double z});

/// The phone's motion sensor, read about 25 times a second.
Stream<Gravity> deviceGravity() =>
    accelerometerEventStream(samplingPeriod: const Duration(milliseconds: 40))
        .map((e) => (x: e.x, y: e.y, z: e.z));

/// Keeps the screen on, or lets it turn off again.
Future<void> deviceKeepAwake(bool on) => WakelockPlus.toggle(enable: on);

/// How far the phone may move from where it is held before the text scrolls,
/// in degrees, so an unsteady hand doesn't move it.
const double tiltDeadZone = 4;

/// How fast the text scrolls when the phone is tilted [degrees] from where it
/// was held, in logical pixels a second. Positive goes on through the text.
double tiltSpeed(double degrees) {
  final beyond = degrees.abs() - tiltDeadZone;
  if (beyond <= 0) return 0;
  return degrees.sign * math.min(900, 12 * beyond + 1.2 * beyond * beyond);
}

/// How upright the phone is held, in degrees: 0 lying flat, 90 standing.
double tiltAngle(Gravity g, {required bool landscape}) {
  // Turned on its side, either long edge can be the top one.
  final up = landscape ? g.x.abs() : g.y;
  return math.atan2(up, g.z) * 180 / math.pi;
}

/// Whether tilting the phone scrolls the Bible text. It is not remembered:
/// the reader turns it on when they want it.
class TiltScroll extends ChangeNotifier {
  TiltScroll({this.gravity = deviceGravity, this.keepAwake = deviceKeepAwake});

  final Stream<Gravity> Function() gravity;
  final Future<void> Function(bool on) keepAwake;

  StreamSubscription<Gravity>? _sensor;
  Gravity? _latest;
  bool _failed = false;

  bool get isOn => _sensor != null;

  /// Whether the last try ended because the phone has no motion sensor.
  bool get failed => _failed;

  /// The newest sensor reading, smoothed; null until there is one.
  Gravity? get latest => _latest;

  void toggle() => isOn ? stop() : start();

  void start() {
    if (isOn) return;
    _failed = false;
    _latest = null;
    _sensor = gravity().listen(
      (g) {
        final old = _latest;
        const share = 0.25;
        _latest = old == null
            ? g
            : (
                x: old.x + (g.x - old.x) * share,
                y: old.y + (g.y - old.y) * share,
                z: old.z + (g.z - old.z) * share,
              );
      },
      onError: (Object _) {
        _failed = true;
        stop();
      },
    );
    unawaited(_awake(true));
    notifyListeners();
  }

  void stop() {
    if (!isOn) return;
    unawaited(_sensor?.cancel());
    _sensor = null;
    unawaited(_awake(false));
    notifyListeners();
  }

  Future<void> _awake(bool on) async {
    try {
      await keepAwake(on);
    } on Object {
      // The screen may turn off while reading; nothing else depends on it.
    }
  }

  @override
  void dispose() {
    if (isOn) {
      unawaited(_sensor?.cancel());
      _sensor = null;
      unawaited(_awake(false));
    }
    super.dispose();
  }
}

/// Scrolls the text in [child] while [tilt] is on: tipping the top of the
/// phone away goes on, tipping it closer goes back. The angle the phone is
/// held at when it starts, or after each touch, is where the text rests.
class TiltScroller extends StatefulWidget {
  const TiltScroller({super.key, required this.tilt, required this.child});

  final TiltScroll? tilt;
  final Widget child;

  @override
  State<TiltScroller> createState() => _TiltScrollerState();
}

class _TiltScrollerState extends State<TiltScroller>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double? _rest;
  bool? _landscape;
  int _touches = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.tilt?.addListener(_changed);
    _changed();
  }

  @override
  void didUpdateWidget(TiltScroller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tilt == widget.tilt) return;
    oldWidget.tilt?.removeListener(_changed);
    widget.tilt?.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.tilt?.removeListener(_changed);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The sensor would go on using the battery behind other apps.
    if (state == AppLifecycleState.paused) widget.tilt?.stop();
  }

  void _changed() {
    final on = widget.tilt?.isOn ?? false;
    if (on == _ticker.isActive) return;
    if (on) {
      _rest = null;
      _last = Duration.zero;
      unawaited(_ticker.start());
    } else {
      _ticker.stop();
    }
  }

  void _tick(Duration now) {
    final seconds = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final gravity = widget.tilt?.latest;
    if (gravity == null) return;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    if (landscape != _landscape) _rest = null;
    _landscape = landscape;
    // While the text is touched, or a menu or sheet is over it, it rests.
    if (_touches > 0 || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      _rest = null;
      return;
    }
    final angle = tiltAngle(gravity, landscape: landscape);
    final rest = _rest ??= angle;
    final move = tiltSpeed(rest - angle) * math.min(seconds, 0.1);
    if (move == 0) return;
    final position = _position();
    if (position == null) return;
    final target = (position.pixels + move).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) position.jumpTo(target);
  }

  /// The scroll position of the text.
  ScrollPosition? _position() {
    ScrollPosition? found;
    void visit(Element element) {
      if (found != null) return;
      if (element case StatefulElement(:final ScrollableState state)
          when state.widget.axis == Axis.vertical) {
        final position = state.position;
        if (position.hasContentDimensions) found = position;
        return;
      }
      element.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _touches++,
    onPointerUp: (_) => _touches = math.max(0, _touches - 1),
    onPointerCancel: (_) => _touches = math.max(0, _touches - 1),
    child: widget.child,
  );
}
