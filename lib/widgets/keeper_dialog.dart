import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../look.dart';
import 'surfaces.dart';

/// [showDialog], over a softly blurred screen where dialogs are glass.
Future<T?> showKeeperDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  if (!Surfaces.of(context).liquid || !lookNotifier.value.blur) {
    return showDialog<T>(
        context: context,
        barrierDismissible: barrierDismissible,
        builder: builder);
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, _, __) => SafeArea(child: Builder(builder: builder)),
    // The blur grows beside the fade. Inside it there is nothing to blur.
    transitionBuilder: (context, animation, _, child) => Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                  sigmaX: 10 * animation.value, sigmaY: 10 * animation.value),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Positioned.fill(
          child: FadeTransition(
              opacity: CurvedAnimation(parent: animation, curve: settleCurve),
              child: child),
        ),
      ],
    ),
  );
}
