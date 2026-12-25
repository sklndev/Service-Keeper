import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Opens a page out of the button that asked for it, and folds back into it.
Route<T> revealRoute<T>(Rect? from, Color color, WidgetBuilder builder) {
  if (from == null) return MaterialPageRoute<T>(builder: builder);
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return FadeTransition(opacity: animation, child: child);
      }
      final size = MediaQuery.sizeOf(context);
      final surface = Theme.of(context).scaffoldBackgroundColor;
      final open = CurvedAnimation(
        parent: animation,
        curve: const Cubic(0.2, 0, 0, 1),
        reverseCurve: const Cubic(0.3, 0, 0.8, 0.15),
      );
      return AnimatedBuilder(
        animation: open,
        child: child,
        builder: (context, child) {
          final t = open.value;
          // The page sits inside the window and grows with it, so nothing is
          // cut mid-word on the way. Same tree at every t, so it keeps state.
          return Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.lerp(from, Offset.zero & size, t)!,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                      lerpDouble(from.shortestSide / 2, 0, t)!),
                  child: ColoredBox(
                    color:
                        Color.lerp(color, surface, (t * 2.5).clamp(0.0, 1.0))!,
                    child: Opacity(
                      opacity: ((t - 0.5) / 0.4).clamp(0.0, 1.0),
                      child: FittedBox(
                        fit: BoxFit.fitWidth,
                        alignment: Alignment.topCenter,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox.fromSize(size: size, child: child),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
