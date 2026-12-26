import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/app_choice.dart';
import 'package:service_keeper/models/monitored_service.dart';

void main() {
  RunningService service(String cls,
          {bool running = true,
          bool exported = true,
          String permission = ''}) =>
      RunningService(
        packageName: 'com.maker.app',
        serviceClass: cls,
        appName: 'App',
        isRunning: running,
        isExported: exported,
        permission: permission,
      );
  List<String> suggested(List<RunningService> services) => [
        for (final s in AppChoice.group(services).single.suggested)
          s.serviceClass
      ];
  const own = 'com.maker.app.Location';
  const hidden = 'com.maker.app.Sync';
  const library = 'androidx.work.Something';

  test('suggests what runs, belongs to the app and can be started', () {
    expect(
        suggested([
          service(own),
          service(hidden, exported: false),
          service(library),
          service('com.maker.app.Asleep', running: false),
          service('com.maker.app.Access',
              permission: 'android.permission.BIND_ACCESSIBILITY_SERVICE'),
        ]),
        [own]);
    expect(suggested([service(hidden, exported: false), service(library)]),
        [hidden]);
    expect(suggested([service(library)]), [library]);
    expect(suggested([service(own, running: false)]), isEmpty);
  });

  test('is found by app, package or service', () {
    final app = AppChoice.group([service(own)]).single;
    for (final q in ['APP', 'maker', 'locat']) {
      expect(app.matches(q), isTrue);
    }
    expect(app.matches('other'), isFalse);
  });
}
