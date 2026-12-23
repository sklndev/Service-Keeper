import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/services/old_app_migration_service.dart';
import 'package:service_keeper/services/restore_service.dart';

String _backup({
  String package = 'com.example.app',
  String serviceClass = 'com.example.app.BarService',
  List<String> a11yKeys = const ['com.example.app/com.example.app.A11y'],
}) =>
    jsonEncode({
      'version': 3,
      'exportedAt': '2026-12-23T07:00:00.000',
      'services': [
        {
          'packageName': package,
          'serviceClass': serviceClass,
          'displayLabel': 'Bar',
          'intervalMinutes': 15,
          'enabled': true,
        }
      ],
      'a11yMonitoredKeys': a11yKeys,
      'appSettings': {'defaultCheckInterval': 30},
    });

void main() {
  test('steps follow the state of the old app and the import', () {
    MigrationStep step(bool installed, bool imported, bool backup) =>
        OldAppMigrationService.stepFor(
            oldAppInstalled: installed, imported: imported, hasBackup: backup);

    expect(step(true, false, false), MigrationStep.bringData);
    expect(step(true, false, true), MigrationStep.confirmImport);
    expect(step(true, true, false), MigrationStep.removeOldApp);
    expect(step(false, true, false), MigrationStep.done);
    // A backup is still offered if the old app was removed by hand first.
    expect(step(false, false, true), MigrationStep.confirmImport);
  });

  test('an installed app without listed services, as when disabled, is kept',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('me.skln.servicekeeper/shizuku');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? name = 'Example';
    messenger.setMockMethodCallHandler(channel,
        (call) async => call.method == 'getAppName' ? name : const <Object>[]);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    var restore = await RestoreService.prepare(_backup());
    expect(restore.missingPackages, isEmpty);
    expect(restore.services.single.enabled, isTrue);

    name = null;
    restore = await RestoreService.prepare(_backup());
    expect(restore.missingPackages, {'com.example.app'});
  });

  group('reconcile', () {
    test('keeps monitors of installed apps', () {
      final r = RestoreService.reconcile(_backup(), {'com.example.app'});
      expect(r.services.single.enabled, isTrue);
      expect(r.a11yKeys, hasLength(1));
      expect(r.missingPackages, isEmpty);
    });

    test('disables monitors of missing apps instead of dropping them', () {
      final r = RestoreService.reconcile(_backup(), {});
      expect(r.services.single.enabled, isFalse);
      expect(r.a11yKeys, isEmpty);
    });

    test('rejects names that could inject shell commands', () {
      for (final bad in [
        _backup(package: r'com.example.app; reboot'),
        _backup(serviceClass: r'com.example.$(reboot)'),
        _backup(serviceClass: 'com.example.Bar\nreboot'),
        _backup(a11yKeys: ['com.example.app/a:b;reboot']),
      ]) {
        expect(() => RestoreService.reconcile(bad, {'com.example.app'}),
            throwsFormatException);
      }
    });

    test('rejects unusable files before anything is replaced', () {
      final badHistory = jsonDecode(_backup()) as Map<String, dynamic>;
      badHistory['auditLog'] = [
        {'timestamp': 'nonsense'}
      ];
      final badInterval = jsonDecode(_backup()) as Map<String, dynamic>;
      (badInterval['services'] as List).first['intervalMinutes'] = 0;
      for (final bad in [
        '',
        '[]',
        '{}',
        '{"version": 3}',
        jsonEncode(badHistory),
        jsonEncode(badInterval),
      ]) {
        expect(() => RestoreService.reconcile(bad, {}), throwsA(anything),
            reason: bad);
      }
    });

    test('drops history row ids, which could clash', () {
      final json = jsonDecode(_backup()) as Map<String, dynamic>;
      json['auditLog'] = [
        {
          'id': 7,
          'timestamp': '2026-12-23T07:00:00.000',
          'package_name': 'com.example.app',
          'service_class': 'com.example.app.BarService',
          'display_label': 'Bar',
          'event_type': 'RESTART_SUCCESS',
        }
      ];
      final r = RestoreService.reconcile(jsonEncode(json), {});
      expect(r.events.single.id, isNull);
    });

    test('never adds access that is switched off in Android', () {
      final r = RestoreService.reconcile(_backup(), {'com.example.app'});
      expect(r.onlyEnabled({}, {}).a11yKeys, isEmpty);
      expect(r.onlyEnabled(r.a11yKeys, {}).a11yKeys, r.a11yKeys);
    });
  });
}
