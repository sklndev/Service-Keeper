import 'package:flutter/material.dart';

import 'run_card.dart';
import 'surfaces.dart';
import 'glass_rim.dart';

/// Rows that share one shape, as the app's cards do.
class CardRun extends StatelessWidget {
  const CardRun({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GlassStack(
          child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: Surfaces.of(context).gap),
            RunCard(
              first: i == 0,
              last: i == children.length - 1,
              child: SizedBox(width: double.infinity, child: children[i]),
            ),
          ],
        ],
      ));
}
