import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('reads the queue under the key the native side writes', () async {
    SharedPreferences.setMockInitialValues({
      'flutter.pending_audit_events':
          '[{"ts":"2026-12-23T10:00:00Z","pkg":"com.a","cls":"com.a.S",'
              '"lbl":"S","evt":"RESTART_SUCCESS","trg":"AUTOMATIC"}]',
    });
    final prefs = await SharedPreferences.getInstance();

    final rows = await DatabaseService.readPendingEvents(prefs);
    expect(rows.single['package_name'], 'com.a');
    expect(rows.single['event_type'], 'RESTART_SUCCESS');
    final time = rows.single['timestamp'] as String;
    expect(time, isNot(endsWith('Z')));
    expect(DateTime.parse(time).toUtc(), DateTime.utc(2026, 12, 23, 10));

    await prefs.clear();
    expect(await DatabaseService.readPendingEvents(prefs), isEmpty);
  });
}
