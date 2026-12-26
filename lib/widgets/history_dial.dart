import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../models/audit_event.dart';
import '../models/dial_shape.dart';
import '../models/keeper_gap.dart';
import '../models/outage.dart';
import '../models/stop_pattern.dart';
import '../models/watch_summary.dart';
import '../theme.dart';
import 'balanced_text.dart';
import 'connected_choice.dart';
import 'watch_dial.dart';
import 'watch_header.dart' show durationText;
import 'week_spiral.dart';
import 'smooth_size.dart';

/// History's dial: one day as on the Services tab, or the week, for which the
/// ring winds up into a spiral and says what it shows.
class HistoryDial extends StatefulWidget {
  const HistoryDial({
    super.key,
    required this.diameter,
    required this.week,
    required this.onWeek,
    required this.day,
    required this.onDay,
    required this.oldest,
    required this.until,
    required this.events,
    required this.gaps,
    required this.appColors,
    required this.nameOf,
    required this.oneApp,
    required this.scrub,
    required this.onScrub,
    required this.onAppInfo,
  });

  final double diameter;
  final bool week;
  final ValueChanged<bool> onWeek;

  /// Days before today, and the most there are.
  final int day, oldest;
  final ValueChanged<int> onDay;

  /// The end of the day shown.
  final DateTime until;

  /// Stops and restarts of at least the day and the week.
  final List<AuditEvent> events;
  final List<KeeperGap> gaps;
  final Map<String, Color>? appColors;
  final String Function(String packageName) nameOf;

  /// Every event is of the same app, so its name goes without saying.
  final bool oneApp;
  final int? scrub;
  final ValueChanged<int?> onScrub;
  final ValueChanged<String> onAppInfo;

  @override
  State<HistoryDial> createState() => _HistoryDialState();
}

class _HistoryDialState extends State<HistoryDial>
    with SingleTickerProviderStateMixin {
  late final _wind = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      reverseDuration: const Duration(milliseconds: 520),
      value: widget.week ? 1 : 0);
  WeekMark? _picked;
  Timer? _linger;

  // Worked out once per load. A finger on the dial rebuilds this constantly.
  late List<Outage> _outages;
  StopPattern? _pattern;
  late List<WeekMark> _marks;

  void _read() {
    final now = DateTime.now();
    _outages = outagesIn(widget.events, now: now);
    _pattern = findPattern(widget.events, now);
    _marks = weekMarks(widget.events, now, appColors: widget.appColors);
  }

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(HistoryDial old) {
    super.didUpdateWidget(old);
    if (!identical(old.events, widget.events) ||
        !identical(old.appColors, widget.appColors)) {
      _read();
    }
    if (old.week == widget.week) return;
    _picked = null;
    if (MediaQuery.disableAnimationsOf(context)) {
      _wind.value = widget.week ? 1 : 0;
    } else {
      widget.week ? _wind.forward() : _wind.reverse();
    }
  }

  @override
  void dispose() {
    _linger?.cancel();
    _wind.dispose();
    super.dispose();
  }

  void _pick(WeekMark? mark) {
    _linger?.cancel();
    if (mark?.age != _picked?.age) {
      if (mark != null) Haptics.tick();
      setState(() => _picked = mark);
    }
  }

  /// Stays up long enough to read.
  void _letGo() {
    _linger?.cancel();
    _linger = Timer(const Duration(seconds: 4), () => _pick(null));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final now = DateTime.now();
    final start = clockStart(widget.until);
    final weekStart = now.subtract(const Duration(days: WeekSpiral.turns));
    final today = [
      for (final e in widget.events)
        if (!e.timestamp.isBefore(start) && !e.timestamp.isAfter(widget.until))
          e
    ];
    final outages = _outages;
    final pattern = _pattern;
    final marks = _marks;
    double age(DateTime t) => now.difference(t).inSeconds / 86400;

    return Column(
      children: [
        SizedBox(
          height: widget.diameter + 12,
          child: LayoutBuilder(builder: (context, constraints) {
            final centre =
                Offset(constraints.maxWidth / 2, widget.diameter / 2 + 6);
            final radius = widget.diameter / 2 - 30;
            return AnimatedBuilder(
              animation: _wind,
              builder: (context, _) {
                final w = const Cubic(0.65, 0, 0.2, 1).transform(_wind.value);
                final spiral = WeekSpiral(
                  now: now,
                  centre: centre,
                  radius: radius,
                  wound: w,
                  marks: marks,
                  outages: [
                    for (final o in outages)
                      if (o.matters && o.to.isAfter(weekStart))
                        (age(o.to), age(o.from))
                  ],
                  gaps: [
                    for (final g in widget.gaps)
                      if (g.to.isAfter(weekStart)) (age(g.to), age(g.from))
                  ]..sort((a, b) => a.$1.compareTo(b.$1)),
                  spoke: pattern?.minute,
                  picked: _picked?.age,
                  colors: cs,
                  weekdays: MaterialLocalizations.of(context).narrowWeekdays,
                  labels: theme.textTheme.labelSmall!.copyWith(
                      fontSize: 10,
                      color: cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()]),
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (w < 0.34)
                      IgnorePointer(
                        ignoring: widget.week,
                        child: Opacity(
                          opacity: (1 - w * 3).clamp(0.0, 1.0),
                          child: _day(context, today, outages, centre, radius),
                        ),
                      ),
                    if (w > 0)
                      Semantics(
                        label: _insight(context, pattern, outages, weekStart)
                            .join('. '),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) {
                            _pick(spiral.markAt(d.localPosition));
                            _letGo();
                          },
                          onHorizontalDragUpdate: (d) =>
                              _pick(spiral.markAt(d.localPosition)),
                          onHorizontalDragEnd: (_) => _letGo(),
                          child: CustomPaint(painter: spiral),
                        ),
                      ),
                  ],
                );
              },
            );
          }),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 220,
          child: ConnectedChoice(
            value: widget.week ? 1 : 0,
            options: [
              (Icons.watch_later_outlined, l10n.historyDay),
              (Icons.cyclone, l10n.historyWeek),
            ],
            onChanged: (i) {
              Haptics.tick();
              widget.onWeek(i == 1);
            },
          ),
        ),
        const SizedBox(height: 8),
        SmoothSize(
          duration: const Duration(milliseconds: 300),
          child: widget.week
              // With the spoke, not before it.
              ? FadeTransition(
                  opacity: CurvedAnimation(
                      parent: _wind, curve: const Interval(0.55, 0.85)),
                  child: _said(context, pattern, outages, weekStart, now))
              : _days(context),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _day(BuildContext context, List<AuditEvent> today,
      List<Outage> outages, Offset centre, double radius) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final slots = clockSlots(
        today.where((e) =>
            e.eventType == AuditEventType.restartSuccess ||
            e.eventType == AuditEventType.restartFailed),
        widget.until);
    int count(AuditEventType type) =>
        today.where((e) => e.eventType == type).length;
    final failed = count(AuditEventType.restartFailed);
    final done = count(AuditEventType.restartSuccess);
    final here = [
      for (final o in outages)
        if (o.matters && o.ages(widget.until) != null) o
    ];
    final down = downtime(here);
    final at = widget.scrub;
    final title = at == null
        ? '$done'
        : clockTime(slots[at].isEmpty
            ? DateTime(2000, 1, 1, at ~/ 4, at % 4 * 15)
            : slots[at].last.timestamp);
    final note = at == null
        ? [
            l10n.historyRestarts(done),
            if (down.inMinutes > 0) l10n.downFor(durationText(l10n, down)),
            if (failed > 0) l10n.watchFailed(failed),
          ].join('\n')
        : slots[at].isEmpty
            ? l10n.watchNoRestartHere
            : {for (final e in slots[at]) _nameOf(e)}.take(3).join('\n');
    return Stack(
      fit: StackFit.expand,
      children: [
        WatchDial(
          // A new day draws itself afresh.
          key: ValueKey(widget.day),
          slots: slots,
          shape: DialShape(
            now: widget.until,
            center: centre,
            radius: radius,
            lineMid: centre,
            lineWidth: widget.diameter,
            t: 0,
          ),
          appColors: widget.appColors,
          scrub: at,
          onScrub: widget.onScrub,
          semanticLabel: '${_dayName(context)}. $title $note',
          outages: [for (final o in here) o.ages(widget.until)!],
          gaps: [
            for (final g in widget.gaps)
              if (g.within(widget.until) case final part?)
                part.ages(widget.until)
          ],
        ),
        Positioned.fromRect(
          rect: Rect.fromCenter(
              center: centre, width: radius * 1.4, height: radius * 1.3),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        style: titleStyle(theme.textTheme, cs.onSurface, 40)),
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
      ],
    );
  }

  String _nameOf(AuditEvent e) =>
      widget.oneApp ? e.displayLabel : widget.nameOf(e.packageName);

  String _dayName(BuildContext context) => switch (widget.day) {
        0 => context.l10n.historyToday,
        1 => context.l10n.historyYesterday,
        _ => MaterialLocalizations.of(context).formatMediumDate(widget.until),
      };

  Widget _days(BuildContext context) {
    final l10n = context.l10n;
    final day = widget.day;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: l10n.historyEarlier,
          onPressed: day >= widget.oldest ? null : () => widget.onDay(day + 1),
          icon: const Icon(Icons.chevron_left),
        ),
        SizedBox(
          width: 150,
          child: Text(_dayName(context),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall),
        ),
        IconButton(
          tooltip: l10n.historyLater,
          onPressed: day == 0 ? null : () => widget.onDay(day - 1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  /// What the week shows, and how sure that is.
  List<String> _insight(BuildContext context, StopPattern? pattern,
      List<Outage> outages, DateTime weekStart) {
    final l10n = context.l10n;
    if (pattern != null) {
      final time = clockTimeOfMinute(pattern.minute);
      return [
        widget.oneApp
            ? l10n.patternHere(time)
            : l10n.patternApp(widget.nameOf(pattern.packageName), time),
        l10n.patternDays(pattern.days, pattern.of),
      ];
    }
    final restarts = widget.events
        .where((e) =>
            e.eventType == AuditEventType.restartSuccess &&
            e.timestamp.isAfter(weekStart))
        .length;
    final down = downtime(outages.where((o) => o.to.isAfter(weekStart)));
    return [
      restarts == 0 ? l10n.watchNoRestartHere : l10n.cardRestarts(restarts),
      [
        l10n.historyLastWeek,
        if (down.inMinutes > 0) l10n.downFor(durationText(l10n, down)),
      ].join(' · '),
    ];
  }

  Widget _said(BuildContext context, StopPattern? pattern, List<Outage> outages,
      DateTime weekStart, DateTime now) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final picked = _picked;
    var [title, note] = _insight(context, pattern, outages, weekStart);
    if (picked != null) {
      final at = now.subtract(
          Duration(seconds: (picked.age * Duration.secondsPerDay).round()));
      final slot = [
        for (final e in widget.events)
          if (e.isRestart && e.timestamp.difference(at).inMinutes.abs() < 15) e
      ];
      title =
          '${MaterialLocalizations.of(context).formatMediumDate(at)} · ${clockTime(at)}';
      note = [
        {for (final e in slot) _nameOf(e)}.take(3).join(', '),
        if (picked.failed) l10n.restartFailed,
      ].join(' · ');
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          BalancedText(title,
              textAlign: TextAlign.center,
              style: titleStyle(theme.textTheme, cs.onSurface, 20)),
          const SizedBox(height: 4),
          BalancedText(note,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant)),
          if (pattern != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TextButton.icon(
                onPressed: () => widget.onAppInfo(pattern.packageName),
                icon: const Icon(Icons.battery_saver, size: 18),
                label: Text(l10n.patternFix),
              ),
            ),
        ],
      ),
    );
  }
}
