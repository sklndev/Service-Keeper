import 'package:flutter/material.dart';
import 'surfaces.dart';

/// Rows that share one shape whatever the chosen style, for sheets and the
/// welcome pages. Cards in the app use CardRun.
class PlainRun extends StatelessWidget {
  const PlainRun(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 3),
            Material(
              // Lets a sheet of glass show through.
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHigh
                  .withValues(alpha: Surfaces.of(context).liquid ? 0.5 : 1),
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(i == 0 ? 24 : 4),
                bottom: Radius.circular(i == rows.length - 1 ? 24 : 4),
              ),
              child: SizedBox(width: double.infinity, child: rows[i]),
            ),
          ],
        ],
      );
}
