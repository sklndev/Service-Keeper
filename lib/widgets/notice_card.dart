import 'package:flutter/material.dart';
import 'surfaces.dart';
import 'smooth_size.dart';
import '../look.dart';
import 'glass_rim.dart';

enum NoticeTone { tip, warning, problem }

/// Something to know or fix, as a card in the list it concerns.
class NoticeCard extends StatefulWidget {
  const NoticeCard({
    super.key,
    required this.icon,
    required this.text,
    this.tone = NoticeTone.tip,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final IconData icon;
  final String text;
  final NoticeTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  State<NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends State<NoticeCard> {
  /// A long tip shows its start until tapped.
  bool _whole = false;

  @override
  Widget build(BuildContext context) {
    final NoticeCard(:icon, :text, :tone, :actionLabel, :onAction, :onDismiss) =
        widget;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (fill, ink) = switch (tone) {
      NoticeTone.tip => (cs.secondaryContainer, cs.onSecondaryContainer),
      NoticeTone.warning => (cs.tertiaryContainer, cs.onTertiaryContainer),
      NoticeTone.problem => (cs.errorContainer, cs.onErrorContainer),
    };

    final action = actionLabel == null
        ? null
        : TextButton(
            style: TextButton.styleFrom(foregroundColor: ink),
            onPressed: onAction,
            child: Text(actionLabel),
          );
    final glass = Surfaces.of(context).cards == Finish.liquid;
    // Beside a long label the text would be a narrow column.
    final below = (actionLabel?.length ?? 0) > 14;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Glass(
          on: glass,
          radius: BorderRadius.circular(Surfaces.of(context).outer),
          child: Material(
            color: fill.withValues(alpha: glass ? 0.5 : 1),
            borderRadius: BorderRadius.circular(Surfaces.of(context).outer),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onAction ?? () => setState(() => _whole = !_whole),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20, color: ink),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmoothSize(
                            duration: const Duration(milliseconds: 220),
                            child: Text(text,
                                maxLines: _whole || onAction != null ? null : 3,
                                overflow: _whole || onAction != null
                                    ? null
                                    : TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 13, height: 1.4, color: ink)),
                          ),
                          if (action != null && below)
                            Transform.translate(
                                // Its words line up with the text, not its edge.
                                offset: const Offset(-12, 4),
                                child: action),
                        ],
                      ),
                    ),
                    if (action != null && !below) ...[
                      const SizedBox(width: 4),
                      action,
                    ],
                    if (onDismiss != null)
                      IconButton(
                        onPressed: onDismiss,
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        icon: Icon(Icons.close, size: 18, color: ink),
                      )
                    else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          )),
    );
  }
}
