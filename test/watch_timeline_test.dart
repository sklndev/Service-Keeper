import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/audit_event.dart';
import 'package:service_keeper/models/dial_shape.dart';
import 'package:service_keeper/models/watch_summary.dart';
import 'package:service_keeper/widgets/watch_dial.dart';

void main() {
  testWidgets('the line answers taps and drags inside a page view',
      (tester) async {
    final now = DateTime(2026, 5, 2, 20);
    final at = DateTime(2026, 5, 2, 12, 5);
    final pages = PageController();
    int? scrub;
    var zoom = 1.0, panned = 0.0;
    DialShape shape() => DialShape(
          now: now,
          center: const Offset(200, 200),
          radius: 100,
          lineMid: const Offset(200, 90),
          lineWidth: 360,
          t: 1,
          zoom: zoom,
          focus: 0.65,
        );
    Widget app() => MaterialApp(
          home: PageView(controller: pages, children: [
            WatchDial(
              slots: clockSlots([
                AuditEvent(
                  timestamp: at,
                  packageName: 'a',
                  serviceClass: 'a.S',
                  displayLabel: 'S',
                  eventType: AuditEventType.restartSuccess,
                )
              ], now),
              shape: shape(),
              onScrub: (slot) => scrub = slot,
              onPan: (ages, done) => panned += ages,
              semanticLabel: '',
            ),
            const Text('other tab'),
          ]),
        );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    Offset spike() => shape().at(shape().ageOfSlot(clockSlot(at))).$1;

    await tester.tapAt(spike());
    await tester.pump();
    expect(scrub, clockSlot(at));
    await tester.pump(const Duration(seconds: 5));
    expect(scrub, isNull);

    // Sideways scrubs instead of turning the page.
    final finger = await tester.startGesture(const Offset(300, 90));
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(-10, 0));
    }
    expect(scrub, isNotNull);
    await finger.up();
    await tester.pumpAndSettle();
    expect(scrub, isNull);
    expect(pages.page, 0);

    // Stretched, a drag moves the line. A tap still answers.
    zoom = 4;
    await tester.pumpWidget(app());
    await tester.dragFrom(const Offset(300, 90), const Offset(-90, 0));
    expect(panned, greaterThan(0.03));
    await tester.tapAt(spike());
    await tester.pump();
    expect(scrub, clockSlot(at));
    await tester.pump(const Duration(seconds: 5));
  });
}
