import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import 'setting_row.dart';

/// A setting on a scale. Its value sits beside the name, and over the thumb
/// while it is dragged.
class SettingSlider extends StatefulWidget {
  const SettingSlider({
    super.key,
    this.icon,
    required this.title,
    this.tip,
    required this.value,
    this.min = 0,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.live = false,
    this.enabled = true,
    this.onBlocked,
    this.resetTo,
  });

  final IconData? icon;
  final String title;
  final String? tip;

  /// 1 is shown as 100%.
  final double value, min, max;
  final int divisions;
  final ValueChanged<double> onChanged;

  /// Applies at every step. Otherwise when the finger lifts, for what would
  /// move the slider itself.
  final bool live;
  final bool enabled;
  final VoidCallback? onBlocked;

  /// The default. A button offers it while the value differs.
  final double? resetTo;

  @override
  State<SettingSlider> createState() => _SettingSliderState();
}

class _SettingSliderState extends State<SettingSlider> {
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = _dragged ?? widget.value;
    final label = '${(value * 100).round()}%';
    final reset = widget.resetTo;
    final percent = Text(label,
        style: theme.textTheme.labelLarge?.copyWith(
            color: widget.enabled
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()]));
    return SettingRow(
      icon: widget.icon,
      title: widget.title,
      tip: widget.tip,
      enabled: widget.enabled,
      onTap: widget.enabled ? null : widget.onBlocked,
      trailing: reset == null
          ? percent
          : Row(mainAxisSize: MainAxisSize.min, children: [
              // Keeps its place, so the row doesn't move under the finger.
              Visibility(
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                visible: widget.enabled && (value - reset).abs() * 100 >= 0.5,
                child: IconButton(
                  icon: const Icon(Icons.restart_alt, size: 20),
                  tooltip: context.l10n.reset,
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    Haptics.tick();
                    widget.onChanged(reset);
                  },
                ),
              ),
              percent,
            ]),
      below: Slider(
        value: value.clamp(widget.min, widget.max),
        min: widget.min,
        max: widget.max,
        divisions: widget.divisions,
        label: label,
        showValueIndicator: ShowValueIndicator.onDrag,
        semanticFormatterCallback: (v) => '${(v * 100).round()}%',
        onChanged: !widget.enabled
            ? null
            : (v) {
                if (v == value) return;
                Haptics.tick();
                setState(() => _dragged = v);
                if (widget.live) widget.onChanged(v);
              },
        onChangeEnd: (v) {
          setState(() => _dragged = null);
          widget.onChanged(v);
        },
      ),
    );
  }
}
