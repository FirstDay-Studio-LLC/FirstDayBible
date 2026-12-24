// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:math' as math;

import 'package:firstday_bible/src/reader/tilt_scroll.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Gravity on a phone held at [degrees] from lying flat.
Gravity held(double degrees) {
  final a = degrees * math.pi / 180;
  return (x: 0, y: 9.8 * math.sin(a), z: 9.8 * math.cos(a));
}

void main() {
  test('small movements rest, larger ones scroll faster both ways', () {
    expect(tiltSpeed(3), 0);
    expect(tiltSpeed(-3), 0);
    expect(tiltSpeed(10), greaterThan(0));
    expect(tiltSpeed(20), greaterThan(tiltSpeed(10)));
    expect(tiltSpeed(-20), -tiltSpeed(20));
    expect(tiltAngle(held(40), landscape: false), closeTo(40, 0.01));
    expect(tiltAngle((x: -9.8, y: 0, z: 0), landscape: true), 90);
  });

  testWidgets('tipping the top away goes on, and a touch rests', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sensor = StreamController<Gravity>.broadcast(sync: true);
    addTearDown(sensor.close);
    final awake = <bool>[];
    final tilt = TiltScroll(
      gravity: () => sensor.stream,
      keepAwake: (on) async => awake.add(on),
    );
    addTearDown(tilt.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: TiltScroller(
          tilt: tilt,
          child: ListView(
            controller: scroll,
            children: const [SizedBox(height: 9000)],
          ),
        ),
      ),
    );
    Future<void> hold(double degrees) async {
      for (var i = 0; i < 30; i++) {
        sensor.add(held(degrees));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    await hold(20);
    expect(scroll.offset, 0);
    tilt.start();
    await hold(50);
    expect(scroll.offset, 0, reason: 'how it is held is where it rests');
    await hold(30);
    final on = scroll.offset;
    expect(on, greaterThan(20));
    await hold(70);
    expect(scroll.offset, lessThan(on));

    final finger = await tester.startGesture(const Offset(200, 400));
    await hold(20);
    final touched = scroll.offset;
    await hold(20);
    expect(scroll.offset, touched);
    await finger.up();
    await hold(20);
    expect(scroll.offset, touched, reason: 'the new angle is the resting one');

    tilt.stop();
    await hold(0);
    expect(scroll.offset, touched);
    expect(awake, [true, false]);
  });

  testWidgets('a device without the sensor turns itself off', (tester) async {
    final tilt = TiltScroll(
      gravity: () => Stream.error(StateError('no sensor')),
      keepAwake: (_) async {},
    );
    addTearDown(tilt.dispose);
    tilt.start();
    await tester.pump();
    expect(tilt.isOn, isFalse);
    expect(tilt.failed, isTrue);
  });
}
