import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/keeper_gap.dart';
import '../models/monitored_service.dart';
import 'database_service.dart';

class StorageService {
  final _db = DatabaseService();

  // SharedPreferences key used by MonitorWorker.kt on the native side
  static const _nativeKey = 'monitored_services';

  // Separate keys for a11y and notification listener monitoring
  // (never mixed into the main service DB)
  static const _a11yKey = 'a11y_monitored';
  static const _notifKey = 'notif_monitored';

  Future<List<MonitoredService>> loadServices() => _db.loadServices();

  Future<void> saveServices(List<MonitoredService> services) async {
    await _db.saveAllServices(services);
    await _syncToPrefs(services);
  }

  Future<void> addService(MonitoredService service) async {
    await _db.upsertService(service);
    await _syncToPrefs(await _db.loadServices());
  }

  Future<void> removeService(MonitoredService service) async {
    await _db.removeService(service);
    await _syncToPrefs(await _db.loadServices());
  }

  Future<void> updateService(MonitoredService service) async {
    await _db.upsertService(service);
    await _syncToPrefs(await _db.loadServices());
  }

  /// Keeps flutter.monitored_services in SharedPreferences so MonitorWorker
  /// can read it on device boot without needing Flutter running.
  Future<void> _syncToPrefs(List<MonitoredService> services) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nativeKey, MonitoredService.listToJson(services));
  }

  // ── Accessibility monitor storage ─────────────────────────────────────────

  /// When Service Keeper itself was off. Written natively, so load the restarts
  /// or the history first. That reads the preferences afresh.
  Future<List<KeeperGap>> loadKeeperGaps() async {
    final prefs = await SharedPreferences.getInstance();
    return KeeperGap.parse(prefs.getString('keeper_gaps'));
  }

  /// Watches every access found on the very first start. After that nothing is
  /// watched without being asked for.
  Future<void> adoptAccess(
      Future<(Set<String>, Set<String>)> Function() find) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final a11y = prefs.containsKey(_a11yKey);
    final notif = prefs.containsKey(_notifKey);
    if (a11y && notif) return;
    final (services, listeners) = await find();
    if (!a11y) await prefs.setString(_a11yKey, jsonEncode(services.toList()));
    if (!notif) {
      await prefs.setString(_notifKey, jsonEncode(listeners.toList()));
    }
  }

  Future<Set<String>> loadA11yMonitoredKeys() async {
    final prefs = await SharedPreferences.getInstance();
    // An answered notification changes it outside the app.
    await prefs.reload();
    final raw = prefs.getString(_a11yKey);
    if (raw == null) return {};
    return Set<String>.from(jsonDecode(raw) as List);
  }

  Future<void> addA11yMonitored(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadA11yMonitoredKeys();
    keys.add('$pkg/$cls');
    await prefs.setString(_a11yKey, jsonEncode(keys.toList()));
  }

  Future<void> removeA11yMonitored(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadA11yMonitoredKeys();
    keys.remove('$pkg/$cls');
    await prefs.setString(_a11yKey, jsonEncode(keys.toList()));
  }

  // ── Notification listener monitor storage ─────────────────────────────────

  Future<Set<String>> loadNotifMonitoredKeys() async {
    final prefs = await SharedPreferences.getInstance();
    // An answered notification changes it outside the app.
    await prefs.reload();
    final raw = prefs.getString(_notifKey);
    if (raw == null) return {};
    return Set<String>.from(jsonDecode(raw) as List);
  }

  Future<void> addNotifMonitored(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadNotifMonitoredKeys();
    keys.add('$pkg/$cls');
    await prefs.setString(_notifKey, jsonEncode(keys.toList()));
  }

  Future<void> removeNotifMonitored(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadNotifMonitoredKeys();
    keys.remove('$pkg/$cls');
    await prefs.setString(_notifKey, jsonEncode(keys.toList()));
  }

  // ── Accessibility notification preferences ────────────────────────────────
  // Stores keys where notifications are DISABLED (default = enabled)

  static const _a11yNotifOffKey = 'a11y_notif_off';

  Future<Set<String>> loadA11yNotifOffKeys() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_a11yNotifOffKey);
    if (raw == null) return {};
    return Set<String>.from(jsonDecode(raw) as List);
  }

  Future<void> setA11yNotifOff(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadA11yNotifOffKeys();
    keys.add('$pkg/$cls');
    await prefs.setString(_a11yNotifOffKey, jsonEncode(keys.toList()));
  }

  Future<void> clearA11yNotifOff(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadA11yNotifOffKeys();
    keys.remove('$pkg/$cls');
    await prefs.setString(_a11yNotifOffKey, jsonEncode(keys.toList()));
  }

  // ── Notification listener notification preferences ────────────────────────
  // Stores keys where notifications are DISABLED (default = enabled)

  static const _notifListenerNotifOffKey = 'notif_listener_notif_off';

  Future<Set<String>> loadNotifListenerNotifOffKeys() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notifListenerNotifOffKey);
    if (raw == null) return {};
    return Set<String>.from(jsonDecode(raw) as List);
  }

  Future<void> setNotifListenerNotifOff(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadNotifListenerNotifOffKeys();
    keys.add('$pkg/$cls');
    await prefs.setString(_notifListenerNotifOffKey, jsonEncode(keys.toList()));
  }

  Future<void> clearNotifListenerNotifOff(String pkg, String cls) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = await loadNotifListenerNotifOffKeys();
    keys.remove('$pkg/$cls');
    await prefs.setString(_notifListenerNotifOffKey, jsonEncode(keys.toList()));
  }

  // ── Global interval check setting ────────────────────────────────────────

  static const _globalIntervalEnabledKey = 'global_interval_enabled';

  Future<bool> getGlobalIntervalEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_globalIntervalEnabledKey) ?? true;
  }

  Future<void> setGlobalIntervalEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_globalIntervalEnabledKey, enabled);
  }

  static const _defaultCheckIntervalKey = 'default_check_interval';

  /// In minutes, for services without an interval of their own.
  Future<int> getDefaultCheckInterval() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_defaultCheckIntervalKey) ?? 15;
  }

  Future<void> setDefaultCheckInterval(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_defaultCheckIntervalKey, minutes);
  }

  // ── App relaunch idle gating ────────────────────────────────────────────
  // Read natively (with the "flutter." prefix) by MonitorWorker.kt and
  // KeeperForegroundService.kt before attempting the app-relaunch fallback.
  // Mode is one of: 'always', 'no_foreground_app', 'inactivity', 'locked'.

  static const _relaunchIdleModeKey = 'relaunch_idle_mode';
  static const _relaunchInactivitySecondsKey = 'relaunch_inactivity_seconds';

  Future<String> getRelaunchIdleMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_relaunchIdleModeKey) ?? 'inactivity';
  }

  Future<void> setRelaunchIdleMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_relaunchIdleModeKey, mode);
  }

  Future<int> getRelaunchInactivitySeconds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_relaunchInactivitySecondsKey) ?? 60;
  }

  Future<void> setRelaunchInactivitySeconds(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_relaunchInactivitySecondsKey, seconds);
  }

  static const _relaunchWaitForMediaKey = 'relaunch_wait_for_media';

  Future<bool> getRelaunchWaitForMedia() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_relaunchWaitForMediaKey) ?? false;
  }

  Future<void> setRelaunchWaitForMedia(bool wait) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_relaunchWaitForMediaKey, wait);
  }

  // ── Bulk-save for backup/restore ──────────────────────────────────────────

  Future<void> saveA11yMonitoredKeys(Set<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_a11yKey, jsonEncode(keys.toList()));
  }

  Future<void> saveNotifMonitoredKeys(Set<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notifKey, jsonEncode(keys.toList()));
  }

  Future<void> saveA11yNotifOffKeys(Set<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_a11yNotifOffKey, jsonEncode(keys.toList()));
  }

  Future<void> saveNotifListenerNotifOffKeys(Set<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notifListenerNotifOffKey, jsonEncode(keys.toList()));
  }

  // ── Restored-but-missing package tracking ────────────────────────────────

  static const _restoredMissingKey = 'restored_missing_packages';

  Future<Set<String>> loadRestoredMissingPackages() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_restoredMissingKey);
    if (raw == null) return <String>{};
    return Set<String>.from(jsonDecode(raw) as List);
  }

  Future<void> saveRestoredMissingPackages(Set<String> packages) async {
    final prefs = await SharedPreferences.getInstance();
    if (packages.isEmpty) {
      await prefs.remove(_restoredMissingKey);
    } else {
      await prefs.setString(_restoredMissingKey, jsonEncode(packages.toList()));
    }
  }

  Future<void> clearRestoredMissingPackage(String packageName) async {
    final packages = await loadRestoredMissingPackages();
    packages.remove(packageName);
    await saveRestoredMissingPackages(packages);
  }
}
