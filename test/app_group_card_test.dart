import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/generated/app_localizations.dart';
import 'package:service_keeper/widgets/action_sheet.dart';
import 'package:service_keeper/widgets/app_group_card.dart';
import 'package:service_keeper/widgets/surfaces.dart';

const _name = 'Notification History Pro Extended Edition';

Future<void> _pump(
  WidgetTester tester, {
  int state = 1,
  bool expanded = false,
  bool missing = false,
  bool selected = false,
  double textScale = 1,
  double? progress,
  bool settle = true,
  void Function(int)? onState,
  void Function(String)? onAction,
  VoidCallback? onSelect,
  bool compact = false,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(extensions: [Surfaces(compact: compact)]),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: AppGroupCard(
          expanded: expanded,
          onToggleExpanded: () {},
          packageName: 'a.b',
          appName: _name,
          subtitle: '1 of 2 stopped',
          groupState: state,
          hasIssue: true,
          isSelected: selected,
          isRestoredMissing: missing,
          onSelect: onSelect,
          onGroupStateChanged: onState ?? (_) {},
          progress: progress,
          actions: const [
            SheetAction('a', Icons.restart_alt, 'Restart'),
            SheetAction('b', Icons.history, 'History'),
            SheetAction('x', Icons.tune, 'Settings'),
          ],
          onAction: onAction,
        ),
      ),
    ),
  ));
  if (settle) await tester.pumpAndSettle();
}

void main() {
  testWidgets('compact: one row with the mode, the first action and More',
      (tester) async {
    final picked = <int>[];
    final done = <String>[];
    await _pump(tester,
        expanded: true,
        compact: true,
        state: 2,
        onState: picked.add,
        onAction: done.add);
    expect(find.text('History'), findsNothing);
    expect(find.text('Off'), findsNothing);

    await tester.tap(find.text('Restart'));
    await tester.tap(find.text('Notify'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(done, ['a', 'b']);
    expect(picked, [0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mode is picked by name, inside the open card',
      (tester) async {
    final picked = <int>[];
    await _pump(tester, onState: picked.add);
    expect(find.text('Notify'), findsNothing);
    expect(find.text('1 of 2 stopped'), findsOneWidget);

    await _pump(tester, expanded: true, onState: picked.add);
    await tester.tap(find.text('Notify'));
    await tester.tap(find.text('Off'));
    expect(picked, [2, 0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long-pressing the name selects', (tester) async {
    // A tooltip on the name used to swallow this.
    var selects = 0;
    await _pump(tester, onSelect: () => selects++);
    await tester.longPress(find.text(_name));
    expect(selects, 1);
  });

  testWidgets('a selected card turns its icon into a tick', (tester) async {
    await _pump(tester);
    expect(find.byIcon(Icons.check), findsNothing);
    await _pump(tester, selected: true);
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('two actions show by name, the rest open from More',
      (tester) async {
    final done = <String>[];
    await _pump(tester, expanded: true, onAction: done.add);
    await tester.tap(find.text('History'));
    expect(find.text('Settings'), findsNothing);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(done, ['b', 'x']);
  });

  testWidgets('the border runs only while the app restarts', (tester) async {
    await _pump(tester);
    expect(tester.hasRunningAnimations, isFalse);
    await _pump(tester, progress: 0.5, settle: false);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.hasRunningAnimations, isTrue);
    await _pump(tester);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a missing app says so, and large text still fits',
      (tester) async {
    await _pump(tester, state: 0, missing: true, expanded: true, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('App not installed'), findsOneWidget);
  });
}
