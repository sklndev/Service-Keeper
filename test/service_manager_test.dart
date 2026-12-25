import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/monitored_service.dart';
import 'package:service_keeper/services/service_manager.dart';
import 'package:service_keeper/services/shizuku_service.dart';

const _pkg = 'com.example.app';
const _dead =
    '* ServiceRecord{fd9fefb u0 $_pkg/.BarService c:shell}\n    app=null\n';
const _live =
    '* ServiceRecord{fd9fefb u0 $_pkg/.BarService c:shell}\n    app=ProcessRecord{4c 1:$_pkg/u0a1}\n';

/// Direct starts fail; [_startAction] (if any) is the broadcast that starts the service.
class _FakeShizuku extends ShizukuService {
  _FakeShizuku(this._startAction, {this.hopeless = false});
  final bool hopeless;
  final String? _startAction;
  final commands = <String>[];
  final relaunched = <String>[];
  final queued = <String>[];
  bool running = false;

  @override
  Future<String?> exec(String command) async {
    commands.add(command);
    if (command.startsWith('am start-foreground-service') ||
        command.startsWith('am startservice')) {
      return 'Error: Requires permission not exported from uid 1';
    }
    if (_startAction != null && command.contains('-a $_startAction ')) {
      running = true;
    }
    if (command.startsWith('dumpsys activity services')) {
      return running ? _live : _dead;
    }
    return '';
  }

  @override
  Future<bool> relaunchApp(String packageName) async {
    relaunched.add(packageName);
    return true;
  }

  @override
  Future<bool> noteFailedStart(MonitoredService service) async => hopeless;

  @override
  Future<void> queueRelaunch(MonitoredService service) async {
    queued.add(service.packageName);
  }
}

MonitoredService _service() => MonitoredService.fromJson({
      'packageName': _pkg,
      'serviceClass': '$_pkg.BarService',
      'displayLabel': 'BarService',
      'intervalMinutes': 15,
      'enabled': true,
      'appRestartEnabled': true,
    });

void main() {
  test('a record with app=null is not running', () async {
    final shizuku = _FakeShizuku(null);
    final manager = ServiceManager(shizuku);
    expect(await manager.isServiceRunning(_service()), isFalse);
    shizuku.running = true;
    expect(await manager.isServiceRunning(_service()), isTrue);
  });

  test('a start broadcast is preferred over launching the app', () async {
    final shizuku = _FakeShizuku('$_pkg.INTENT_START_SERVICE');
    final (ok, detail) = await ServiceManager(shizuku).startService(_service());
    expect(ok, isTrue);
    expect(detail, contains('INTENT_START_SERVICE'));
    expect(shizuku.relaunched, isEmpty);
  });

  test('launches the app after at most two broadcasts', () async {
    final shizuku = _FakeShizuku(null);
    final (ok, detail) = await ServiceManager(shizuku).startService(_service());
    expect(ok, isTrue);
    expect(detail, 'restart method: app launch');
    expect(shizuku.relaunched, [_pkg]);
    expect(shizuku.commands.where((c) => c.startsWith('am broadcast')),
        hasLength(2));
  });

  test('no relaunch is queued for a service only its app can start', () async {
    final shizuku = _FakeShizuku(null, hopeless: true);
    expect(
        await ServiceManager(shizuku).startService(_service(), automatic: true),
        (false, ServiceManager.onlyOwnApp));
    expect(shizuku.queued, isEmpty);
  });

  test('an automatic restart queues the app launch, a manual one does not',
      () async {
    final shizuku = _FakeShizuku(null);
    final manager = ServiceManager(shizuku);
    expect(await manager.startService(_service(), automatic: true),
        (false, ServiceManager.relaunchQueued));
    expect(shizuku.relaunched, isEmpty);
    expect(shizuku.queued, [_pkg]);
    expect((await manager.startService(_service())).$1, isTrue);
    expect(shizuku.queued, hasLength(1));
  });
}
