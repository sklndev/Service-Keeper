import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/dial_shape.dart';
import '../models/watch_summary.dart';

/// The dial with nothing on it: ticks that the hand drops into place as it goes
/// round once ([wound]), and a ripple that runs through them from the hand
/// ([pulse]).
class DialRing extends CustomPainter {
  DialRing({
    required this.color,
    required this.now,
    required this.centre,
    required this.radius,
    required this.wound,
    required this.pulse,
    this.source,
  });

  final Color color;
  final DateTime now;
  final Offset centre;
  final double radius, wound, pulse;

  /// Where the ripple starts, as a share of the way round from midnight. Null
  /// is the hand.
  final double? source;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = DialShape(
      now: now,
      center: centre,
      radius: radius,
      lineMid: centre,
      lineWidth: 0,
      t: 0,
    );
    for (var i = 0; i < clockSlotCount; i++) {
      final age = shape.ageOfSlot(i);
      // Behind the hand, over the last eighth of its turn.
      final p = ((wound * 1.12 - age) / 0.12).clamp(0.0, 1.0);
      if (p == 0) continue;
      final (foot, out) = shape.at(age);
      final major = i % 24 == 0;
      // Falls in from outside, a little too far, and settles.
      final drop = 34 * (1 - Curves.easeOutBack.transform(p));
      // The ripple runs both ways.
      final from =
          source == null ? 0.0 : shape.ageOfTime((source! * 1440).round());
      final gap = (age - from).abs();
      final away = math.min(gap, 1 - gap) * 2;
      final wave = pulse <= 0 || pulse >= 1
          ? 0.0
          : math.exp(-math.pow((away - pulse * 1.25) / 0.16, 2));
      canvas.drawLine(
        foot + out * (drop - (major ? 3 : 0)),
        foot + out * (drop + (major ? 10 : 7) + 13 * wave),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (major ? 2 : 1.5) + 1.5 * wave
          ..color = color.withValues(
              alpha: p * (0.62 + 0.38 * math.max(wave, major ? 1 : 0))),
      );
    }
    if (wound <= 0) return;
    final (foot, out) = shape.at(wound);
    final hand = Paint()
      ..color = color.withValues(alpha: (wound * 8).clamp(0.0, 1.0))
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    canvas
      ..drawLine(foot - out * 19, foot - out * 8, hand)
      ..drawCircle(foot - out * 8, 3, hand);
  }

  @override
  bool shouldRepaint(DialRing old) =>
      old.wound != wound ||
      old.pulse != pulse ||
      old.radius != radius ||
      old.centre != centre;
}
