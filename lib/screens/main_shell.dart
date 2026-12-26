import '../l10n/l10n.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../look.dart';
import '../theme.dart';
import '../widgets/edge_blur.dart';
import '../widgets/expressive_nav_bar.dart';
import '../widgets/notice_card.dart';
import '../widgets/panes.dart';
import '../widgets/selection_toolbar.dart';
import '../widgets/update_sheet.dart';
import '../widgets/wash.dart';
import '../models/access_count.dart';
import '../services/app_info_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/old_app_migration_service.dart';
import '../services/shizuku_service.dart';
import '../services/storage_service.dart';
import '../services/keeper_backup.dart';
import '../services/system_service.dart';
import '../services/update_service.dart';
import 'about_screen.dart';
import 'accessibility_monitor_screen.dart';
import 'home_screen.dart';
import 'migration_screen.dart';
import 'notification_monitor_screen.dart';
import 'service_audit_screen.dart';
import 'settings_screen.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/surfaces.dart';
import '../widgets/choice_menu.dart';
import '../widgets/whats_new.dart';
import 'help_screen.dart';
import '../widgets/keeper_dialog.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  late final PageController _pageController = PageController();

  final _shizuku = ShizukuService();
  final _system = SystemService();
  final _storage = StorageService();

  ShizukuStatus _shizukuStatus = ShizukuStatus.notInstalled;
  DateTime? _shizukuReadySince;
  Timer? _durationTimer;
  bool _batteryExempt = true;
  bool _notificationPermissionGranted = true;
  bool? _appRestartTipDismissed;
  bool? _monitoringExplainerDismissed;

  final _refreshCallbacks = <int, VoidCallback>{};
  void Function(Rect? origin)? _addService;

  /// Watched permissions that are off, on the Accessibility and Notifications
  /// tabs.
  List<int> _revoked = const [0, 0];

  /// The apps they belong to, by package, and their names.
  Map<String, String> _revokedApps = const {};

  /// Stopped services, on the Services tab.
  int _stopped = 0;

  /// The tab a tap is on its way to. Pages passed on the way don't count.
  int? _heading;
  final _actionKey = GlobalKey();
  SelectionState? _selectionState;
  String? _undoLabel;
  VoidCallback? _undoAction;
  Timer? _undoTimer;

  void _registerUndo(String? label, VoidCallback? action) {
    _undoTimer?.cancel();
    _undoTimer = null;
    setState(() {
      _undoLabel = label;
      _undoAction = action;
    });
    if (action != null) {
      _undoTimer = Timer(const Duration(seconds: 10), () {
        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        setState(() {
          _undoLabel = null;
          _undoAction = null;
        });
      });
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Bar style, blur and swipes don't reach here through the theme.
    lookNotifier.addListener(_onLook);
    _init();
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    _undoTimer?.cancel();
    _pageController.dispose();
    lookNotifier.removeListener(_onLook);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkShizuku().then((_) => _maybeShowForceStop());
      _checkBatteryOptimization();
      _checkNotificationPermission();
      _countRevoked();
      _maybeShowMigration();
    } else if (state == AppLifecycleState.paused) {
      KeeperBackup.exportIfChanged();
    }
  }

  Future<void> _init() async {
    await _reloadBannerStates();
    await _checkShizuku();
    await _checkBatteryOptimization();
    await _checkNotificationPermission();
    await _storage.adoptAccess(_accessInUse);
    await _countRevoked();
    await _maybeShowMigration();
    await _maybeShowForceStop();
    await _maybeShowWhatsNew();
    await UpdateService.checkAtStart(_offerUpdate);
  }

  void _openHelp() => Navigator.push(
      context, MaterialPageRoute<void>(builder: (_) => const HelpScreen()));

  /// Once after an update.
  Future<void> _maybeShowWhatsNew() async {
    if (_migrationOpen || !await whatsNewDue()) return;
    await _uncovered();
    if (!mounted) return;
    await markWhatsNewSeen();
    if (!mounted) return;
    if (await showWhatsNew(context) && mounted) _openHelp();
  }

  Future<(Set<String>, Set<String>)> _accessInUse() async {
    final installed = {
      for (final s in await AppInfoService().getInstalledServices())
        '${s.packageName}/${s.serviceClass}'
    };
    return (
      (await _system.getEnabledAccessibilityServices()).intersection(installed),
      (await _system.getEnabledNotificationListeners()).intersection(installed),
    );
  }

  /// The splash covers this screen while it loads. Nothing may pop up over it.
  Future<void> _uncovered() async {
    final ticking = TickerMode.getValuesNotifier(context);
    while (mounted && !ticking.value.enabled) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  bool _forceStopChecked = false;

  /// Names the app that stopped this one, once per stop. Checked once per start,
  /// because a force stop always ends the process.
  Future<void> _maybeShowForceStop() async {
    if (_forceStopChecked ||
        _migrationOpen ||
        _shizukuStatus != ShizukuStatus.ready) return;
    _forceStopChecked = true;
    await _uncovered();
    final stop = await _system.getForceStop();
    if (stop == null) return;
    final prefs = await SharedPreferences.getInstance();
    final time = stop.time.millisecondsSinceEpoch;
    // Android's two records of one stop are a few milliseconds apart.
    if (time <= (prefs.getInt('force_stop_seen') ?? 0) + 2000) return;
    if (!mounted) return;
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    final when = '${material.formatMediumDate(stop.time)} '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(stop.time))}';
    final name = stop.name;
    final packageName = stop.packageName;
    final open = await showKeeperDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.forceStopTitle),
        content: Text(name == null
            ? l10n.forceStopUnknownBody(when)
            : l10n.forceStopBody(name, when)),
        actions: [
          if (name != null && packageName != null)
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.forceStopOpenApp(name))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: Text(l10n.ok)),
        ],
      ),
    );
    await prefs.setInt('force_stop_seen', time);
    if (open == true) await _system.openApp(packageName!);
  }

  bool _migrationOpen = false;
  bool _migrationPostponed = false;

  Future<void> _maybeShowMigration() async {
    if (_migrationOpen) return;
    _migrationOpen = true;
    try {
      final migration = OldAppMigrationService();
      // "Later" lasts until the next start, but a newly shared backup always opens.
      if (!await migration.shouldShow(postponed: _migrationPostponed)) return;
      await _uncovered();
      if (!mounted) return;
      await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MigrationScreen()));
      _migrationPostponed = true;
      if (!mounted) return;
      for (final refresh in _refreshCallbacks.values) {
        refresh();
      }
      await _checkShizuku();
    } finally {
      _migrationOpen = false;
    }
  }

  Future<void> _reloadBannerStates() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted)
      setState(() {
        _appRestartTipDismissed =
            prefs.getBool('app_restart_tip_dismissed') ?? false;
        _monitoringExplainerDismissed =
            prefs.getBool('monitoring_explainer_dismissed') ?? false;
      });
  }

  Future<void> _checkShizuku() async {
    final status = await _shizuku.checkStatus();
    if (!mounted) return;
    final wasReady = _shizukuStatus == ShizukuStatus.ready;
    final prefs = await SharedPreferences.getInstance();
    if (status == ShizukuStatus.ready) {
      if (_shizukuReadySince == null) {
        final stored = prefs.getInt('shizuku_ready_since');
        final since = stored != null
            ? DateTime.fromMillisecondsSinceEpoch(stored)
            : DateTime.now();
        if (stored == null) {
          await prefs.setInt(
              'shizuku_ready_since', since.millisecondsSinceEpoch);
        }
        setState(() {
          _shizukuStatus = status;
          _shizukuReadySince = since;
        });
        // Timer calls _checkShizuku so it detects when Shizuku goes offline
        _durationTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
          if (mounted) _checkShizuku();
        });
      } else {
        setState(() => _shizukuStatus = status);
      }
    } else {
      await prefs.remove('shizuku_ready_since');
      _durationTimer?.cancel();
      _durationTimer = null;
      setState(() {
        _shizukuStatus = status;
        _shizukuReadySince = null;
      });
      // Notify user if Shizuku just went offline
      if (wasReady) {
        await _system.postShizukuOfflineNotification();
      }
    }
  }

  Future<void> _checkBatteryOptimization() async {
    final exempt = await _system.isBatteryOptimizationExempt();
    if (mounted) setState(() => _batteryExempt = exempt);
  }

  Future<void> _checkNotificationPermission() async {
    final granted = await _system.isNotificationPermissionGranted();
    if (mounted) setState(() => _notificationPermissionGranted = granted);
  }

  Future<void> _countRevoked() async {
    final a11y = await _storage.loadA11yMonitoredKeys();
    final notif = await _storage.loadNotifMonitoredKeys();
    if (a11y.isEmpty && notif.isEmpty) return;
    final granted = [
      await _system.getEnabledAccessibilityServices(),
      await _system.getEnabledNotificationListeners(),
    ];
    final names = <String, String?>{};
    // Only a missing permission needs to know if its app is still there.
    for (final key in [
      ...a11y.difference(granted[0]),
      ...notif.difference(granted[1])
    ]) {
      final pkg = key.split('/').first;
      names[pkg] ??= await AppInfoService().getAppName(pkg);
    }
    final now = [
      revokedCount(a11y, granted[0], installed: (p) => names[p] != null),
      revokedCount(notif, granted[1], installed: (p) => names[p] != null),
    ];
    final apps = {
      for (final MapEntry(:key, :value) in names.entries)
        if (value != null) key: value
    };
    if (!mounted ||
        listEquals(now, _revoked) && mapEquals(apps, _revokedApps)) {
      return;
    }
    setState(() {
      _revoked = now;
      _revokedApps = apps;
    });
  }

  Future<void> _requestShizukuPermission() async {
    await _shizuku.requestPermission();
    await _checkShizuku();
  }

  Future<void> _dismissTip(String pref, VoidCallback mark) async {
    setState(mark);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(pref, true);
  }

  /// Cards for the top of a tab: what needs fixing, then one tip at a time.
  List<Widget> _notices(int tab) {
    final l10n = context.l10n;
    return [
      // The Services tab says it in the dial instead.
      if (_shizukuStatus != ShizukuStatus.ready && tab != 0)
        NoticeCard(
          icon: Icons.warning_amber,
          tone: NoticeTone.problem,
          text: switch (_shizukuStatus) {
            ShizukuStatus.permissionDenied => l10n.shizukuPermissionDenied,
            ShizukuStatus.notRunning => l10n.shizukuNotRunning,
            _ => l10n.shizukuNotInstalled,
          },
          actionLabel: l10n.tapToFix,
          onAction: _showShizukuWarning,
        ),
      if (!_batteryExempt)
        NoticeCard(
          icon: Icons.battery_alert,
          tone: NoticeTone.warning,
          text: l10n.batteryOptimizationActiveChecksMayBeDelayed,
          actionLabel: l10n.tapToFix,
          onAction: () => _system.requestBatteryOptimizationExemption(),
        ),
      if (!_notificationPermissionGranted)
        NoticeCard(
          icon: Icons.notifications_off,
          tone: NoticeTone.warning,
          text: l10n.notificationPermissionWarning,
          actionLabel: l10n.tapToFix,
          onAction: () async {
            await _system.requestNotificationPermission();
            await _checkNotificationPermission();
          },
        ),
      // Tips wait until nothing needs fixing.
      if (!_batteryExempt || !_notificationPermissionGranted)
        ...[]
      else if (tab == 0 && _monitoringExplainerDismissed == false)
        NoticeCard(
          icon: Icons.info_outline,
          text: l10n.liveMonitoringInfo,
          onDismiss: () => _dismissTip('monitoring_explainer_dismissed',
              () => _monitoringExplainerDismissed = true),
        )
      else if (tab == 0 && _appRestartTipDismissed == false)
        NoticeCard(
          icon: Icons.open_in_browser_outlined,
          text: l10n.restartFallbackTip,
          onDismiss: () => _dismissTip('app_restart_tip_dismissed',
              () => _appRestartTipDismissed = true),
        ),
    ];
  }

  void _showShizukuWarning() {
    showKeeperDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.shizukuRequired),
        content: Text(
          context.l10n.shizukuSetupInstructions,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.l10n.ok)),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _requestShizukuPermission();
            },
            child: Text(context.l10n.grantPermission),
          ),
        ],
      ),
    );
  }

  void _onLook() => setState(() {});

  void _offerUpdate(UpdateInfo info) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.l10n.updateAvailable(info.version)),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
          label: context.l10n.updateShow,
          onPressed: () => showUpdateSheet(context, found: info)),
    ));
  }

  void _onNavTap(int i) {
    setState(() {
      _currentIndex = i;
      _heading = i;
    });
    _countRevoked();
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  /// The app menu that every tab's header carries.
  Widget _buildOverflow() {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Builder(
      builder: (button) => IconButton(
        tooltip: MaterialLocalizations.of(context).showMenuTooltip,
        icon: const Icon(Icons.more_vert),
        style: Surfaces.of(context).iconButton(cs) ??
            IconButton.styleFrom(
              backgroundColor: cs.secondaryContainer,
              foregroundColor: cs.onSecondaryContainer,
            ),
        onPressed: () async {
          final v = await showChoiceMenu<String>(button, options: [
            if (_undoAction != null)
              MenuOption('undo', l10n.undoAction(_undoLabel ?? l10n.lastAction),
                  icon: Icons.undo),
            MenuOption('history', l10n.history,
                icon: Icons.history, gap: _undoAction != null),
            MenuOption('settings', l10n.settings,
                icon: Icons.settings_outlined),
            MenuOption('help', l10n.help, icon: Icons.help_outline, gap: true),
            MenuOption('about', l10n.about, icon: Icons.info_outline),
          ]);
          if (!mounted) return;
          if (v == 'undo') _undoAction?.call();
          if (v == 'history') {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ServiceAuditScreen.all()));
          }
          if (v == 'settings') {
            Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ).then((_) async {
              // Settings can restore a backup, so read it all again.
              await _reloadBannerStates();
              for (final refresh in _refreshCallbacks.values) {
                refresh();
              }
            });
          }
          if (v == 'help') _openHelp();
          if (v == 'about') {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AboutScreen()));
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selection = _selectionState;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(theme),
      // Back leaves the selection before it leaves the app.
      child: PopScope(
        canPop: selection == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _selectionState?.onClearSelection();
        },
        child: Stack(
          children: [
            const Positioned.fill(child: Wash()),
            Scaffold(
              backgroundColor: Colors.transparent,
              // Content scrolls behind the floating bar. Each list ends with a
              // spacer of the bar's height, reported as bottom padding.
              extendBody: true,
              body: PageView(
                controller: _pageController,
                onPageChanged: (i) {
                  if (_heading != null && _heading != i) return;
                  setState(() {
                    _currentIndex = i;
                    _heading = null;
                  });
                },
                children: [
                  _KeepAlive(
                    child: HomeScreen(
                      shizukuStatus: _shizukuStatus,
                      shizukuSince: _shizukuReadySince,
                      onShizukuWarning: _showShizukuWarning,
                      onRegister: ({
                        required VoidCallback refresh,
                        required void Function(Rect? origin) addService,
                      }) {
                        _refreshCallbacks[0] = refresh;
                        _addService = addService;
                      },
                      onSelectionChange: (state) =>
                          setState(() => _selectionState = state),
                      onUndoChange: _registerUndo,
                      overflow: _buildOverflow(),
                      notices: _notices(0),
                      revoked: _revoked[0] + _revoked[1],
                      revokedApps: _revokedApps,
                      onShowRevoked: () => _onNavTap(_revoked[0] > 0 ? 1 : 2),
                      onStoppedChange: (n) => setState(() => _stopped = n),
                    ),
                  ),
                  _KeepAlive(
                    child: AccessibilityMonitorScreen(
                      onRegisterRefresh: (cb) => _refreshCallbacks[1] = cb,
                      onUndoChange: _registerUndo,
                      overflow: _buildOverflow(),
                      notices: _notices(1),
                    ),
                  ),
                  _KeepAlive(
                    child: NotificationMonitorScreen(
                      onRegisterRefresh: (cb) => _refreshCallbacks[2] = cb,
                      overflow: _buildOverflow(),
                      notices: _notices(2),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: _buildBottomBar(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final selection = _selectionState;
    final theme = Theme.of(context);
    final background = theme.scaffoldBackgroundColor;
    final still = MediaQuery.disableAnimationsOf(context);

    final nav = lookNotifier.value.nav;
    // These sit on the edge, so nothing scrolls behind them.
    final docked = nav.isDocked;
    // While selecting, the toolbar takes the navigation bar's place.
    final bar = AnimatedSwitcher(
      duration: still ? Duration.zero : const Duration(milliseconds: 260),
      switchInCurve: settleCurve,
      switchOutCurve: Curves.easeIn,
      // Unclipped, or the bar's shadow would end in a straight line.
      transitionBuilder: (child, t) => FadeTransition(
        opacity: t,
        child: SlideTransition(
          position:
              Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(t),
          child: child,
        ),
      ),
      child: selection == null
          ? KeyedSubtree(
              key: const ValueKey('nav'),
              child: ExpressiveNavBar(
                selectedIndex: _currentIndex,
                onDestinationSelected: _onNavTap,
                trailing: _buildTabAction(),
                style: lookNotifier.value.nav,
                destinations: [
                  ExpressiveNavDestination(
                    badge: _stopped,
                    icon: Icons.apps_outlined,
                    selectedIcon: Icons.apps,
                    label: context.l10n.services,
                  ),
                  ExpressiveNavDestination(
                    badge: _revoked[0],
                    icon: Icons.accessibility_outlined,
                    selectedIcon: Icons.accessibility,
                    label: context.l10n.accessibility,
                  ),
                  ExpressiveNavDestination(
                    badge: _revoked[1],
                    icon: Icons.notifications_outlined,
                    selectedIcon: Icons.notifications,
                    label: context.l10n.notifications,
                  ),
                ],
              ),
            )
          : Padding(
              key: const ValueKey('selection'),
              padding: EdgeInsets.only(
                  top: 8, bottom: MediaQuery.paddingOf(context).bottom + 10),
              child: Center(
                  heightFactor: 1, child: _buildSelectionToolbar(selection)),
            ),
    );
    // Beside the list instead of over it, on a screen with room for both.
    if (!docked && Panes.fit(context)) {
      return Align(
        alignment: AlignmentDirectional.bottomStart,
        heightFactor: 1,
        child: SizedBox(width: Panes.leftWidth(context), child: bar),
      );
    }
    final fade = DecoratedBox(
      // Content fades out under the floating bar.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.7],
          colors: [
            background.withValues(alpha: 0),
            background.withValues(
                alpha: docked
                    ? 0
                    : lookNotifier.value.blur
                        ? 0.7
                        : 0.92),
          ],
        ),
      ),
      child: bar,
    );
    if (!lookNotifier.value.blur || docked) return fade;
    return Stack(children: [
      const Positioned.fill(child: EdgeBlur()),
      fade,
    ]);
  }

  Widget _buildSelectionToolbar(SelectionState selection) {
    final l10n = context.l10n;
    return SelectionToolbar(
      count: selection.count,
      onClose: selection.onClearSelection,
      onRestart: selection.onRestartSelected,
      onRemove: selection.onRemoveSelected,
      menu: Builder(
        builder: (button) => IconButton(
          tooltip: MaterialLocalizations.of(context).showMenuTooltip,
          icon: const Icon(Icons.more_vert),
          onPressed: () async {
            final v = await showChoiceMenu<String>(button, options: [
              MenuOption('enable', l10n.enableMonitoring,
                  icon: Icons.play_arrow_outlined),
              MenuOption('disable', l10n.disableMonitoring,
                  icon: Icons.block_outlined),
              MenuOption('configure', l10n.configure,
                  icon: Icons.tune_outlined),
              MenuOption('select_all', l10n.selectAll,
                  icon: Icons.select_all, gap: true),
              MenuOption('invert', l10n.invertSelection, icon: Icons.flip),
            ]);
            if (!mounted) return;
            switch (v) {
              case 'enable':
                selection.onEnableSelected();
              case 'disable':
                selection.onDisableSelected();
              case 'configure':
                selection.onConfigureSelected();
              case 'select_all':
                selection.onSelectAll();
              case 'invert':
                selection.onInvertSelection();
            }
          },
        ),
      ),
    );
  }

  /// The "+" beside the bar: add whatever the tab watches.
  Widget _buildTabAction() {
    final adds = _currentIndex == 0;
    final cs = Theme.of(context).colorScheme;
    final surfaces = Surfaces.of(context);
    // Holo had no floating button. Its actions sat in the bar.
    final holo = lookNotifier.value.nav == NavStyle.kitkat;
    final glass = surfaces.buttons != Finish.solid && !holo;
    final button = FloatingActionButton(
      key: _actionKey,
      heroTag: null,
      shape: glass || surfaces.style == AppStyle.oreo
          ? const CircleBorder()
          : surfaces.style == AppStyle.expressive
              ? cookieShape
              : RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: glass || holo
          ? Colors.transparent
          : surfaces.style == AppStyle.oreo
              ? cs.primary
              : null,
      foregroundColor: glass || holo
          ? cs.onSurface
          : surfaces.style == AppStyle.oreo
              ? cs.onPrimary
              : null,
      elevation: glass || holo ? 0 : null,
      highlightElevation: glass || holo ? 0 : null,
      tooltip: adds ? context.l10n.addService : context.l10n.openSettings,
      onPressed: switch (_currentIndex) {
        0 => _shizukuStatus == ShizukuStatus.ready
            ? () {
                final box =
                    _actionKey.currentContext?.findRenderObject() as RenderBox?;
                _addService?.call(box == null
                    ? null
                    : box.localToGlobal(Offset.zero,
                            ancestor: Navigator.of(context)
                                .context
                                .findRenderObject()) &
                        box.size);
              }
            : _showShizukuWarning,
        1 => () => _system.openAccessibilitySettings(),
        _ => () => _system.openNotificationListenerSettings(),
      },
      child: Icon(adds ? Icons.add : Icons.open_in_new),
    );
    if (holo) return button;
    return switch (surfaces.buttons) {
      Finish.solid => button,
      Finish.frosted => CustomPaint(
          painter: const GlassShadow(),
          child: FrostedGlass(
              tint: cs.primaryContainer.withValues(alpha: 0.55),
              child: button)),
      Finish.liquid => CustomPaint(
          painter: const GlassShadow(),
          child: LiquidGlass(
              tint: cs.primaryContainer.withValues(alpha: 0.28),
              child: button)),
    };
  }
}

class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive({required this.child});

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
