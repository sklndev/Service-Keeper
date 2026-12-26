import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/audit_event.dart';
import 'package:service_keeper/models/outage.dart';

void main() {
  final noon = DateTime(2026, 12, 25, 12);
  AuditEvent event(int minute, AuditEventType type, [String service = 'S']) =>
      AuditEvent(
        timestamp: noon.add(Duration(minutes: minute)),
        packageName: 'a',
        serviceClass: service,
        displayLabel: service,
        eventType: type,
      );
  const down = AuditEventType.detectedStopped;
  const failed = AuditEventType.restartFailed;
  const back = AuditEventType.restartSuccess;
  List<(int, int, bool)> read(List<AuditEvent> events,
          {Set<String> stopped = const {}}) =>
      [
        for (final o in outagesIn(events,
            now: noon.add(const Duration(minutes: 600)), stopped: stopped))
          (
            o.from.difference(noon).inMinutes,
            o.to.difference(noon).inMinutes,
            o.open
          )
      ];

  test('runs from the first sighting to the restart, through failed tries', () {
    expect(
        read([
          event(0, down),
          event(0, failed),
          event(15, down),
          event(15, failed),
          event(30, back),
          event(90, back), // Asked for by hand, nothing was down.
        ]),
        [(0, 30, false)]);
  });

  test('never claims more than was seen', () {
    // It came back by itself some time after minute 15, unrecorded.
    expect(
        read([
          event(0, down),
          event(15, down),
          event(300, down),
          event(301, back)
        ]),
        [(0, 15, false), (300, 301, false)]);
    expect(read([event(590, down)]), [(590, 590, false)]);
    expect(read([event(500, down)], stopped: {'a/S'}), [(500, 600, true)]);
  });

  test('services that were down together count once', () {
    final outages = outagesIn([
      event(0, down),
      event(20, back),
      event(10, down, 'T'),
      event(30, back, 'T'),
      event(40, down),
      event(40, back),
    ], now: noon);
    expect(downtime(outages), const Duration(minutes: 30));
  });
}
