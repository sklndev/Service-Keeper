import 'package:flutter/material.dart';
import '../app_settings_notifier.dart';
import '../l10n/l10n.dart';
import '../models/audit_event.dart';
import '../models/monitored_service.dart';
import '../models/dial_shape.dart';
import '../models/keeper_gap.dart';
import '../models/watch_summary.dart';
import '../services/app_info_service.dart';
import '../services/database_service.dart';
import '../services/storage_service.dart';
import '../widgets/expressive_loader.dart';
import '../widgets/run_card.dart';
import '../widgets/surfaces.dart';
import '../widgets/watch_dial.dart';
import '../widgets/wash_page.dart';

/// Counts midnights, not periods of 24 hours. UTC keeps clock changes out of it.
@visibleForTesting
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

enum AuditCategory { service, accessibility, notification }

enum AuditFilter { all, restarts, settings, notifications, lifecycle }

class ServiceAuditScreen extends StatefulWidget {
  /// Null shows every app.
  final String? _packageName;
  final String? _serviceClass;
  final String _appLabel;
  final AuditCategory _category;

  ServiceAuditScreen({super.key, required MonitoredService service})
      : _packageName = service.packageName,
        _serviceClass = service.serviceClass,
        _appLabel = service.displayLabel,
        _category = AuditCategory.service;

  const ServiceAuditScreen.forApp({
    super.key,
    required String packageName,
    required String appName,
  })  : _packageName = packageName,
        _serviceClass = null,
        _appLabel = appName,
        _category = AuditCategory.service;

  const ServiceAuditScreen.forAccessibility({
    super.key,
    required String packageName,
    required String serviceClass,
    required String appName,
  })  : _packageName = packageName,
        _serviceClass = serviceClass,
        _appLabel = appName,
        _category = AuditCategory.accessibility;

  const ServiceAuditScreen.forNotification({
    super.key,
    required String packageName,
    required String serviceClass,
    required String appName,
  })  : _packageName = packageName,
        _serviceClass = serviceClass,
        _appLabel = appName,
        _category = AuditCategory.notification;

  const ServiceAuditScreen.all({super.key})
      : _packageName = null,
        _serviceClass = null,
        _appLabel = '',
        _category = AuditCategory.service;

  @override
  State<ServiceAuditScreen> createState() => _ServiceAuditScreenState();
}

class _ServiceAuditScreenState extends State<ServiceAuditScreen> {
  final _db = DatabaseService();
  List<AuditEvent> _events = [];
  bool _loading = true;
  AuditFilter _filter = AuditFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Days before today.
  int _day = 0;
  int? _scrub;
  List<KeeperGap> _gaps = [];
  final _names = <String, String>{};

  /// Filled while coloured cards are on.
  final _colors = <String, Color>{};

  Future<void> _load() async {
    await _db.importPendingEvents();
    final events = await _db.getEvents(
      packageName: widget._packageName,
      serviceClass: widget._serviceClass,
      limit: 2000,
    );
    final gaps = await StorageService().loadKeeperGaps();
    if (colorfulCardsNotifier.value) {
      for (final pkg in events.map((e) => e.packageName).toSet()) {
        final color = await AppInfoService().savedAppColor(pkg);
        if (color != null) _colors[pkg] = color;
      }
    }
    if (widget._packageName == null) {
      for (final pkg in events.map((e) => e.packageName).toSet()) {
        _names[pkg] =
            await AppInfoService().getAppName(pkg) ?? pkg.split('.').last;
      }
    }
    if (!mounted) return;
    setState(() {
      _events = events;
      _gaps = gaps;
      _loading = false;
    });
  }

  /// Today ends now. Other days are whole, from midnight to midnight.
  DateTime get _until {
    final now = DateTime.now();
    return _day == 0
        ? now
        : DateTime(now.year, now.month, now.day - _day, 23, 59, 59);
  }

  String get _title => widget._packageName == null
      ? context.l10n.history
      : switch (widget._category) {
          AuditCategory.service => context.l10n.historyFor(widget._appLabel),
          AuditCategory.accessibility =>
            context.l10n.accessibilityHistory(widget._appLabel),
          AuditCategory.notification =>
            context.l10n.notificationHistory(widget._appLabel),
        };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final until = _until;
    final from = clockStart(until);
    final day = [
      for (final e in _events)
        if (!e.timestamp.isBefore(from) && !e.timestamp.isAfter(until)) e
    ];
    // A finger on the dial narrows the list to that quarter hour.
    final at = _scrub;
    final shown = [
      for (final e in day)
        if (_matchesFilter(e) && (at == null || clockSlot(e.timestamp) == at)) e
    ];

    return WashPage(
      child: Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: _loading
            ? const Center(child: ExpressiveLoader(size: 48))
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _dial(context, day, until)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          _filterChip(AuditFilter.all, l10n.all),
                          _filterChip(AuditFilter.restarts, l10n.restarts),
                          _filterChip(AuditFilter.settings, l10n.settings),
                          _filterChip(
                              AuditFilter.notifications, l10n.notifications),
                          _filterChip(AuditFilter.lifecycle, l10n.lifecycle),
                        ],
                      ),
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _events.isEmpty
                              ? l10n.noEventsRecordedYet
                              : day.isEmpty || at != null
                                  ? l10n.historyQuiet
                                  : l10n.noEventsMatchThisFilter,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                          12, 0, 12, MediaQuery.paddingOf(context).bottom + 24),
                      sliver: SliverList.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, __) =>
                            SizedBox(height: Surfaces.of(context).gap),
                        itemBuilder: (_, i) => RunCard(
                          first: i == 0,
                          last: i == shown.length - 1,
                          child: _buildEventTile(shown[i]),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _dial(BuildContext context, List<AuditEvent> day, DateTime until) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final slots = clockSlots(
        day.where((e) =>
            e.eventType == AuditEventType.restartSuccess ||
            e.eventType == AuditEventType.restartFailed),
        until);
    int count(AuditEventType type) =>
        slots.expand((s) => s).where((e) => e.eventType == type).length;
    final failed = count(AuditEventType.restartFailed);
    final done = count(AuditEventType.restartSuccess);
    final at = _scrub;
    final title = at == null
        ? '$done'
        : '${'${at ~/ 4}'.padLeft(2, '0')}:'
            '${'${at % 4 * 15}'.padLeft(2, '0')}';
    final note = at == null
        ? [
            l10n.historyRestarts(done),
            if (failed > 0) l10n.watchFailed(failed),
          ].join('\n')
        : slots[at].isEmpty
            ? l10n.watchNoRestartHere
            : {
                for (final e in slots[at])
                  _names[e.packageName] ?? e.displayLabel
              }.take(3).join('\n');
    final oldest = _events.isEmpty
        ? 0
        : calendarDaysBetween(_events.last.timestamp, DateTime.now());
    final label = switch (_day) {
      0 => l10n.historyToday,
      1 => l10n.historyYesterday,
      _ => MaterialLocalizations.of(context).formatMediumDate(until),
    };

    const diameter = 248.0;
    return Column(
      children: [
        SizedBox(
          height: diameter + 12,
          child: LayoutBuilder(builder: (context, constraints) {
            final centre = Offset(constraints.maxWidth / 2, diameter / 2 + 4);
            return Stack(
              fit: StackFit.expand,
              children: [
                WatchDial(
                  // A new day draws itself afresh.
                  key: ValueKey(_day),
                  slots: slots,
                  shape: DialShape(
                    now: until,
                    center: centre,
                    radius: diameter / 2 - 30,
                    lineMid: centre,
                    lineWidth: diameter,
                    t: 0,
                  ),
                  appColors: colorfulCardsNotifier.value ? _colors : null,
                  scrub: at,
                  onScrub: (slot) => setState(() => _scrub = slot),
                  semanticLabel: '$label. $note',
                  gaps: [
                    for (final g in _gaps)
                      if (g.within(until) case final part?) part.ages(until)
                  ],
                ),
                Center(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: SizedBox(
                        width: diameter - 92,
                        height: diameter - 100,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(title,
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    letterSpacing: -1,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  )),
                              Text(note,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: l10n.historyEarlier,
              onPressed: _day >= oldest ? null : () => setState(() => _day++),
              icon: const Icon(Icons.chevron_left),
            ),
            SizedBox(
              width: 150,
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall),
            ),
            IconButton(
              tooltip: l10n.historyLater,
              onPressed: _day == 0 ? null : () => setState(() => _day--),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _filterChip(AuditFilter value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  bool _matchesFilter(AuditEvent e) {
    if (_filter == AuditFilter.all) return true;
    return switch (_filter) {
      AuditFilter.all => true,
      AuditFilter.restarts => e.eventType == AuditEventType.detectedStopped ||
          e.eventType == AuditEventType.restartAttempted ||
          e.eventType == AuditEventType.restartSuccess ||
          e.eventType == AuditEventType.restartFailed,
      AuditFilter.settings => e.eventType == AuditEventType.intervalChanged ||
          e.eventType == AuditEventType.configChanged,
      AuditFilter.notifications =>
        e.eventType == AuditEventType.notificationsEnabled ||
            e.eventType == AuditEventType.notificationsDisabled,
      AuditFilter.lifecycle => e.eventType == AuditEventType.added ||
          e.eventType == AuditEventType.removed ||
          e.eventType == AuditEventType.enabled ||
          e.eventType == AuditEventType.disabled,
    };
  }

  String _serviceEventLabel(AuditEventType type) => switch (type) {
        AuditEventType.detectedStopped => context.l10n.detectedStopped,
        AuditEventType.restartAttempted => context.l10n.restartAttempted,
        AuditEventType.restartSuccess => context.l10n.restartedSuccessfully,
        AuditEventType.restartFailed => context.l10n.restartFailed,
        AuditEventType.added => context.l10n.addedToMonitoring,
        AuditEventType.removed => context.l10n.removedFromMonitoring,
        AuditEventType.enabled => context.l10n.monitoringEnabled,
        AuditEventType.disabled => context.l10n.monitoringDisabled,
        AuditEventType.notificationsEnabled =>
          context.l10n.notificationsEnabled,
        AuditEventType.notificationsDisabled =>
          context.l10n.notificationsDisabled,
        AuditEventType.intervalChanged => context.l10n.checkIntervalChanged,
        AuditEventType.configChanged => context.l10n.configChanged,
      };

  String _eventLabel(AuditEventType t) {
    if (widget._category == AuditCategory.service) return _serviceEventLabel(t);
    return switch (t) {
      AuditEventType.detectedStopped => context.l10n.accessRevoked,
      AuditEventType.restartAttempted => context.l10n.reEnableAttempted,
      AuditEventType.restartSuccess => context.l10n.accessReEnabled,
      AuditEventType.restartFailed => context.l10n.reEnableFailed,
      _ => _serviceEventLabel(t),
    };
  }

  Widget _buildEventTile(AuditEvent e) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (icon, color) = _iconAndColor(e.eventType, cs);
    final fallback = e.eventType == AuditEventType.restartSuccess &&
        (e.notes ?? '').toLowerCase().contains('broadcast fallback');
    final small = theme.textTheme.bodySmall
        ?.copyWith(fontSize: 12, color: cs.onSurfaceVariant);
    const quiet = {
      AuditEventType.detectedStopped,
      AuditEventType.added,
      AuditEventType.removed,
      AuditEventType.enabled,
      AuditEventType.disabled,
    };
    final notes = quiet.contains(e.eventType) ? '' : e.notes ?? '';

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(_eventLabel(e.eventType),
          style: theme.textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              [
                if (widget._packageName == null)
                  _names[e.packageName] ?? e.packageName,
                if (widget._serviceClass == null) e.displayLabel,
                _formatTs(e.timestamp),
                if (e.trigger != null)
                  e.trigger == AuditTrigger.automatic ? l10n.auto : l10n.manual,
                if (fallback) l10n.fallback,
              ].join(' · '),
              style: small),
          if (notes.isNotEmpty)
            Text(notes,
                style: small?.copyWith(
                    color: e.eventType == AuditEventType.restartFailed
                        ? cs.error
                        : null)),
        ],
      ),
    );
  }

  (IconData, Color) _iconAndColor(AuditEventType t, ColorScheme cs) =>
      switch (t) {
        AuditEventType.detectedStopped => (
            Icons.stop_circle_outlined,
            cs.tertiary
          ),
        AuditEventType.restartAttempted => (Icons.refresh, cs.onSurfaceVariant),
        AuditEventType.restartSuccess => (Icons.check_circle, cs.primary),
        AuditEventType.restartFailed => (Icons.error, cs.error),
        AuditEventType.added => (Icons.add_circle_outline, cs.primary),
        AuditEventType.removed => (Icons.remove_circle_outline, cs.error),
        AuditEventType.enabled => (Icons.toggle_on_outlined, cs.primary),
        AuditEventType.disabled => (
            Icons.toggle_off_outlined,
            cs.onSurfaceVariant
          ),
        AuditEventType.notificationsEnabled => (
            Icons.notifications_active_outlined,
            cs.primary
          ),
        AuditEventType.notificationsDisabled => (
            Icons.notifications_off_outlined,
            cs.onSurfaceVariant
          ),
        AuditEventType.intervalChanged => (
            Icons.schedule_outlined,
            cs.onSurfaceVariant
          ),
        AuditEventType.configChanged => (
            Icons.tune_outlined,
            cs.onSurfaceVariant
          ),
      };

  String _formatTs(DateTime dt) {
    final days = calendarDaysBetween(dt, DateTime.now());
    final time =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    if (days == 0) return context.l10n.today((time).toString());
    if (days == 1) return context.l10n.yesterday((time).toString());
    return '${dt.day}/${dt.month}/${dt.year} $time';
  }
}
