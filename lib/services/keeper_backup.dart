import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup_service.dart';
import 'database_service.dart';
import 'storage_service.dart';

/// Collects a full backup and writes it to the folders chosen in settings.
class KeeperBackup {
  static const _channel = MethodChannel('me.skln.servicekeeper/shizuku');

  /// "never", "changes", "daily" or "weekly".
  static const autoKey = 'backup_auto';
  static const _exportedKey = 'backup_exported';

  static Future<BackupData> collect({bool history = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService();
    return BackupData(
      version: BackupService.currentVersion,
      exportedAt: DateTime.now(),
      services: await storage.loadServices(),
      a11yMonitoredKeys: await storage.loadA11yMonitoredKeys(),
      notifMonitoredKeys: await storage.loadNotifMonitoredKeys(),
      a11yNotifOffKeys: await storage.loadA11yNotifOffKeys(),
      notifListenerNotifOffKeys: await storage.loadNotifListenerNotifOffKeys(),
      settings: AppBackupSettings(
        useAppColors: prefs.getBool('use_app_colors') ?? false,
        globalIntervalEnabled: prefs.getBool('global_interval_enabled') ?? true,
        defaultCheckInterval: prefs.getInt('default_check_interval') ?? 15,
        useMaterialYou: prefs.getBool('use_material_you') ?? false,
        more: {
          for (final key in AppBackupSettings.moreKeys.keys)
            if (prefs.get(key) case final Object value) key: value,
        },
      ),
      auditLog: [
        if (history)
          for (final e in await DatabaseService().getAllEvents()) e.toMap()
      ],
    );
  }

  /// What the user set up, without what changes by itself, such as the history.
  static String fingerprint(BackupData data) => jsonEncode([
        for (final s in data.services)
          s.toJson()
            ..remove('lastRestarted')
            ..remove('lastChecked')
            ..remove('wasRunning'),
        ...[
          data.a11yMonitoredKeys,
          data.notifMonitoredKeys,
          data.a11yNotifOffKeys,
          data.notifListenerNotifOffKeys
        ].map((keys) => keys.toList()..sort()),
        data.settings.toJson(),
      ]);

  static String stamp(DateTime t) => t
      .toIso8601String()
      .substring(0, 19)
      .replaceAll(RegExp('[-:]'), '')
      .replaceAll('T', '_');

  /// Folder names by target ("local" or "cloud").
  static Future<Map<String, String>> folders() async =>
      await _channel.invokeMapMethod<String, String>('backupFolders') ?? {};

  /// False if the user backed out.
  static Future<bool> pickFolder(String target) async =>
      await _channel
          .invokeMethod<bool>('pickBackupFolder', {'target': target}) ??
      false;

  static Future<void> clearFolder(String target) =>
      _channel.invokeMethod('clearBackupFolder', {'target': target});

  static Future<void> setAuto(String every) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(autoKey, every);
    await _channel
        .invokeMethod('scheduleTask', {'task': 'backup', 'every': every});
  }

  /// The daily or weekly backup, while the app is closed.
  static Future<void> exportScheduled() async {
    final prefs = await SharedPreferences.getInstance();
    if (const ['daily', 'weekly'].contains(prefs.getString(autoKey))) {
      await export(automatic: true);
    }
  }

  /// Writes to every folder and returns how many took it.
  static Future<int> export({bool automatic = false}) async {
    final data = await collect();
    final saved = await _channel.invokeMethod<int>('saveBackup', {
          'content': BackupService.encode(data),
          'stamp': stamp(data.exportedAt),
          'automatic': automatic,
        }) ??
        0;
    if (saved > 0) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_exportedKey, fingerprint(data).hashCode);
    }
    return saved;
  }

  /// Backs up when the app is left, if that is on and something was changed.
  static Future<void> exportIfChanged() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(autoKey) != 'changes') return;
      final changed = fingerprint(await collect(history: false)).hashCode;
      if (prefs.getInt(_exportedKey) == changed) return;
      await export(automatic: true);
    } on PlatformException {
      // The folder is out of reach. The next time the app is left tries again.
    }
  }
}
