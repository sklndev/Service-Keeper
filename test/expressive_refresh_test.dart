import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/widgets/expressive_loader.dart';
import 'package:service_keeper/widgets/expressive_refresh.dart';

void main() {
  testWidgets('a pull shows the loader until the refresh is done',
      (tester) async {
    final done = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExpressiveRefresh(
          onRefresh: () {
            calls++;
            return done.future;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [SizedBox(height: 40)],
          ),
        ),
      ),
    ));
    expect(find.byType(ExpressiveLoader), findsNothing);
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 1);
    // The badge starts on its way the frame after.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ExpressiveLoader), findsOneWidget);
    done.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ExpressiveLoader), findsNothing);
  });
}
