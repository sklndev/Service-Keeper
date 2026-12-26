import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/widgets/setting_slider.dart';

void main() {
  testWidgets('reset gives the default back, and only when it differs',
      (tester) async {
    var value = 0.4;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SettingSlider(
            title: 'Border',
            value: value,
            resetTo: 0.07,
            max: 1,
            divisions: 100,
            onChanged: (v) => setState(() => value = v),
          ),
        ),
      ),
    ));
    await tester.tap(find.byIcon(Icons.restart_alt));
    await tester.pump();
    expect(value, 0.07);
    expect(find.byIcon(Icons.restart_alt).hitTestable(), findsNothing);
  });
}
