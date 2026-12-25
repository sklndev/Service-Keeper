import 'package:flutter/material.dart';

import 'wash.dart';
import 'surfaces.dart';

/// A screen on the app's background. Its scaffold and app bar are see-through.
class WashPage extends StatelessWidget {
  const WashPage({super.key, required this.child, this.maxWidth = 720});

  final Widget child;

  /// Lines as long as a tablet is wide are hard to read.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final old = Surfaces.of(context).style.isOld;
    return Stack(children: [
      const Positioned.fill(child: Wash()),
      Theme(
        data: theme.copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          appBarTheme: theme.appBarTheme.copyWith(
              // Older styles have a solid one.
              backgroundColor: old ? null : Colors.transparent,
              scrolledUnderElevation: 0),
        ),
        child: Center(
          child: ConstrainedBox(
            // A solid app bar has to reach both edges.
            constraints:
                BoxConstraints(maxWidth: old ? double.infinity : maxWidth),
            child: child,
          ),
        ),
      ),
    ]);
  }
}
