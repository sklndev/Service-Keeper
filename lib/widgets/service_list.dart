import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/app_choice.dart';
import '../models/monitored_service.dart';
import 'app_tile.dart';
import 'run_card.dart';
import 'service_switch_row.dart';

/// Every app as a row that opens onto its services, for choosing them one by
/// one or all the running ones at once. A sliver.
class ServiceList extends StatefulWidget {
  const ServiceList({
    super.key,
    required this.apps,
    required this.query,
    required this.icon,
    required this.isWatched,
    required this.onChanged,
  });

  final List<AppChoice> apps;
  final String query;
  final Uint8List? Function(String packageName) icon;
  final bool Function(RunningService) isWatched;
  final Future<void> Function(RunningService, bool on) onChanged;

  @override
  State<ServiceList> createState() => _ServiceListState();
}

class _ServiceListState extends State<ServiceList> {
  bool _runningOnly = false;
  bool _ownOnly = false;

  /// What of [app] the search and the two filters leave.
  List<RunningService> _shown(AppChoice app) {
    final query = widget.query;
    final whole = app.matchesName(query);
    return [
      for (final s in app.services)
        if ((!_runningOnly || s.isRunning) &&
            (!_ownOnly || s.isAppOwned) &&
            (whole || AppChoice.serviceMatches(s, query)))
          s
    ];
  }

  Widget _app(AppChoice app, List<RunningService> services) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final running = services.where((s) => s.isRunning).toList();
    final unwatched = [
      for (final s in running)
        if (!widget.isWatched(s)) s
    ];
    final watched = app.services.where(widget.isWatched).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: RunCard(
        first: true,
        last: true,
        child: ExpansionTile(
          key: PageStorageKey(app.packageName),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: SizedBox.square(
              dimension: 40,
              child: AppAvatar(
                  name: app.name, icon: widget.icon(app.packageName))),
          title: Text(app.name,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          subtitle: Text(
            [
              l10n.serviceCount(services.length),
              if (running.isNotEmpty) l10n.runningCount(running.length),
              if (watched > 0) l10n.monitored('$watched'),
            ].join(' · '),
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
          ),
          children: [
            if (unwatched.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      for (final s in unwatched) {
                        await widget.onChanged(s, true);
                      }
                    },
                    icon: const Icon(Icons.playlist_add, size: 18),
                    label: Text(l10n.monitorRunningService(unwatched.length)),
                  ),
                ),
              ),
            for (final s in services)
              ServiceSwitchRow(s,
                  watched: widget.isWatched(s),
                  onChanged: (on) => widget.onChanged(s, on)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final found = [
      for (final app in widget.apps)
        if (_shown(app) case final services when services.isNotEmpty)
          (app, services)
    ];
    return SliverMainAxisGroup(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Wrap(spacing: 8, children: [
            FilterChip(
              label: Text(l10n.runningOnly),
              selected: _runningOnly,
              onSelected: (v) => setState(() => _runningOnly = v),
            ),
            FilterChip(
              label: Text(l10n.appServicesOnly),
              selected: _ownOnly,
              onSelected: (v) => setState(() => _ownOnly = v),
            ),
          ]),
        ),
      ),
      if (found.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: Text(l10n.noMatchingServices)),
          ),
        ),
      SliverList.builder(
        itemCount: found.length,
        itemBuilder: (context, i) => _app(found[i].$1, found[i].$2),
      ),
    ]);
  }
}
