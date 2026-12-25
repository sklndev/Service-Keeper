import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/screens/splash_screen.dart';
import 'package:service_keeper/app_settings_notifier.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/main.dart';
import 'package:service_keeper/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final entry in <Locale, String>{
    const Locale('en', 'US'): 'Service Keeper',
    const Locale('zh', 'CN'): '服务守护',
    const Locale('fr', 'FR'): 'Service Keeper',
  }.entries) {
    testWidgets('App uses the system locale ${entry.key}', (tester) async {
      tester.binding.platformDispatcher.localesTestValue = [entry.key];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(const ServiceKeeperApp(home: SplashScreen()));
      await tester.pump();
      expect(find.text(entry.value), findsWidgets);

      // Flush the splash screen's delayed animation timers.
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('A saved language overrides the system locale', (tester) async {
    tester.binding.platformDispatcher.localesTestValue = [const Locale('zh')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    appLanguageNotifier.value = AppLanguage.english;
    addTearDown(() => appLanguageNotifier.value = AppLanguage.system);

    await tester.pumpWidget(const ServiceKeeperApp(home: SplashScreen()));
    await tester.pump();
    expect(find.text('Service Keeper'), findsWidgets);

    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Settings switches language and saves the selected preference',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.platformDispatcher.localesTestValue = [const Locale('zh')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    appLanguageNotifier.value = AppLanguage.system;
    addTearDown(() => appLanguageNotifier.value = AppLanguage.system);

    await tester.pumpWidget(ValueListenableBuilder<AppLanguage>(
      valueListenable: appLanguageNotifier,
      builder: (context, language, _) => MaterialApp(
        locale: language.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SettingsScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('语言'), findsOneWidget);
    expect(find.text('跟随系统'), findsOneWidget);

    await tester.tap(find.text('语言'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(appLanguagePreferenceKey), 'en');
    expect(
        AppLanguage.fromPreference(prefs.getString(appLanguagePreferenceKey)),
        AppLanguage.english);

    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(prefs.getString(appLanguagePreferenceKey), 'zh');

    await tester.tap(find.text('语言'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    expect(find.text('跟随系统'), findsOneWidget);
    expect(prefs.getString(appLanguagePreferenceKey), 'system');
    expect(appLanguageNotifier.value.locale, isNull);
  });

  test('English plural forms and Chinese service counts', () async {
    final english = await AppLocalizations.delegate.load(const Locale('en'));
    final chinese = await AppLocalizations.delegate.load(const Locale('zh'));

    expect(english.serviceCount(1), '1 service');
    expect(english.serviceCount(2), '2 services');
    expect(chinese.serviceCount(1), '1 个服务');
    expect(chinese.serviceCount(2), '2 个服务');
  });
}
