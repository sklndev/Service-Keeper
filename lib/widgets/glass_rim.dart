import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../look.dart';
import 'tilt.dart';

/// What to draw: the [body] goes behind words, the [edge] over them.
enum GlassPart { all, body, edge }

/// Draws the light on a piece of glass. Liquid glass has one light: a hairline
/// where it enters, shade just inside, and a pool of light with a hint of colour
/// where it leaves.
///
/// [whole] is what the light falls on, if [shape] is only a part of it. A
/// [raised] piece, such as a button, has a body of its own.
void paintGlass(
  Canvas canvas,
  RRect shape, {
  required bool dark,
  Finish finish = Finish.liquid,
  double strength = 1,
  bool raised = false,
  GlassPart draw = GlassPart.all,
  Rect? whole,
}) {
  final rect = whole ?? shape.outerRect;
  shape = shape.scaleRadii();
  Color white(double a) => Colors.white.withValues(alpha: a * strength);
  Color black(double a) => Colors.black.withValues(alpha: a * strength);
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  if (finish == Finish.frosted) {
    canvas.drawRRect(
        shape.deflate(0.6), edge..color = white(dark ? 0.14 : 0.55));
    return;
  }

  final light = GlassLight.instance.direction;
  // Out to the edge of the box, so it reaches the corners of a wide card.
  final far = light.dx.abs() > light.dy.abs() ? light.dx : light.dy;
  final from = Alignment(light.dx / far.abs(), light.dy / far.abs());
  Shader across(List<double> stops, List<Color> colors) =>
      LinearGradient(begin: from, end: -from, stops: stops, colors: colors)
          .createShader(rect);

  canvas
    ..save()
    ..clipRRect(shape);
  if (raised && draw != GlassPart.edge) {
    canvas.drawRRect(
        shape,
        Paint()
          ..shader = across(
              const [0, 0.55, 1],
              dark
                  ? [white(0.03), white(0.07), white(0.2)]
                  : [black(0.06), black(0.01), white(0.4)]));
  }
  // Round all of it, so cards in a stack are shaded as one piece.
  final corner = [
    shape.tlRadiusX,
    shape.trRadiusX,
    shape.blRadiusX,
    shape.brRadiusX
  ].reduce(math.max);
  final outline =
      RRect.fromRectAndRadius(rect, Radius.circular(corner)).scaleRadii();
  if (draw != GlassPart.edge) {
    // Where the light leaves it gathers. Faintly on what has words under it.
    final pool = raised ? (dark ? 0.12 : 0.24) : (dark ? 0.07 : 0.1);
    canvas.drawRect(
        shape.outerRect,
        Paint()
          ..shader = RadialGradient(
            center: -from * 0.86,
            radius: 1.1,
            colors: [white(pool), white(0)],
          ).createShader(rect));
  }
  if (draw == GlassPart.body) return canvas.restore();
  canvas
    ..drawRRect(
        outline.deflate(5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..shader = across(const [
            0,
            0.4,
            0.7,
            1
          ], [
            black(dark ? 0.22 : 0.1),
            black(0),
            white(0),
            white(dark ? 0.1 : 0.3)
          ]))
    ..restore();
  _hairline(canvas, shape, rect, light, dark, strength);
}

/// The lit edge, by the same rule as liquid_glass.frag: every bit of it is as
/// bright as it faces the light or looks away from it. Edges inside a stack
/// are only hinted at.
void _hairline(Canvas canvas, RRect shape, Rect whole, Offset light, bool dark,
    double strength) {
  const width = 1.2;
  double lit(double angle) {
    final facing = math.cos(angle) * light.dx + math.sin(angle) * light.dy;
    final way = facing > 0 ? 0.85 : 0.55;
    return (0.10 + way * facing * facing) * (dark ? 0.62 : 0.9);
  }

  final line = shape.deflate(width / 2);
  final box = shape.outerRect;
  double share(double gap) => gap.abs() < 2 ? 1 : 0.3;
  final right = share(box.right - whole.right);
  final bottom = share(box.bottom - whole.bottom);
  final left = share(box.left - whole.left);
  final top = share(box.top - whole.top);

  void draw(double shift, Color Function(double angle, double share) colour) {
    final r = line.inflate(shift);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    void side(Offset a, Offset b, double angle, double share) {
      if ((b - a).distance > 0.1) {
        canvas.drawLine(a, b, paint..color = colour(angle, share));
      }
    }

    side(Offset(r.right, r.top + r.trRadiusY),
        Offset(r.right, r.bottom - r.brRadiusY), 0, right);
    side(Offset(r.left + r.blRadiusX, r.bottom),
        Offset(r.right - r.brRadiusX, r.bottom), math.pi / 2, bottom);
    side(Offset(r.left, r.top + r.tlRadiusY),
        Offset(r.left, r.bottom - r.blRadiusY), math.pi, left);
    side(Offset(r.left + r.tlRadiusX, r.top),
        Offset(r.right - r.trRadiusX, r.top), math.pi * 1.5, top);

    void turn(Offset centre, double radius, double start, double a, double b) {
      if (radius < 0.1) return;
      final arc = Rect.fromCircle(center: centre, radius: radius);
      canvas.drawArc(
          arc,
          start,
          math.pi / 2,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..shader = SweepGradient(
              endAngle: math.pi / 2,
              transform: GradientRotation(start),
              colors: [
                for (var i = 0; i <= 6; i++)
                  colour(start + math.pi / 12 * i, a + (b - a) * i / 6),
              ],
            ).createShader(arc));
    }

    turn(Offset(r.right - r.brRadiusX, r.bottom - r.brRadiusY), r.brRadiusX, 0,
        right, bottom);
    turn(Offset(r.left + r.blRadiusX, r.bottom - r.blRadiusY), r.blRadiusX,
        math.pi / 2, bottom, left);
    turn(Offset(r.left + r.tlRadiusX, r.top + r.tlRadiusY), r.tlRadiusX,
        math.pi, left, top);
    turn(Offset(r.right - r.trRadiusX, r.top + r.trRadiusY), r.trRadiusX,
        math.pi * 1.5, top, right);
  }

  // What the bar's shadow does for it: white alone is lost on a pale page.
  if (!dark) {
    draw(
        width / 2,
        (angle, share) => Colors.black.withValues(
            alpha: (0.07 + 0.05 * math.sin(angle)) * share * strength));
  }
  draw(
      0,
      (angle, share) => Colors.white
          .withValues(alpha: math.min(1, lit(angle) * share * strength)));
}

/// The light on a card or button, drawn over it. It moves with the phone.
class GlassRim extends Decoration {
  const GlassRim({
    required this.radius,
    required this.dark,
    this.finish = Finish.liquid,
    this.strength = 1,
    this.raised = false,
    this.draw = GlassPart.all,
    this.box,
    this.part,
  });

  final BorderRadius radius;
  final Finish finish;
  final bool dark, raised;
  final GlassPart draw;

  /// Less for something that is disabled.
  final double strength;

  /// The decorated widget's own context. With it, the light falls on the whole
  /// [GlassStack] around it instead of on this piece alone.
  final BuildContext? box;

  /// Which of how many pieces this is, for a list that builds them as it
  /// scrolls and so has no box around them all.
  final (int, int)? part;

  GlassRim _round(BorderRadius radius) => GlassRim(
      radius: radius,
      finish: finish,
      dark: dark,
      strength: strength,
      raised: raised,
      draw: draw,
      box: box,
      part: part);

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
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _RimPainter(this, onChanged);

  @override
  bool operator ==(Object other) =>
      other is GlassRim &&
      radius == other.radius &&
      finish == other.finish &&
      dark == other.dark &&
      strength == other.strength &&
      raised == other.raised &&
      draw == other.draw &&
      box == other.box &&
      part == other.part;

  @override
  int get hashCode =>
      Object.hash(radius, finish, dark, strength, raised, draw, box, part);
}

class _RimPainter extends BoxPainter {
  _RimPainter(this.rim, super.onChanged) {
    if (_follows) GlassLight.instance.addListener(onChanged!);
  }

  final GlassRim rim;
  RenderGlassStack? _stack;

  bool get _follows => rim.finish == Finish.liquid && onChanged != null;

  @override
  void dispose() {
    if (_follows) GlassLight.instance.removeListener(onChanged!);
    _stack?.resized.remove(onChanged);
    super.dispose();
  }

  /// The whole that this is a part of, as seen from here.
  Rect? _whole(Rect rect) {
    if (rim.part case (final i, final n)) {
      return Rect.fromLTWH(
          rect.left, rect.top - i * rect.height, rect.width, n * rect.height);
    }
    final box = rim.box;
    if (box == null || !box.mounted) return null;
    final stack = box.findAncestorRenderObjectOfType<RenderGlassStack>();
    if (stack != _stack) {
      _stack?.resized.remove(onChanged);
      _stack = stack;
      if (onChanged != null) stack?.resized.add(onChanged!);
    }
    final own = box.findRenderObject();
    if (stack == null || own is! RenderBox) return null;
    return (rect.topLeft - own.localToGlobal(Offset.zero, ancestor: stack)) &
        stack.size;
  }

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    paintGlass(canvas, rim.radius.toRRect(rect),
        dark: rim.dark,
        finish: rim.finish,
        strength: rim.strength,
        raised: rim.raised,
        draw: rim.draw,
        whole: rim.finish == Finish.liquid ? _whole(rect) : null);
  }
}

/// Cards in here are lit as one piece of glass.
class GlassStack extends SingleChildRenderObjectWidget {
  const GlassStack({super.key, super.child});

  @override
  RenderGlassStack createRenderObject(BuildContext context) =>
      RenderGlassStack();
}

class RenderGlassStack extends RenderProxyBox {
  /// Called when the stack grows or shrinks, as cards below an opened one move
  /// without being painted again.
  final resized = <VoidCallback>{};

  Size? _was;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _was) return;
    _was = size;
    for (final repaint in resized.toList()) {
      repaint();
    }
  }
}

/// The light on something of liquid glass, if [on].
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    this.on = true,
    this.radius = const BorderRadius.all(Radius.circular(999)),
    this.raised = false,
    this.strength = 1,
    this.words = false,
    required this.child,
  });

  final bool on, raised;
  final BorderRadius radius;
  final double strength;

  /// The child is only what is written on it, so the glass can lie behind.
  final bool words;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    GlassRim rim(GlassPart draw) => GlassRim(
        radius: radius,
        dark: Theme.of(context).brightness == Brightness.dark,
        raised: raised,
        draw: draw,
        strength: strength);
    final lit = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: rim(words ? GlassPart.edge : GlassPart.all),
      child: child,
    );
    return words
        ? DecoratedBox(decoration: rim(GlassPart.body), child: lit)
        : lit;
  }
}

/// For Material's own widgets, which take a shape but nothing to draw on top.
/// The light is where it was when they were last painted.
class GlassShape extends RoundedRectangleBorder {
  const GlassShape({
    super.borderRadius = const BorderRadius.all(Radius.circular(999)),
    required this.dark,
    this.raised = false,
  });

  final bool dark, raised;

  @override
  GlassShape copyWith({BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      GlassShape(
          borderRadius: borderRadius ?? this.borderRadius,
          dark: dark,
          raised: raised);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is GlassShape
      ? copyWith(
          borderRadius:
              BorderRadiusGeometry.lerp(a.borderRadius, borderRadius, t))
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is GlassShape
      ? b.copyWith(
          borderRadius:
              BorderRadiusGeometry.lerp(borderRadius, b.borderRadius, t))
      : super.lerpTo(b, t);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      paintGlass(canvas, borderRadius.resolve(textDirection).toRRect(rect),
          dark: dark, raised: raised);

  @override
  bool operator ==(Object other) =>
      super == other &&
      other is GlassShape &&
      dark == other.dark &&
      raised == other.raised;

  @override
  int get hashCode => Object.hash(super.hashCode, dark, raised);
}
