import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/monitored_service.dart';
import 'action_sheet.dart';
import 'service_row.dart';
import 'wavy_progress.dart';

/// A monitored service as a row, with its details and actions in a sheet.
class ServiceTile extends StatelessWidget {
  const ServiceTile({
    super.key,
    required this.service,
    required this.title,
    required this.now,
    required this.intervalMinutes,
    required this.checksOn,
    required this.isRestarting,
    required this.onToggle,
    required this.onAction,
    required this.onSelect,
    this.selected,
    this.accentColor,
  });

  final MonitoredService service;
  final String title;
  final DateTime now;
  final int intervalMinutes;

  /// Scheduled checks are on.
  final bool checksOn;
  final bool isRestarting;
  final VoidCallback onToggle;

  /// "configure", "restart", "history", "alerts", "report" or "remove".
  final void Function(String action) onAction;
  final VoidCallback onSelect;

  /// Null outside selection mode.
  final bool? selected;
  final Color? accentColor;

  String _ago(BuildContext context, DateTime at) {
    final l10n = context.l10n;
    final d = now.difference(at);
    if (d.inMinutes < 1) return l10n.justNow;
    if (d.inMinutes < 60) return l10n.minutesAgo('${d.inMinutes}');
    if (d.inHours < 24) return l10n.hoursAgo('${d.inHours}');
    return l10n.daysAgo('${d.inDays}');
  }

  String _state(BuildContext context) => isRestarting
      ? context.l10n.restarting
      : switch (service.state) {
          ServiceState.running => context.l10n.running,
          ServiceState.crashed => context.l10n.notRunning,
          ServiceState.stopped => context.l10n.sectionOff,
          ServiceState.unknown => context.l10n.unknown,
          ServiceState.unstartable => context.l10n.unstartable,
        };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final checked = service.lastChecked;
    return ServiceRow(
      title: title,
      status: [
        _state(context),
        if (service.enabled && checked != null && !isRestarting)
          context.l10n.rowChecked(_ago(context, checked)),
      ].join(' · '),
      color: isRestarting
          ? cs.tertiary
          : switch (service.state) {
              ServiceState.running => cs.primary,
              ServiceState.crashed => cs.error,
              _ => cs.outline,
            },
      on: service.enabled,
      busy: isRestarting,
      selected: selected,
      accent: accentColor,
      onToggle: selected == null ? onToggle : null,
      onTap: selected == null ? () => _open(context) : onSelect,
      onLongPress: selected == null ? onSelect : null,
    );
  }

  Future<void> _open(BuildContext context) async {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final alerts = service.notificationsEnabled;
    final checked = service.lastChecked;
    final restarted = service.lastRestarted;
    final custom = service.customIntervalMinutes != null ? l10n.custom : '';
    final every = intervalMinutes < 60
        ? l10n.everyMinutes('$intervalMinutes', custom)
        : l10n.everyHours('${intervalMinutes ~/ 60}', custom);
    final total = Duration(minutes: intervalMinutes);
    final left =
        checked == null ? total : total - DateTime.now().difference(checked);
    final small = theme.textTheme.bodySmall
        ?.copyWith(fontSize: 13, height: 1.5, color: cs.onSurfaceVariant);

    final choice = await showActionSheet(
      context,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(service.serviceClass, style: small),
          const SizedBox(height: 8),
          Text(_state(context),
              style: small?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: switch (service.state) {
                    ServiceState.crashed => cs.error,
                    ServiceState.unstartable => cs.onSurfaceVariant,
                    _ => cs.primary,
                  })),
          if (service.state == ServiceState.unstartable)
            Text(l10n.unstartableHint, style: small),
          if (checked != null)
            Text(l10n.lastChecked(_ago(context, checked)), style: small),
          if (restarted != null)
            Text(l10n.lastRestarted(_ago(context, restarted)), style: small),
          if (service.appRestartEnabled)
            Text(l10n.appRestartEnabled, style: small)
          else if (service.state == ServiceState.crashed ||
              service.state == ServiceState.unstartable)
            Text(l10n.recoverServiceHint, style: small),
          if (checksOn && service.enabled) ...[
            Text(every, style: small),
            const SizedBox(height: 8),
            WavyProgress(
              value: left.inSeconds / total.inSeconds,
              color: cs.primary,
              track: cs.surfaceContainerHighest,
            ),
          ],
        ],
      ),
      actions: [
        SheetAction('restart', Icons.restart_alt, l10n.restartNow),
        SheetAction('history', Icons.history, l10n.viewHistory),
        SheetAction(
            'alerts',
            alerts ? Icons.notifications_off_outlined : Icons.notifications,
            alerts ? l10n.alertsOff : l10n.alertsOn),
        SheetAction('configure', Icons.tune_outlined, l10n.configure),
        SheetAction('report', Icons.bug_report_outlined, l10n.reportIssue),
        SheetAction('remove', Icons.delete_outline, l10n.remove, danger: true),
      ],
    );
    if (choice != null) onAction(choice);
  }
}
