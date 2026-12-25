import 'package:flutter/material.dart';

import 'wash.dart';
import 'surfaces.dart';

/// A screen on the app's background. Its scaffold and app bar are see-through.
class WashPage extends StatelessWidget {
  const WashPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(children: [
      const Positioned.fill(child: Wash()),
      Theme(
        data: theme.copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          appBarTheme: theme.appBarTheme.copyWith(
              // Older styles have a solid one.
              backgroundColor:
                  Surfaces.of(context).style.isOld ? null : Colors.transparent,
              scrolledUnderElevation: 0),
        ),
        child: child,
      ),
    ]);
  }
}
