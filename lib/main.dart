import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'app_settings_notifier.dart';
import 'l10n/l10n.dart';
import 'look.dart';
import 'screens/main_shell.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
import 'widgets/whats_new.dart';
import 'services/keeper_backup.dart';
import 'services/system_service.dart';
import 'services/update_service.dart';
import 'widgets/ui_scale.dart';
import 'services/app_info_service.dart';
import 'theme.dart';

export 'theme.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName == 'serviceCheck' && inputData != null) {
      final pkg = inputData['packageName'] as String?;
      final cls = inputData['serviceClass'] as String?;
      final label = inputData['displayLabel'] as String? ?? '';
      final selfChain = inputData['selfChain'] as bool? ?? false;
      final intervalMinutes = inputData['intervalMinutes'] as int? ?? 15;

      if (pkg != null && cls != null) {
        await _checkAndRestart(pkg, cls, label);
      }

      // Re-schedule self for sub-15-min intervals
      if (selfChain && pkg != null && cls != null) {
        final tag = '${pkg}_${cls.replaceAll('.', '_')}';
        Workmanager().registerOneOffTask(
          '${tag}_once',
          'serviceCheck',
          tag: tag,
          initialDelay: Duration(minutes: intervalMinutes),
          inputData: inputData,
        );
      }
    }
    return Future.value(true);
  });
}

/// Jobs that DartWorker.kt runs while the app is closed.
@pragma('vm:entry-point')
Future<void> backgroundMain(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  var ok = true;
  try {
    switch (args.first) {
      case 'backup':
        await KeeperBackup.exportScheduled();
      case 'updates':
        await UpdateService.checkInBackground();
    }
  } catch (_) {
    ok = false;
  }
  await const MethodChannel('me.skln.servicekeeper/shizuku')
      .invokeMethod('taskDone', {'ok': ok});
}

Future<void> _checkAndRestart(
    String packageName, String serviceClass, String label) async {
  // Native shell execution is not directly available in the Dart isolate;
  // the MonitorWorker.kt handles the actual Shizuku calls from WorkManager.
  // This Dart callback is a placeholder for any pure-Dart work.
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Apache 2.0 asks for its text to travel with the font.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Roboto'],
        await rootBundle.loadString('assets/fonts/Roboto-LICENSE.txt'));
  });

  final prefs = await SharedPreferences.getInstance();
  materialYouNotifier.value = prefs.getBool('use_material_you') ?? false;
  colorfulCardsNotifier.value = prefs.getBool('use_app_colors') ?? false;
  appLanguageNotifier.value = AppLanguage.fromPreference(
    prefs.getString(appLanguagePreferenceKey),
  );

  if (materialYouNotifier.value) {
    wallpaperSeedNotifier.value = await AppInfoService.getWallpaperSeedColor();
  }

  await Workmanager().initialize(
    callbackDispatcher,
    isInDebugMode: false,
  );

  await loadLook(prefs);
  final welcome = await WelcomeScreen.shouldShow();
  // Nothing is "new" to a new install.
  if (welcome) await markWhatsNewSeen();
  final start = _startScreen(
    splash: await SystemService().takeSplash(),
    welcome: welcome,
  );

  runApp(ServiceKeeperApp(home: start));
}

/// Splash on a fresh start, otherwise straight back in.
Widget _startScreen({required bool splash, required bool welcome}) {
  final first =
      welcome ? const WelcomeScreen(next: MainShell()) : const MainShell();
  return splash ? SplashScreen(next: first) : first;
}

class ServiceKeeperApp extends StatelessWidget {
  const ServiceKeeperApp({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ListenableBuilder(
          listenable: Listenable.merge([
            materialYouNotifier,
            wallpaperSeedNotifier,
            appLanguageNotifier,
            lookNotifier,
          ]),
          builder: (context, _) {
            final useMY = materialYouNotifier.value;
            final seed = wallpaperSeedNotifier.value;
            final look = lookNotifier.value;

            return MaterialApp(
              onGenerateTitle: (context) => context.l10n.appName,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: appLanguageNotifier.value.locale,
              debugShowCheckedModeBanner: false,
              themeMode: look.shownMode,
              theme: buildLightTheme(
                  useMY ? lightDynamic : null, useMY ? seed : null, look),
              darkTheme: buildDarkTheme(
                  useMY ? darkDynamic : null, useMY ? seed : null, look),
              builder: (context, child) =>
                  UiScale(scale: look.scale, child: child!),
              home: home,
            );
          },
        );
      },
    );
  }
}
