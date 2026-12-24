import '../l10n/l10n.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:service_keeper/widgets/page_banner.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/backup_service.dart';
import '../services/database_service.dart';
import '../services/old_app_migration_service.dart';
import '../services/restore_service.dart';
import '../services/shizuku_service.dart';
import '../services/storage_service.dart';
import '../services/system_service.dart';
import 'about_screen.dart';
import 'accessibility_monitor_screen.dart';
import 'home_screen.dart';
import 'migration_screen.dart';
import 'notification_monitor_screen.dart';
import 'settings_screen.dart';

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
  final _db = DatabaseService();

  ShizukuStatus _shizukuStatus = ShizukuStatus.notInstalled;
  DateTime? _shizukuReadySince;
  Timer? _durationTimer;
  bool _batteryExempt = true;
  bool _notificationPermissionGranted = true;
  bool? _appRestartTipDismissed;
  bool? _monitoringExplainerDismissed;
  bool? _toggleExplainerDismissed;

  final _refreshCallbacks = <int, VoidCallback>{};
  VoidCallback? _runMonitorNow;
  VoidCallback? _checkStatuses;
  VoidCallback? _addService;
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
    _init();
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    _undoTimer?.cancel();
    _pageController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkShizuku().then((_) => _maybeShowForceStop());
      _checkBatteryOptimization();
      _checkNotificationPermission();
      _maybeShowMigration();
    }
  }

  Future<void> _init() async {
    await _reloadBannerStates();
    await _checkShizuku();
    await _checkBatteryOptimization();
    await _checkNotificationPermission();
    await _loadIntervalSetting();
    await _maybeShowMigration();
    await _maybeShowForceStop();
  }

  bool _forceStopChecked = false;

  /// Names the app that stopped this one, once per stop. Checked once per start,
  /// because a force stop always ends the process.
  Future<void> _maybeShowForceStop() async {
    if (_forceStopChecked ||
        _migrationOpen ||
        _shizukuStatus != ShizukuStatus.ready) return;
    _forceStopChecked = true;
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
    final open = await showDialog<bool>(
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

  Future<void> _loadIntervalSetting() async {
    // HomeScreen reads this itself; called here only to trigger HomeScreen refresh after settings change
  }

  Future<void> _reloadBannerStates() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted)
      setState(() {
        _appRestartTipDismissed =
            prefs.getBool('app_restart_tip_dismissed') ?? false;
        _monitoringExplainerDismissed =
            prefs.getBool('monitoring_explainer_dismissed') ?? false;
        _toggleExplainerDismissed =
            prefs.getBool('toggle_explainer_dismissed') ?? false;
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

  Future<void> _requestShizukuPermission() async {
    await _shizuku.requestPermission();
    await _checkShizuku();
  }

  String _formatActiveDuration() {
    final since = _shizukuReadySince;
    if (since == null) return '';
    final d = DateTime.now().difference(since);
    if (d.inDays > 0)
      return context.l10n.durationDaysHoursMinutes(
          (d.inDays).toString(),
          (d.inHours.remainder(24)).toString(),
          (d.inMinutes.remainder(60)).toString());
    if (d.inHours > 0)
      return context.l10n.durationHoursMinutes(
          (d.inHours).toString(), (d.inMinutes.remainder(60)).toString());
    if (d.inMinutes > 0)
      return context.l10n.durationMinutes((d.inMinutes).toString());
    return context.l10n.justNow;
  }

  Widget _buildShizukuBanner() {
    final color =
        _shizukuStatus == ShizukuStatus.ready ? Colors.green : Colors.orange;
    final isReady = _shizukuStatus == ShizukuStatus.ready;
    final duration = isReady ? _formatActiveDuration() : '';
    final label = switch (_shizukuStatus) {
      ShizukuStatus.ready => context.l10n.shizukuActive(
          (duration.isNotEmpty ? ' · $duration' : '').toString()),
      ShizukuStatus.permissionDenied => context.l10n.shizukuPermissionDenied,
      ShizukuStatus.notRunning => context.l10n.shizukuNotRunning,
      ShizukuStatus.notInstalled => context.l10n.shizukuNotInstalled,
    };
    final icon = isReady ? Icons.check_circle : Icons.warning_amber;
    return GestureDetector(
      onTap: !isReady ? _showShizukuWarning : null,
      child: Container(
        color: color.withValues(alpha: 0.12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w600, fontSize: 13)),
          if (!isReady) ...[
            const Spacer(),
            Text(context.l10n.tapToFix,
                style: TextStyle(color: color, fontSize: 12)),
          ],
        ]),
      ),
    );
  }

  Widget _buildBatteryBanner() {
    if (_batteryExempt) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () async => _system.requestBatteryOptimizationExemption(),
      child: Container(
        color: Colors.deepOrange.withValues(alpha: 0.12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Icon(Icons.battery_alert, color: Colors.deepOrange, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.batteryOptimizationActiveChecksMayBeDelayed,
              style: TextStyle(
                  color: Colors.deepOrange,
                  fontWeight: FontWeight.w600,
                  fontSize: 13),
            ),
          ),
          Text(context.l10n.tapToFix,
              style: TextStyle(color: Colors.deepOrange, fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _buildMonitoringExplainerBanner() {
    if (_monitoringExplainerDismissed != false) return const SizedBox.shrink();
    return PageBanner(
      pref: 'monitoring_explainer_dismissed',
      dismissed: false,
      text: context.l10n.liveMonitoringInfo,
      onDismiss: () {
        if (mounted) setState(() => _monitoringExplainerDismissed = true);
      },
      icon: Icons.info,
      color:
          Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4),
      textColor: Theme.of(context).colorScheme.onPrimaryContainer,
      iconColor: Theme.of(context).colorScheme.onPrimaryContainer,
      pageIndex: 0,
      pageController: _pageController,
    );
  }

  Widget _buildAppRestartTipBanner() {
    if (_appRestartTipDismissed != false) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return PageBanner(
      pref: 'app_restart_tip_dismissed',
      dismissed: false,
      text: context.l10n.restartFallbackTip,
      onDismiss: () {
        if (mounted) setState(() => _appRestartTipDismissed = true);
      },
      icon: Icons.open_in_browser_outlined,
      color: cs.tertiaryContainer.withValues(alpha: 0.45),
      textColor: cs.onTertiaryContainer,
      iconColor: cs.onTertiaryContainer,
      pageIndex: 0,
      pageController: _pageController,
    );
  }

  Widget _buildToggleExplainerBanner() {
    if (_toggleExplainerDismissed != false) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    Widget stateItem({
      required IconData icon,
      required Color indicatorColor,
      required Color iconColor,
      required String label,
      required String description,
    }) {
      return Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: indicatorColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 14, color: iconColor),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: tt.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700, color: cs.onSurface)),
                  Text(description,
                      style: tt.labelSmall
                          ?.copyWith(fontSize: 10, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      color: cs.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune, size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(context.l10n.howTheToggleWorks,
                  style: tt.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
              const Spacer(),
              GestureDetector(
                onTap: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('toggle_explainer_dismissed', true);
                  if (mounted) setState(() => _toggleExplainerDismissed = true);
                },
                child: Icon(Icons.close, size: 16, color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stateItem(
                icon: Icons.block_outlined,
                indicatorColor: cs.outlineVariant,
                iconColor: cs.onSurfaceVariant,
                label: context.l10n.off,
                description: context.l10n.notMonitored,
              ),
              stateItem(
                icon: Icons.visibility,
                indicatorColor: cs.secondaryContainer,
                iconColor: cs.onSecondaryContainer,
                label: context.l10n.monitor,
                description: context.l10n.silentNoAlerts,
              ),
              stateItem(
                icon: Icons.notifications_active,
                indicatorColor: cs.primaryContainer,
                iconColor: cs.onPrimaryContainer,
                label: context.l10n.monitorNotify,
                description: context.l10n.watchedAlerted,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationPermissionBanner() {
    if (_notificationPermissionGranted) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () async {
        await _system.requestNotificationPermission();
        await _checkNotificationPermission();
      },
      child: Container(
        color: Colors.amber.withValues(alpha: 0.15),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Icon(Icons.notifications_off, color: Colors.amber, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.notificationPermissionWarning,
              style: TextStyle(
                  color: Colors.amber,
                  fontWeight: FontWeight.w600,
                  fontSize: 13),
            ),
          ),
          Text(context.l10n.tapToFix,
              style: TextStyle(color: Colors.amber, fontSize: 12)),
        ]),
      ),
    );
  }

  void _showShizukuWarning() {
    showDialog(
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

  Future<void> _backup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final services = await _storage.loadServices();
      final a11yKeys = await _storage.loadA11yMonitoredKeys();
      final notifKeys = await _storage.loadNotifMonitoredKeys();
      final a11yNotifOff = await _storage.loadA11yNotifOffKeys();
      final notifListenerNotifOff =
          await _storage.loadNotifListenerNotifOffKeys();
      final events = await _db.getAllEvents();
      final now = DateTime.now();

      final settings = AppBackupSettings(
        useAppColors: prefs.getBool('use_app_colors') ?? false,
        globalIntervalEnabled: prefs.getBool('global_interval_enabled') ?? true,
        defaultCheckInterval: prefs.getInt('default_check_interval') ?? 15,
        useMaterialYou: prefs.getBool('use_material_you') ?? false,
      );

      final data = BackupData(
        version: BackupService.currentVersion,
        exportedAt: now,
        services: services,
        a11yMonitoredKeys: a11yKeys,
        notifMonitoredKeys: notifKeys,
        a11yNotifOffKeys: a11yNotifOff,
        notifListenerNotifOffKeys: notifListenerNotifOff,
        settings: settings,
        auditLog: events.map((e) => e.toMap()).toList(),
      );

      final ts =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
          '_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/service_keeper_backup_$ts.json');
      await file.writeAsString(BackupService.encode(data));
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json')],
        subject: context.l10n.serviceKeeperBackup,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.l10n.backupFailed((e).toString())),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _restore() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final bytes = result.files.single.bytes;
      final path = result.files.single.path;
      final String content;
      if (bytes != null) {
        content = utf8.decode(bytes);
      } else if (path != null) {
        content = await File(path).readAsString();
      } else {
        return;
      }

      final prepared = await RestoreService.prepare(content);
      final missingPackages = prepared.missingPackages;
      final adjustedServices = prepared.services;
      final adjustedA11yKeys = prepared.a11yKeys;
      final adjustedNotifKeys = prepared.notifKeys;

      if (!mounted) return;
      final currentServices = await _storage.loadServices();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.l10n.restoreBackup),
          content: Text(
            context.l10n.restoreConfirmation(
                currentServices.length,
                (adjustedServices.length).toString(),
                (adjustedA11yKeys.length).toString(),
                (adjustedNotifKeys.length).toString(),
                (prepared.events.length).toString(),
                missingPackages.isNotEmpty
                    ? context.l10n.restoreMissingWarning(missingPackages.length)
                    : ''),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.l10n.cancel)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.l10n.restore)),
          ],
        ),
      );
      if (ok != true) return;

      await RestoreService.apply(prepared, _storage, _db);
      _loadIntervalSetting();

      _refreshCallbacks[0]?.call();
      _refreshCallbacks[1]?.call();
      _refreshCallbacks[2]?.call();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.restoredServicesAndHistoryEvents(
                  (adjustedServices.length).toString(),
                  missingPackages.isNotEmpty
                      ? context.l10n.restoreMissingCount(missingPackages.length)
                      : '',
                  (prepared.events.length).toString()),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.l10n.restoreFailed((e).toString())),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  void _onNavTap(int i) {
    setState(() => _currentIndex = i);
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: _selectionState != null
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: context.l10n.clearSelection,
                onPressed: () => _selectionState?.onClearSelection(),
              )
            : null,
        title: _selectionState != null
            ? Text(context.l10n.selected((_selectionState!.count).toString()))
            : Text(context.l10n.appName),
        actions: _selectionState != null
            ? [
                IconButton(
                  icon: const Icon(Icons.play_circle_outline),
                  tooltip: context.l10n.restartSelected,
                  onPressed: () => _selectionState?.onRestartSelected(),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    switch (v) {
                      case 'enable':
                        _selectionState?.onEnableSelected();
                        break;
                      case 'disable':
                        _selectionState?.onDisableSelected();
                        break;
                      case 'configure':
                        _selectionState?.onConfigureSelected();
                        break;
                      case 'select_all':
                        _selectionState?.onSelectAll();
                        break;
                      case 'invert':
                        _selectionState?.onInvertSelection();
                        break;
                      case 'remove':
                        _selectionState?.onRemoveSelected();
                        break;
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: 'enable',
                        child: Text(context.l10n.enableMonitoring)),
                    PopupMenuItem(
                        value: 'disable',
                        child: Text(context.l10n.disableMonitoring)),
                    PopupMenuItem(
                        value: 'configure',
                        child: Text(context.l10n.configure)),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                        value: 'select_all',
                        child: Text(context.l10n.selectAll)),
                    PopupMenuItem(
                        value: 'invert',
                        child: Text(context.l10n.invertSelection)),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(context.l10n.remove,
                          style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              ]
            : [
                if (_currentIndex == 0 &&
                    _shizukuStatus == ShizukuStatus.ready) ...[
                  IconButton(
                    icon: const Icon(Icons.play_circle_outline),
                    tooltip: context.l10n.runMonitorNow,
                    onPressed: () => _runMonitorNow?.call(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: context.l10n.checkStatusesNow,
                    onPressed: () => _checkStatuses?.call(),
                  ),
                ] else if (_currentIndex != 0)
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: context.l10n.refresh,
                    onPressed: () => _refreshCallbacks[_currentIndex]?.call(),
                  ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'undo') _undoAction?.call();
                    if (v == 'settings') {
                      Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SettingsScreen()),
                      ).then((bannersReset) async {
                        _loadIntervalSetting();
                        _refreshCallbacks[0]?.call();
                        if (bannersReset == true) {
                          await _reloadBannerStates();
                          _refreshCallbacks[1]?.call();
                          _refreshCallbacks[2]?.call();
                        }
                      });
                    }
                    if (v == 'backup') _backup();
                    if (v == 'restore') _restore();
                    if (v == 'about') {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AboutScreen()));
                    }
                  },
                  itemBuilder: (_) => [
                    if (_undoAction != null) ...[
                      PopupMenuItem(
                        value: 'undo',
                        child: Row(children: [
                          const Icon(Icons.undo, size: 18),
                          const SizedBox(width: 8),
                          Text(context.l10n.undoAction(
                              _undoLabel ?? context.l10n.lastAction)),
                        ]),
                      ),
                      const PopupMenuDivider(),
                    ],
                    PopupMenuItem(
                        value: 'settings', child: Text(context.l10n.settings)),
                    PopupMenuItem(
                        value: 'backup', child: Text(context.l10n.backup)),
                    PopupMenuItem(
                        value: 'restore', child: Text(context.l10n.restore)),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                        value: 'about', child: Text(context.l10n.about)),
                  ],
                ),
              ],
      ),
      body: Column(
        children: [
          _buildShizukuBanner(),
          _buildBatteryBanner(),
          _buildNotificationPermissionBanner(),
          _buildToggleExplainerBanner(),
          _buildMonitoringExplainerBanner(),
          _buildAppRestartTipBanner(),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _currentIndex = i),
              children: [
                _KeepAlive(
                  child: HomeScreen(
                    shizukuStatus: _shizukuStatus,
                    onRequestShizukuPermission: _requestShizukuPermission,
                    onRegister: ({
                      required VoidCallback refresh,
                      required VoidCallback runMonitorNow,
                      required VoidCallback checkStatuses,
                      required VoidCallback addService,
                    }) {
                      _refreshCallbacks[0] = refresh;
                      _runMonitorNow = runMonitorNow;
                      _checkStatuses = checkStatuses;
                      _addService = addService;
                    },
                    onSelectionChange: (state) =>
                        setState(() => _selectionState = state),
                    onUndoChange: _registerUndo,
                  ),
                ),
                _KeepAlive(
                  child: AccessibilityMonitorScreen(
                    onRegisterRefresh: (cb) => _refreshCallbacks[1] = cb,
                    pageController: _pageController,
                    onUndoChange: _registerUndo,
                  ),
                ),
                _KeepAlive(
                  child: NotificationMonitorScreen(
                    onRegisterRefresh: (cb) => _refreshCallbacks[2] = cb,
                    pageController: _pageController,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _currentIndex == 0 && _selectionState == null
          ? FloatingActionButton.extended(
              onPressed: _shizukuStatus == ShizukuStatus.ready
                  ? () => _addService?.call()
                  : _showShizukuWarning,
              icon: const Icon(Icons.add),
              label: Text(context.l10n.addService),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onNavTap,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps),
            label: context.l10n.services,
          ),
          NavigationDestination(
            icon: Icon(Icons.accessibility_outlined),
            selectedIcon: Icon(Icons.accessibility),
            label: context.l10n.accessibility,
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: context.l10n.notifications,
          ),
        ],
      ),
    );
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
