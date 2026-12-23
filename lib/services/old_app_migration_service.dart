import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'database_service.dart';
import 'restore_service.dart';
import 'shizuku_service.dart';
import 'storage_service.dart';
import 'system_service.dart';

enum MigrationStep { bringData, confirmImport, removeOldApp, done }

class IncomingBackup {
  final int id;
  final PreparedRestore restore;

  /// Accessibility and notification entries left out because they are off in Android.
  final int leftOut;

  const IncomingBackup(this.id, this.restore, this.leftOut);
}

/// What to show now, and the backup waiting to be confirmed, if any.
class MigrationState {
  final MigrationStep step;
  final IncomingBackup? incoming;
  final DateTime? importedAt;

  /// This app's name in the share menu. Follows Android's language, which can
  /// differ from the language chosen in the app.
  final String importLabel;

  const MigrationState(
      this.step, this.incoming, this.importedAt, this.importLabel);
}

/// Moves a user over from the app's previous ID, com.shaunkleyn.service_keeper.
/// The old app's releases cannot be updated, so everything runs from this app.
class OldAppMigrationService {
  static const _channel = MethodChannel('me.skln.servicekeeper/shizuku');
  static const _importedAtKey = 'old_app_data_imported_at';
  static const _skippedKey = 'old_app_migration_skipped';

  final _shizuku = ShizukuService();
  final _storage = StorageService();

  static MigrationStep stepFor({
    required bool oldAppInstalled,
    required bool imported,
    required bool hasBackup,
  }) {
    if (hasBackup) return MigrationStep.confirmImport;
    if (!oldAppInstalled) return MigrationStep.done;
    return imported ? MigrationStep.removeOldApp : MigrationStep.bringData;
  }

  Future<T?> _invoke<T>(String method, [Map<String, Object>? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> _call(String method, [Map<String, Object>? arguments]) async =>
      await _invoke<bool>(method, arguments) ?? false;

  Future<int> _incomingId() async =>
      await _invoke<int>('incomingBackupId') ?? 0;

  Future<bool> isOldAppInstalled() => _call('isOldAppInstalled');
  Future<bool> openOldApp() => _call('openOldApp');
  Future<bool> requestSystemRemoval() => _call('requestOldAppSystemRemoval');

  /// Whether to show the migration screen when the app opens or resumes.
  Future<bool> shouldShow({bool postponed = false}) async {
    if (await _incomingId() != 0) return true;
    if (postponed) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_skippedKey) ?? false) return false;
    return isOldAppInstalled();
  }

  Future<void> skip() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_skippedKey, true);
  }

  /// Reads the current state. The backup is read again every time, so sharing a
  /// newer one replaces the one on screen.
  /// Throws a [FormatException] if the received file is not a usable backup.
  Future<MigrationState> load() async {
    IncomingBackup? incoming;
    final id = await _incomingId();
    if (id != 0) {
      try {
        final content = await _invoke<String>('readIncomingBackup');
        final all = await RestoreService.prepare(content ?? '');
        final system = SystemService();
        final restore = all.onlyEnabled(
          await system.getEnabledAccessibilityServices(),
          await system.getEnabledNotificationListeners(),
        );
        final leftOut = all.a11yKeys.length +
            all.notifKeys.length -
            restore.a11yKeys.length -
            restore.notifKeys.length;
        incoming = IncomingBackup(id, restore, leftOut);
      } catch (_) {
        await discard(id);
        throw const FormatException('Not a Service Keeper backup');
      }
    }
    final prefs = await SharedPreferences.getInstance();
    final importedAt = DateTime.tryParse(prefs.getString(_importedAtKey) ?? '');
    final step = stepFor(
      oldAppInstalled: await isOldAppInstalled(),
      imported: importedAt != null,
      hasBackup: incoming != null,
    );
    final importLabel = await _invoke<String>('importLabel') ??
        'Import into new Service Keeper';
    return MigrationState(step, incoming, importedAt, importLabel);
  }

  Future<int> currentServiceCount() async =>
      (await _storage.loadServices()).length;

  /// Deletes the received backup, unless a newer one has replaced it.
  Future<void> discard(int id) => _call('clearIncomingBackup', {'id': id});

  /// Imports the backup, and checks it was stored before the old app can be
  /// offered for removal.
  Future<void> import(IncomingBackup incoming) async {
    await RestoreService.apply(incoming.restore, _storage, DatabaseService());
    if (await currentServiceCount() != incoming.restore.services.length) {
      throw StateError('Imported services could not be verified');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_importedAtKey, DateTime.now().toIso8601String());
    await discard(incoming.id);
  }

  /// Goes back to bringing data over, for changes made in the old app since.
  Future<void> startAgain() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_importedAtKey);
  }

  Future<ShizukuStatus> shizukuStatus() => _shizuku.checkStatus();

  /// Asks for Shizuku access if needed, then removes the old app.
  /// Returns false if the old app is still installed.
  Future<bool> removeOldApp() async {
    final allowed = await _shizuku.checkStatus() == ShizukuStatus.ready ||
        await _shizuku.requestPermission();
    return allowed && await _call('removeOldApp');
  }
}
