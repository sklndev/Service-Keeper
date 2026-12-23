import 'package:flutter/material.dart';
import '../app_settings_notifier.dart';
import '../l10n/l10n.dart';

/// Saves [language], and tells the user if that failed.
Future<void> changeAppLanguage(
    BuildContext context, AppLanguage language) async {
  bool saved;
  try {
    saved = await saveAppLanguage(language);
  } catch (_) {
    saved = false;
  }
  if (!saved && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.languageSaveFailed)),
    );
  }
}

/// Switches between English and Simplified Chinese. Shows the other language in
/// its own script, so it can be found without understanding the current one.
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final other = Localizations.localeOf(context).languageCode == 'zh'
        ? AppLanguage.english
        : AppLanguage.simplifiedChinese;
    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(shape: const StadiumBorder()),
      onPressed: () => changeAppLanguage(context, other),
      icon: const Icon(Icons.translate, size: 18),
      label: Text(other == AppLanguage.english ? 'English' : '简体中文'),
    );
  }
}
