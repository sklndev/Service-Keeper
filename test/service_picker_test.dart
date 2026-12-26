import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/models/monitored_service.dart';
import 'package:service_keeper/screens/service_picker_screen.dart';
import 'package:service_keeper/services/service_manager.dart';
import 'package:service_keeper/services/shizuku_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('one tap watches the running part of an app', (tester) async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('me.skln.servicekeeper/shizuku'),
            (call) async => switch (call.method) {
                  'getInstalledServices' => [
                      for (final cls in ['Location', 'Asleep'])
                        {
                          'p': 'com.maker.app',
                          'c': 'com.maker.app.$cls',
                          'n': 'Locator',
                          'e': true,
                          'pm': '',
                        }
                    ],
                  'execCommand' =>
                    'ServiceRecord{abc123 u0 com.maker.app/.Location}',
                  _ => null,
                });
    final added = <MonitoredService>[], removed = <MonitoredService>[];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ServicePickerScreen(
                alreadyMonitored: const [],
                manager: ServiceManager(ShizukuService()),
                onServiceAdded: (s) async => added.add(s),
                onServiceRemoved: (s) async => removed.add(s),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Locator'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Locator'));
    await tester.pumpAndSettle();
    expect(added.single.serviceClass, 'com.maker.app.Location');

    // Its services, where the one just added can be switched off again.
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('.Location'));
    await tester.pumpAndSettle();
    expect(removed.single.serviceClass, 'com.maker.app.Location');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Leaving takes the snack bar along.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Choose'), findsNothing);
  });
}
