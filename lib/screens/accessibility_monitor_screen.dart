import '../l10n/l10n.dart';
import '../widgets/access_list.dart';
import '../widgets/action_sheet.dart';
import '../widgets/notice_card.dart';
import '../widgets/report_issue.dart';
import '../widgets/service_row.dart';
import '../watch_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:service_keeper/widgets/undo_snack_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_settings_notifier.dart';
import '../services/app_info_service.dart';
import '../services/diagnostics_service.dart';
import '../services/storage_service.dart';
import '../services/system_service.dart';
import 'service_audit_screen.dart';

class AccessibilityMonitorScreen extends StatefulWidget {
  final void Function(VoidCallback refresh) onRegisterRefresh;

  /// The app menu, shown beside refresh.
  final Widget overflow;
  final List<Widget> notices;
  final void Function(String? label, VoidCallback? action)? onUndoChange;

  const AccessibilityMonitorScreen({
    super.key,
    required this.onRegisterRefresh,
    this.overflow = const SizedBox.shrink(),
    this.notices = const [],
    this.onUndoChange,
  });

  @override
  State<AccessibilityMonitorScreen> createState() =>
      _AccessibilityMonitorScreenState();
}

class _AccessibilityMonitorScreenState extends State<AccessibilityMonitorScreen>
    with WidgetsBindingObserver {
  final _appInfo = AppInfoService();
  final _storage = StorageService();
  final _system = SystemService();

  List<
      ({
        String packageName,
        String serviceClass,
        String appName,
        bool exported,
        String permission
      })> _a11yServices = [];
  Set<String> _enabledKeys = {};
  Set<String> _monitoredKeys = {};
  Set<String> _notifOffKeys = {};
  Map<String, Uint8List?> _iconCache = {};
  Map<String, Color> _colorCache = {};
  bool _loading = true;
  bool _permInfoDismissed = false;
  bool _revokeBannerDismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    colorfulCardsNotifier.addListener(_onColorfulCardsChanged);
    widget.onRegisterRefresh(_load);
    _load();
  }

  @override
  void dispose() {
    colorfulCardsNotifier.removeListener(_onColorfulCardsChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onColorfulCardsChanged() {
    if (!mounted) return;
    setState(() {});
    _generateColors();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshEnabledState();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();

    final all = await _appInfo.getInstalledServices();
    final a11y = all
        .where((s) =>
            s.permission == 'android.permission.BIND_ACCESSIBILITY_SERVICE')
        .toList();

    final enabled = await _system.getEnabledAccessibilityServices();
    var monKeys = await _storage.loadA11yMonitoredKeys();
    final notifOff = await _storage.loadA11yNotifOffKeys();

    final newKeys = enabled
        .where((k) =>
            !monKeys.contains(k) &&
            a11y.any((s) => '${s.packageName}/${s.serviceClass}' == k))
        .toSet();
    if (newKeys.isNotEmpty) {
      monKeys = {...monKeys, ...newKeys};
      for (final k in newKeys) {
        final slash = k.indexOf('/');
        if (slash >= 0) {
          await _storage.addA11yMonitored(
              k.substring(0, slash), k.substring(slash + 1));
        }
      }
    }

    final validKeys =
        a11y.map((s) => '${s.packageName}/${s.serviceClass}').toSet();
    final staleKeys = monKeys.where((k) => !validKeys.contains(k)).toSet();
    if (staleKeys.isNotEmpty) {
      monKeys = monKeys.difference(staleKeys);
      for (final k in staleKeys) {
        final slash = k.indexOf('/');
        if (slash >= 0) {
          await _storage.removeA11yMonitored(
              k.substring(0, slash), k.substring(slash + 1));
        }
      }
    }

    if (mounted) {
      setState(() {
        _a11yServices = a11y;
        _enabledKeys = enabled;
        _monitoredKeys = monKeys;
        _notifOffKeys = notifOff;
        _permInfoDismissed = prefs.getBool('a11y_perm_info_dismissed') ?? false;
        _revokeBannerDismissed =
            prefs.getBool('a11y_revoke_banner_dismissed') ?? false;
        _loading = false;
      });
    }
    await _fetchIcons(a11y.map((s) => s.packageName).toSet());
  }

  Future<void> _refreshEnabledState() async {
    final prev = Set<String>.from(_enabledKeys);
    final enabled = await _system.getEnabledAccessibilityServices();
    if (!mounted) return;
    final newlyEnabled = enabled
        .difference(prev)
        .where((k) =>
            _a11yServices.any((s) => '${s.packageName}/${s.serviceClass}' == k))
        .toSet();
    final revoked =
        prev.difference(enabled).where(_monitoredKeys.contains).toSet();
    setState(() {
      _enabledKeys = enabled;
      if (newlyEnabled.isNotEmpty)
        _monitoredKeys = {..._monitoredKeys, ...newlyEnabled};
      if (revoked.isNotEmpty)
        _monitoredKeys = Set.from(_monitoredKeys)..removeAll(revoked);
    });
    for (final k in newlyEnabled) {
      final slash = k.indexOf('/');
      if (slash >= 0)
        await _storage.addA11yMonitored(
            k.substring(0, slash), k.substring(slash + 1));
    }
    for (final k in revoked) {
      final slash = k.indexOf('/');
      if (slash >= 0)
        await _storage.removeA11yMonitored(
            k.substring(0, slash), k.substring(slash + 1));
    }
  }

  Future<void> _fetchIcons(Set<String> packages) async {
    for (final pkg in packages) {
      final bytes = await _appInfo.getAppIcon(pkg);
      if (bytes != null && mounted) setState(() => _iconCache[pkg] = bytes);
    }
    _generateColors();
  }

  void _generateColors() {
    if (!colorfulCardsNotifier.value) return;
    _appInfo.loadAppColors(_iconCache, _colorCache, (pkg, color) {
      if (mounted) setState(() => _colorCache[pkg] = color);
    });
  }

  Future<void> _toggle(
      String packageName, String serviceClass, String appName) async {
    final key = '$packageName/$serviceClass';
    final nowMonitored = !_monitoredKeys.contains(key);
    setState(() {
      if (nowMonitored)
        _monitoredKeys.add(key);
      else
        _monitoredKeys.remove(key);
    });
    if (nowMonitored) {
      await _storage.addA11yMonitored(packageName, serviceClass);
    } else {
      await _storage.removeA11yMonitored(packageName, serviceClass);
    }
    if (mounted) {
      showWatchToast(context,
          name: appName,
          kind: WatchKind.accessibility,
          mode: !nowMonitored ? 0 : (_notifOffKeys.contains(key) ? 1 : 2));
    }
  }

  Future<void> _setGroupState(String packageName,
      List<({String serviceClass, String appName})> services, int state) async {
    final prevMonitored = Set<String>.from(_monitoredKeys);
    final prevNotifOff = Set<String>.from(_notifOffKeys);

    if (state == 0) {
      setState(() {
        for (final s in services) {
          final key = '$packageName/${s.serviceClass}';
          _monitoredKeys.remove(key);
          _notifOffKeys.add(key);
        }
      });
      for (final s in services) {
        await _storage.removeA11yMonitored(packageName, s.serviceClass);
        await _storage.setA11yNotifOff(packageName, s.serviceClass);
      }
    } else {
      final applicable = services
          .where((s) => _enabledKeys.contains('$packageName/${s.serviceClass}'))
          .toList();
      final alreadyMonitored = services
          .where(
              (s) => _monitoredKeys.contains('$packageName/${s.serviceClass}'))
          .toList();
      if (applicable.isEmpty && alreadyMonitored.isEmpty) {
        await _showPermissionRequiredDialog(
            packageName, services.first.serviceClass, services.first.appName);
        if (mounted) setState(() {});
        return;
      }
      setState(() {
        for (final s in applicable) {
          _monitoredKeys.add('$packageName/${s.serviceClass}');
        }
        for (final s in services) {
          final key = '$packageName/${s.serviceClass}';
          if (state == 1) {
            _notifOffKeys.add(key);
          } else {
            _notifOffKeys.remove(key);
          }
        }
      });
      for (final s in applicable) {
        await _storage.addA11yMonitored(packageName, s.serviceClass);
      }
      for (final s in services) {
        if (state == 1) {
          await _storage.setA11yNotifOff(packageName, s.serviceClass);
        } else {
          await _storage.clearA11yNotifOff(packageName, s.serviceClass);
        }
      }
    }
    if (!mounted) return;
    final appName = services.first.appName;
    final message = watchToast(context.l10n,
        name: appName, kind: WatchKind.accessibility, mode: state);

    Future<void> undoFn() async {
      setState(() {
        _monitoredKeys = prevMonitored;
        _notifOffKeys = prevNotifOff;
      });
      for (final s in services) {
        final key = '$packageName/${s.serviceClass}';
        if (prevMonitored.contains(key)) {
          await _storage.addA11yMonitored(packageName, s.serviceClass);
        } else {
          await _storage.removeA11yMonitored(packageName, s.serviceClass);
        }
        if (prevNotifOff.contains(key)) {
          await _storage.setA11yNotifOff(packageName, s.serviceClass);
        } else {
          await _storage.clearA11yNotifOff(packageName, s.serviceClass);
        }
      }
      widget.onUndoChange?.call(null, null);
    }

    widget.onUndoChange?.call(message, undoFn);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(buildUndoSnackBar(
          context: context, message: message, onUndo: undoFn));
  }

  Future<void> _showPermissionRequiredDialog(
      String packageName, String serviceClass, String appName) async {
    if (!mounted) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.permissionRequired),
        content: Text(
          context.l10n.accessibilityPermissionRequired((appName).toString()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.l10n.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.l10n.openSettings)),
        ],
      ),
    );
    if (result == true && mounted) {
      await _system.openAccessibilitySettings(
          packageName: packageName, serviceClass: serviceClass);
    }
  }

  Future<void> _reportServiceIssue(
    String packageName,
    String appName,
    String serviceClass,
  ) {
    final key = '$packageName/$serviceClass';
    return reportIssue(
      context,
      loading: context.l10n.gatheringDiagnostics,
      title: 'Accessibility service issue: ${serviceClass.split('.').last} ($packageName)',
      body: (diag) => diag.buildExternalServiceReport(
        reportType: 'Accessibility Service',
        packageName: packageName,
        appName: appName,
        serviceClass: serviceClass,
        isMonitored: _monitoredKeys.contains(key),
        isEnabled: _enabledKeys.contains(key),
        notificationsEnabled: !_notifOffKeys.contains(key),
      ),
    );
  }

  Future<void> _reportAppIssue(
    String packageName,
    String appName,
    List<({String serviceClass, String appName})> services,
  ) =>
      reportIssue(
        context,
        loading: context.l10n.gatheringDiagnostics,
        title: 'Accessibility services issue: $appName ($packageName)',
        body: (diag) => diag.buildExternalAppReport(
          reportType: 'Accessibility Services',
          packageName: packageName,
          appName: appName,
          services: [
            for (final svc in services)
              DiagnosticsReportService(
                displayLabel: svc.serviceClass.split('.').last,
                serviceClass: svc.serviceClass,
                isMonitored:
                    _monitoredKeys.contains('$packageName/${svc.serviceClass}'),
                isEnabled:
                    _enabledKeys.contains('$packageName/${svc.serviceClass}'),
                notificationsEnabled:
                    !_notifOffKeys.contains('$packageName/${svc.serviceClass}'),
              ),
          ],
        ),
      );

  Map<String, List<({String serviceClass, String appName})>> _grouped() {
    final groups = <String, List<({String serviceClass, String appName})>>{};
    for (final s in _a11yServices) {
      groups.putIfAbsent(s.packageName, () => []).add((
        serviceClass: s.serviceClass,
        appName: s.appName,
      ));
    }
    return groups;
  }

  Future<void> _dismissTip(String pref, VoidCallback mark) async {
    setState(mark);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(pref, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = _grouped();
    final pkgs = groups.keys.toList()
      ..sort((a, b) {
        final an = groups[a]!.first.appName.toLowerCase();
        final bn = groups[b]!.first.appName.toLowerCase();
        return an.compareTo(bn);
      });

    AccessApp app(String pkg) {
      final services = groups[pkg]!;
      final color = colorfulCardsNotifier.value ? _colorCache[pkg] : null;
      final keys = [for (final s in services) '$pkg/${s.serviceClass}'];
      final watched = keys.where(_monitoredKeys.contains);
      return AccessApp(
        packageName: pkg,
        appName: services.first.appName,
        icon: _iconCache[pkg],
        color: color,
        services: services.length,
        watched: watched.length,
        granted: watched.where(_enabledKeys.contains).length,
        anyGranted: keys.any(_enabledKeys.contains),
        silent: watched.isNotEmpty && watched.every(_notifOffKeys.contains),
        rows: [
          for (final svc in services)
            _buildServiceTile(context, pkg, svc, color),
        ],
      );
    }

    return AccessList(
      apps: [for (final pkg in pkgs) app(pkg)],
      loading: _loading,
      emptyIcon: Icons.accessibility_new,
      emptyText: l10n.noThirdPartyAccessibilityServicesFound,
      overflow: widget.overflow,
      notices: [
        ...widget.notices,
        if (!_permInfoDismissed)
          NoticeCard(
            icon: Icons.lock_open,
            text: l10n.accessibilityPermissionInfo,
            onDismiss: () => _dismissTip(
                'a11y_perm_info_dismissed', () => _permInfoDismissed = true),
          )
        else if (!_revokeBannerDismissed)
          NoticeCard(
            icon: Icons.info_outline,
            text: l10n.accessibilityPermissionRevocationInfo,
            onDismiss: () => _dismissTip('a11y_revoke_banner_dismissed',
                () => _revokeBannerDismissed = true),
          ),
      ],
      onRefresh: _load,
      onOpenSettings: () => _system.openAccessibilitySettings(),
      onMode: (pkg, mode) => _setGroupState(pkg, groups[pkg]!, mode),
      onManage: (pkg) => _system.openAccessibilitySettings(packageName: pkg),
      actions: [
        SheetAction(
            'manage_permission', Icons.security_outlined, l10n.swipeManage),
        SheetAction('history', Icons.history, l10n.history),
        SheetAction(
            'report_issue', Icons.bug_report_outlined, l10n.reportIssue),
      ],
      onAction: (pkg, v) {
        final services = groups[pkg]!;
        if (v == 'history') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServiceAuditScreen.forApp(
                packageName: pkg,
                appName: services.first.appName,
              ),
            ),
          );
        } else if (v == 'manage_permission') {
          _system.openAccessibilitySettings(packageName: pkg);
        } else if (v == 'report_issue') {
          _reportAppIssue(pkg, services.first.appName, services);
        }
      },
    );
  }

  Widget _buildServiceTile(
    BuildContext context,
    String pkg,
    ({String serviceClass, String appName}) svc,
    Color? appColor,
  ) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final key = '$pkg/${svc.serviceClass}';
    final enabled = _enabledKeys.contains(key);
    final monitored = _monitoredKeys.contains(key);

    Future<void> open() async {
      final theme = Theme.of(context);
      final choice = await showActionSheet(
        context,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(svc.serviceClass.split('.').last,
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(svc.serviceClass,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant)),
          ],
        ),
        actions: [
          SheetAction('manage', Icons.security_outlined, l10n.managePermission),
          SheetAction('history', Icons.history, l10n.history),
          SheetAction('report', Icons.bug_report_outlined, l10n.reportIssue),
        ],
      );
      if (!mounted) return;
      switch (choice) {
        case 'manage':
          _system.openAccessibilitySettings(
              packageName: pkg, serviceClass: svc.serviceClass);
        case 'history':
          Navigator.push(
            this.context,
            MaterialPageRoute(
              builder: (_) => ServiceAuditScreen.forAccessibility(
                packageName: pkg,
                serviceClass: svc.serviceClass,
                appName: svc.appName,
              ),
            ),
          );
        case 'report':
          _reportServiceIssue(pkg, svc.appName, svc.serviceClass);
      }
    }

    return ServiceRow(
      title: svc.serviceClass.split('.').last,
      status: enabled
          ? l10n.accessOn
          : (monitored ? l10n.accessRevoked : l10n.accessOff),
      color: enabled ? cs.primary : (monitored ? cs.error : cs.outline),
      on: monitored,
      accent: appColor,
      onTap: open,
      onToggle: () => enabled
          ? _toggle(pkg, svc.serviceClass, svc.appName)
          : _showPermissionRequiredDialog(pkg, svc.serviceClass, svc.appName),
    );
  }
}
