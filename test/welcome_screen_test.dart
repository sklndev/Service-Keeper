import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/app_settings_notifier.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/screens/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app({double textScale = 1}) => ValueListenableBuilder<AppLanguage>(
      valueListenable: appLanguageNotifier,
      builder: (context, language, _) => MaterialApp(
        locale: language.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const WelcomeScreen(next: Text('next')),
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appLanguageNotifier.value = AppLanguage.english;
    addTearDown(() => appLanguageNotifier.value = AppLanguage.system);
    // The permissions page asks the native side what is already allowed.
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    for (final name in ['shizuku_api', 'me.skln.servicekeeper/shizuku']) {
      messenger.setMockMethodCallHandler(MethodChannel(name),
          (call) async => call.method == 'getAppName' ? null : false);
    }
  });

  testWidgets('switches to Chinese and back with one tap', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();
    expect(find.text('开始使用'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('asks for permissions, finishes and is not shown again',
      (tester) async {
    expect(await WelcomeScreen.shouldShow(), isTrue);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Get it'), findsOneWidget);
    expect(find.text('Allow'), findsNWidgets(2));
    await tester.tap(find.text('Finish without Shizuku'));
    await tester.pumpAndSettle();
    expect(find.text('next'), findsOneWidget);
    expect(await WelcomeScreen.shouldShow(), isFalse);
  });

  testWidgets('an app thrown off the dial comes back, unless it is off',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    final app = find.byIcon(Icons.location_on);
    final home = tester.getCenter(app);

    // Let go inside the dial, it only slides back.
    await tester.drag(app, const Offset(0, -20));
    await tester.pumpAndSettle();
    expect((tester.getCenter(app) - home).distance, lessThan(1));
    expect(find.text('1 restart'), findsNothing);

    await tester.fling(app, const Offset(60, -120), 1500);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect((tester.getCenter(app) - home).distance, greaterThan(200));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('It’s back'), findsOneWidget);
    expect(find.text('1 restart'), findsOneWidget);

    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    await tester.tap(app);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('It’s gone'), findsOneWidget);

    // Watching it again is what brings it back.
    await tester.tap(find.text('Monitor'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('2 restarts'), findsOneWidget);
  });

  testWidgets('every page fits a small screen with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(textScale: 2));
    await tester.pumpAndSettle();
    for (final button in ['Get started', 'Next', 'Finish without Shizuku']) {
      expect(find.text(button).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull, reason: button);
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
    }
    expect(find.text('next'), findsOneWidget);
  });
}
