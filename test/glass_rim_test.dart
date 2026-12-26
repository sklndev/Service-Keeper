import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/look.dart';
import 'package:service_keeper/main.dart';
import 'package:service_keeper/widgets/card_run.dart';
import 'package:service_keeper/widgets/connected_choice.dart';
import 'package:service_keeper/widgets/glass_rim.dart';
import 'package:service_keeper/widgets/keeper_switch.dart';

void main() {
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockStreamHandler(const EventChannel('me.skln.servicekeeper/tilt'),
          MockStreamHandler.inline(onListen: (_, __) {})));

  Future<void> show(WidgetTester tester, Look look, Widget child) =>
      tester.pumpWidget(MaterialApp(
          theme: buildLightTheme(null, null, look),
          home: Scaffold(body: Center(child: child))));

  for (final style in AppStyle.values) {
    testWidgets('liquid controls are glass in $style', (tester) async {
      await show(
        tester,
        const Look().withStyle(style).copyWith(buttons: Finish.liquid),
        Column(children: [
          ConnectedChoice(
              value: 0,
              options: const [(Icons.add, 'a'), (Icons.remove, 'b')],
              onChanged: (_) {}),
          KeeperSwitch(value: true, onChanged: (_) {}),
        ]),
      );
      expect(find.byType(Glass), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a stack is lit again when a card in it grows', (tester) async {
    final look = const Look().copyWith(cards: Finish.liquid);
    final height = ValueNotifier(40.0);
    await show(
        tester,
        look,
        // As in the app, where nothing limits its height.
        SingleChildScrollView(
            child: ValueListenableBuilder(
                valueListenable: height,
                builder: (_, h, __) => CardRun(children: [
                      SizedBox(height: h),
                      const SizedBox(height: 40),
                    ]))));
    final stack =
        tester.renderObject<RenderGlassStack>(find.byType(GlassStack));
    expect(stack.resized, hasLength(2));
    var told = 0;
    stack.resized.add(() => told++);
    height.value = 90;
    await tester.pump();
    expect(told, 1);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
