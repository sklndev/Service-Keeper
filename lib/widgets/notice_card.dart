import 'package:flutter/material.dart';
import 'surfaces.dart';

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

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: fill,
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
                  child: AnimatedSize(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    alignment: Alignment.topCenter,
                    child: Text(text,
                        maxLines: _whole || onAction != null ? null : 3,
                        overflow: _whole || onAction != null
                            ? null
                            : TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontSize: 13, height: 1.4, color: ink)),
                  ),
                ),
                if (actionLabel != null) ...[
                  const SizedBox(width: 4),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: ink),
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ],
                if (onDismiss != null)
                  IconButton(
                    onPressed: onDismiss,
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: Icon(Icons.close, size: 18, color: ink),
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
