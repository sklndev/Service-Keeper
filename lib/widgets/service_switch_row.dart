import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/monitored_service.dart';
import 'keeper_switch.dart';

/// One service of an app, with a switch for watching it.
class ServiceSwitchRow extends StatelessWidget {
  const ServiceSwitchRow(this.service,
      {super.key, required this.watched, required this.onChanged});

  final RunningService service;
  final bool watched;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 10),
      title: Text(service.displayServiceClass,
          style: theme.textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: Text(
        [
          service.isRunning ? l10n.running : l10n.notRunning,
          if (service.isJobService) l10n.onDemand,
          if (!service.isExported) l10n.notExported,
        ].join(' · '),
        style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 13,
            color: service.isRunning ? cs.primary : cs.onSurfaceVariant),
      ),
      trailing: KeeperSwitch(value: watched, onChanged: onChanged),
      onTap: () => onChanged(!watched),
    );
  }
}
