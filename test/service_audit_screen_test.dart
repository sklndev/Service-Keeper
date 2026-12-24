import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/screens/service_audit_screen.dart';

void main() {
  test('an event from yesterday is not counted as today', () {
    final now = DateTime(2026, 12, 24, 7, 26);
    expect(calendarDaysBetween(DateTime(2026, 12, 24, 0, 1), now), 0);
    expect(calendarDaysBetween(DateTime(2026, 12, 23, 8, 52), now), 1);
    expect(calendarDaysBetween(DateTime(2026, 12, 22, 23, 59), now), 2);
  });
}
