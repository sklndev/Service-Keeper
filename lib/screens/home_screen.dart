import '../look.dart';
import '../l10n/l10n.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../app_settings_notifier.dart';
import '../models/monitored_service.dart';
import '../models/audit_event.dart';
import '../services/service_manager.dart';
import '../services/shizuku_service.dart';
import '../services/storage_service.dart';
import '../services/app_info_service.dart';
import '../services/database_service.dart';
import '../services/system_service.dart';
import '../theme.dart';
import '../widgets/action_sheet.dart';
import '../widgets/app_group_card.dart';
import '../widgets/expressive_loader.dart';
import '../widgets/m3e_dismissable/m3e_dismissible.dart';
import '../widgets/service_tile.dart';
import '../widgets/undo_snack_bar.dart';
import '../widgets/report_issue.dart';
import '../widgets/reveal_route.dart';
import '../widgets/notice_card.dart';
import '../widgets/section_label.dart';
import '../widgets/services_sheet.dart';
import '../widgets/suggested_apps.dart';
import '../widgets/swipe_style.dart';
import '../widgets/watch_header.dart';
import '../widgets/watch_log.dart';
import '../widgets/panes.dart';
import '../models/keeper_gap.dart';
import '../models/outage.dart';
import '../models/stop_pattern.dart';
import '../models/app_choice.dart';
import '../models/watch_summary.dart';
import '../watch_toast.dart';
import 'service_picker_screen.dart';
import 'service_detail_screen.dart';
import 'app_settings_screen.dart';
import 'service_audit_screen.dart';
import '../widgets/surfaces.dart';
import '../widgets/glass_rim.dart';
import '../widgets/keeper_dialog.dart';

class SelectionState {
  final int count;
  final VoidCallback onClearSelection;
  final VoidCallback onSelectAll;
  final VoidCallback onInvertSelection;
  final VoidCallback onRestartSelected;
  final VoidCallback onRemoveSelected;
  final VoidCallback onEnableSelected;
  final VoidCallback onDisableSelected;
  final VoidCallback onConfigureSelected;

  const SelectionState({
    required this.count,
    required this.onClearSelection,
    required this.onSelectAll,
    required this.onInvertSelection,
    required this.onRestartSelected,
    required this.onRemoveSelected,
    required this.onEnableSelected,
    required this.onDisableSelected,
    required this.onConfigureSelected,
  });
}

class HomeScreen extends StatefulWidget {
  final ShizukuStatus shizukuStatus;
  final DateTime? shizukuSince;

  /// Something needs Shizuku, which is not ready.
  final VoidCallback onShizukuWarning;
  final void Function({
    required VoidCallback refresh,
    required void Function(Rect? origin) addService,
  }) onRegister;

  /// The app menu, shown beside "Check now".
  final Widget overflow;

  /// Cards about permissions and tips, shown above the apps.
  final List<Widget> notices;

  /// Revoked permissions on the other tabs, and the way to them.
  final int revoked;
  final Map<String, String> revokedApps;
  final VoidCallback? onShowRevoked;

  /// How many services are stopped, whenever that changes.
  final ValueChanged<int>? onStoppedChange;
  final void Function(SelectionState?)? onSelectionChange;
  final void Function(String? label, VoidCallback? action)? onUndoChange;

  const HomeScreen({
    super.key,
    required this.shizukuStatus,
    this.shizukuSince,
    required this.onShizukuWarning,
    required this.onRegister,
    this.onSelectionChange,
    this.onUndoChange,
    this.overflow = const SizedBox.shrink(),
    this.notices = const [],
    this.revoked = 0,
    this.revokedApps = const {},
    this.onShowRevoked,
    this.onStoppedChange,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _storage = StorageService();
  final _shizuku = ShizukuService();
  final _appInfo = AppInfoService();
  final _db = DatabaseService();
  final _system = SystemService();
  late final ServiceManager _manager;

  List<MonitoredService> _services = [];
  Map<String, Uint8List?> _iconCache = {};
  Map<String, String> _appNameCache = {};
  Map<String, Color> _appColorCache = {};
  bool _globalIntervalEnabled = true;
  int _defaultIntervalMinutes = 15;
  bool _loading = true;
  Set<String> _restoredMissingPackages = {};
  final _expandedGroups = <String, bool>{};
  final _restartingServices = <String>{};
  final _selectedServices = <String>{};
  final _checkingServices = <String>{};
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  List<AuditEvent> _restarts = [];
  DateTime? _restartsLoadedAt;
  bool _busy = false;
  final _scroll = ScrollController();

  /// Services done, failed and to do, for each app being restarted.
  final _progress = <String, ({int done, int failed, int total})>{};

  /// The app whose services are starting right now.
  String? _restartingApp;
  List<KeeperGap> _gaps = [];
  List<Outage> _outages = [];

  /// An app stopped at the same hour most days, unless that was dismissed.
  StopPattern? _pattern;
  int _stoppedCount = 0;

  /// The quarter hour under a finger on the dial.
  int? _scrub;
  TimelineView _view = (zoom: 1, focus: 0.5, moving: false);

  /// Section names the user has folded away.
  final _folded = <String>{};

  /// A pull to refresh is past its trigger point.
  bool _pulling = false;
  bool get _isInSelectionMode => _selectedServices.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    colorfulCardsNotifier.addListener(_onColorfulCardsChanged);
    _startClockTicker();
    _manager = ServiceManager(_shizuku);
    widget.onRegister(refresh: _reload, addService: _addService);
    _init();
  }

  @override
  void dispose() {
    colorfulCardsNotifier.removeListener(_onColorfulCardsChanged);
    WidgetsBinding.instance.removeObserver(this);
    _stopClockTicker();
    _scroll.dispose();
    super.dispose();
  }

  void _onColorfulCardsChanged() {
    if (!mounted) return;
    setState(() {});
    _generateAppColors();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Shizuku can become ready after the services have loaded.
    if (!_loading && oldWidget.shizukuStatus != widget.shizukuStatus) {
      _refreshStatuses();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _now = DateTime.now();
      _startClockTicker();
      _loadServices().then((_) => _refreshStatuses());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive) {
      _stopClockTicker();
    }
  }

  void _startClockTicker() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final previous = _now;
      _now = DateTime.now();

      final shouldTickUi = _globalIntervalEnabled &&
          _services.any((s) => s.enabled && s.lastChecked != null);
      // Everything here is told in minutes, so a few seconds late is on time.
      if ((shouldTickUi && _now.second % 5 == 0) ||
          previous.minute != _now.minute) {
        setState(() {});
      }
      // The native side restarts services while this screen is open.
      final loadedAt = _restartsLoadedAt;
      if (loadedAt != null && _now.difference(loadedAt).inSeconds >= 5) {
        _loadRestarts();
      }

      if (shouldTickUi) {
        _checkOverdueServices();
      }
    });
  }

  static const _patternSeenKey = 'pattern_seen';

  /// Once per start, since it takes days to change.
  Future<void> _loadPattern() async {
    final now = DateTime.now();
    final found = findPattern(
      await _db.watchEventsSince(now.subtract(const Duration(days: 7))),
      now,
    );
    final prefs = await SharedPreferences.getInstance();
    if (!mounted ||
        found == null ||
        prefs.getString(_patternSeenKey) == found.packageName ||
        !_services.any((s) => s.packageName == found.packageName)) {
      return;
    }
    setState(() => _pattern = found);
  }

  Widget _patternCard(StopPattern pattern) {
    final l10n = context.l10n;
    final pkg = pattern.packageName;
    return NoticeCard(
      icon: Icons.nights_stay_outlined,
      text:
          '${l10n.patternApp(_appNameCache[pkg] ?? pkg.split('.').last, clockTimeOfMinute(pattern.minute))}. ${l10n.patternDays(pattern.days, pattern.of)}',
      actionLabel: l10n.patternFix,
      onAction: () => _system.openAppInfo(pkg),
      onDismiss: () async {
        setState(() => _pattern = null);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_patternSeenKey, pkg);
      },
    );
  }

  Future<void> _loadRestarts([Map<String, bool>? known]) async {
    final now = DateTime.now();
    _restartsLoadedAt = now;
    // What the native side did is queued until someone reads it.
    await _db.importPendingEvents();
    final events = await _db.watchEventsSince(
      now.subtract(const Duration(hours: 24)),
    );
    final gaps = await _storage.loadKeeperGaps();
    final refused = known ?? await _system.unstartableServices();
    if (mounted) {
      setState(() {
        _services = [for (final s in _services) s.withRefusals(refused)];
        final unstartable = {
          for (final s in _services)
            if (s.unstartable) s.fullServiceName,
        };
        // Nobody can fix those, and a queued relaunch has yet to happen, so
        // neither is a failure. History keeps them.
        _restarts = [
          for (final e in events)
            if (e.eventType == AuditEventType.restartSuccess ||
                e.eventType == AuditEventType.restartFailed &&
                    !(unstartable.contains(
                          '${e.packageName}/${e.serviceClass}',
                        ) ||
                        (e.notes ?? '').contains(
                          ServiceManager.relaunchQueued,
                        )))
              e,
        ];
        _outages = [
          for (final o in outagesIn(
            events,
            now: DateTime.now(),
            stopped: {
              for (final s in _services)
                if (_isStopped(s)) s.fullServiceName,
            },
            patience: Duration(
              minutes: math.max(60, _defaultIntervalMinutes * 2 + 5),
            ),
          ))
            if (!unstartable.contains('${o.packageName}/${o.serviceClass}')) o,
        ];
        _gaps = gaps;
      });
      _feelMend();
    }
  }

  /// Runs [work] with the dial's light going round.
  Future<void> _whileBusy(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
      await _loadRestarts();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkNow() async {
    if (widget.shizukuStatus != ShizukuStatus.ready) {
      widget.onShizukuWarning();
      return;
    }
    await _whileBusy(() async {
      await _runMonitorNow();
      // The native pass runs in the background, so give it a moment.
      await Future<void>.delayed(const Duration(seconds: 3));
      if (mounted) await _refreshStatuses();
    });
  }

  void _checkOverdueServices() {
    if (widget.shizukuStatus != ShizukuStatus.ready) return;
    if (!_globalIntervalEnabled) return;
    for (final s in _services) {
      if (!s.enabled || s.lastChecked == null) continue;
      final key = s.fullServiceName;
      if (_checkingServices.contains(key)) continue;
      final elapsed = _now.difference(s.lastChecked!).inSeconds;
      if (elapsed >= _effectiveInterval(s) * 60) {
        _checkingServices.add(key);
        _checkDue(s).whenComplete(() => _checkingServices.remove(key));
      }
    }
  }

  void _stopClockTicker() {
    _clockTimer?.cancel();
    _clockTimer = null;
  }

  Future<void> _init() async {
    await _db.importPendingEvents();
    await _loadSettings();
    await _loadServices();
    final missing = await _storage.loadRestoredMissingPackages();
    if (mounted) setState(() => _restoredMissingPackages = missing);
    await _system.rescheduleAllMonitorWork();
    if (!mounted) return;
    setState(() => _loading = false);
    _loadPattern();
    await _refreshStatuses();
  }

  Future<void> _reload() async {
    final oldDefault = _defaultIntervalMinutes;
    final wasOn = _globalIntervalEnabled;
    await _loadSettings();
    await _loadServices();
    final missing = await _storage.loadRestoredMissingPackages();
    if (mounted) setState(() => _restoredMissingPackages = missing);
    if (_defaultIntervalMinutes != oldDefault ||
        _globalIntervalEnabled != wasOn) {
      await _rescheduleGlobalIntervalServices();
    }
  }

  Future<void> _loadSettings() async {
    final enabled = await _storage.getGlobalIntervalEnabled();
    final minutes = await _storage.getDefaultCheckInterval();
    if (mounted) {
      setState(() {
        _globalIntervalEnabled = enabled;
        _defaultIntervalMinutes = minutes;
      });
    }
  }

  int _effectiveInterval(MonitoredService service) =>
      service.customIntervalMinutes ?? _defaultIntervalMinutes;

  String _intervalLabelForNotes(int? customIntervalMinutes) {
    return customIntervalMinutes == null
        ? 'default ($_defaultIntervalMinutes min)'
        : '$customIntervalMinutes min';
  }

  Future<void> _rescheduleGlobalIntervalServices() async {
    for (final s in _services) {
      final updated = s.customIntervalMinutes != null
          ? s
          : s.copyWith(intervalMinutes: _defaultIntervalMinutes);
      await _storage.updateService(updated);
      // Cancels it when checks are off.
      await _scheduleWork(updated);
    }
  }

  Future<void> _log(
    MonitoredService s,
    AuditEventType type,
    AuditTrigger trigger, {
    String? notes,
  }) {
    return _db.addEvent(
      AuditEvent(
        timestamp: DateTime.now(),
        packageName: s.packageName,
        serviceClass: s.serviceClass,
        displayLabel: s.displayLabel,
        eventType: type,
        trigger: trigger,
        notes: (notes == null || notes.isEmpty) ? null : notes,
      ),
    );
  }

  Future<void> _loadServices() async {
    final saved = await _storage.loadServices();
    final refused = await _system.unstartableServices();
    final list = [for (final s in saved) s.withRefusals(refused)];
    if (mounted) {
      setState(() {
        _services = list;
        if (_selectedServices.isNotEmpty) {
          final validKeys = list.map((s) => s.fullServiceName).toSet();
          _selectedServices.removeWhere((k) => !validKeys.contains(k));
        }
      });
      _notifySelection();
      _feelMend();
    }
    _fetchIconsAndNames(list);
    _loadRestarts(refused);
    _system.startKeeperService(list.length);
    // That start is what records how long the app was off before it.
    if (_loading) Timer(const Duration(seconds: 2), _loadRestarts);
    _cleanupUninstalledServices(list);
  }

  Future<void> _cleanupUninstalledServices(
    List<MonitoredService> services,
  ) async {
    final packages = services.map((s) => s.packageName).toSet();
    final uninstalledPkgs = <String>{};
    for (final pkg in packages) {
      final name = await _appInfo.getAppName(pkg);
      if (name == null) uninstalledPkgs.add(pkg);
    }
    // Restored monitors wait, disabled, for their app to be installed again.
    uninstalledPkgs.removeAll(await _storage.loadRestoredMissingPackages());
    if (uninstalledPkgs.isEmpty) return;
    for (final s in services.where(
      (s) => uninstalledPkgs.contains(s.packageName),
    )) {
      await _storage.removeService(s);
      Workmanager().cancelByTag(s.workTag);
      await _system.cancelMonitorWork(s.workTag);
    }
    final updated = await _storage.loadServices();
    if (mounted) {
      setState(() => _services = updated);
      final names = uninstalledPkgs.map((p) => p.split('.').last).join(', ');
      _say(context.l10n.removedUninstalledApps(names));
    }
  }

  Future<void> _fetchIconsAndNames(List<MonitoredService> services) async {
    final packages = services.map((s) => s.packageName).toSet();
    final icons = await Future.wait([
      for (final pkg in packages)
        if (_iconCache[pkg] == null)
          _appInfo.getAppIcon(pkg).then((icon) => MapEntry(pkg, icon)),
    ]);
    if (mounted && icons.isNotEmpty) {
      setState(() => _iconCache = {..._iconCache, ...Map.fromEntries(icons)});
    }

    final nameMap = <String, String>{};
    for (final s in services) {
      if (nameMap.containsKey(s.packageName)) continue;
      if (s.appName != null) {
        nameMap[s.packageName] = s.appName!;
      } else {
        final name = await _appInfo.getAppName(s.packageName);
        nameMap[s.packageName] = name ?? s.packageName.split('.').last;
      }
    }
    if (mounted) setState(() => _appNameCache = {..._appNameCache, ...nameMap});

    _generateAppColors();
  }

  void _generateAppColors() {
    if (!colorfulCardsNotifier.value) return;
    _appInfo.loadAppColors(_iconCache, _appColorCache, (pkg, color) {
      if (mounted) setState(() => _appColorCache[pkg] = color);
    });
  }

  Future<void> _refreshStatuses() async {
    if (widget.shizukuStatus != ShizukuStatus.ready) return;
    final running = Map.fromEntries(
      await Future.wait([
        for (final pkg in {for (final s in _services) s.packageName})
          _manager.runningIn(pkg).then((now) => MapEntry(pkg, now)),
      ]),
    );
    // Null where Shizuku could not tell.
    final states = {
      for (final s in _services)
        s.fullServiceName: running[s.packageName]?.contains(s.fullServiceName),
    };
    final now = DateTime.now();
    // Only the state, read afresh, or a change made meanwhile would be undone.
    await _storage.saveServices([
      for (final s in await _storage.loadServices())
        states[s.fullServiceName] == null
            ? s
            : s.copyWith(
                wasRunning: states[s.fullServiceName],
                // A stopped one keeps its time, so its restart is not put off.
                lastChecked: states[s.fullServiceName] == true
                    ? now
                    : s.lastChecked ?? now,
              ),
    ]);
    if (mounted) await _loadServices();
  }

  void _say(String text, {bool bad = false}) {
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: bad ? TextStyle(color: cs.onError) : null),
        backgroundColor: bad ? cs.error : null,
        // A failure comes with advice, which takes longer to read.
        duration: Duration(seconds: bad ? 6 : 4),
      ),
    );
  }

  /// A tap in the hand when the last stopped service comes back.
  void _feelMend() {
    final count = _services.where(_isStopped).length;
    if (count == _stoppedCount) return;
    if (count == 0) Haptics.thud();
    _stoppedCount = count;
    widget.onStoppedChange?.call(count);
  }

  Future<void> _runMonitorNow() async {
    if (widget.shizukuStatus != ShizukuStatus.ready) {
      widget.onShizukuWarning();
      return;
    }
    final enabledCount = _services.where((s) => s.enabled).length;
    if (enabledCount == 0) {
      if (mounted) _say(context.l10n.noEnabledServicesToCheck);
      return;
    }
    final queued = await _system.runMonitorNowForAll();
    if (!mounted) return;
    _say(context.l10n.monitorTriggered(queued));
  }

  Future<void> _scheduleWork(MonitoredService service) async {
    if (!service.enabled || !_globalIntervalEnabled) {
      Workmanager().cancelByTag(service.workTag);
      await _system.cancelMonitorWork(service.workTag);
      return;
    }

    final minutes = service.intervalMinutes;

    await _system.scheduleMonitorWork(
      packageName: service.packageName,
      serviceClass: service.serviceClass,
      displayLabel: service.displayLabel,
      intervalMinutes: minutes,
      appRestartEnabled: service.appRestartEnabled,
    );

    Workmanager().cancelByTag(service.workTag);

    if (minutes >= 15) {
      await Workmanager().registerPeriodicTask(
        service.workTag,
        'serviceCheck',
        tag: service.workTag,
        frequency: Duration(minutes: minutes),
        inputData: {
          'packageName': service.packageName,
          'serviceClass': service.serviceClass,
          'displayLabel': service.displayLabel,
        },
        constraints: Constraints(networkType: NetworkType.notRequired),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
      );
    } else {
      await Workmanager().registerOneOffTask(
        '${service.workTag}_once',
        'serviceCheck',
        tag: service.workTag,
        initialDelay: Duration(minutes: minutes),
        inputData: {
          'packageName': service.packageName,
          'serviceClass': service.serviceClass,
          'displayLabel': service.displayLabel,
          'intervalMinutes': minutes,
          'selfChain': true,
        },
      );
    }

    Workmanager().cancelByTag(service.workTag);
  }

  /// [reload] is false for all but the last of several added together.
  Future<void> _onServicePicked(
    MonitoredService result, {
    bool reload = true,
  }) async {
    final existingForApp =
        _services.where((s) => s.packageName == result.packageName).toList();
    final appRestartEnabled = existingForApp.isNotEmpty
        ? existingForApp.every((s) => s.appRestartEnabled)
        : false;
    // New services use global interval by default (customIntervalMinutes = null)
    final service = result.copyWith(
      customIntervalMinutes: null,
      intervalMinutes: _defaultIntervalMinutes,
      appRestartEnabled: appRestartEnabled,
    );
    await _storage.addService(service);
    await _log(service, AuditEventType.added, AuditTrigger.manual);
    if (reload) await _loadServices();
    await _scheduleWork(service);
  }

  Future<void> _openAppSettings(
    String pkg,
    String appName,
    List<MonitoredService> services,
  ) async {
    if (services.isEmpty) return;
    final customIntervals =
        services.map((s) => s.customIntervalMinutes).toSet();
    final currentCustomInterval = customIntervals.length == 1
        ? customIntervals.first
        : services.first.customIntervalMinutes;
    final appRestartEnabled = services.every((s) => s.appRestartEnabled);
    final previousIntervalLabel = _intervalLabelForNotes(currentCustomInterval);

    final result = await Navigator.push<AppSettingsResult>(
      context,
      MaterialPageRoute(
        builder: (_) => AppSettingsScreen(
          appName: appName,
          globalIntervalEnabled: _globalIntervalEnabled,
          globalIntervalMinutes: _defaultIntervalMinutes,
          customIntervalMinutes: currentCustomInterval,
          appRestartEnabled: appRestartEnabled,
        ),
      ),
    );

    if (result == null) return;

    final effectiveMinutes =
        result.customIntervalMinutes ?? _defaultIntervalMinutes;
    var changedRestart = false;
    var changedInterval = false;

    for (final s in services) {
      final updated = s.copyWith(
        customIntervalMinutes: result.customIntervalMinutes,
        intervalMinutes: effectiveMinutes,
        appRestartEnabled: result.appRestartEnabled,
      );
      await _storage.updateService(updated);
      if (s.enabled && _globalIntervalEnabled) await _scheduleWork(updated);

      if (updated.customIntervalMinutes != s.customIntervalMinutes ||
          updated.intervalMinutes != s.intervalMinutes) {
        changedInterval = true;
      }
      if (updated.appRestartEnabled != s.appRestartEnabled) {
        changedRestart = true;
      }
    }

    if (changedInterval || changedRestart) {
      final anchor = services.first;
      if (changedInterval) {
        await _log(
          anchor,
          AuditEventType.intervalChanged,
          AuditTrigger.manual,
          notes:
              'App settings: check interval $previousIntervalLabel -> ${_intervalLabelForNotes(result.customIntervalMinutes)} for ${services.length} service(s)',
        );
      }
      if (changedRestart) {
        await _log(
          anchor,
          AuditEventType.configChanged,
          AuditTrigger.manual,
          notes:
              'App settings: restart fallback ${appRestartEnabled ? 'on' : 'off'} -> ${result.appRestartEnabled ? 'on' : 'off'} for ${services.length} service(s)',
        );
      }
    }

    await _loadServices();

    if (!mounted) return;
    final updates = <String>[];
    if (changedInterval) updates.add(context.l10n.checkIntervalChange);
    if (changedRestart) updates.add(context.l10n.restartFallback);
    if (updates.isNotEmpty) {
      _say(
        context.l10n.appSettingsUpdated(
          appName,
          updates.join(context.l10n.andSeparator),
        ),
      );
    }
  }

  Future<void> _chooseServices(String pkg) async {
    final all = await _manager.listAllServices();
    final app =
        AppChoice.group(all.where((s) => s.packageName == pkg)).firstOrNull;
    if (app == null || !mounted) return;
    MonitoredService? watched(RunningService s) => _services
        .where((m) => m.packageName == pkg && m.serviceClass == s.serviceClass)
        .firstOrNull;
    await showServicesSheet(
      context,
      app: app,
      icon: _iconCache[pkg],
      isWatched: (s) => watched(s) != null,
      onChanged: (s, on) async {
        if (on) return _onServicePicked(s.toMonitored());
        if (watched(s) case final service?) await _drop(service);
      },
    );
  }

  Future<void> _addService([Rect? origin]) async {
    await Navigator.push(
      context,
      revealRoute<void>(
        origin,
        Theme.of(context).colorScheme.primaryContainer,
        (_) => ServicePickerScreen(
          alreadyMonitored: _services,
          manager: _manager,
          onServiceAdded: _onServicePicked,
          onServiceRemoved: _drop,
        ),
      ),
    );
  }

  Future<void> _configureService(MonitoredService service) async {
    final updated = await Navigator.push<MonitoredService>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceDetailScreen(
          service: service,
          globalIntervalEnabled: _globalIntervalEnabled,
          globalIntervalMinutes: _defaultIntervalMinutes,
        ),
      ),
    );
    if (updated == null) return;
    await _storage.updateService(updated);
    if (updated.customIntervalMinutes != service.customIntervalMinutes ||
        updated.intervalMinutes != service.intervalMinutes) {
      await _log(
        updated,
        AuditEventType.intervalChanged,
        AuditTrigger.manual,
        notes:
            'Service settings: check interval ${_intervalLabelForNotes(service.customIntervalMinutes)} -> ${_intervalLabelForNotes(updated.customIntervalMinutes)}',
      );
    }
    await _loadServices();
    await _scheduleWork(updated);
  }

  Future<void> _toggleService(MonitoredService service) async {
    final updated = service.copyWith(enabled: !service.enabled);
    showWatchToast(
      context,
      name: service.displayLabel,
      kind: WatchKind.service,
      mode: !updated.enabled ? 0 : (updated.notificationsEnabled ? 2 : 1),
    );
    await _storage.updateService(updated);
    await _log(
      updated,
      updated.enabled ? AuditEventType.enabled : AuditEventType.disabled,
      AuditTrigger.manual,
    );
    await _loadServices();
    await _scheduleWork(updated);
  }

  Future<void> _removeService(MonitoredService service) async {
    final ok = await showKeeperDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.removeService),
        content: Text(
          context.l10n.stopMonitoring((service.displayLabel).toString()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: dangerButton(Theme.of(context).colorScheme),
            child: Text(context.l10n.remove),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _drop(service);
  }

  Future<void> _drop(MonitoredService service) async {
    Workmanager().cancelByTag(service.workTag);
    await _system.cancelMonitorWork(service.workTag);
    await _storage.removeService(service);
    await _log(service, AuditEventType.removed, AuditTrigger.manual);
    await _loadServices();
  }

  Future<void> _restartNow(MonitoredService service) async {
    if (widget.shizukuStatus != ShizukuStatus.ready) {
      widget.onShizukuWarning();
      return;
    }
    final key = service.fullServiceName;
    setState(() {
      _restartingServices.add(key);
      _progress[service.packageName] = (done: 0, failed: 0, total: 1);
      _restartingApp = service.packageName;
    });

    await _log(
      service,
      AuditEventType.restartAttempted,
      AuditTrigger.manual,
      notes:
          'Manual restart requested (app restart fallback: ${service.appRestartEnabled ? 'on' : 'off'})',
    );
    final (ok, detail) = await _manager.startService(service);

    bool? nowRunning;
    MonitoredService updated;
    if (ok) {
      final viaAppLaunch = detail == ServiceManager.viaAppLaunch;
      if (viaAppLaunch) {
        // JobIntentService runs via job scheduler — won't appear in dumpsys immediately.
        // Treat app launch success as service restart success.
        nowRunning = true;
      } else {
        await Future.delayed(const Duration(seconds: 3));
        nowRunning = await _manager.isServiceRunning(service);
      }
      updated = service.copyWith(
        lastRestarted: DateTime.now(),
        wasRunning: nowRunning ?? true,
        lastChecked: nowRunning != null ? DateTime.now() : service.lastChecked,
      );
      await _log(
        service,
        nowRunning == true
            ? AuditEventType.restartSuccess
            : AuditEventType.restartFailed,
        AuditTrigger.manual,
        notes: detail,
      );
    } else {
      nowRunning = await _manager.isServiceRunning(service);
      updated = service.copyWith(wasRunning: nowRunning ?? false);
      await _log(
        service,
        AuditEventType.restartFailed,
        AuditTrigger.manual,
        notes: detail,
      );
    }

    await _storage.updateService(updated);
    if (!mounted) return;
    setState(() {
      _restartingServices.remove(key);
      _progress.remove(service.packageName);
      _restartingApp = null;
    });
    await _loadServices();

    if (mounted) {
      final name = service.displayLabel;
      if (ok && nowRunning == true) {
        _say(context.l10n.serviceRestartedSuccessfully(name));
      } else if (detail == ServiceManager.onlyOwnApp) {
        _say(context.l10n.unstartableToast(name));
      } else {
        _say(context.l10n.failedToRestart(name), bad: true);
      }
    }
  }

  DateTime _retryTime(
    MonitoredService service, [
    Duration delay = const Duration(seconds: 30),
  ]) =>
      DateTime.now()
          .subtract(Duration(minutes: service.intervalMinutes))
          .add(delay);

  Future<void> _checkDue(MonitoredService service) async {
    if (widget.shizukuStatus != ShizukuStatus.ready) return;

    final running = await _manager.isServiceRunning(service);

    if (running == null) {
      await _storage.updateService(
        service.copyWith(lastChecked: _retryTime(service)),
      );
      await _loadServices();
      return;
    }

    if (running) {
      await _storage.updateService(
        service.copyWith(wasRunning: true, lastChecked: DateTime.now()),
      );
      await _loadServices();
      return;
    }

    if (service.unstartable && !service.appRestartEnabled) {
      await _storage.updateService(
        service.copyWith(wasRunning: false, lastChecked: DateTime.now()),
      );
      await _loadServices();
      return;
    }

    await _log(
      service,
      AuditEventType.detectedStopped,
      AuditTrigger.automatic,
      notes:
          'Health check detected stopped service (interval: ${service.intervalMinutes} min)',
    );
    await _log(
      service,
      AuditEventType.restartAttempted,
      AuditTrigger.automatic,
      notes:
          'Automatic restart after failed health check (app restart fallback: ${service.appRestartEnabled ? 'on' : 'off'})',
    );
    final (ok, detail) = await _manager.startService(service, automatic: true);

    if (!ok) {
      await _log(
        service,
        AuditEventType.restartFailed,
        AuditTrigger.automatic,
        notes: detail,
      );
      // The background service takes over, or nobody can, so skip the quick
      // retry and the error.
      final queued = detail == ServiceManager.relaunchQueued ||
          detail == ServiceManager.onlyOwnApp;
      await _storage.updateService(
        service.copyWith(
          wasRunning: false,
          lastChecked: queued ? DateTime.now() : _retryTime(service),
        ),
      );
      await _loadServices();
      if (mounted && !queued) {
        final hint =
            service.appRestartEnabled ? null : context.l10n.enableFallbackHint;
        _say(
          context.l10n.couldNotRestart(service.displayLabel, hint ?? ''),
          bad: true,
        );
      }
      return;
    }

    final viaAppLaunch = detail == ServiceManager.viaAppLaunch;
    bool? nowRunning;
    if (viaAppLaunch) {
      nowRunning =
          true; // JobIntentService won't appear in dumpsys; treat launch as success
    } else {
      await Future.delayed(const Duration(seconds: 3));
      nowRunning = await _manager.isServiceRunning(service);
    }

    if (nowRunning == true) {
      await _log(
        service,
        AuditEventType.restartSuccess,
        AuditTrigger.automatic,
        notes: detail,
      );
      await _storage.updateService(
        service.copyWith(
          wasRunning: true,
          lastChecked: DateTime.now(),
          lastRestarted: DateTime.now(),
        ),
      );
    } else {
      await _log(
        service,
        AuditEventType.restartFailed,
        AuditTrigger.automatic,
        notes: detail,
      );
      await _storage.updateService(
        service.copyWith(
          wasRunning: false,
          lastChecked: _retryTime(service),
          lastRestarted: DateTime.now(),
        ),
      );
      if (mounted) {
        final hint =
            service.appRestartEnabled ? null : context.l10n.enableFallbackHint;
        _say(
          context.l10n.couldNotRestart(service.displayLabel, hint ?? ''),
          bad: true,
        );
      }
    }
    await _loadServices();
  }

  Future<void> _restartAll(List<MonitoredService> services) async {
    if (widget.shizukuStatus != ShizukuStatus.ready) {
      widget.onShizukuWarning();
      return;
    }
    final enabled = services
        // Asking by hand may open the app again, whatever failed before.
        .where(
          (s) =>
              s.enabled &&
              (s.state != ServiceState.unstartable || s.appRestartEnabled),
        )
        .toList();
    if (enabled.isEmpty) {
      if (services.any((s) => s.enabled)) {
        _say(
          context.l10n.unstartableToast(
            services.first.appName ?? services.first.displayLabel,
          ),
        );
      }
      return;
    }

    setState(() {
      for (final s in enabled) {
        _restartingServices.add(s.fullServiceName);
        final before = _progress[s.packageName]?.total ?? 0;
        _progress[s.packageName] = (done: 0, failed: 0, total: before + 1);
      }
    });

    int successCount = 0;
    int failCount = 0;

    for (final s in enabled) {
      if (mounted) setState(() => _restartingApp = s.packageName);
      final successBefore = successCount;
      var runsNow = true;
      await _log(
        s,
        AuditEventType.restartAttempted,
        AuditTrigger.manual,
        notes:
            'Bulk manual restart (app restart fallback: ${s.appRestartEnabled ? 'on' : 'off'})',
      );
      final (ok, detail) = await _manager.startService(s);

      if (ok) {
        bool? nowRunning;
        if (detail == ServiceManager.viaAppLaunch) {
          nowRunning = true; // JobIntentService; treat launch as success
        } else {
          await Future.delayed(const Duration(seconds: 2));
          nowRunning = await _manager.isServiceRunning(s);
        }
        if (nowRunning == true) {
          successCount++;
          await _log(
            s,
            AuditEventType.restartSuccess,
            AuditTrigger.manual,
            notes: detail,
          );
          await _storage.updateService(
            s.copyWith(
              lastRestarted: DateTime.now(),
              wasRunning: true,
              lastChecked: DateTime.now(),
            ),
          );
        } else {
          failCount++;
          runsNow = false;
          await _log(
            s,
            AuditEventType.restartFailed,
            AuditTrigger.manual,
            notes: detail,
          );
          await _storage.updateService(s.copyWith(wasRunning: nowRunning));
        }
      } else {
        failCount++;
        await _log(
          s,
          AuditEventType.restartFailed,
          AuditTrigger.manual,
          notes: detail,
        );
        runsNow = await _manager.isServiceRunning(s) ?? false;
        await _storage.updateService(s.copyWith(wasRunning: runsNow));
      }

      if (!mounted) continue; // The rest still get restarted.
      setState(() {
        _restartingServices.remove(s.fullServiceName);
        final p = _progress[s.packageName]!;
        final ok = successCount > successBefore;
        _progress[s.packageName] = (
          done: p.done + (ok ? 1 : 0),
          failed: p.failed + (ok ? 0 : 1),
          total: p.total,
        );
        // Shown at once, row by row, instead of all together at the end.
        _services = [
          for (final x in _services)
            x.packageName == s.packageName && x.serviceClass == s.serviceClass
                ? x.copyWith(wasRunning: runsNow, lastChecked: DateTime.now())
                : x,
        ];
      });
    }

    // Long enough to read the last count on the card.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _restartingApp = null;
      for (final s in enabled) {
        _progress.remove(s.packageName);
      }
    });
    await _loadServices();
    if (mounted) {
      final l10n = context.l10n;
      _say(
        failCount == 0
            ? l10n.allServicesRestarted(successCount)
            : successCount == 0
                ? l10n.servicesRestartFailed(failCount)
                : l10n.restartResults('$successCount', '$failCount'),
        bad: failCount > 0,
      );
    }
  }

  bool _isServiceSelected(MonitoredService s) =>
      _selectedServices.contains(s.fullServiceName);
  bool _isAppSelected(List<MonitoredService> services) =>
      services.isNotEmpty && services.every(_isServiceSelected);
  bool _isAppPartiallySelected(List<MonitoredService> services) =>
      !_isAppSelected(services) && services.any(_isServiceSelected);
  List<MonitoredService> get _selectedServiceList => _services
      .where((s) => _selectedServices.contains(s.fullServiceName))
      .toList();

  void _toggleServiceSelection(MonitoredService s) {
    final key = s.fullServiceName;
    setState(() {
      if (_selectedServices.contains(key)) {
        _selectedServices.remove(key);
      } else {
        _selectedServices.add(key);
      }
    });
    _notifySelection();
  }

  void _toggleAppSelection(List<MonitoredService> services) {
    final allSelected = _isAppSelected(services);
    setState(() {
      for (final s in services) {
        final key = s.fullServiceName;
        if (allSelected) {
          _selectedServices.remove(key);
        } else {
          _selectedServices.add(key);
        }
      }
    });
    _notifySelection();
  }

  void _clearSelection() {
    setState(() => _selectedServices.clear());
    _notifySelection();
  }

  void _selectAll() {
    setState(() {
      for (final s in _services) {
        _selectedServices.add(s.fullServiceName);
      }
    });
    _notifySelection();
  }

  void _invertSelection() {
    setState(() {
      final allKeys = _services.map((s) => s.fullServiceName).toSet();
      final inverted = allKeys.difference(_selectedServices);
      _selectedServices
        ..clear()
        ..addAll(inverted);
    });
    _notifySelection();
  }

  void _notifySelection() {
    if (_selectedServices.isEmpty) {
      widget.onSelectionChange?.call(null);
      return;
    }
    widget.onSelectionChange?.call(
      SelectionState(
        count: _selectedServices.length,
        onClearSelection: _clearSelection,
        onSelectAll: _selectAll,
        onInvertSelection: _invertSelection,
        onRestartSelected: _restartSelected,
        onRemoveSelected: _removeSelected,
        onEnableSelected: _enableSelected,
        onDisableSelected: _disableSelected,
        onConfigureSelected: _configureSelected,
      ),
    );
  }

  Future<void> _removeApp(
    String pkg,
    String appName,
    List<MonitoredService> services,
  ) async {
    final ok = await showKeeperDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.removeApp),
        content: Text(context.l10n.stopMonitoringApp((appName).toString())),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: dangerButton(Theme.of(context).colorScheme),
            child: Text(context.l10n.remove),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final s in services) {
      Workmanager().cancelByTag(s.workTag);
      await _system.cancelMonitorWork(s.workTag);
      await _storage.removeService(s);
      await _log(s, AuditEventType.removed, AuditTrigger.manual);
    }
    if (_restoredMissingPackages.contains(pkg)) {
      await _storage.clearRestoredMissingPackage(pkg);
      _restoredMissingPackages.remove(pkg);
    }
    await _loadServices();
  }

  Future<void> _removeSelected() async {
    final selected = _selectedServiceList;
    if (selected.isEmpty) return;
    final ok = await showKeeperDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.removeServices),
        content: Text(
          context.l10n.removeMonitoringForServices(selected.length),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: dangerButton(Theme.of(context).colorScheme),
            child: Text(context.l10n.remove),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final s in selected) {
      Workmanager().cancelByTag(s.workTag);
      await _system.cancelMonitorWork(s.workTag);
      await _storage.removeService(s);
      await _log(s, AuditEventType.removed, AuditTrigger.manual);
    }
    _clearSelection();
    await _loadServices();
  }

  Future<void> _enableSelected() async {
    for (final s in _selectedServiceList) {
      final updated = s.copyWith(enabled: true);
      await _storage.updateService(updated);
      await _log(updated, AuditEventType.enabled, AuditTrigger.manual);
      await _scheduleWork(updated);
    }
    _clearSelection();
    await _loadServices();
  }

  Future<void> _disableSelected() async {
    for (final s in _selectedServiceList) {
      final updated = s.copyWith(enabled: false);
      await _storage.updateService(updated);
      await _log(updated, AuditEventType.disabled, AuditTrigger.manual);
      await _scheduleWork(updated);
    }
    _clearSelection();
    await _loadServices();
  }

  Future<void> _restartSelected() async {
    final selected = _selectedServiceList;
    if (selected.isEmpty) return;
    await _restartAll(selected);
    _clearSelection();
  }

  Future<void> _configureSelected() async {
    final selected = _selectedServiceList;
    if (selected.isEmpty) return;
    final updated = await Navigator.push<MonitoredService>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceDetailScreen(
          service: selected.first,
          globalIntervalEnabled: _globalIntervalEnabled,
          globalIntervalMinutes: _defaultIntervalMinutes,
        ),
      ),
    );
    if (updated == null) return;
    for (final s in selected) {
      final updatedS = s.copyWith(
        customIntervalMinutes: updated.customIntervalMinutes,
        intervalMinutes: updated.intervalMinutes,
      );
      await _storage.updateService(updatedS);
      await _scheduleWork(updatedS);
      if (updatedS.customIntervalMinutes != s.customIntervalMinutes ||
          updatedS.intervalMinutes != s.intervalMinutes) {
        final mins = updatedS.customIntervalMinutes ?? _defaultIntervalMinutes;
        await _log(
          updatedS,
          AuditEventType.intervalChanged,
          AuditTrigger.manual,
          notes: 'Every ${mins}m (bulk configure)',
        );
      }
    }
    _clearSelection();
    await _loadServices();
  }

  Future<void> _reportServiceIssue(
    MonitoredService service,
    String appName,
  ) =>
      reportIssue(
        context,
        loading: context.l10n.gatheringDiagnosticsEllipsis,
        title:
            'Service not kept alive: ${service.displayLabel} (${service.packageName})',
        body: (diag) => diag.buildServiceReport(service, appName),
      );

  Future<void> _reportAppIssue(
    String pkg,
    String appName,
    List<MonitoredService> services,
  ) =>
      reportIssue(
        context,
        loading: context.l10n.gatheringDiagnosticsEllipsis,
        title: 'Services not kept alive: $appName ($pkg)',
        body: (diag) => diag.buildAppReport(pkg, appName, services),
      );

  void _viewAppHistory(String packageName, String appName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceAuditScreen.forApp(
          packageName: packageName,
          appName: appName,
        ),
      ),
    );
  }

  Future<void> _toggleServiceNotification(MonitoredService service) async {
    final nowEnabled = !service.notificationsEnabled;
    final updated = service.copyWith(notificationsEnabled: nowEnabled);
    setState(() {
      _services = _services.map((s) => s == service ? updated : s).toList();
    });
    await _storage.updateService(updated);
    await _log(
      updated,
      nowEnabled
          ? AuditEventType.notificationsEnabled
          : AuditEventType.notificationsDisabled,
      AuditTrigger.manual,
    );
    if (mounted) {
      showWatchToast(
        context,
        name: service.displayLabel,
        kind: WatchKind.service,
        mode: nowEnabled ? 2 : 1,
      );
    }
  }

  Future<void> _setGroupState(
    String pkg,
    List<MonitoredService> services,
    int state,
  ) async {
    final previous = List<MonitoredService>.from(services);
    final nowEnabled = state != 0;
    final nowNotif = state == 2;
    for (final s in services) {
      final updated = s.copyWith(
        enabled: nowEnabled,
        notificationsEnabled: nowNotif,
      );
      await _storage.updateService(updated);
      if (s.enabled != nowEnabled) {
        await _log(
          updated,
          nowEnabled ? AuditEventType.enabled : AuditEventType.disabled,
          AuditTrigger.manual,
        );
      }
      if (s.notificationsEnabled != nowNotif) {
        await _log(
          updated,
          nowNotif
              ? AuditEventType.notificationsEnabled
              : AuditEventType.notificationsDisabled,
          AuditTrigger.manual,
          notes: 'App group state changed',
        );
      }
      await _scheduleWork(updated);
    }
    await _loadServices();
    if (!mounted) return;
    final appName = _appNameCache[pkg] ?? pkg.split('.').last;
    final message = watchToast(
      context.l10n,
      name: appName,
      kind: WatchKind.service,
      mode: state,
    );

    Future<void> undoFn() async {
      for (final s in previous) {
        await _storage.updateService(s);
        await _scheduleWork(s);
      }
      await _loadServices();
      widget.onUndoChange?.call(null, null);
    }

    widget.onUndoChange?.call(message, undoFn);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        buildUndoSnackBar(context: context, message: message, onUndo: undoFn),
      );
  }

  List<(String pkg, String appName, List<MonitoredService> services)>
      _groupedServices() {
    final groups = <String, List<MonitoredService>>{};
    for (final s in _services) {
      groups.putIfAbsent(s.packageName, () => []).add(s);
    }
    final result = groups.entries.map((e) {
      final name = _appNameCache[e.key] ?? e.key.split('.').last;
      final sorted = [...e.value]..sort(
          (a, b) => a.displayLabel.toLowerCase().compareTo(
                b.displayLabel.toLowerCase(),
              ),
        );
      return (e.key, name, sorted);
    }).toList();
    result.sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final diameter = WatchHeader.diameterFor(
      MediaQuery.sizeOf(context),
      textScale,
    );
    final expanded = WatchHeader.expandedHeight(top, diameter, textScale);
    final collapsed = WatchHeader.collapsedHeight(top);
    final open = {
      for (final e in _expandedGroups.entries)
        if (e.value) e.key,
    };

    String nameOf(String pkg) => _appNameCache[pkg] ?? pkg.split('.').last;

    Widget header(double t, {double? size, double gap = 24}) => WatchHeader(
          t: t,
          top: top,
          diameter: size ?? diameter,
          gap: gap,
          services: _services,
          restarts: _restarts,
          appColors: colorfulCardsNotifier.value ? _appColorCache : null,
          now: _now,
          shizuku: widget.shizukuStatus,
          shizukuSince: widget.shizukuSince,
          appName: nameOf,
          busy: _busy || _restartingServices.isNotEmpty,
          loading: _loading,
          onRestart: (stopped) => _whileBusy(() => _restartAll(stopped)),
          onFixShizuku: widget.onShizukuWarning,
          onAdd: () => _addService(),
          revoked: widget.revoked,
          revokedApps: widget.revokedApps.values.toList(),
          gaps: _gaps,
          outages: _outages,
          restarting: _progress.isEmpty
              ? null
              : (
                  _progress.values.fold(0, (n, p) => n + p.done),
                  _progress.values.fold(0, (n, p) => n + p.total),
                ),
          onShowRevoked: widget.onShowRevoked,
          onShowFailed: (pkg) => _viewAppHistory(pkg, nameOf(pkg)),
          scrub: _scrub,
          onScrub: (slot) => setState(() => _scrub = slot),
          view: _view,
          onView: (view) => setState(() => _view = view),
          onShowHistory: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ServiceAuditScreen.all()),
          ),
          highlightApps: open.isEmpty ? null : open,
          leading: _pulling
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: ExpressiveLoader(),
                )
              : null,
          actions: [
            IconButton.filledTonal(
              style: Surfaces.of(context)
                  .iconButton(Theme.of(context).colorScheme),
              tooltip: context.l10n.watchCheckNow,
              onPressed: _busy ? null : _checkNow,
              icon: _busy
                  ? const ExpressiveLoader(size: 18)
                  : const Icon(Icons.refresh),
            ),
            widget.overflow,
          ],
        );

    final list = [
      for (final notice in widget.notices) SliverToBoxAdapter(child: notice),
      if (_pattern case final pattern?)
        SliverToBoxAdapter(child: _patternCard(pattern)),
      if (!_loading) ..._sections(context),
      SliverToBoxAdapter(
        child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
      ),
    ];
    const physics = AlwaysScrollableScrollPhysics();

    return RefreshIndicator.noSpinner(
      onRefresh: () => _whileBusy(_refreshStatuses),
      onStatusChange: (status) {
        final pulling = status == RefreshIndicatorStatus.armed ||
            status == RefreshIndicatorStatus.snap ||
            status == RefreshIndicatorStatus.refresh;
        if (pulling == _pulling) return;
        if (status == RefreshIndicatorStatus.armed) {
          Haptics.tick();
        }
        setState(() => _pulling = pulling);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (Panes.fit(context)) {
            // The watch stays put, the apps scroll beside it. The dial takes what
            // the navigation bar under it leaves.
            final bar = MediaQuery.paddingOf(context).bottom;
            final free = WatchHeader.expandedHeight(top, 0, textScale, 0);
            final room = constraints.maxHeight - bar - free;
            final size = math
                .min(Panes.leftWidth(context) - 40, room)
                .clamp(180.0, 340.0);
            final gap = (room - size).clamp(0.0, 24.0);
            return Panes(
              left: Padding(
                padding: EdgeInsets.only(bottom: bar),
                child: Column(
                  children: [
                    SizedBox(
                      height: math.min(
                        WatchHeader.expandedHeight(top, size, textScale, gap),
                        constraints.maxHeight - bar,
                      ),
                      child: header(0, size: size, gap: gap),
                    ),
                    Expanded(
                      child: WatchLog(
                        slots: clockSlots(_restarts, _now),
                        now: _now,
                        appName: nameOf,
                        scrub: _scrub,
                        onScrub: (slot) => setState(() => _scrub = slot),
                        onOpen: (pkg) => _viewAppHistory(pkg, nameOf(pkg)),
                      ),
                    ),
                  ],
                ),
              ),
              right: CustomScrollView(
                physics: physics,
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: top)),
                  ...list,
                ],
              ),
            );
          }
          return NotificationListener<ScrollEndNotification>(
            onNotification: (n) => _settleHeader(n, expanded - collapsed),
            child: CustomScrollView(
              controller: _scroll,
              physics: physics,
              slivers: [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: WatchHeaderDelegate(
                    expanded: expanded,
                    collapsed: collapsed,
                    builder: header,
                  ),
                ),
                ...list,
                // A short list still scrolls far enough to unroll the dial all
                // the way, so it never rests half open.
                if (_services.isNotEmpty)
                  SliverLayoutBuilder(
                    builder: (context, sliver) => SliverToBoxAdapter(
                      child: SizedBox(
                        height: math.max(
                          0,
                          sliver.viewportMainAxisExtent +
                              expanded -
                              collapsed -
                              sliver.precedingScrollExtent,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The header rests as a ring or as a timeline, never halfway.
  bool _settleHeader(ScrollEndNotification n, double range) {
    if (n.depth != 0) return false;
    final offset = n.metrics.pixels;
    if (offset <= 0 || offset >= range) return false;
    final target =
        offset < range / 2 ? 0.0 : math.min(range, n.metrics.maxScrollExtent);
    if ((target - offset).abs() < 1) return false;
    Future.microtask(() {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: settleCurve,
      );
    });
    return false;
  }

  /// Stopped apps first, so a problem is never off screen.
  List<Widget> _sections(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final groups = _groupedServices();
    final ready = widget.shizukuStatus == ShizukuStatus.ready;
    if (groups.isEmpty) {
      return [
        if (ready)
          SliverToBoxAdapter(
            child: SuggestedApps(
              manager: _manager,
              onPicked: (services) async {
                for (final s in services) {
                  await _onServicePicked(s, reload: s == services.last);
                }
              },
            ),
          ),
      ];
    }
    final stopped = [
      for (final g in groups)
        if (ready && (g.$3.any(_isStopped) || _progress.containsKey(g.$1))) g,
    ];
    // Running, but without the access they need.
    final revoked = [
      for (final g in groups)
        if (ready && !stopped.contains(g) && _lostAccess(g.$1)) g,
    ];
    final running = [
      for (final g in groups)
        if (!stopped.contains(g) &&
            !revoked.contains(g) &&
            g.$3.any((s) => s.enabled))
          g,
    ];
    // Their services can't be started, and none runs by itself right now.
    final unstartable = [
      for (final g in running)
        if (_onlyUnstartable(g.$3)) g,
    ];
    running.removeWhere(unstartable.contains);
    final off = [
      for (final g in groups)
        if (!revoked.contains(g) && !g.$3.any((s) => s.enabled)) g,
    ];
    final parts = [
      if (ready) ...[
        ('stopped', l10n.sectionStopped, stopped, cs.error),
        ('revoked', l10n.sectionRevoked, revoked, cs.error),
        ('running', l10n.sectionRunning, running, cs.primary),
        ('unstartable', l10n.unstartable, unstartable, cs.onSurfaceVariant),
        ('off', l10n.sectionOff, off, cs.onSurfaceVariant),
      ] else
        ('all', '', groups, cs.primary),
    ].where((p) => p.$3.isNotEmpty).toList();
    // One kind needs no heading.
    final labelled = parts.length > 1;

    var before = 0;
    int arrival(int cards) => (before += cards) - cards;

    return [
      for (final (key, label, apps, color) in parts)
        ...foldingSection(
          context,
          id: key,
          label: label,
          count: apps.length,
          color: color,
          labelled: labelled,
          folded: _folded.contains(key),
          onToggle: () => setState(() {
            if (!_folded.remove(key)) _folded.add(key);
          }),
          builder: ((first) =>
              (_) => _buildAppGroups(apps, first))(arrival(apps.length)),
        ),
    ];
  }

  Widget _buildAppGroupCard(
    BuildContext context,
    String pkg,
    String appName,
    List<MonitoredService> services, {
    required bool first,
    required bool last,
  }) {
    final vivid = colorfulCardsNotifier.value ? _appColorCache[pkg] : null;
    final appColor = Surfaces.of(context).appColor(Theme.of(context), vivid);
    final isMissingAfterRestore = _restoredMissingPackages.contains(pkg);
    final stopped =
        services.where((s) => s.state == ServiceState.crashed).length;
    final ready = widget.shizukuStatus == ShizukuStatus.ready;
    final lostAccess = ready && stopped == 0 && _lostAccess(pkg);
    final anyIssue = stopped > 0 || lostAccess;
    final anyEnabled = services.any((s) => s.enabled);
    final watched = services.where((s) => s.enabled);
    final allEnabledNotifOff =
        anyEnabled && watched.every((s) => !s.notificationsEnabled);
    final groupState = !anyEnabled
        ? 0
        : allEnabledNotifOff
            ? 1
            : 2;
    final l10n = context.l10n;
    final restarts = _restarts
        .where(
          (e) =>
              e.packageName == pkg &&
              e.eventType == AuditEventType.restartSuccess,
        )
        .length;
    final unstartable =
        watched.where((s) => s.state == ServiceState.unstartable).length;
    final status = lostAccess
        ? l10n.accessRevoked
        : !anyEnabled
            ? l10n.cardOff
            : widget.shizukuStatus != ShizukuStatus.ready
                ? l10n.cardNotWatched
                : anyIssue
                    ? [
                        l10n.cardStopped(watched.length, stopped),
                        if (downSince(_outages, pkg) case final since?)
                          durationText(l10n, _now.difference(since)),
                      ].join(' · ')
                    : watched.every((s) => s.state == ServiceState.unknown)
                        ? l10n.watchChecking
                        : [
                            if (watched.length > unstartable)
                              l10n.cardRunning(watched.length - unstartable),
                            if (unstartable > 0)
                              l10n.cardUnstartable(unstartable)
                            else if (restarts > 0)
                              l10n.cardRestarts(restarts),
                          ].join(' · ');

    final progress = _progress[pkg];
    final at = _scrub;
    final scrubbed = at != null &&
        clockSlots(_restarts, _now)[at].any((e) => e.packageName == pkg);

    return AppGroupCard(
      key: ValueKey(pkg),
      statusColor: !anyEnabled && !lostAccess ||
              widget.shizukuStatus != ShizukuStatus.ready ||
              !lostAccess && _onlyUnstartable(services)
          ? Theme.of(context).colorScheme.outlineVariant
          : anyIssue
              ? Theme.of(context).colorScheme.error
              : Theme.of(context).colorScheme.primary,
      expanded: _expandedGroups[pkg] ?? false,
      onToggleExpanded: () => setState(
        () => _expandedGroups[pkg] = !(_expandedGroups[pkg] ?? false),
      ),
      packageName: pkg,
      appName: appName,
      iconBytes: _iconCache[pkg],
      highlighted: scrubbed,
      progress: progress == null || _restartingApp != pkg
          ? null
          : (progress.done + progress.failed) / progress.total,
      first: first,
      last: last,
      appColor: appColor,
      subtitle: progress == null
          ? status
          : [
              l10n.cardRestarting(progress.done, progress.total),
              if (progress.failed > 0) l10n.watchFailed(progress.failed),
            ].join(' · '),
      groupState: groupState,
      hasIssue: anyIssue,
      // The dial has the button when this is the only one.
      trailing: !ready ||
              !anyIssue ||
              progress != null ||
              _isInSelectionMode ||
              !lostAccess && _stoppedApps == 1
          ? null
          : FilledButton(
              style: smallDangerButton(Theme.of(context).colorScheme),
              onPressed: lostAccess
                  ? widget.onShowRevoked
                  : () => _whileBusy(
                        () => _restartAll(services.where(_isStopped).toList()),
                      ),
              child: Text(lostAccess ? l10n.accessFix : l10n.watchRestart),
            ),
      dimToggle: widget.shizukuStatus != ShizukuStatus.ready,
      onGroupStateChanged: (state) => _setGroupState(pkg, services, state),
      actions: [
        SheetAction('restart_all', Icons.restart_alt, l10n.restartAll),
        SheetAction('view_history', Icons.history, l10n.history),
        SheetAction('add_services', Icons.checklist, l10n.chooseServices),
        SheetAction('app_settings', Icons.tune_outlined, l10n.appSettings),
        SheetAction(
          'report_issue',
          Icons.bug_report_outlined,
          l10n.reportIssue,
        ),
        SheetAction(
          'remove_app',
          Icons.delete_outline,
          l10n.removeApp,
          danger: true,
        ),
      ],
      onAction: (v) {
        if (v == 'app_settings') _openAppSettings(pkg, appName, services);
        if (v == 'add_services') _chooseServices(pkg);
        if (v == 'restart_all') _restartAll(services);
        if (v == 'view_history') _viewAppHistory(pkg, appName);
        if (v == 'report_issue') _reportAppIssue(pkg, appName, services);
        if (v == 'remove_app') _removeApp(pkg, appName, services);
      },
      onSelect: () => _toggleAppSelection(services),
      isInSelectionMode: _isInSelectionMode,
      isSelected: _isAppSelected(services),
      isPartiallySelected: _isAppPartiallySelected(services),
      isRestoredMissing: isMissingAfterRestore,
      children: [_buildServiceGroup(context, pkg, services, appColor, vivid)],
    );
  }

  /// The user's choice for one side of an app's card, or null for no swipe.
  (IconData, String)? _swipeLook(SwipeChoice choice) {
    final l10n = context.l10n;
    return switch (choice) {
      // Restarting needs Shizuku.
      SwipeChoice.restart => widget.shizukuStatus == ShizukuStatus.ready
          ? (Icons.restart_alt, l10n.restartAll)
          : null,
      SwipeChoice.history => (Icons.history, l10n.history),
      SwipeChoice.settings => (Icons.tune_outlined, l10n.appSettings),
      SwipeChoice.off => (Icons.block_outlined, l10n.swipeOff),
      SwipeChoice.remove => (Icons.delete_outline, l10n.removeApp),
      SwipeChoice.none => null,
    };
  }

  Future<void> _swiped(
    SwipeChoice choice,
    String pkg,
    String appName,
    List<MonitoredService> services,
  ) async {
    switch (choice) {
      case SwipeChoice.restart:
        _restartAll(services);
      case SwipeChoice.history:
        _viewAppHistory(pkg, appName);
      case SwipeChoice.settings:
        _openAppSettings(pkg, appName, services);
      case SwipeChoice.off:
        await _setGroupState(
          pkg,
          services,
          services.any((s) => s.enabled) ? 0 : 2,
        );
      case SwipeChoice.remove:
        await _removeApp(pkg, appName, services);
      case SwipeChoice.none:
    }
  }

  Widget _buildAppGroups(
    List<(String, String, List<MonitoredService>)> groups,
    int arrival,
  ) {
    final look = lookNotifier.value;
    bool open(int i) =>
        i >= 0 && i < groups.length && (_expandedGroups[groups[i].$1] ?? false);
    return GlassStack(
      child: M3EDismissibleCardColumn(
        arrival: arrival,
        itemCount: groups.length,
        itemBuilder: (context, i) {
          final (pkg, appName, services) = groups[i];
          return _buildAppGroupCard(
            context,
            pkg,
            appName,
            services,
            first: i == 0 || open(i) || open(i - 1),
            last: i == groups.length - 1 || open(i) || open(i + 1),
          );
        },
        // An open card has its own swipeable rows.
        canSwipe: (i) =>
            !_isInSelectionMode && !(_expandedGroups[groups[i].$1] ?? false),
        isOpen: open,
        style: swipeStyle(
          context,
          color: Surfaces.of(context).runFill(Theme.of(context).colorScheme),
          right: _swipeLook(look.swipeRight),
          left: _swipeLook(look.swipeLeft),
          // Red is for taking something away.
          leftFill: look.swipeLeft == SwipeChoice.remove
              ? null
              : Theme.of(context).colorScheme.tertiaryContainer,
          leftInk: look.swipeLeft == SwipeChoice.remove
              ? null
              : Theme.of(context).colorScheme.onTertiaryContainer,
        ),
        // Never true: the list reload is what takes a removed card away.
        onDismiss: (i, direction) async {
          final (pkg, appName, services) = groups[i];
          await _swiped(
            direction == DismissDirection.startToEnd
                ? look.swipeRight
                : look.swipeLeft,
            pkg,
            appName,
            services,
          );
          return false;
        },
      ),
    );
  }

  Widget _buildServiceGroup(
    BuildContext context,
    String pkg,
    List<MonitoredService> services,
    Color? appColor,
    Color? vivid,
  ) {
    final row = AppGroupCard.rowColor(Theme.of(context), appColor);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: M3EDismissibleCardColumn(
        itemCount: services.length,
        itemBuilder: (context, i) =>
            _buildServiceRow(context, pkg, services[i], vivid),
        canSwipe: (_) => !_isInSelectionMode,
        style: swipeStyle(
          context,
          color: row,
          outer: 16,
          rows: true,
          right: widget.shizukuStatus == ShizukuStatus.ready
              ? (Icons.restart_alt, context.l10n.restartNow)
              : null,
          left: (Icons.delete_outline, context.l10n.remove),
        ),
        onDismiss: (i, direction) async {
          if (direction == DismissDirection.startToEnd) {
            _restartNow(services[i]);
          } else {
            await _removeService(services[i]);
          }
          return false;
        },
      ),
    );
  }

  Widget _buildServiceRow(
    BuildContext context,
    String pkg,
    MonitoredService s,
    Color? appColor,
  ) {
    // Many services carry their app's name, which would make every row the same.
    final shared = _services
            .where(
              (x) => x.packageName == pkg && x.displayLabel == s.displayLabel,
            )
            .length >
        1;
    return ServiceTile(
      service: s,
      title: shared ? s.serviceClass.split('.').last : s.displayLabel,
      now: _now,
      accentColor: appColor,
      checksOn: _globalIntervalEnabled,
      intervalMinutes: _effectiveInterval(s),
      isRestarting: _restartingServices.contains(s.fullServiceName),
      selected: _isInSelectionMode ? _isServiceSelected(s) : null,
      onSelect: () => _toggleServiceSelection(s),
      onToggle: () => _toggleService(s),
      onAction: (action) {
        switch (action) {
          case 'configure':
            _configureService(s);
          case 'restart':
            _restartNow(s);
          case 'history':
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ServiceAuditScreen(service: s)),
            );
          case 'alerts':
            _toggleServiceNotification(s);
          case 'report':
            _reportServiceIssue(s, _appNameCache[pkg] ?? pkg.split('.').last);
          case 'remove':
            _removeService(s);
        }
      },
    );
  }

  bool _onlyUnstartable(List<MonitoredService> services) => services
      .where((s) => s.enabled)
      .every((s) => s.state == ServiceState.unstartable);

  int get _stoppedApps =>
      {for (final s in _services.where(_isStopped)) s.packageName}.length;

  bool _lostAccess(String pkg) => widget.revokedApps.containsKey(pkg);

  bool _isStopped(MonitoredService s) =>
      s.enabled && s.state == ServiceState.crashed;
}
