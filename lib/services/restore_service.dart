import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_settings_notifier.dart';
import '../look.dart';
import '../models/audit_event.dart';
import '../models/monitored_service.dart';
import 'app_info_service.dart';
import 'backup_service.dart';
import 'database_service.dart';
import 'storage_service.dart';
import 'system_service.dart';

/// A backup checked and adjusted to this device: services of apps that are not
/// installed are disabled, and their accessibility/notification entries dropped.
class PreparedRestore {
  final List<MonitoredService> services;
  final Set<String> a11yKeys;
  final Set<String> notifKeys;
  final Set<String> a11yNotifOffKeys;
  final Set<String> notifListenerNotifOffKeys;
  final AppBackupSettings settings;
  final List<AuditEvent> events;
  final Set<String> missingPackages;

  const PreparedRestore({
    required this.services,
    required this.a11yKeys,
    required this.notifKeys,
    required this.a11yNotifOffKeys,
    required this.notifListenerNotifOffKeys,
    required this.settings,
    required this.events,
    required this.missingPackages,
  });

  /// Limits accessibility and notification monitoring to what is switched on in
  /// Android now. Monitoring turns entries back on, so an unknown file must not
  /// be able to grant that access to an app the user never gave it to.
  PreparedRestore onlyEnabled(Set<String> a11y, Set<String> listeners) =>
      PreparedRestore(
        services: services,
        a11yKeys: a11yKeys.intersection(a11y),
        notifKeys: notifKeys.intersection(listeners),
        a11yNotifOffKeys: a11yNotifOffKeys,
        notifListenerNotifOffKeys: notifListenerNotifOffKeys,
        settings: settings,
        events: events,
        missingPackages: missingPackages,
      );
}

/// Restore logic shared by "Restore from file" and the old-app import.
class RestoreService {
  static final _package = RegExp(r'^\w+(\.\w+)+$');
  static final _component = RegExp(r'^\w+(\.\w+)+/[\w.$]+$');

  static Future<PreparedRestore> prepare(String content) async {
    // Asked per app, because a list of services leaves out apps that are disabled.
    final appInfo = AppInfoService();
    final packages =
        BackupService.decode(content).services.map((s) => s.packageName);
    final installed = <String>{
      for (final package in packages.toSet())
        if (await appInfo.getAppName(package) != null) package,
    };
    return reconcile(content, installed);
  }

  /// Everything that can fail on a bad file fails here, before any data is replaced.
  static PreparedRestore reconcile(
      String content, Set<String> installedPackages) {
    final json = jsonDecode(content);
    if (json is! Map || json['version'] is! int || json['services'] is! List) {
      throw const FormatException('Not a Service Keeper backup');
    }
    final backup = BackupService.decode(content);
    // Names end up in privileged shell commands, and the file can come from
    // anywhere, so refuse anything that is not a plain component name.
    final components = {
      for (final s in backup.services) s.fullServiceName,
      ...backup.a11yMonitoredKeys,
      ...backup.notifMonitoredKeys,
      ...backup.a11yNotifOffKeys,
      ...backup.notifListenerNotifOffKeys,
    };
    if (!components.every(_component.hasMatch) ||
        !backup.services.every((s) => _package.hasMatch(s.packageName))) {
      throw const FormatException('Invalid component name in backup');
    }
    if (backup.services.any(
        (s) => s.intervalMinutes < 1 || (s.customIntervalMinutes ?? 1) < 1)) {
      throw const FormatException('Invalid check interval in backup');
    }
    final missing =
        BackupService.findMissingPackages(backup.services, installedPackages);
    Set<String> present(Set<String> keys) =>
        BackupService.filterKeysForMissing(keys, missing);
    return PreparedRestore(
      services: BackupService.disableMissingServices(backup.services, missing),
      a11yKeys: present(backup.a11yMonitoredKeys),
      notifKeys: present(backup.notifMonitoredKeys),
      a11yNotifOffKeys: present(backup.a11yNotifOffKeys),
      notifListenerNotifOffKeys: present(backup.notifListenerNotifOffKeys),
      settings: backup.settings,
      // Row ids belong to the other database and could clash with rows here.
      events: backup.auditLog
          .map((e) => AuditEvent.fromMap({...e, 'id': null}))
          .toList(),
      missingPackages: missing,
    );
  }

  static Future<void> apply(
      PreparedRestore r, StorageService storage, DatabaseService db) async {
    // Background checks do not look at the list, so stop the replaced ones.
    final system = SystemService();
    for (final s in await storage.loadServices()) {
      await system.cancelMonitorWork(s.workTag);
    }
    await storage.saveServices(r.services);
    await storage.saveA11yMonitoredKeys(r.a11yKeys);
    await storage.saveNotifMonitoredKeys(r.notifKeys);
    await storage.saveA11yNotifOffKeys(r.a11yNotifOffKeys);
    await storage.saveNotifListenerNotifOffKeys(r.notifListenerNotifOffKeys);
    await storage.saveRestoredMissingPackages(r.missingPackages);
    await db.importAuditEvents(r.events);

    final prefs = await SharedPreferences.getInstance();
    final s = r.settings;
    await prefs.setBool('use_app_colors', s.useAppColors);
    await prefs.setBool('global_interval_enabled', s.globalIntervalEnabled);
    await prefs.setInt('default_check_interval', s.defaultCheckInterval);
    await prefs.setBool('use_material_you', s.useMaterialYou);
    for (final MapEntry(:key, :value) in s.more.entries) {
      await switch (value) {
        final bool v => prefs.setBool(key, v),
        final int v => prefs.setInt(key, v),
        _ => prefs.setString(key, '$value'),
      };
    }
    colorfulCardsNotifier.value = s.useAppColors;
    materialYouNotifier.value = s.useMaterialYou;
    if (s.useMaterialYou) {
      wallpaperSeedNotifier.value =
          await AppInfoService.getWallpaperSeedColor();
    }
    appLanguageNotifier.value =
        AppLanguage.fromPreference(prefs.getString(appLanguagePreferenceKey));
    await loadLook(prefs);
    await system.rescheduleAllMonitorWork();
  }

  /// Adds what the backup watches to what is watched now. Settings and history
  /// stay as they are.
  static Future<({int added, int updated})> merge(
      PreparedRestore r, StorageService storage) async {
    final now = {for (final s in await storage.loadServices()) s: s};
    final updated = r.services.where(now.containsKey).length;
    for (final s in r.services) {
      final old = now.remove(s);
      now[s] = old == null
          ? s
          : s.copyWith(
              wasRunning: old.wasRunning,
              lastChecked: old.lastChecked,
              lastRestarted: old.lastRestarted);
    }
    await storage.saveServices(now.values.toList());
    final a11y = await storage.loadA11yMonitoredKeys();
    final notif = await storage.loadNotifMonitoredKeys();
    await storage.saveA11yMonitoredKeys({...a11y, ...r.a11yKeys});
    await storage.saveNotifMonitoredKeys({...notif, ...r.notifKeys});
    await storage.saveA11yNotifOffKeys({
      ...(await storage.loadA11yNotifOffKeys()).difference(r.a11yKeys),
      ...r.a11yNotifOffKeys
    });
    await storage.saveNotifListenerNotifOffKeys({
      ...(await storage.loadNotifListenerNotifOffKeys())
          .difference(r.notifKeys),
      ...r.notifListenerNotifOffKeys
    });
    await storage.saveRestoredMissingPackages(
        {...await storage.loadRestoredMissingPackages(), ...r.missingPackages});
    await SystemService().rescheduleAllMonitorWork();
    return (
      added: r.services.length -
          updated +
          r.a11yKeys.difference(a11y).length +
          r.notifKeys.difference(notif).length,
      updated: updated,
    );
  }
}
