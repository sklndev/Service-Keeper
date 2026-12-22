import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

final materialYouNotifier = ValueNotifier<bool>(false);
final wallpaperSeedNotifier = ValueNotifier<Color?>(null);
final colorfulCardsNotifier = ValueNotifier<bool>(false);

enum AppLanguage {
  system('system', null),
  english('en', Locale('en')),
  simplifiedChinese('zh', Locale('zh'));

  const AppLanguage(this.preferenceValue, this.locale);

  final String preferenceValue;
  final Locale? locale;

  static AppLanguage fromPreference(String? value) => switch (value) {
        'en' => english,
        'zh' => simplifiedChinese,
        _ => system,
      };
}

const appLanguagePreferenceKey = 'app_language';
final appLanguageNotifier = ValueNotifier<AppLanguage>(AppLanguage.system);

Future<bool> saveAppLanguage(AppLanguage language) async {
  final prefs = await SharedPreferences.getInstance();
  final saved = await prefs.setString(
    appLanguagePreferenceKey,
    language.preferenceValue,
  );
  if (saved) appLanguageNotifier.value = language;
  return saved;
}
