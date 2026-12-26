import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/app_choice.dart';
import 'package:service_keeper/models/monitored_service.dart';

void main() {
  test('an app with only a system-bound service up still counts as running',
      () {
    final app = AppChoice.group([
      const RunningService(
        packageName: 'com.example.app',
        serviceClass: 'com.example.app.Listener',
        isRunning: true,
        isExported: true,
        permission: 'android.permission.BIND_NOTIFICATION_LISTENER_SERVICE',
      ),
    ]).single;
    expect(app.suggested, isEmpty);
    expect(app.isRunning, isTrue);
  });
}
