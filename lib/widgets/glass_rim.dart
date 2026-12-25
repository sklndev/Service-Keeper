import 'package:flutter/material.dart';

import '../look.dart';

/// The light on the edge of a glass card, drawn over it.
class GlassRim extends Decoration {
  const GlassRim({
    required this.radius,
    required this.finish,
    required this.dark,
  });

  final BorderRadius radius;
  final Finish finish;
  final bool dark;

  GlassRim _round(BorderRadius radius) =>
      GlassRim(radius: radius, finish: finish, dark: dark);

  // Cards change their corners as they open.
  @override
  Decoration? lerpFrom(Decoration? a, double t) => a is GlassRim
      ? _round(BorderRadius.lerp(a.radius, radius, t)!)
      : super.lerpFrom(a, t);

  @override
  Decoration? lerpTo(Decoration? b, double t) => b is GlassRim
      ? b._round(BorderRadius.lerp(radius, b.radius, t)!)
      : super.lerpTo(b, t);

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _RimPainter(this);

  @override
  bool operator ==(Object other) =>
      other is GlassRim &&
      radius == other.radius &&
      finish == other.finish &&
      dark == other.dark;

  @override
  int get hashCode => Object.hash(radius, finish, dark);
}

class _RimPainter extends BoxPainter {
  _RimPainter(this.rim);

  final GlassRim rim;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    final shape = rim.radius.toRRect(rect);
    Color light(double a) => Colors.white.withValues(alpha: a);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    if (rim.finish == Finish.frosted) {
      canvas.drawRRect(
          shape.deflate(0.6), edge..color = light(rim.dark ? 0.14 : 0.55));
      return;
    }
    // Thick glass: a soft band inside the edge, brightest where light enters
    // at the top left and leaves at the bottom right.
    LinearGradient lit(double strong, double weak) => LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.35, 0.7, 1],
          colors: [
            light(strong),
            light(weak),
            light(weak),
            light(strong * 0.8)
          ],
        );
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 9
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
            ..shader = lit(rim.dark ? 0.24 : 0.85, rim.dark ? 0.05 : 0.3)
                .createShader(rect))
      ..restore()
      ..drawRRect(
          shape.deflate(0.6),
          edge
            ..shader = lit(rim.dark ? 0.55 : 1, rim.dark ? 0.1 : 0.45)
                .createShader(rect));
  }
}
