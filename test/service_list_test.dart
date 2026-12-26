import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/models/app_choice.dart';
import 'package:service_keeper/models/monitored_service.dart';
import 'package:service_keeper/widgets/service_list.dart';

RunningService service(String cls, {required bool running}) => RunningService(
      packageName: 'com.example.app',
      serviceClass: cls,
      appName: 'Example',
      isRunning: running,
      isExported: true,
      permission: '',
    );

void main() {
  testWidgets('watches an app\'s running services, and only those',
      (tester) async {
    final watched = <String>{'com.example.app.Already'};
    final apps = AppChoice.group([
      service('com.example.app.Sync', running: true),
      service('com.example.app.Idle', running: false),
      service('com.example.app.Already', running: true),
    ]);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: CustomScrollView(slivers: [
          ServiceList(
            apps: apps,
            query: '',
            icon: (_) => null,
            isWatched: (s) => watched.contains(s.serviceClass),
            onChanged: (s, on) async => watched.add(s.serviceClass),
          ),
        ]),
      ),
    ));
    await tester.tap(find.text('Example'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monitor 1 running service'));
    expect(watched, {'com.example.app.Already', 'com.example.app.Sync'});
  });
}
