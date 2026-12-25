import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/generated/app_localizations.dart';
import 'package:service_keeper/widgets/app_group_card.dart';
import 'package:service_keeper/widgets/m3e_dismissable/m3e_dismissible.dart';

void main() {
  testWidgets('grouped cards open, and swipe both ways without leaving',
      (tester) async {
    final swipes = <(int, DismissDirection)>[];
    var open = false;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            child: M3EDismissibleCardColumn(
              itemCount: 2,
              canSwipe: (i) => !(open && i == 0),
              onDismiss: (i, direction) async {
                swipes.add((i, direction));
                return false;
              },
              itemBuilder: (_, i) => AppGroupCard(
                expanded: open && i == 0,
                onToggleExpanded: () => setState(() => open = !open),
                packageName: 'a.b$i',
                appName: 'App $i',
                subtitle: 'Running',
                children: const [SizedBox(height: 40, child: Text('svc'))],
              ),
            ),
          ),
        ),
      ),
    ));

    await tester.drag(find.text('App 1'), const Offset(600, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.text('App 1'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(swipes,
        [(1, DismissDirection.startToEnd), (1, DismissDirection.endToStart)]);
    expect(find.text('App 1'), findsOneWidget);

    await tester.tap(find.text('App 0'));
    await tester.pumpAndSettle();
    expect(find.text('svc'), findsOneWidget);
    await tester.drag(find.text('App 0'), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(swipes.length, 2);
    expect(tester.takeException(), isNull);
  });
}
