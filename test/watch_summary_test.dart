import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/audit_event.dart';
import 'package:service_keeper/models/monitored_service.dart';
import 'package:service_keeper/models/watch_summary.dart';

AuditEvent _restart(DateTime at) => AuditEvent(
      timestamp: at,
      packageName: 'a.b',
      serviceClass: 'a.b.S',
      displayLabel: 'S',
      eventType: AuditEventType.restartSuccess,
    );

MonitoredService _service(
        {bool enabled = true, bool? running, bool relaunch = false}) =>
    MonitoredService(
      packageName: 'a.b',
      serviceClass: 'a.b.S',
      displayLabel: 'S',
      enabled: enabled,
      wasRunning: running,
      appRestartEnabled: relaunch,
    );

void main() {
  test('restarts land on their quarter hour, last 24 h only', () {
    final now = DateTime(2026, 5, 2, 22, 40);
    final slots = clockSlots([
      _restart(DateTime(2026, 5, 2, 3, 5)),
      _restart(DateTime(2026, 5, 1, 23, 0)),
      // Yesterday's share of the current quarter hour is already over 23h45.
      _restart(DateTime(2026, 5, 1, 22, 35)),
      // In the future: a clock that was set back.
      _restart(DateTime(2026, 5, 2, 23, 0)),
    ], now);

    expect(slots[clockSlot(DateTime(2026, 5, 2, 3, 0))], hasLength(1));
    expect(slots[clockSlot(DateTime(2026, 5, 1, 23, 0))], hasLength(1));
    expect(slots.expand((s) => s), hasLength(2));
  });

  test('the watch reports the most urgent thing first', () {
    WatchState state(List<MonitoredService> s, {bool ready = true}) =>
        watchState(s, ready: ready);

    expect(state([_service(running: false)], ready: false),
        WatchState.notWatching);
    expect(state([]), WatchState.empty);
    expect(state([_service(enabled: false)]), WatchState.off);
    expect(state([_service(running: true), _service(running: false)]),
        WatchState.stopped);
    expect(state([_service()]), WatchState.checking);
    expect(state([_service(running: true)]), WatchState.allRunning);
  });

  test('a service only its app can start is not a stopped one', () {
    ServiceState state(MonitoredService s, Map<String, bool> refused) =>
        s.withRefusals(refused).state;
    final stopped = _service(running: false);
    final withRelaunch = _service(running: false, relaunch: true);

    expect(state(stopped, {}), ServiceState.crashed);
    expect(state(stopped, {'a.b/a.b.S': false}), ServiceState.unstartable);
    // Opening the app is still worth a try, until that failed too.
    expect(state(withRelaunch, {'a.b/a.b.S': false}), ServiceState.crashed);
    expect(state(withRelaunch, {'a.b/a.b.S': true}), ServiceState.unstartable);
    // It runs when its app wants it to.
    expect(state(_service(running: true), {'a.b/a.b.S': true}),
        ServiceState.running);
    expect(
        watchState([
          _service(running: true),
          stopped.withRefusals({'a.b/a.b.S': false})
        ], ready: true),
        WatchState.allRunning);
  });
}
