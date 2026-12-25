import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/dial_shape.dart';
import 'package:service_keeper/models/watch_summary.dart';

DialShape _shape(double t, {DateTime? now}) => DialShape(
      now: now ?? DateTime(2026, 5, 2, 8, 20),
      center: const Offset(200, 200),
      radius: 100,
      lineMid: const Offset(200, 80),
      lineWidth: 360,
      t: t,
    );

void main() {
  test('as a ring, each quarter hour sits where a 24 h clock puts it', () {
    final shape = _shape(0);
    for (var slot = 0; slot < clockSlotCount; slot++) {
      final (foot, out) = shape.at(shape.ageOfSlot(slot));
      final angle = (slot + 0.5) / clockSlotCount * 2 * math.pi;
      final expected = Offset(math.sin(angle), -math.cos(angle));
      expect((out - expected).distance, lessThan(1e-6), reason: 'slot $slot');
      expect((foot - const Offset(200, 200) - expected * 100).distance,
          lessThan(1e-6));
    }
  });

  test('unrolled, it is a level line with the oldest on the left', () {
    final shape = _shape(1);
    final oldest = (clockSlot(shape.now) + 1) % clockSlotCount;
    var last = -double.infinity;
    for (var i = 0; i < clockSlotCount; i++) {
      final slot = (oldest + i) % clockSlotCount;
      final (foot, out) = shape.at(shape.ageOfSlot(slot));
      expect(foot.dy, 80);
      expect(out, const Offset(0, -1));
      expect(foot.dx, greaterThan(last));
      expect(foot.dx, inInclusiveRange(20, 380));
      last = foot.dx;
    }
  });

  test('ticks never jump while unrolling', () {
    var before = _shape(0);
    for (var step = 1; step <= 200; step++) {
      final after = _shape(step / 200);
      for (final age in const [0.005, 0.25, 0.5, 0.75, 0.995]) {
        final moved = (after.at(age).$1 - before.at(age).$1).distance;
        expect(moved, lessThan(14), reason: 'step $step age $age');
      }
      before = after;
    }
  });

  test('a touch finds the tick under it in either shape', () {
    for (final t in const [0.0, 1.0]) {
      final shape = _shape(t);
      final (foot, out) = shape.at(shape.ageOfSlot(17));
      final (slot, distance) = shape.nearest(foot + out * 8);
      expect(slot, 17);
      expect(distance, lessThan(0.5));
    }
  });
}
