import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/widgets/smooth_size.dart';

void main() {
  for (final still in [false, true]) {
    testWidgets('resizes with animations ${still ? 'off' : 'on'}',
        (tester) async {
      Widget box(double height) => MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Center(
              child: SmoothSize(child: SizedBox(height: height, width: 10)),
            ),
          );
      double shown() => tester.getSize(find.byType(SmoothSize)).height;
      await tester.pumpWidget(box(40));
      await tester.pumpWidget(box(200));
      await tester.pump(const Duration(milliseconds: 30));
      expect(shown(), still ? 200 : lessThan(200));
      await tester.pumpAndSettle();
      expect(shown(), 200);
    });
  }
}
