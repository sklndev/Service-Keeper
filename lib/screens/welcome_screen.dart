import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../look.dart';
import '../theme.dart';
import '../l10n/l10n.dart';
import '../services/shizuku_service.dart';
import '../services/system_service.dart';
import '../widgets/app_group_card.dart';
import '../widgets/connected_choice.dart';
import '../widgets/language_toggle.dart';
import '../widgets/plain_run.dart';
import '../widgets/surfaces.dart';

/// Shown once, on the first start, before [next]: what the app does, how to
/// set an app's mode, and the permissions it needs.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.next});

  final Widget next;

  static const _seenKey = 'welcome_seen';

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_seenKey) ?? false);
  }

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

const _last = 4;

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _page = 0;

  /// Shizuku is allowed, so the app can do its job.
  bool _ready = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(page,
          duration: const Duration(milliseconds: 420),
          curve: settleCurve);
    }
  }

  Future<void> _finish() async {
    final navigator = Navigator.of(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WelcomeScreen._seenKey, true);
    navigator
        .pushReplacement(MaterialPageRoute<void>(builder: (_) => widget.next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(theme),
      child: PopScope(
        canPop: _page == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _go(_page - 1);
        },
        child: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [
                    const _Welcome(),
                    const _KeepRunning(),
                    const _KeepAccess(),
                    const _Modes(),
                    _Permissions(onReady: (ready) {
                      if (ready != _ready) setState(() => _ready = ready);
                    }),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                      child: _controls(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final big = FilledButton.styleFrom(minimumSize: const Size.fromHeight(56));
    Widget words(String text) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 10),
            const Icon(Icons.arrow_forward, size: 20),
          ],
        );

    if (_page == 0) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
              style: big,
              onPressed: () => _go(1),
              child: words(l10n.welcomeStart)),
          TextButton(
              onPressed: () => _go(_last), child: Text(l10n.onboardSkip)),
        ],
      );
    }

    final back = IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => _go(_page - 1),
      icon: const Icon(Icons.arrow_back),
    );
    if (_page == _last) {
      return Row(
        children: [
          back,
          const SizedBox(width: 12),
          Expanded(
            child: _ready
                ? FilledButton(
                    style: big,
                    onPressed: _finish,
                    child: words(l10n.onboardFinish))
                : OutlinedButton(
                    style: big,
                    onPressed: _finish,
                    child: words(l10n.onboardFinishWithout)),
          ),
        ],
      );
    }
    return Row(
      children: [
        back,
        Expanded(
          child: ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i <= _last; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 8,
                    width: i == _page ? 22 : 8,
                    decoration: ShapeDecoration(
                      color: i == _page ? cs.primary : cs.outlineVariant,
                      shape: const StadiumBorder(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        FloatingActionButton(
          heroTag: null,
          shape: cookieShape,
          tooltip: l10n.onboardNext,
          onPressed: () => _go(_page + 1),
          child: const Icon(Icons.arrow_forward),
        ),
      ],
    );
  }
}

/// A page that scrolls when the screen or the text leaves too little room.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.header});

  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                if (header != null)
                  header!
                else
                  SizedBox(height: MediaQuery.paddingOf(context).top + 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.body);

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 30,
                height: 1.15,
                letterSpacing: -0.6,
                fontWeight: FontWeight.w700,
                fontVariations: const [
                  FontVariation('opsz', 32),
                  FontVariation('wght', 700),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(body,
              style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.45, color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, {this.size = 44});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(color: cs.primaryContainer, shape: cookieShape),
      child: Icon(icon, size: size * 0.5, color: cs.onPrimaryContainer),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return _Page(
      header: const _Hero(),
      children: [
        Text(l10n.appName,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineLarge?.copyWith(
              letterSpacing: -0.8,
              fontWeight: FontWeight.w700,
              fontVariations: const [
                FontVariation('opsz', 32),
                FontVariation('wght', 750),
              ],
            )),
        const SizedBox(height: 8),
        Text(l10n.welcomeTagline,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(color: muted)),
        const SizedBox(height: 14),
        const _Promises(),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      return SizedBox(
        width: width,
        height: width * 0.66,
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

class _Promises extends StatelessWidget {
  const _Promises();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    // The title says it, so there is no second line.
    Widget item(IconData icon, String title, {VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Column(
              children: [
                Icon(icon, color: cs.primary, size: 24),
                const SizedBox(height: 6),
                Text(title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );

    final items = [
      item(Icons.favorite, l10n.welcomeFreeTitle),
      item(Icons.code, l10n.welcomeSourceTitle,
          onTap: () => launchUrl(
              Uri.parse('https://github.com/sklndev/Service-Keeper'),
              mode: LaunchMode.externalApplication)),
      item(Icons.visibility_off, l10n.welcomeTrackingTitle),
      item(Icons.smartphone, l10n.welcomeDeviceTitle),
    ];
    return Material(
      color: cs.surfaceContainerHigh,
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

/// Steps a demo round its states. Without motion it rests on [rest].
class _Loop extends StatefulWidget {
  const _Loop({required this.steps, required this.rest, required this.builder});

  final int steps, rest;
  final Widget Function(int step) builder;

  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> {
  Timer? _timer;
  int _step = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) {
      _step = widget.rest;
    } else {
      _timer = Timer.periodic(const Duration(milliseconds: 1600),
          (_) => setState(() => _step = (_step + 1) % widget.steps));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_step);
}

/// The stage a demo card sits on.
class _Stage extends StatelessWidget {
  const _Stage({required this.card, this.done});

  final Widget card;

  /// Pops up under the card when something has been done.
  final String? done;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final text = done;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 28, 12, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(32),
      ),
      child: Column(
        children: [
          // A picture of the app, not a control.
          IgnorePointer(
            child: ExcludeSemantics(
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(24), child: card),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(36),
            child: AnimatedSwitcher(
              duration:
                  still ? Duration.zero : const Duration(milliseconds: 380),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, t) => ScaleTransition(
                scale: Tween(begin: 0.6, end: 1.0).animate(t),
                child: FadeTransition(opacity: t, child: child),
              ),
              child: text == null
                  ? const SizedBox.shrink()
                  : Container(
                      key: ValueKey(text),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: ShapeDecoration(
                          color: cs.primary, shape: const StadiumBorder()),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check, size: 18, color: cs.onPrimary),
                            const SizedBox(width: 6),
                            Text(text,
                                style: TextStyle(
                                    color: cs.onPrimary,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

AppGroupCard _demo({
  required String name,
  required String subtitle,
  required Color stripe,
  bool bad = false,
}) =>
    AppGroupCard(
      expanded: false,
      onToggleExpanded: () {},
      packageName: 'demo.${name.split(' ').first}',
      appName: name,
      subtitle: subtitle,
      statusColor: stripe,
      hasIssue: bad,
    );

class _KeepRunning extends StatelessWidget {
  const _KeepRunning();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return _Page(
      children: [
        // Running, then stopped, then brought back.
        _Loop(
          steps: 3,
          rest: 2,
          builder: (step) => _Stage(
            card: _demo(
              name: 'Family Locator',
              subtitle:
                  step == 1 ? l10n.cardStopped(2, 1) : l10n.cardRunning(2),
              stripe: step == 1 ? cs.error : cs.primary,
              bad: step == 1,
            ),
            done: step == 2 ? l10n.onboardRestarted : null,
          ),
        ),
        _Title(l10n.welcomeRunningTitle, l10n.onboardRunBody),
        PlainRun([
          for (final (icon, text) in [
            (Icons.bolt, l10n.onboardRunLive),
            (Icons.restart_alt, l10n.onboardRunWhole),
            (Icons.schedule, l10n.onboardRunPeriodic),
          ])
            ListTile(leading: Icon(icon, color: cs.primary), title: Text(text)),
        ]),
      ],
    );
  }
}

class _KeepAccess extends StatelessWidget {
  const _KeepAccess();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return _Page(
      children: [
        // On, then switched off by Android, then put back.
        _Loop(
          steps: 3,
          rest: 2,
          builder: (step) => _Stage(
            card: _demo(
              name: 'Macro Pad',
              subtitle: step == 1 ? l10n.accessRevoked : l10n.accessOn,
              stripe: step == 1 ? cs.error : cs.primary,
              bad: step == 1,
            ),
            done: step == 2 ? l10n.onboardRestored : null,
          ),
        ),
        _Title(l10n.onboardAccessTitle, l10n.onboardAccessBody),
        PlainRun([
          for (final (icon, title, body) in [
            (
              Icons.accessibility_new,
              l10n.accessibility,
              l10n.welcomeAccessibilityBody
            ),
            (
              Icons.notifications,
              l10n.notifications,
              l10n.welcomeNotificationBody
            ),
          ])
            ListTile(
              leading: Icon(icon, color: cs.primary),
              title: Text(title),
              subtitle: Text(body),
            ),
        ]),
      ],
    );
  }
}

class _Modes extends StatefulWidget {
  const _Modes();

  @override
  State<_Modes> createState() => _ModesState();
}

class _ModesState extends State<_Modes> with AutomaticKeepAliveClientMixin {
  int _mode = 2;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final options = [
      (Icons.block_outlined, l10n.off, l10n.onboardModeOff),
      (Icons.visibility, l10n.monitor, l10n.onboardModeMonitor),
      (Icons.campaign_outlined, l10n.notify, l10n.onboardModeNotify),
    ];
    final (icon, name, body) = options[_mode];

    return _Page(
      children: [
        _Title(l10n.onboardModeTitle, l10n.onboardModeBody),
        ConnectedChoice(
          value: _mode,
          options: [for (final o in options) (o.$1, o.$2)],
          onChanged: (mode) {
            Haptics.tick();
            setState(() => _mode = mode);
          },
        ),
        const SizedBox(height: 12),
        PlainRun([
          AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 260),
            switchInCurve: const Interval(0.4, 1),
            switchOutCurve: const Interval(0.6, 1),
            child: ListTile(
              key: ValueKey(_mode),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: _Badge(icon),
              title: Text(name,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              subtitle: Text(body),
            ),
          ),
        ]),
      ],
    );
  }
}

class _Permissions extends StatefulWidget {
  const _Permissions({required this.onReady});

  final ValueChanged<bool> onReady;

  @override
  State<_Permissions> createState() => _PermissionsState();
}

class _PermissionsState extends State<_Permissions>
    with WidgetsBindingObserver {
  final _shizuku = ShizukuService();
  final _system = SystemService();
  ShizukuStatus? _status;
  bool _battery = false;
  bool _notifications = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android's own screens grant these, so look again on the way back.
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final status = await _shizuku.checkStatus();
    final battery = await _system.isBatteryOptimizationExempt();
    final notifications = await _system.isNotificationPermissionGranted();
    if (!mounted) return;
    setState(() {
      _status = status;
      _battery = battery;
      _notifications = notifications;
    });
    widget.onReady(status == ShizukuStatus.ready);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final shizuku = _status == ShizukuStatus.ready;

    Widget row(IconData icon, String title, String body, bool granted,
            Future<void> Function() grant) =>
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          leading: _Badge(granted ? Icons.check : icon, size: 40),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(body),
          trailing: granted
              ? Text(l10n.onboardAllowed,
                  style:
                      TextStyle(color: cs.primary, fontWeight: FontWeight.w600))
              : FilledButton.tonal(
                  onPressed: () async {
                    await grant();
                    await _check();
                  },
                  child: Text(l10n.onboardAllow),
                ),
        );

    return _Page(
      children: [
        _Title(l10n.onboardPermTitle, l10n.onboardPermBody),
        PlainRun([
          row(Icons.bolt, 'Shizuku', l10n.onboardPermShizuku, shizuku,
              () => _shizuku.requestPermission()),
          row(
              Icons.battery_charging_full,
              l10n.onboardPermBatteryTitle,
              l10n.onboardPermBattery,
              _battery,
              () => _system.requestBatteryOptimizationExemption()),
          row(
              Icons.notifications,
              l10n.notifications,
              l10n.onboardPermNotifications,
              _notifications,
              () => _system.requestNotificationPermission()),
        ]),
        if (_status != null && !shizuku) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 18, color: cs.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Text(l10n.onboardShizukuHint,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
