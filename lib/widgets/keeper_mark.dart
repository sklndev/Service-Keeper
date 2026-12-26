import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// The app's logo as a drawing, so it takes the theme's colour and its switch
/// can move. Traced from logo-white-no-bg.png, on that file's own grid.
class KeeperMark extends StatelessWidget {
  const KeeperMark({
    super.key,
    required this.size,
    required this.color,
    this.on = 1,
  });

  final double size;
  final Color color;

  /// Where the switch is, from 0, off, to 1, on.
  final double on;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _MarkPainter(color, on.clamp(0, 1)));
}

const _grid = 751.0;
const _middle = 375.0;

/// Half a shield, mirrored: down from its tip, round its shoulder, to its point.
Path _shield({
  required double tip,
  required Offset brow,
  required Offset shoulder,
  required double side,
  required Offset hip,
  required Offset waist,
  required double point,
}) {
  double flip(double x) => _middle * 2 - x;
  return Path()
    ..moveTo(_middle, tip)
    ..quadraticBezierTo(brow.dx, brow.dy, shoulder.dx, shoulder.dy)
    ..lineTo(shoulder.dx, side)
    ..cubicTo(hip.dx, hip.dy, waist.dx, waist.dy, _middle, point)
    ..cubicTo(
        flip(waist.dx), waist.dy, flip(hip.dx), hip.dy, flip(shoulder.dx), side)
    ..lineTo(flip(shoulder.dx), shoulder.dy)
    ..quadraticBezierTo(flip(brow.dx), brow.dy, _middle, tip)
    ..close();
}

final _outer = _shield(
  tip: 14.5,
  brow: const Offset(238.6, 99.5),
  shoulder: const Offset(82.5, 116.3),
  side: 376,
  hip: const Offset(82.5, 525.3),
  waist: const Offset(193.2, 655.1),
  point: 737,
);

final _inner = _shield(
  tip: 90.5,
  brow: const Offset(261.1, 152.4),
  shoulder: const Offset(148, 174.1),
  side: 374,
  hip: const Offset(148, 521.3),
  waist: const Offset(278.6, 616.6),
  point: 663.5,
);

final _track = RRect.fromLTRBR(208, 293, 541, 440.5, const Radius.circular(74));

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color, this.on);

  final Color color;
  final double on;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _grid);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24.5
      ..strokeMiterLimit = 8;
    final knob = Offset(lerpDouble(284, 466, on)!, 366.5);
    canvas
      ..drawPath(_outer, pen)
      ..drawPath(_inner, pen)
      ..drawRRect(_track, pen)
      ..drawCircle(knob - const Offset(2, 0), 74, pen)
      ..drawCircle(knob, 38, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color || old.on != on;
}
