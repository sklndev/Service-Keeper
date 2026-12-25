import 'package:flutter/material.dart';

import 'expressive_loader.dart';
import 'keeper_switch.dart';
import 'surfaces.dart';

/// One service inside an open card: its state, its name, its switch. Everything
/// else is behind a tap.
class ServiceRow extends StatelessWidget {
  const ServiceRow({
    super.key,
    required this.title,
    required this.status,
    required this.color,
    required this.on,
    this.busy = false,
    this.selected,
    this.accent,
    this.onToggle,
    this.onTap,
    this.onLongPress,
  });

  final String title;
  final String status;

  /// Colour of the state mark.
  final Color color;
  final bool on;

  /// Restarting right now.
  final bool busy;

  /// Null outside selection mode.
  final bool? selected;
  final Color? accent;
  final VoidCallback? onToggle;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final toggle = onToggle;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Ink(
        color: selected == true ? cs.primary.withValues(alpha: 0.14) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Center(
                  child: selected != null
                      ? Icon(
                          selected!
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 20,
                          color: selected! ? cs.primary : cs.onSurfaceVariant)
                      : busy
                          ? const ExpressiveLoader(size: 16)
                          : DecoratedBox(
                              decoration: ShapeDecoration(
                                  color: color, shape: const CircleBorder()),
                              child: const SizedBox.square(dimension: 9),
                            ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: Surfaces.of(context).titleWeight,
                          color: cs.onSurface),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color:
                            color == cs.error ? cs.error : cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              KeeperSwitch(
                value: on,
                accent: accent,
                onChanged: toggle == null ? null : (_) => toggle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
