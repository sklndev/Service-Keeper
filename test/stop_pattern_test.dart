import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/audit_event.dart';
import 'package:service_keeper/models/stop_pattern.dart';

void main() {
  final now = DateTime(2026, 12, 25, 21, 50);
  AuditEvent stop(int daysAgo, int hour, int minute, [String app = 'a']) =>
      AuditEvent(
        timestamp: DateTime(2026, 12, 25 - daysAgo, hour, minute),
        packageName: app,
        serviceClass: '$app.S',
        displayLabel: 'S',
        eventType: AuditEventType.detectedStopped,
      );
  final noise = [stop(1, 9, 0), stop(2, 14, 20), stop(4, 3, 5), stop(6, 23, 0)];

  test('finds the hour an app is stopped most days', () {
    final found = findPattern([
      ...noise,
      for (final (day, minute) in [(1, 25), (2, 40), (3, 30), (5, 20), (6, 35)])
        stop(day, 22, minute),
      stop(1, 12, 0, 'b'),
    ], now)!;
    expect((found.packageName, found.days, found.of), ('a', 5, 6));
    expect(found.minute, closeTo(22 * 60 + 30, 5));
  });

  test('also across midnight', () {
    final found = findPattern([
      ...noise,
      stop(1, 23, 50),
      stop(2, 0, 5),
      stop(3, 0, 10),
      stop(5, 23, 55),
    ], now)!;
    expect(found.minute, anyOf(0, 5, 23 * 60 + 55));
    expect(found.days, 4);
  });

  test('stays quiet when nothing stands out', () {
    expect(findPattern(noise, now), isNull);
    expect(findPattern([stop(1, 22, 30), stop(2, 22, 30)], now), isNull);
    // Stopped every half hour, all day long.
    expect(
        findPattern([
          for (var day = 1; day < 7; day++)
            for (var i = 0; i < 48; i++) stop(day, i ~/ 2, i % 2 * 30)
        ], now),
        isNull);
  });
}
