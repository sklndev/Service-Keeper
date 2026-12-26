import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../models/app_choice.dart';
import '../models/monitored_service.dart';
import '../services/app_info_service.dart';
import '../services/service_manager.dart';
import 'app_tile.dart';

/// Apps that run right now, for a list that has nothing in it yet.
class SuggestedApps extends StatefulWidget {
  const SuggestedApps(
      {super.key, required this.manager, required this.onPicked});

  final ServiceManager manager;
  final ValueChanged<List<MonitoredService>> onPicked;

  @override
  State<SuggestedApps> createState() => _SuggestedAppsState();
}

class _SuggestedAppsState extends State<SuggestedApps> {
  static const _most = 8;
  List<AppChoice> _apps = const [];
  final _icons = <String, Uint8List>{};
  String? _picked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await widget.manager.listAllServices();
    final apps = [
      for (final app in AppChoice.group(all))
        if (app.suggested.isNotEmpty) app
    ].take(_most).toList();
    await Future.wait(apps.map((app) async {
      final icon = await AppInfoService().getAppIcon(app.packageName);
      if (icon != null) _icons[app.packageName] = icon;
    }));
    if (mounted) setState(() => _apps = apps);
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: _apps.isEmpty ? 0 : 1,
        duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260),
        curve: settleCurve,
        child: _apps.isEmpty
            ? const SizedBox(width: double.infinity)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                    child: Text(context.l10n.pickerRunning,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.primary)),
                  ),
                  GridView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 104,
                        mainAxisExtent: AppTile.heightFor(context)),
                    children: [
                      for (final app in _apps)
                        AppTile(
                          name: app.name,
                          icon: _icons[app.packageName],
                          watched: _picked == app.packageName,
                          onTap: (_) {
                            if (_picked != null) return;
                            Haptics.tick();
                            setState(() => _picked = app.packageName);
                            widget.onPicked([
                              for (final s in app.suggested) s.toMonitored()
                            ]);
                          },
                        ),
                    ],
                  ),
                ],
              ),
      );
}
