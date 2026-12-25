import 'package:flutter/material.dart';

import 'info_tip.dart';

/// One setting: an icon, its name with an optional "i", a note, and a control.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    this.icon,
    required this.title,
    this.note,
    this.tip,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.below,
  });

  final IconData? icon;
  final String title;
  final String? note, tip;
  final Widget? trailing;
  final VoidCallback? onTap, onLongPress;
  final bool enabled;

  /// A wide control under the text, such as a slider.
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fade = enabled ? 1.0 : 0.45;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, below == null ? 10 : 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon,
                        color: cs.onSurfaceVariant.withValues(alpha: fade)),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(title,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                      color: cs.onSurface
                                          .withValues(alpha: fade))),
                            ),
                            if (tip != null) InfoTip(tip!),
                          ],
                        ),
                        if (note != null)
                          Text(note!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                  height: 1.35,
                                  color: cs.onSurfaceVariant
                                      .withValues(alpha: fade))),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 12),
                    trailing!,
                  ],
                ],
              ),
              if (below != null) below!,
            ],
          ),
        ),
      ),
    );
  }
}
