import 'package:flutter/material.dart';

import '../look.dart';
import 'setting_row.dart';
import 'keeper_switch.dart';

/// A setting that is on or off. The whole row is the switch.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    this.icon,
    required this.title,
    this.note,
    this.tip,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.onBlocked,
  });

  final IconData? icon;
  final String title;
  final String? note, tip;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  /// Says why nothing happens while it isn't [enabled].
  final VoidCallback? onBlocked;

  @override
  Widget build(BuildContext context) {
    void change(bool v) {
      if (!enabled) return onBlocked?.call();
      Haptics.tick();
      onChanged(v);
    }

    return MergeSemantics(
      child: SettingRow(
        icon: icon,
        title: title,
        note: note,
        tip: tip,
        enabled: enabled,
        onTap: () => change(!value),
        trailing:
            KeeperSwitch(value: value, onChanged: enabled ? change : null),
      ),
    );
  }
}
