import 'package:flutter/material.dart';

import 'plain_run.dart';

class SheetAction {
  const SheetAction(this.value, this.icon, this.label, {this.danger = false});

  final String value;
  final IconData icon;
  final String label;
  final bool danger;
}

/// The app's bottom sheet.
Future<T?> showKeeperSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: builder,
    );

/// A bottom sheet of actions for [header], as one connected run. Returns the
/// chosen action's value.
Future<String?> showActionSheet(
  BuildContext context, {
  required Widget header,
  required List<SheetAction> actions,
}) {
  final cs = Theme.of(context).colorScheme;
  return showKeeperSheet<String>(
    context,
    (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              child: header,
            ),
            PlainRun([
              for (final action in actions)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  iconColor: action.danger ? cs.error : cs.onSurfaceVariant,
                  textColor: action.danger ? cs.error : cs.onSurface,
                  leading: Icon(action.icon),
                  title: Text(action.label),
                  onTap: () => Navigator.pop(context, action.value),
                ),
            ]),
          ],
        ),
      ),
    ),
  );
}
