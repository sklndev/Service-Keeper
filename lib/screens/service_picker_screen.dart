import 'dart:math' as math;
import '../look.dart';
import '../l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/monitored_service.dart';
import '../services/service_manager.dart';
import '../services/app_info_service.dart';
import '../widgets/app_group_card.dart';
import '../widgets/expressive_loader.dart';
import '../widgets/info_tip.dart';
import '../widgets/run_card.dart';
import '../widgets/section_label.dart';
import '../widgets/surfaces.dart';
import '../widgets/wash_page.dart';

class _Section {
  final String appName;
  final String packageName;
  final List<RunningService> services;
  final bool isMonitoredGroup;

  _Section({
    required this.appName,
    required this.packageName,
    required this.services,
    this.isMonitoredGroup = false,
  });

  int get runningCount => services.where((s) => s.isRunning).length;
}

class ServicePickerScreen extends StatefulWidget {
  final List<MonitoredService> alreadyMonitored;
  final ServiceManager manager;
  final String initialQuery;
  final Future<void> Function(MonitoredService) onServiceAdded;

  const ServicePickerScreen({
    super.key,
    required this.alreadyMonitored,
    required this.manager,
    required this.onServiceAdded,
    this.initialQuery = '',
  });

  @override
  State<ServicePickerScreen> createState() => _ServicePickerScreenState();
}

class _ServicePickerScreenState extends State<ServicePickerScreen> {
  final _appInfo = AppInfoService();

  List<RunningService> _allServices = [];
  List<_Section> _monitoredSections = [];
  List<_Section> _unmonitoredSections = [];
  final _iconCache = <String, Uint8List>{};
  final _iconsAsked = <String>{};
  final _addedThisSession = <String>{};

  bool _loading = true;
  String? _error;
  String _query = '';
  bool _filterRunning = false;
  bool _filterAppOwned = false;

  /// Apps opened or closed by hand, and groups folded away.
  final _toggled = <String>{};
  final _folded = <String>{};
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    _searchController = TextEditingController(text: widget.initialQuery);
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.manager.listAllServices();
      setState(() {
        _allServices = list;
        _buildSections();
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// Called for each row as it scrolls in. All of them at once, with hundreds of
  /// apps, made this screen stutter (#10).
  Future<void> _fetchIcon(String packageName) async {
    if (!_iconsAsked.add(packageName)) return;
    final icon = await _appInfo.getAppIcon(packageName);
    if (mounted && icon != null) {
      setState(() => _iconCache[packageName] = icon);
    }
  }

  void _buildSections() {
    final q = _query.toLowerCase();

    final visible = _allServices.where((s) {
      if (_filterRunning && !s.isRunning) return false;
      if (_filterAppOwned && !s.isAppOwned) return false;
      if (q.isNotEmpty) {
        return s.packageName.toLowerCase().contains(q) ||
            s.serviceClass.toLowerCase().contains(q) ||
            (s.appName?.toLowerCase().contains(q) ?? false);
      }
      return true;
    }).toList();

    final monitored = visible.where(_isMonitored).toList();
    final unmonitored = visible.where((s) => !_isMonitored(s)).toList();

    _Section toSection(
        String pkg, List<RunningService> svcs, bool isMonitored) {
      final sorted = [...svcs]..sort((a, b) {
          final owned = (a.isAppOwned ? 0 : 1) - (b.isAppOwned ? 0 : 1);
          return owned != 0 ? owned : a.serviceClass.compareTo(b.serviceClass);
        });
      return _Section(
        appName: svcs.first.appName ?? pkg,
        packageName: pkg,
        services: sorted,
        isMonitoredGroup: isMonitored,
      );
    }

    String sortName(String pkg, Map<String, List<RunningService>> g) =>
        (g[pkg]!.first.appName ?? pkg).toLowerCase();

    final monGroups = <String, List<RunningService>>{};
    for (final s in monitored)
      monGroups.putIfAbsent(s.packageName, () => []).add(s);
    final monPkgs = monGroups.keys.toList()
      ..sort(
          (a, b) => sortName(a, monGroups).compareTo(sortName(b, monGroups)));

    final unmonGroups = <String, List<RunningService>>{};
    for (final s in unmonitored)
      unmonGroups.putIfAbsent(s.packageName, () => []).add(s);
    final unmonPkgs = unmonGroups.keys.toList()
      ..sort((a, b) =>
          sortName(a, unmonGroups).compareTo(sortName(b, unmonGroups)));

    _monitoredSections =
        monPkgs.map((p) => toSection(p, monGroups[p]!, true)).toList();
    _unmonitoredSections =
        unmonPkgs.map((p) => toSection(p, unmonGroups[p]!, false)).toList();
  }

  bool _isMonitored(RunningService s) {
    final key = '${s.packageName}/${s.serviceClass}';
    if (_addedThisSession.contains(key)) return true;
    return widget.alreadyMonitored.any(
      (m) => m.packageName == s.packageName && m.serviceClass == s.serviceClass,
    );
  }

  Future<void> _pick(RunningService s) async {
    final ms = MonitoredService(
      packageName: s.packageName,
      serviceClass: s.serviceClass,
      displayLabel: _labelFor(s),
      appName: s.appName,
      wasRunning: s.isRunning,
      lastChecked: DateTime.now(),
    );
    await widget.onServiceAdded(ms);
    if (!mounted) return;
    setState(() {
      _addedThisSession.add('${s.packageName}/${s.serviceClass}');
      _buildSections();
    });
  }

  Future<void> _addAllRunning(_Section section) async {
    final toAdd =
        section.services.where((s) => s.isRunning && !_isMonitored(s)).toList();
    for (final s in toAdd) {
      await _pick(s);
      if (!mounted) return;
    }
  }

  String _labelFor(RunningService s) {
    if (s.packageName.contains('life360')) return 'Life360';
    return s.serviceClass.split('.').last;
  }

  Widget _avatar(String packageName) {
    final cs = Theme.of(context).colorScheme;
    _fetchIcon(packageName);
    final bytes = _iconCache[packageName];
    return CircleAvatar(
      radius: 20,
      backgroundImage: bytes == null ? null : MemoryImage(bytes),
      backgroundColor:
          bytes == null ? cs.surfaceContainerHighest : Colors.transparent,
      child: bytes != null
          ? null
          : Text(
              packageName.split('.').last.characters.first.toUpperCase(),
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
    );
  }

  /// Searching or filtering opens every app, to show what matched.
  bool _isOpen(_Section s) =>
      (_query.isNotEmpty || _filterRunning) != _toggled.contains(_keyOf(s));

  String _keyOf(_Section s) => '${s.packageName}${s.isMonitoredGroup}';

  void _filter(VoidCallback change) => setState(() {
        change();
        _toggled.clear();
        _buildSections();
      });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final surfaces = Surfaces.of(context);
    return WashPage(
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.selectService),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.refreshServices,
              onPressed: _loading ? null : _load,
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: l10n.searchAppPackageOrService,
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  // The older styles only draw a line under it.
                  filled: !surfaces.style.isOld,
                  border: surfaces.style.isOld
                      ? null
                      : OutlineInputBorder(
                          borderRadius: BorderRadius.circular(surfaces.button),
                          borderSide: BorderSide.none),
                ),
                onChanged: (v) => _filter(() => _query = v),
              ),
            ),
          ),
        ),
        body: _loading
            ? const Center(child: ExpressiveLoader(size: 48))
            : _error != null
                ? _failed(l10n)
                : _list(l10n),
      ),
    );
  }

  Widget _failed(AppLocalizations l10n) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.error_outline,
              size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(l10n.loadingServicesFailed(_error!),
              textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: Text(l10n.retry)),
        ]),
      );

  Widget _list(AppLocalizations l10n) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 0),
              child: Row(children: [
                Flexible(
                  child: Wrap(spacing: 8, children: [
                    ChoiceChip(
                      label: Text(l10n.runningOnly),
                      selected: _filterRunning,
                      onSelected: (v) => _filter(() => _filterRunning = v),
                    ),
                    ChoiceChip(
                      label: Text(l10n.appServicesOnly),
                      selected: _filterAppOwned,
                      onSelected: (v) => _filter(() => _filterAppOwned = v),
                    ),
                  ]),
                ),
                InfoTip(l10n.appServiceInfo),
              ]),
            ),
          ),
          if (_monitoredSections.isEmpty && _unmonitoredSections.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                  child: Text(_allServices.isEmpty
                      ? l10n.noServicesDetected
                      : l10n.noMatchingServices)),
            ),
          ..._group(l10n.pickerMonitored, _monitoredSections),
          ..._group(l10n.available, _unmonitoredSections),
          SliverToBoxAdapter(
              child:
                  SizedBox(height: MediaQuery.paddingOf(context).bottom + 24)),
        ],
      );

  List<Widget> _group(String label, List<_Section> apps) {
    if (apps.isEmpty) return const [];
    final folded = _folded.contains(label);
    final surfaces = Surfaces.of(context);
    bool open(int i) => i >= 0 && i < apps.length && _isOpen(apps[i]);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SectionLabel(
            label: label,
            count: apps.length,
            folded: folded,
            onTap: () => setState(() {
              if (!_folded.remove(label)) _folded.add(label);
            }),
          ),
        ),
      ),
      if (!folded)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverList.builder(
            itemCount: apps.length,
            itemBuilder: (context, i) => Padding(
              key: ValueKey(_keyOf(apps[i])),
              padding: EdgeInsets.only(
                  top: i == 0
                      ? 0
                      : surfaces.gap +
                          (open(i) || open(i - 1) ? surfaces.openGap : 0)),
              child: RunCard(
                first: i == 0 || open(i) || open(i - 1),
                last: i == apps.length - 1 || open(i) || open(i + 1),
                child: _app(apps[i]),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _app(_Section section) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final open = _isOpen(section);
    final still = MediaQuery.disableAnimationsOf(context);
    final canAdd = !section.isMonitoredGroup && section.runningCount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          child: ListTile(
            leading: _avatar(section.packageName),
            title: Text(section.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: Surfaces.of(context).titleWeight)),
            subtitle: Text([
              l10n.pickerServices(section.services.length),
              if (section.runningCount > 0)
                l10n.runningCount('${section.runningCount}'),
            ].join(' · ')),
            trailing: AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: Duration(milliseconds: still ? 0 : 220),
              child: const Icon(Icons.expand_more, size: 22),
            ),
            onTap: () => setState(() {
              final key = _keyOf(section);
              if (!_toggled.remove(key)) _toggled.add(key);
            }),
          ),
        ),
        AnimatedSize(
          duration: Duration(milliseconds: still ? 0 : 260),
          curve: settleCurve,
          alignment: Alignment.topCenter,
          child: !open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (canAdd)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                          child: FilledButton.icon(
                            onPressed: () => _addAllRunning(section),
                            icon: const Icon(Icons.playlist_add, size: 18),
                            label: Text(l10n
                                .monitorRunningService(section.runningCount)),
                          ),
                        ),
                      Material(
                        color: AppGroupCard.rowColor(theme, null),
                        clipBehavior: Clip.antiAlias,
                        borderRadius: BorderRadius.circular(
                            math.min(16, Surfaces.of(context).outer)),
                        child: Column(children: [
                          for (final (i, s) in section.services.indexed) ...[
                            if (i > 0)
                              Divider(
                                  height: 1,
                                  color: cs.onSurface.withValues(alpha: 0.08)),
                            _service(s),
                          ],
                        ]),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _service(RunningService s) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final monitored = _isMonitored(s);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 14, right: 12),
      minLeadingWidth: 10,
      leading: Icon(Icons.circle,
          size: 9, color: s.isRunning ? cs.primary : cs.outlineVariant),
      title: Text(
        s.displayServiceClass,
        style: TextStyle(
          fontWeight: s.isAppOwned ? FontWeight.w600 : FontWeight.normal,
          fontSize: 13,
        ),
      ),
      subtitle: Text(
        [
          if (s.isRunning) l10n.running,
          if (s.isAppOwned) l10n.appService,
          if (s.isJobService) l10n.onDemand,
          if (!s.isExported) l10n.notExported,
        ].join(' · '),
        style: const TextStyle(fontSize: 12),
      ),
      trailing: Icon(monitored ? Icons.check_circle : Icons.add_circle_outline,
          color: monitored ? cs.primary : cs.onSurfaceVariant),
      onTap: monitored ? null : () => _pick(s),
    );
  }
}
