import 'package:flutter/material.dart';

import '../look.dart';

/// Lets its child grow and shrink smoothly, or at once if animations are off.
/// [AnimatedSize] can't do the latter: it fails on a duration of zero.
class SmoothSize extends StatelessWidget {
  const SmoothSize({
    super.key,
    this.duration = const Duration(milliseconds: 260),
    this.reverseDuration,
    this.alignment = Alignment.topCenter,
    required this.child,
  });

  final Duration duration;
  final Duration? reverseDuration;
  final AlignmentGeometry alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: duration,
          reverseDuration: reverseDuration,
          curve: settleCurve,
          alignment: alignment,
          child: child,
        );
}
