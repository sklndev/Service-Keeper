import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/audit_event.dart';
import 'package:service_keeper/models/watch_summary.dart';
import 'package:service_keeper/screens/service_audit_screen.dart';

void main() {
  test('an event from yesterday is not counted as today', () {
    final now = DateTime(2026, 12, 24, 7, 26);
    expect(calendarDaysBetween(DateTime(2026, 12, 24, 0, 1), now), 0);
    expect(calendarDaysBetween(DateTime(2026, 12, 23, 8, 52), now), 1);
    expect(calendarDaysBetween(DateTime(2026, 12, 22, 23, 59), now), 2);
  });

  test('events that belong together become one story', () {
    final noon = DateTime(2026, 12, 25, 12);
    AuditEvent event(int secondsAgo, AuditEventType type,
            {String app = 'a', String service = 'S'}) =>
        AuditEvent(
          timestamp: noon.subtract(Duration(seconds: secondsAgo)),
          packageName: app,
          serviceClass: '$app.$service',
          displayLabel: service,
          eventType: type,
        );

    final stories = eventStories([
      // Two services of one app stop and come back.
      event(0, AuditEventType.restartSuccess, service: 'T'),
      event(5, AuditEventType.restartSuccess),
      event(8, AuditEventType.restartAttempted),
      event(9, AuditEventType.detectedStopped),
      // Another app in the same minute is its own story.
      event(10, AuditEventType.restartFailed, app: 'b'),
      // So is the first app an hour before, and a change to its settings.
      event(3600, AuditEventType.restartSuccess),
      event(3601, AuditEventType.configChanged),
    ]);
    expect([for (final s in stories) s.length], [4, 1, 1, 1]);
  });
}
