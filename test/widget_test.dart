import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/l10n.dart';
import 'package:service_keeper/main.dart';

void main() {
  for (final entry in <Locale, String>{
    const Locale('en', 'US'): 'Service Keeper',
    const Locale('zh', 'CN'): '服务守护',
    const Locale('fr', 'FR'): 'Service Keeper',
  }.entries) {
    testWidgets('App uses the system locale ${entry.key}', (tester) async {
      tester.binding.platformDispatcher.localesTestValue = [entry.key];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(const ServiceKeeperApp());
      await tester.pump();
      expect(find.text(entry.value), findsWidgets);

      // Flush the splash screen's delayed animation timers.
      await tester.pump(const Duration(seconds: 3));
    });
  }

  test('English plural forms and Chinese service counts', () async {
    final english = await AppLocalizations.delegate.load(const Locale('en'));
    final chinese = await AppLocalizations.delegate.load(const Locale('zh'));

    expect(english.serviceCount(1), '1 service');
    expect(english.serviceCount(2), '2 services');
    expect(chinese.serviceCount(1), '1 个服务');
    expect(chinese.serviceCount(2), '2 个服务');
  });
}
