import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../app_settings_notifier.dart';
import '../look.dart';
import '../theme.dart';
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
import '../widgets/panes.dart';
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

const _restartKinds = {
  AuditEventType.detectedStopped,
  AuditEventType.restartAttempted,
  AuditEventType.restartSuccess,
  AuditEventType.restartFailed,
};

/// Puts together what belongs to one story: an app's services stopping, being
/// tried and coming back within minutes, or the same change made to several.
/// [events] and the groups are newest first.
@visibleForTesting
List<List<AuditEvent>> eventStories(List<AuditEvent> events) {
  final stories = <List<AuditEvent>>[];
  for (final e in events) {
    final after = stories.isEmpty ? null : stories.last.last;
    if (after != null &&
        after.packageName == e.packageName &&
        (after.eventType == e.eventType ||
            _restartKinds.containsAll([after.eventType, e.eventType])) &&
        after.timestamp.difference(e.timestamp).inMinutes < 5) {
      stories.last.add(e);
    } else {
      stories.add([e]);
    }
  }
  return stories;
}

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

  /// Filled as rows scroll in, when the list is about several apps.
  final _icons = <String, Uint8List?>{};

  /// Stories opened to show every step.
  final _open = <AuditEvent>{};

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

    final stories = eventStories(shown);
    final chips = SliverToBoxAdapter(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          spacing: 8,
          children: [
            _filterChip(AuditFilter.all, l10n.all),
            _filterChip(AuditFilter.restarts, l10n.restarts),
            _filterChip(AuditFilter.settings, l10n.settings),
            _filterChip(AuditFilter.notifications, l10n.notifications),
            _filterChip(AuditFilter.lifecycle, l10n.lifecycle),
          ],
        ),
      ),
    );
    final list = shown.isEmpty
        ? SliverToBoxAdapter(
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
        : SliverPadding(
            padding: EdgeInsets.fromLTRB(
                12, 0, 12, MediaQuery.paddingOf(context).bottom + 24),
            sliver: SliverList.builder(
              itemCount: stories.length,
              itemBuilder: (_, i) => _story(stories, i),
            ),
          );
    final wide = Panes.fit(context);

    return WashPage(
      maxWidth: 1200,
      child: Scaffold(
        appBar: AppBar(title: Text(_title)),
        body: _loading
            ? const Center(child: ExpressiveLoader(size: 48))
            : wide
                ? Panes(
                    left: SingleChildScrollView(
                        child: _dial(context, day, until)),
                    right: CustomScrollView(slivers: [chips, list]),
                  )
                : CustomScrollView(slivers: [
                    SliverToBoxAdapter(child: _dial(context, day, until)),
                    chips,
                    list,
                  ]),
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
        : clockTime(DateTime(2000, 1, 1, at ~/ 4, at % 4 * 15));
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
                                  style: titleStyle(
                                      theme.textTheme, cs.onSurface, 40)),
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

  /// What became of the services in a story, and whether it went wrong.
  (String, bool) _outcome(List<AuditEvent> story) {
    final l10n = context.l10n;
    // Services, because one may need several tries.
    int count(AuditEventType type) => {
          for (final e in story)
            if (e.eventType == type) e.serviceClass
        }.length;
    final back = count(AuditEventType.restartSuccess);
    final failed = count(AuditEventType.restartFailed);
    final names = {for (final e in story) e.displayLabel};
    final service = widget._serviceClass == null && names.length == 1
        ? ' · ${names.first}'
        : '';
    final times =
        story.where((e) => e.eventType == AuditEventType.restartSuccess).length;
    if (back + failed < 2) {
      final newest = story.firstWhere(
          (e) =>
              e.eventType == AuditEventType.restartSuccess ||
              e.eventType == AuditEventType.restartFailed,
          orElse: () => story.first);
      final often = times > 1 ? ' ×$times' : '';
      return ('${_eventLabel(newest.eventType)}$service$often', failed > 0);
    }
    return (
      [
        if (back > 0) l10n.historyBack(back),
        if (failed > 0) l10n.watchFailed(failed),
      ].join(' · '),
      failed > 0
    );
  }

  Widget _story(List<List<AuditEvent>> stories, int i) {
    final story = stories[i];
    final e = story.first;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (outcome, bad) = _outcome(story);
    final everyApp = widget._packageName == null;
    final open = _open.contains(e);
    final still = MediaQuery.disableAnimationsOf(context);
    // The day changes at midnight, which is not where this list starts.
    bool crosses(int i) =>
        i > 0 &&
        calendarDaysBetween(
                stories[i].first.timestamp, stories[i - 1].first.timestamp) >
            0;
    final next = i + 1 < stories.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (crosses(i))
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
            child: Text(_dayOf(e.timestamp),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontSize: 13, color: cs.onSurfaceVariant)),
          )
        else if (i > 0)
          SizedBox(height: Surfaces.of(context).gap),
        RunCard(
          first: i == 0 || crosses(i),
          last: !next || crosses(i + 1),
          child: Semantics(
            expanded: open,
            child: InkWell(
              onTap: () => setState(() {
                if (!_open.remove(e)) _open.add(e);
              }),
              child: Column(
                children: [
                  ListTile(
                    leading: everyApp ? _appIcon(e.packageName) : _mark(story),
                    title: Text(
                      everyApp
                          ? _names[e.packageName] ?? e.packageName
                          : outcome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                          fontWeight: Surfaces.of(context).titleWeight,
                          color: bad && !everyApp ? cs.error : null),
                    ),
                    subtitle: !everyApp
                        ? null
                        : Text(
                            outcome,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: bad ? FontWeight.w600 : null,
                                color: bad ? cs.error : cs.onSurfaceVariant),
                          ),
                    trailing: Text(
                      clockTime(e.timestamp),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: Duration(milliseconds: still ? 0 : 260),
                    curve: settleCurve,
                    alignment: Alignment.topCenter,
                    child: open
                        ? _steps(story)
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Every step of a story, oldest first, as it happened.
  Widget _steps(List<AuditEvent> story) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final small = theme.textTheme.bodySmall
        ?.copyWith(color: cs.onSurfaceVariant, height: 1.4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        children: [
          for (final e in story.reversed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(56),
                    child: Text(
                      '${clockTime(e.timestamp)}:'
                      '${'${e.timestamp.second}'.padLeft(2, '0')}',
                      style: small?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: _eventLabel(e.eventType),
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: e.eventType == AuditEventType.restartFailed
                                  ? cs.error
                                  : cs.onSurface),
                        ),
                        TextSpan(
                          text: [
                            '',
                            e.displayLabel,
                            if (e.trigger != null)
                              e.trigger == AuditTrigger.automatic
                                  ? l10n.auto
                                  : l10n.manual,
                          ].join(' · '),
                        ),
                        if ((e.notes ?? '').isNotEmpty)
                          TextSpan(text: '\n${e.notes}'),
                      ]),
                      style: small,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _mark(List<AuditEvent> story) {
    final (_, bad) = _outcome(story);
    final (icon, color) = _iconAndColor(
        bad ? AuditEventType.restartFailed : story.first.eventType,
        Theme.of(context).colorScheme);
    return Icon(icon, color: color);
  }

  Widget _appIcon(String packageName) {
    if (!_icons.containsKey(packageName)) {
      _icons[packageName] = null;
      AppInfoService().getAppIcon(packageName).then((icon) {
        if (mounted && icon != null) setState(() => _icons[packageName] = icon);
      });
    }
    final icon = _icons[packageName];
    final cs = Theme.of(context).colorScheme;
    final name = _names[packageName] ?? packageName;
    return CircleAvatar(
      radius: 20,
      backgroundImage: icon == null ? null : MemoryImage(icon),
      backgroundColor:
          icon == null ? cs.surfaceContainerHighest : Colors.transparent,
      child: icon != null || name.isEmpty
          ? null
          : Text(name.characters.first.toUpperCase(),
              style: TextStyle(color: cs.onSurfaceVariant)),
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

  String _dayOf(DateTime day) => calendarDaysBetween(day, DateTime.now()) == 1
      ? context.l10n.historyYesterday
      : MaterialLocalizations.of(context).formatMediumDate(day);
}
