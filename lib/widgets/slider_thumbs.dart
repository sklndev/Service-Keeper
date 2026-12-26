import 'package:flutter/material.dart';
import 'glass_rim.dart';

/// The wide white capsule of an iOS 26 slider.
class CapsuleThumb extends SliderComponentShape {
  const CapsuleThumb({this.glass = false, this.dark = false});

  final bool glass, dark;

  static const _size = Size(38, 24);

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => _size;

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    final press = activationAnimation.value;
    final rect = Rect.fromCenter(
        center: center,
        width: _size.width * (1 + 0.2 * press),
        height: _size.height * (1 + 0.3 * press));
    final shape =
        RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
    context.canvas
      ..drawRRect(
          shape.shift(const Offset(0, 1.5)),
          Paint()
            ..color = const Color(0x38000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5))
      ..drawRRect(
          shape,
          Paint()
            ..color = Colors.white.withValues(
                alpha: (0.6 + 0.4 * enableAnimation.value) -
                    (glass ? 0.12 + 0.6 * press : 0.25 * press)));
    if (glass) paintGlass(context.canvas, shape, dark: dark, raised: true);
  }
}

/// Holo's small dot in a wide halo.
class HaloThumb extends SliderComponentShape {
  const HaloThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(32);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    final color = Color.lerp(sliderTheme.disabledThumbColor,
        sliderTheme.thumbColor, enableAnimation.value)!;
    context.canvas
      ..drawCircle(center, 12 + 4 * activationAnimation.value,
          Paint()..color = color.withValues(alpha: 0.35))
      ..drawCircle(center, 5, Paint()..color = color);
  }
}
