import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/l10n.dart';
import '../widgets/language_toggle.dart';

/// Shown once, on the first start, before [next].
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.next});

  final Widget next;

  static const _seenKey = 'welcome_seen';
  static const _teal = Color(0xFF00695C);

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_seenKey) ?? false);
  }

  Future<void> _start(BuildContext context) async {
    final navigator = Navigator.of(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenKey, true);
    navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final dark = theme.brightness == Brightness.dark;
    // There is no app bar here to match the system bars to the screen.
    final bars = (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
        .copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: theme.scaffoldBackgroundColor,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: bars,
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      children: [
                        const _Header(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                          child: Column(
                            children: [
                              Text(l10n.appName,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineLarge
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              Text(l10n.welcomeTagline,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyLarge
                                      ?.copyWith(color: muted)),
                              const SizedBox(height: 24),
                              _Feature(
                                  icon: Icons.play_circle_fill,
                                  color: _teal,
                                  background: const Color(0xFFB9F3DC),
                                  title: l10n.welcomeRunningTitle,
                                  body: l10n.welcomeRunningBody),
                              _Feature(
                                  icon: Icons.accessibility_new,
                                  color: const Color(0xFF0D47A1),
                                  background: const Color(0xFFAECBFF),
                                  title: l10n.welcomeAccessibilityTitle,
                                  body: l10n.welcomeAccessibilityBody),
                              _Feature(
                                  icon: Icons.notifications,
                                  color: const Color(0xFF283593),
                                  background: const Color(0xFFDCC8FF),
                                  title: l10n.welcomeNotificationTitle,
                                  body: l10n.welcomeNotificationBody),
                              const SizedBox(height: 8),
                              const _Promises(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: DecoratedBox(
                  decoration: const ShapeDecoration(
                    shape: StadiumBorder(),
                    gradient: LinearGradient(
                        colors: [_teal, Color(0xFF00796B), Color(0xFF00897B)]),
                  ),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(56),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _start(context),
                    child: Row(
                      children: [
                        const SizedBox(width: 24),
                        Expanded(
                          child: Text(l10n.welcomeStart,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w600)),
                        ),
                        const Icon(Icons.arrow_forward),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      return SizedBox(
        width: width,
        height: width * 0.74,
        child: Stack(
          children: [
            // Wider than the screen, so the shapes run off both sides.
            Positioned.fill(
              child: ClipRect(
                child: OverflowBox(
                  maxWidth: width * 1.3,
                  maxHeight: width * 1.3 / 1.5,
                  child: Image.asset('lib/assets/welcome.webp',
                      width: width * 1.3, excludeFromSemantics: true),
                ),
              ),
            ),
            const Align(
              alignment: Alignment.topRight,
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: LanguageToggle(),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _Feature extends StatelessWidget {
  const _Feature({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
                color: background, borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, color: color, size: 34),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Promises extends StatelessWidget {
  const _Promises();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = [
      _Promise(Icons.favorite, const Color(0xFFE53950), l10n.welcomeFreeTitle,
          l10n.welcomeFreeBody),
      _Promise(Icons.lock, const Color(0xFF2E9E50), l10n.welcomeSourceTitle,
          l10n.welcomeSourceBody,
          onTap: () => launchUrl(
              Uri.parse('https://github.com/sklndev/Service-Keeper'),
              mode: LaunchMode.externalApplication)),
      _Promise(Icons.visibility_off, const Color(0xFFF2A100),
          l10n.welcomeTrackingTitle, l10n.welcomeTrackingBody),
      _Promise(Icons.shield, const Color(0xFF2F73E8), l10n.welcomeDeviceTitle,
          l10n.welcomeDeviceBody),
    ];
    return Material(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF12332E)
          : const Color(0xFFE2F8F4),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: LayoutBuilder(builder: (context, constraints) {
          // Two rows when four columns would squeeze the text.
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final columns = constraints.maxWidth / scale < 320 ? 2 : 4;
          return Wrap(
            children: [
              for (final item in items)
                SizedBox(width: constraints.maxWidth / columns, child: item),
            ],
          );
        }),
      ),
    );
  }
}

class _Promise extends StatelessWidget {
  const _Promise(this.icon, this.color, this.title, this.body, {this.onTap});

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Column(
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 6),
            Text(title,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(body,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
