import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../services/system_service.dart';
import '../services/update_service.dart';
import 'card_run.dart';
import 'setting_choice.dart';
import 'setting_row.dart';
import 'setting_switch.dart';
import 'update_sheet.dart';

/// When to look for updates, and a way to look now.
class UpdateSection extends StatefulWidget {
  const UpdateSection({super.key});

  @override
  State<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends State<UpdateSection> {
  String _every = 'never';
  bool _notify = true, _keep = false, _canInstall = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _every = prefs.getString(UpdateService.scheduleKey) ?? 'never';
      _notify = prefs.getBool(UpdateService.notifyKey) ?? true;
      _keep = prefs.getBool(UpdateService.keepFileKey) ?? false;
    });
    final can = await UpdateService.canInstall();
    if (mounted) setState(() => _canInstall = can);
  }

  Future<void> _set(String key, bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, on);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final background = _every == 'daily' || _every == 'weekly';
    return CardRun(children: [
      SettingChoice<String>(
        icon: Icons.schedule,
        title: l10n.updateEvery,
        tip: l10n.updateEveryTip,
        value: _every,
        options: [
          ('start', l10n.updateAtStart, l10n.updateAtStartShort),
          ('daily', l10n.updateDaily, l10n.updateDailyShort),
          ('weekly', l10n.updateWeekly, l10n.updateWeeklyShort),
          ('never', l10n.updateNever, null),
        ],
        onChanged: (v) {
          setState(() => _every = v);
          UpdateService.setSchedule(v);
        },
      ),
      SettingSwitch(
        icon: Icons.notifications_outlined,
        title: l10n.updateNotify,
        value: _notify && background,
        enabled: background,
        onBlocked: () => ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.updateNotifyBlocked))),
        onChanged: (v) async {
          setState(() => _notify = v);
          await _set(UpdateService.notifyKey, v);
          if (v) await SystemService().requestNotificationPermission();
        },
      ),
      if (_canInstall)
        SettingSwitch(
          icon: Icons.save_alt,
          title: l10n.updateKeepFile,
          value: _keep,
          onChanged: (v) {
            setState(() => _keep = v);
            _set(UpdateService.keepFileKey, v);
          },
        ),
      ValueListenableBuilder<UpdateInfo?>(
        valueListenable: UpdateService.available,
        builder: (context, info, _) => SettingRow(
          icon: Icons.new_releases_outlined,
          title: info == null
              ? l10n.updateCheck
              : l10n.updateAvailable(info.version),
          onTap: () => showUpdateSheet(context),
          trailing: const Icon(Icons.chevron_right),
        ),
      ),
    ]);
  }
}
