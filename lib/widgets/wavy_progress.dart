import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Material 3 Expressive progress: the part still to run waves, the rest of
/// the track is flat and ends in a dot.
class WavyProgress extends StatelessWidget {
  const WavyProgress({
    super.key,
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color, track;

  @override
  Widget build(BuildContext context) => Semantics(
        value: '${(value * 100).round()}%',
        child: CustomPaint(
          size: const Size(double.infinity, 10),
          painter: _Wave(value.clamp(0.0, 1.0), color, track),
        ),
      );
}

class _Wave extends CustomPainter {
  const _Wave(this.value, this.color, this.track);

  final double value;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final end = (size.width - 4) * value;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;

    if (end + 8 < size.width - 2) {
      canvas.drawLine(Offset(end + 8, mid), Offset(size.width - 2, mid),
          line..color = track);
    }
    canvas.drawCircle(Offset(size.width - 2, mid), 2, Paint()..color = color);
    if (end <= 0) return;

    final wave = Path()..moveTo(2, mid);
    for (var x = 2.0; x <= end; x += 2) {
      wave.lineTo(x, mid + 2.5 * math.sin((x - 2) / 22 * 2 * math.pi));
    }
    canvas.drawPath(wave, line..color = color);
  }

  @override
  bool shouldRepaint(_Wave old) =>
      old.value != value || old.color != color || old.track != track;
}
