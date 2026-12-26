import 'package:flutter/material.dart';

import 'card_run.dart';
import 'surfaces.dart';
import '../look.dart';
import 'smooth_size.dart';
import 'glass_rim.dart';

/// A group of settings that folds away behind its name.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.icon,
    required this.title,
    required this.open,
    required this.onToggle,
    this.children = const [],
    this.child,
  });

  final IconData icon;
  final String title;
  final bool open;
  final VoidCallback onToggle;
  final List<Widget> children;

  /// Instead of [children], for a section that builds its own rows.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final style = Surfaces.of(context).style;
    final old = style.isOld;
    final holo = style == AppStyle.kitkat;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        children: [
          Semantics(
            header: true,
            expanded: open,
            child: Glass(
                on: !open &&
                    !old &&
                    Surfaces.of(context).cards == Finish.liquid,
                radius: BorderRadius.circular(Surfaces.of(context).platform
                    ? Surfaces.of(context).outer
                    : 28),
                child: Material(
                  color: open
                      ? Colors.transparent
                      : Surfaces.of(context).platform ||
                              Surfaces.of(context).cards == Finish.liquid
                          ? Surfaces.of(context).cardFill(cs)
                          : cs.secondaryContainer.withValues(alpha: 0.6),
                  shape: old
                      ? Border(
                          bottom: BorderSide(
                              width: holo ? 2 : 1,
                              color: cs.onSurface.withValues(
                                  alpha: holo ? 0.3 : (open ? 0 : 0.13))))
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                              Surfaces.of(context).platform
                                  ? Surfaces.of(context).outer
                                  : 28)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onToggle,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                      child: Row(
                        children: [
                          // Those named their groups in words only.
                          if (!old) ...[
                            Icon(icon, size: 22, color: cs.primary),
                            const SizedBox(width: 14),
                          ],
                          Expanded(
                            child: Text(holo ? title.toUpperCase() : title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontSize: old ? 14 : null,
                                    color: holo
                                        ? cs.onSurfaceVariant
                                        : open || old
                                            ? cs.primary
                                            : cs.onSurface)),
                          ),
                          AnimatedRotation(
                            turns: open ? 0.5 : 0,
                            duration: Duration(milliseconds: still ? 0 : 220),
                            curve: Curves.easeInOutCubic,
                            child: Icon(Icons.expand_more,
                                color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                )),
          ),
          SmoothSize(
            duration: const Duration(milliseconds: 280),
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: child ?? CardRun(children: children),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
