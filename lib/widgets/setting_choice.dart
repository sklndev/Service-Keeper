import 'package:flutter/material.dart';

import '../look.dart';
import 'choice_menu.dart';
import 'setting_row.dart';
import 'surfaces.dart';

/// A setting with a few values. The current one shows on a button, in short,
/// and the menu behind it spells them all out.
class SettingChoice<T> extends StatefulWidget {
  const SettingChoice({
    super.key,
    this.icon,
    required this.title,
    this.note,
    this.tip,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.onBlocked,
  });

  final IconData? icon;
  final String title;
  final String? note, tip;
  final T value;

  /// Value, name in the menu, and a shorter name for the button if needed.
  final List<(T, String, String?)> options;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final VoidCallback? onBlocked;

  @override
  State<SettingChoice<T>> createState() => _SettingChoiceState<T>();
}

class _SettingChoiceState<T> extends State<SettingChoice<T>> {
  final _button = GlobalKey();
  bool _open = false;

  Future<void> _show() async {
    if (!widget.enabled) return widget.onBlocked?.call();
    setState(() => _open = true);
    final picked = await showChoiceMenu<T>(
      _button.currentContext!,
      value: widget.value,
      options: [for (final o in widget.options) MenuOption(o.$1, o.$2)],
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked == null) return;
    Haptics.tick();
    widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // These systems show the value as words with an arrow, not on a button.
    final s = Surfaces.of(context);
    final plain = s.platform && !s.liquid;
    final current = widget.options.firstWhere((o) => o.$1 == widget.value,
        orElse: () => widget.options.first);
    // Older settings had the value under the name.
    if (s.style.isOld && !s.liquid) {
      return SettingRow(
        key: _button,
        icon: widget.icon,
        title: widget.title,
        note: [
          current.$2,
          if (widget.note != null) widget.note!,
        ].join('\n'),
        tip: widget.tip,
        enabled: widget.enabled,
        onTap: _show,
      );
    }
    return SettingRow(
      icon: widget.icon,
      title: widget.title,
      note: widget.note,
      tip: widget.tip,
      enabled: widget.enabled,
      onTap: _show,
      trailing: ConstrainedBox(
        key: _button,
        constraints: const BoxConstraints(maxWidth: 156),
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 40),
            padding:
                EdgeInsets.only(left: plain ? 6 : 16, right: plain ? 0 : 10),
            // Closer to the page, or it would vanish into the card.
            backgroundColor:
                plain ? Colors.transparent : s.buttonFill(cs.surface),
            disabledBackgroundColor: plain ? Colors.transparent : null,
            foregroundColor: plain ? cs.onSurfaceVariant : cs.onSurface,
            elevation: 0,
          ),
          onPressed: widget.enabled ? _show : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(current.$3 ?? current.$2,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: _open && !plain ? 0.5 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                child: Icon(
                    s.style == AppStyle.ios
                        ? Icons.unfold_more
                        : plain
                            ? Icons.arrow_drop_down
                            : Icons.expand_more,
                    size: plain && s.style != AppStyle.ios ? 24 : 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
