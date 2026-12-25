import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart' show Curves;

import 'watch_summary.dart';

/// Where each quarter hour of the last day sits while the dial unrolls into a
/// timeline: [t] 0 is the ring, 1 a straight line with the oldest on the left.
///
/// An age runs from 0, a day ago, to 1, now.
class DialShape {
  DialShape({
    required this.now,
    required this.center,
    required this.radius,
    required this.lineMid,
    required this.lineWidth,
    required this.t,
    this.zoom = 1,
    this.focus = 0.5,
  });

  final DateTime now;

  /// Centre of the ring.
  final Offset center;

  /// Radius the ticks start from.
  final double radius;

  /// Middle of the unrolled line.
  final Offset lineMid;
  final double lineWidth;
  final double t;

  /// How many times the line is stretched, and the age in its middle. The ring
  /// always shows the whole day.
  final double zoom, focus;

  late final double _line = ((t - 0.85) / 0.15).clamp(0.0, 1.0);
  late final double stretch = lerpDouble(1, zoom, _line)!;
  late final double _middle = lerpDouble(0.5, focus, _line)!;

  /// How much of a tick shows, since a stretched line runs past its ends.
  double inView(Offset foot) => stretch <= 1
      ? 1
      : ((lineWidth / 2 + 6 - (foot.dx - lineMid.dx).abs()) / 14)
          .clamp(0.0, 1.0);

  late final int _nowSlot = clockSlot(now);

  /// How far the ring has opened out. It leads the scroll, so the ring stays
  /// clear of the list rising under it.
  late final double k =
      1 - math.pow(1 - ((t - 0.05) / 0.95).clamp(0.0, 1.0), 1.8).toDouble();

  /// The ring turns first, so it opens at the bottom.
  late final double _turn = () {
    final middle = (((_nowSlot + 1) / clockSlotCount) * 2 * math.pi + math.pi) %
        (2 * math.pi);
    final wrapped = middle > math.pi ? middle - 2 * math.pi : middle;
    final done =
        Curves.easeInOut.transform((t / 0.4).clamp(0.0, 1.0).toDouble());
    return wrapped * (1 - done);
  }();

  double ageOfSlot(int slot) =>
      ((slot - _nowSlot - 1) % clockSlotCount + 0.5) / clockSlotCount;

  /// The age of a time of day, in minutes from midnight.
  double ageOfTime(int minutes) =>
      ((minutes / 15 - _nowSlot - 1) % clockSlotCount) / clockSlotCount;

  /// The foot of the tick at [age] and the direction it grows.
  (Offset, Offset) at(double age) {
    final span = 2 * math.pi * (1 - k);
    final length = lerpDouble(2 * math.pi * radius, lineWidth, k)!;
    // The top of the ring becomes the middle of the line.
    final apex = Offset.lerp(center - Offset(0, radius), lineMid, k)!;
    final along = (age - _middle) * stretch;
    if (span < 0.001) {
      return (apex + Offset(length * along, 0), const Offset(0, -1));
    }
    final r = length / span;
    final angle = span * along + _turn;
    final out = Offset(math.sin(angle), -math.cos(angle));
    return (apex + Offset(0, r) + out * r, out);
  }

  /// The quarter hour nearest to [p], and how far away its tick is.
  (int, double) nearest(Offset p) {
    var best = 0;
    var distance = double.infinity;
    for (var slot = 0; slot < clockSlotCount; slot++) {
      final (foot, out) = at(ageOfSlot(slot));
      final d = (p - foot - out * 8).distance;
      if (d < distance) {
        distance = d;
        best = slot;
      }
    }
    return (best, distance);
  }
}
