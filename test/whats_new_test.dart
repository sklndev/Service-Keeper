import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/screens/welcome_screen.dart';
import 'package:service_keeper/widgets/whats_new.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('an update shows what is new once', () async {
    SharedPreferences.setMockInitialValues({'monitored_services': '[]'});
    expect(await WelcomeScreen.shouldShow(), isFalse);
    expect(await whatsNewDue(), isTrue);
    await markWhatsNewSeen();
    expect(await whatsNewDue(), isFalse);
  });

  test('a new install gets the welcome', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await WelcomeScreen.shouldShow(), isTrue);
  });
}
