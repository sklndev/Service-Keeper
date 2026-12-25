import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../look.dart';
import 'surfaces.dart';

/// The Material 3 Expressive loading shape: it turns and changes form.
class ExpressiveLoader extends StatefulWidget {
  const ExpressiveLoader({super.key, this.size = 24, this.color});

  final double size;
  final Color? color;

  @override
  State<ExpressiveLoader> createState() => _ExpressiveLoaderState();
}

const _shapes = <StarBorder>[
  StarBorder(
      points: 9,
      innerRadiusRatio: 0.8,
      pointRounding: 0.5,
      valleyRounding: 0.45),
  StarBorder.polygon(sides: 5, pointRounding: 0.35),
  StarBorder(
      points: 4,
      innerRadiusRatio: 0.66,
      pointRounding: 0.7,
      valleyRounding: 0.3),
  StarBorder.polygon(sides: 6, pointRounding: 0.55),
  StarBorder(
      points: 6,
      innerRadiusRatio: 0.76,
      pointRounding: 0.7,
      valleyRounding: 0.3),
];

class _ExpressiveLoaderState extends State<ExpressiveLoader>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3250))
    ..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (Surfaces.of(context).style) {
      case AppStyle.ios:
        return CupertinoActivityIndicator(
            radius: widget.size / 2, color: widget.color);
      case AppStyle.material || AppStyle.oreo || AppStyle.kitkat:
        return SizedBox.square(
            dimension: widget.size,
            child: CircularProgressIndicator(
                strokeWidth: widget.size < 30 ? 2.5 : 4, color: widget.color));
      case _:
    }
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
      child: AnimatedBuilder(
        animation: _turn,
        builder: (context, _) {
          final at = _turn.value * _shapes.length;
          final i = at.floor() % _shapes.length;
          // Each change takes most of its turn, then the shape holds.
          final f = Curves.easeInOutCubic
              .transform(((at - at.floor()) / 0.75).clamp(0.0, 1.0));
          final shape = still
              ? _shapes.first
              : ShapeBorder.lerp(
                  _shapes[i], _shapes[(i + 1) % _shapes.length], f)!;
          // Two whole turns a loop, so it wraps without a jump.
          final angle = 2 * math.pi * _turn.value +
              (still ? 0 : (i + f) * 2 * math.pi / _shapes.length);
          return Transform.rotate(
            angle: angle,
            child: DecoratedBox(
              decoration: ShapeDecoration(color: color, shape: shape),
              child: SizedBox.square(dimension: widget.size),
            ),
          );
        },
      ),
    );
  }
}
