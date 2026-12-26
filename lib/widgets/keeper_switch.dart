import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import 'surfaces.dart';
import 'glass_rim.dart';
import 'tilt.dart';

/// A switch as the chosen style's system draws it.
class KeeperSwitch extends StatefulWidget {
  const KeeperSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.accent,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? accent;

  @override
  State<KeeperSwitch> createState() => _KeeperSwitchState();
}

class _KeeperSwitchState extends State<KeeperSwitch> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = Surfaces.of(context);
    final style = surfaces.style;
    final change = widget.onChanged;
    final glass = surfaces.liquid;
    if (!surfaces.platform && !glass) {
      return Switch(
        value: widget.value,
        activeTrackColor: widget.accent,
        onChanged: change,
        thumbIcon: style != AppStyle.expressive
            ? null
            : WidgetStateProperty.resolveWith((states) => Icon(
                states.contains(WidgetState.selected)
                    ? Icons.check
                    : Icons.close)),
      );
    }
    final still = MediaQuery.disableAnimationsOf(context);
    final size = switch (style) {
      _ when glass || style == AppStyle.ios => const Size(64, 28),
      AppStyle.oreo => const Size(38, 20),
      _ => const Size(98, 24),
    };
    final accent = widget.accent ?? surfaces.switchColor(theme.colorScheme);
    return Semantics(
      toggled: widget.value,
      enabled: change != null,
      child: Opacity(
        opacity: change == null ? 0.45 : 1,
        child: InkResponse(
          onTap: change == null ? null : () => change(!widget.value),
          onHighlightChanged: (v) => setState(() => _pressed = v),
          radius: 24,
          child: SizedBox(
            height: 48,
            width: size.width + 6,
            child: Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: widget.value ? 1 : 0),
                duration: Duration(milliseconds: still ? 0 : 220),
                curve: settleCurve,
                builder: (context, on, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: _pressed ? 1 : 0),
                  duration: Duration(milliseconds: still ? 0 : 160),
                  builder: (context, press, _) => CustomPaint(
                    size: size,
                    painter: _SwitchPainter(
                      style: style,
                      glass: glass,
                      on: on,
                      press: press,
                      accent: accent,
                      dark: theme.brightness == Brightness.dark,
                      label: glass || style != AppStyle.kitkat
                          ? ''
                          : widget.value
                              ? context.l10n.switchOn
                              : context.l10n.switchOff,
                      font: theme.textTheme.labelSmall!,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchPainter extends CustomPainter {
  _SwitchPainter({
    required this.style,
    required this.glass,
    required this.on,
    required this.press,
    required this.accent,
    required this.dark,
    required this.label,
    required this.font,
  }) : super(repaint: glass ? GlassLight.instance : null);

  final AppStyle style;
  final bool glass;
  final double on, press;
  final Color accent;
  final bool dark;
  final String label;
  final TextStyle font;

  @override
  void paint(Canvas canvas, Size size) => switch (style) {
        _ when glass || style == AppStyle.ios => _ios(canvas, size),
        AppStyle.oreo => _oreo(canvas, size),
        _ => _holo(canvas, size),
      };

  /// iOS 26: a wide capsule thumb that swells into clear glass under a finger.
  void _ios(Canvas canvas, Size size) {
    final off = dark ? const Color(0xFF39393D) : const Color(0xFFE1E1E6);
    // Glass swells on its way over as well.
    final press = glass
        ? math.max(this.press, (4 * on * (1 - on)).clamp(0.0, 1.0))
        : this.press;
    final track = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.height / 2));
    canvas.drawRRect(
        track,
        Paint()
          ..color = Color.lerp(glass ? off.withValues(alpha: 0.6) : off,
              glass ? accent.withValues(alpha: 0.9) : accent, on)!);
    if (glass) paintGlass(canvas, track, dark: dark, strength: 0.8);
    const thumb = Size(38, 24);
    final centre = Offset(
        2 + thumb.width / 2 + (size.width - thumb.width - 4) * on,
        size.height / 2);
    final rect = Rect.fromCenter(
        center: centre,
        width: thumb.width * (1 + 0.32 * press),
        height: thumb.height * (1 + 0.45 * press));
    final shape =
        RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
    canvas
      ..drawRRect(
          shape.shift(const Offset(0, 1.5)),
          Paint()
            ..color = const Color(0x2E000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3))
      ..drawRRect(
          shape,
          Paint()
            ..color = Colors.white.withValues(
                alpha: glass ? 0.88 - 0.68 * press : 1 - 0.45 * press));
    if (glass) {
      paintGlass(canvas, shape, dark: dark, raised: true);
    } else if (press > 0) {
      canvas.drawRRect(
          shape.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Colors.white.withValues(alpha: press));
    }
  }

  /// Material Design 1: a thin track with a raised round thumb.
  void _oreo(Canvas canvas, Size size) {
    final trackOff = dark ? const Color(0x4DFFFFFF) : const Color(0x42000000);
    final thumbOff = dark ? const Color(0xFFBDBDBD) : const Color(0xFFFAFAFA);
    final middle = size.height / 2;
    canvas.drawRRect(
        RRect.fromLTRBR(2, middle - 7, size.width - 2, middle + 7,
            const Radius.circular(7)),
        Paint()
          ..color = Color.lerp(trackOff, accent.withValues(alpha: 0.4), on)!);
    final centre = Offset(10 + (size.width - 20) * on, middle);
    canvas
      ..drawCircle(
          centre + const Offset(0, 1),
          10,
          Paint()
            ..color = const Color(0x52000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6))
      ..drawCircle(
          centre, 10, Paint()..color = Color.lerp(thumbOff, accent, on)!);
  }

  /// Holo: a flat block with its state written on it.
  void _holo(Canvas canvas, Size size) {
    final track = Offset.zero & size;
    final off = dark ? const Color(0xFF525355) : const Color(0xFF9A9A9A);
    final width = size.width / 2;
    final thumb = Rect.fromLTWH(width * on, 0, width, size.height);
    canvas
      ..drawRect(
          track,
          Paint()
            ..color = dark ? const Color(0xFF252525) : const Color(0xFFD5D5D5))
      ..drawRect(
          track.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color =
                (dark ? Colors.white : Colors.black).withValues(alpha: 0.12))
      ..drawRect(
          thumb,
          Paint()
            ..color = Color.lerp(
                Color.lerp(off, accent, on), Colors.white, 0.2 * press)!);
    final text = TextPainter(
      text: TextSpan(
          text: label,
          style: font.copyWith(
              fontSize: 13, fontWeight: FontWeight.w400, color: Colors.white)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    text.paint(canvas, thumb.center - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_SwitchPainter old) =>
      on != old.on ||
      press != old.press ||
      accent != old.accent ||
      dark != old.dark ||
      label != old.label ||
      glass != old.glass ||
      style != old.style;
}
