import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Two panes side by side: what the screen has to say on the left, with the
/// navigation under it, and the list it is about on the right.
class Panes extends StatelessWidget {
  const Panes({super.key, required this.left, required this.right});

  final Widget left, right;

  /// Whether a screen has room for both.
  static bool fit(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 720;

  static double leftWidth(BuildContext context) =>
      math.min(400, MediaQuery.sizeOf(context).width * 0.42);

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: leftWidth(context), child: left),
          Expanded(child: right),
        ],
      );
}
