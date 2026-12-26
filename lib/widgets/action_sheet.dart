import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'plain_run.dart';
import '../look.dart';
import 'glass_rim.dart';
import 'surfaces.dart';

class SheetAction {
  const SheetAction(this.value, this.icon, this.label, {this.danger = false});

  final String value;
  final IconData icon;
  final String label;
  final bool danger;
}

/// The app's bottom sheet.
Future<T?> showKeeperSheet<T>(BuildContext context, WidgetBuilder builder) {
  final surfaces = Surfaces.of(context);
  final cs = Theme.of(context).colorScheme;
  final corners = BorderRadius.vertical(top: Radius.circular(surfaces.dialog));
  final glass = surfaces.liquid && lookNotifier.value.blur;
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: !glass,
    elevation: glass ? 0 : null,
    backgroundColor: glass ? Colors.transparent : cs.surfaceContainerLow,
    shape: RoundedRectangleBorder(borderRadius: corners),
    clipBehavior: glass ? Clip.antiAlias : null,
    builder: !glass
        ? builder
        : (context) => BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Glass(
                radius: corners,
                child: ColoredBox(
                  color: cs.surfaceContainerLow.withValues(alpha: 0.6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Material's own handle would lie outside the glass.
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Container(
                          width: 32,
                          height: 4,
                          decoration: ShapeDecoration(
                              color: cs.onSurfaceVariant,
                              shape: const StadiumBorder()),
                        ),
                      ),
                      Flexible(child: builder(context)),
                    ],
                  ),
                ),
              ),
            ),
  );
}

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
