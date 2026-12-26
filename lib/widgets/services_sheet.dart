import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/app_choice.dart';
import '../models/monitored_service.dart';
import '../theme.dart';
import 'action_sheet.dart';
import 'app_tile.dart';
import 'keeper_switch.dart';
import 'plain_run.dart';

/// The services of one app, each with a switch for watching it.
Future<void> showServicesSheet(
  BuildContext context, {
  required AppChoice app,
  required Uint8List? icon,
  required bool Function(RunningService) isWatched,
  required Future<void> Function(RunningService, bool on) onChanged,
}) =>
    showKeeperSheet<void>(
      context,
      (context) => _Services(
          app: app, icon: icon, isWatched: isWatched, onChanged: onChanged),
    );

class _Services extends StatefulWidget {
  const _Services({
    required this.app,
    required this.icon,
    required this.isWatched,
    required this.onChanged,
  });

  final AppChoice app;
  final Uint8List? icon;
  final bool Function(RunningService) isWatched;
  final Future<void> Function(RunningService, bool on) onChanged;

  @override
  State<_Services> createState() => _ServicesState();
}

class _ServicesState extends State<_Services> {
  late final _on = {
    for (final s in widget.app.services)
      if (widget.isWatched(s)) s.serviceClass
  };

  Future<void> _set(RunningService s, bool on) async {
    setState(() => on ? _on.add(s.serviceClass) : _on.remove(s.serviceClass));
    await widget.onChanged(s, on);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final small = theme.textTheme.bodySmall
        ?.copyWith(fontSize: 13, color: cs.onSurfaceVariant);

    Widget row(RunningService s) {
      final on = _on.contains(s.serviceClass);
      return ListTile(
        contentPadding: const EdgeInsets.only(left: 16, right: 10),
        title: Text(s.displayServiceClass,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600)),
        subtitle: Text(
          [
            s.isRunning ? l10n.running : l10n.notRunning,
            if (s.isJobService) l10n.onDemand,
            if (!s.isExported) l10n.notExported,
          ].join(' · '),
          style: small?.copyWith(color: s.isRunning ? cs.primary : null),
        ),
        trailing: KeeperSwitch(value: on, onChanged: (v) => _set(s, v)),
        onTap: () => _set(s, !on),
      );
    }

    final own = widget.app.services.where((s) => s.isAppOwned).toList();
    final libraries = widget.app.services.where((s) => !s.isAppOwned).toList();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              child: Row(children: [
                SizedBox.square(
                    dimension: 44,
                    child: AppAvatar(name: widget.app.name, icon: widget.icon)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.app.name,
                          style: titleStyle(theme.textTheme, cs.onSurface, 20)),
                      const SizedBox(height: 2),
                      Text(
                          widget.app.services.any((s) => s.isRunning)
                              ? l10n.pickerHint
                              : l10n.pickerIdle,
                          style: small),
                    ],
                  ),
                ),
              ]),
            ),
            if (own.isNotEmpty) PlainRun([for (final s in own) row(s)]),
            if (libraries.isNotEmpty) ...[
              if (own.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
                  child: Text(l10n.pickerLibraries,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontSize: 13, color: cs.onSurfaceVariant)),
                ),
              PlainRun([for (final s in libraries) row(s)]),
            ],
          ],
        ),
      ),
    );
  }
}
