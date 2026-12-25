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
    final messenger =
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    for (final name in ['shizuku_api', 'me.skln.servicekeeper/shizuku']) {
      messenger.setMockMethodCallHandler(
          MethodChannel(name), (call) async => false);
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

  testWidgets('skips to the permissions, finishes and is not shown again',
      (tester) async {
    expect(await WelcomeScreen.shouldShow(), isTrue);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip intro'));
    await tester.pumpAndSettle();
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Allow'), findsNWidgets(3));
    await tester.tap(find.text('Finish without Shizuku'));
    await tester.pumpAndSettle();
    expect(find.text('next'), findsOneWidget);
    expect(await WelcomeScreen.shouldShow(), isFalse);
  });

  testWidgets('every page fits a small screen with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(textScale: 2));
    await tester.pumpAndSettle();
    expect(find.text('Get started').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Get started'));
    for (var page = 1; page < 4; page++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'page $page');
      await tester.tap(find.byTooltip('Next'));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'permissions');
    expect(find.text('Finish without Shizuku').hitTestable(),
        findsOneWidget);
  });
}
