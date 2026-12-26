import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import 'liquid_glass.dart';
import 'surfaces.dart';

/// Floats above the navigation bar while things are selected, and is made of
/// the same stuff.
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final surfaces = Surfaces.of(context);
    final nav = surfaces.liquid ? NavStyle.liquid : lookNotifier.value.nav;
    final glass = nav == NavStyle.liquid || nav == NavStyle.frosted;
    final (fill, ink) = switch (nav) {
      NavStyle.liquid || NavStyle.frosted => (Colors.transparent, cs.onSurface),
      NavStyle.expressive => (cs.primary, cs.onPrimary),
      _ => (cs.surfaceContainerHigh, cs.onSurface),
    };
    final row = Material(
      color: fill,
      elevation: glass ? 0 : 6,
      shadowColor: Colors.black45,
      shape: glass || !surfaces.style.isOld
          ? const StadiumBorder()
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(surfaces.button)),
      child: IconButtonTheme(
        data: IconButtonThemeData(
            style: IconButton.styleFrom(foregroundColor: ink)),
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
                    style: theme.textTheme.titleSmall?.copyWith(color: ink)),
              ),
              IconButton(
                tooltip: context.l10n.restartSelected,
                onPressed: onRestart,
                icon: const Icon(Icons.restart_alt),
              ),
              IconButton(
                tooltip: context.l10n.remove,
                onPressed: onRemove,
                // Red would not show on the app's own colour.
                color: nav == NavStyle.expressive ? ink : cs.error,
                icon: const Icon(Icons.delete_outline),
              ),
              menu,
            ],
          ),
        ),
      ),
    );
    if (!glass) return row;
    return CustomPaint(
      painter: const GlassShadow(),
      child: nav == NavStyle.liquid
          ? LiquidGlass(tint: cs.surface.withValues(alpha: 0.3), child: row)
          : FrostedGlass(
              tint: cs.surfaceContainerHighest.withValues(alpha: 0.6),
              child: row),
    );
  }
}
