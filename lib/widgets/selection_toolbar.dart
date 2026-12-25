import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Floats above the navigation bar while things are selected.
class SelectionToolbar extends StatelessWidget {
  const SelectionToolbar({
    super.key,
    required this.count,
    required this.onClose,
    required this.onRestart,
    required this.onRemove,
    required this.menu,
  });

  final int count;
  final VoidCallback onClose;
  final VoidCallback onRestart;
  final VoidCallback onRemove;

  /// The rest of the actions.
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      elevation: 6,
      shadowColor: Colors.black45,
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: context.l10n.clearSelection,
              onPressed: onClose,
              icon: const Icon(Icons.close),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 12),
              child: Text(context.l10n.selected('$count'),
                  style: Theme.of(context).textTheme.titleSmall),
            ),
            IconButton.filledTonal(
              tooltip: context.l10n.restartSelected,
              onPressed: onRestart,
              icon: const Icon(Icons.restart_alt),
            ),
            IconButton(
              tooltip: context.l10n.remove,
              onPressed: onRemove,
              color: cs.error,
              icon: const Icon(Icons.delete_outline),
            ),
            menu,
          ],
        ),
      ),
    );
  }
}
