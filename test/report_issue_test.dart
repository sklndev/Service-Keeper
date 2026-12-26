import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/widgets/report_issue.dart';

void main() {
  testWidgets('the loading dialog closes when the report fails',
      (tester) async {
    final report = Completer<String>();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => reportIssue(context,
                loading: 'Gathering', title: 'T', body: (_) => report.future),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Gathering'), findsOneWidget);

    report.completeError('no shell');
    await tester.pumpAndSettle();
    expect(find.text('Gathering'), findsNothing);
    expect(find.textContaining('no shell'), findsOneWidget);
    expect(find.text('go'), findsOneWidget);
  });
}
