import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../look.dart';
import '../l10n/l10n.dart';
import '../models/audit_event.dart';
import '../models/dial_shape.dart';
import '../models/keeper_gap.dart';
import '../models/monitored_service.dart';
import '../models/outage.dart';
import '../models/watch_summary.dart';
import '../services/shizuku_service.dart';
import '../theme.dart';
import 'balanced_text.dart';
import 'surfaces.dart';
import 'wash.dart';
import 'watch_dial.dart';
import 'glass_rim.dart';

/// Pins [WatchHeader] and turns the scroll into how far it has unrolled.
class WatchHeaderDelegate extends SliverPersistentHeaderDelegate {
  const WatchHeaderDelegate({
    required this.expanded,
    required this.collapsed,
    required this.builder,
  });

  final double expanded, collapsed;
  final Widget Function(double t) builder;

  @override
  double get maxExtent => expanded;

  @override
  double get minExtent => collapsed;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final t = (shrinkOffset / (expanded - collapsed)).clamp(0.0, 1.0);
    // Without motion it is either the ring or the line, nothing between.
    return builder(
        MediaQuery.disableAnimationsOf(context) ? t.roundToDouble() : t);
  }

  @override
  bool shouldRebuild(WatchHeaderDelegate old) => true;
}

/// How far the timeline is stretched and the age in its middle. [moving] while a
/// finger has hold of it.
typedef TimelineView = ({double zoom, double focus, bool moving});

TimelineView _within(double zoom, double focus, {bool moving = false}) {
  final edge = 0.5 / zoom;
  return (zoom: zoom, focus: focus.clamp(edge, 1 - edge), moving: moving);
}

/// The top of the Services screen: is everything running, the day's restarts,
/// and the one thing to do about it. At [t] 0 the words sit inside the 24-hour
/// ring. At 1 they are the screen's title, above the same day as a timeline.
class WatchHeader extends StatelessWidget {
  const WatchHeader({
    super.key,
    required this.t,
    required this.top,
    required this.diameter,
    this.gap = 24,
    required this.services,
    required this.restarts,
    required this.now,
    required this.shizuku,
    required this.shizukuSince,
    required this.appName,
    required this.actions,
    required this.onRestart,
    required this.onFixShizuku,
    required this.onAdd,
    required this.onScrub,
    this.scrub,
    this.view = (zoom: 1, focus: 0.5, moving: false),
    this.onView,
    this.onShowHistory,
    this.highlightApps,
    this.busy = false,
    this.loading = false,
    this.leading,
    this.revoked = 0,
    this.revokedApps = const [],
    this.onShowRevoked,
    this.onShowFailed,
    this.gaps = const [],
    this.outages = const [],
    this.appColors,
    this.restarting,
  });

  /// Each app's colour, while cards are coloured.
  final Map<String, Color>? appColors;

  /// When Service Keeper itself was off.
  final List<KeeperGap> gaps;

  /// When services were down in the last day.
  final List<Outage> outages;

  /// Services back and services to do, while a restart runs.
  final (int, int)? restarting;

  /// Permissions revoked elsewhere in the app, which "All running" must not
  /// paper over.
  final int revoked;

  /// The names of the apps that lost them.
  final List<String> revokedApps;
  final VoidCallback? onShowRevoked;

  /// Opens the history of the app whose restart failed last.
  final void Function(String packageName)? onShowFailed;

  final double t;

  /// The status bar's height.
  final double top;
  final double diameter;

  /// Between the status bar and the dial.
  final double gap;
  final List<MonitoredService> services;
  final List<AuditEvent> restarts;
  final DateTime now;
  final ShizukuStatus shizuku;
  final DateTime? shizukuSince;
  final String Function(String packageName) appName;

  /// Buttons at the top right.
  final List<Widget> actions;
  final void Function(List<MonitoredService> stopped) onRestart;
  final VoidCallback onFixShizuku;
  final VoidCallback onAdd;
  final ValueChanged<int?> onScrub;
  final int? scrub;

  /// The part of the day the timeline shows.
  final TimelineView view;
  final ValueChanged<TimelineView>? onView;
  final VoidCallback? onShowHistory;

  /// Apps whose spikes stay lit.
  final Set<String>? highlightApps;

  /// A check or restart is in progress.
  final bool busy;

  /// Services haven't loaded yet.
  final bool loading;

  /// Shown at the top left while the ring is whole.
  final Widget? leading;

  /// The ring grows with the text it has to hold.
  static double diameterFor(Size size, double textScale) => math
      .min(size.width * 0.7, size.height * 0.31 * textScale.clamp(1.0, 1.4))
      .clamp(188.0, 272.0);

  static double expandedHeight(double top, double diameter, double textScale,
          [double gap = 24]) =>
      top + gap + diameter + 40 * math.max(1.0, textScale);

  static double collapsedHeight(double top) => top + 156;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ready = shizuku == ShizukuStatus.ready;
    final state =
        loading ? WatchState.checking : watchState(services, ready: ready);
    final slots = clockSlots(restarts, now);
    final events = slots.expand((s) => s);
    final stopped = services
        .where((s) => s.enabled && s.state == ServiceState.crashed)
        .toList();
    int inState(ServiceState state) =>
        services.where((s) => s.enabled && s.state == state).length;
    final running = inState(ServiceState.running);
    final unstartable = inState(ServiceState.unstartable);
    DateTime? checkedAt;
    for (final s in services) {
      final at = s.lastChecked;
      if (at != null && (checkedAt == null || at.isAfter(checkedAt))) {
        checkedAt = at;
      }
    }

    // An open card narrows the dial to its app, and so the numbers.
    bool counts(String pkg) => highlightApps?.contains(pkg) ?? true;
    int of(AuditEventType type) => events
        .where((e) => e.eventType == type && counts(e.packageName))
        .length;
    final down = downtime(outages.where((o) => counts(o.packageName)));
    final ownCount = of(AuditEventType.restartSuccess);
    final ownFailed = of(AuditEventType.restartFailed);
    final facts = <_Fact>[
      (
        text: ownCount == 0
            ? l10n.watchNoRestartHere
            : l10n.cardRestarts(ownCount),
        tail: l10n.in24h,
        bad: false
      ),
      if (down.inMinutes > 0)
        (text: l10n.downFor(durationText(l10n, down)), tail: '', bad: false),
      if (ownFailed > 0)
        (text: l10n.watchFailed(ownFailed), tail: '', bad: true),
    ];
    final factsText = facts.map((f) => f.text + f.tail).join('\n');
    var title = '';
    String? note;
    var noteIsBad = false;
    Widget? button;
    switch (state) {
      case WatchState.notWatching:
        title = l10n.watchNotWatching;
        note = switch (shizuku) {
          ShizukuStatus.permissionDenied => l10n.shizukuPermissionDenied,
          ShizukuStatus.notInstalled => l10n.shizukuNotInstalled,
          _ => l10n.shizukuNotRunning,
        };
        noteIsBad = true;
        button = FilledButton(
            style: dangerButton(cs),
            onPressed: onFixShizuku,
            child: Text(l10n.watchFix));
      case WatchState.empty:
        title = l10n.watchEmpty;
        button = FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: Text(l10n.addService));
      case WatchState.off:
        title = l10n.watchOff;
        note = l10n.watchOffHint;
      case WatchState.stopped:
        final apps = stopped.map((s) => s.packageName).toSet();
        title = l10n.watchServicesStopped(stopped.length);
        note = apps.length == 1
            ? [
                appName(apps.first),
                if (downSince(outages, apps.first) case final since?)
                  durationText(l10n, now.difference(since)),
              ].join(' · ')
            : l10n.watchAppCount(apps.length);
        noteIsBad = true;
        button = FilledButton(
            style: dangerButton(cs),
            onPressed: busy ? null : () => onRestart(stopped),
            child: Text(l10n.watchRestart));
      case WatchState.checking:
        title = loading ? '' : l10n.watchChecking;
      case WatchState.allRunning when revoked > 0:
        title = l10n.accessRevokedCount(revoked);
        note = revokedApps.length == 1
            ? revokedApps.first
            : l10n.watchAppCount(revokedApps.length);
        noteIsBad = true;
        button = FilledButton(
            style: dangerButton(cs),
            onPressed: onShowRevoked,
            child: Text(l10n.accessFix));
      case WatchState.allRunning:
        // "All" would not be true with some of them out of reach.
        title = unstartable == 0
            ? l10n.watchAllRunning
            : l10n.watchRunning(running);
        note = factsText;
    }
    if (restarting case (final done, final total)) {
      title = l10n.restarting;
      note = l10n.cardRestarting(done, total);
      noteIsBad = false;
      button = null;
    }
    final today = [for (final g in gaps) g.within(now)].nonNulls.toList();
    final asleep = today.fold(Duration.zero, (sum, g) => sum + g.length);
    final spoken = [title, note].whereType<String>().join('. ');
    AuditEvent? lastFailed, justBack;
    for (final e in events) {
      if (e.eventType == AuditEventType.restartFailed &&
          (lastFailed == null || e.timestamp.isAfter(lastFailed.timestamp))) {
        lastFailed = e;
      }
      if (e.eventType == AuditEventType.restartSuccess &&
          now.difference(e.timestamp).inSeconds < 60) {
        justBack = e;
      }
    }

    // Under the ring, as whole phrases so a narrow screen never splits one.
    final footnote = switch (state) {
      WatchState.empty => [l10n.noMonitoredServicesHint],
      WatchState.notWatching => <String>[],
      _ => [
          // Name what came back, while it is news.
          if (justBack != null)
            l10n.watchRestarted(appName(justBack.packageName))
          else if (checkedAt != null)
            now.difference(checkedAt).inMinutes < 1
                ? l10n.watchCheckedNow
                : l10n.watchCheckedAgo(
                    durationText(l10n, now.difference(checkedAt))),
          if (unstartable > 0) l10n.cardUnstartable(unstartable),
          if (asleep.inMinutes > 0)
            l10n.keeperOff(durationText(l10n, asleep))
          else if (shizukuSince != null)
            l10n.watchShizukuUp(
                durationText(l10n, now.difference(shizukuSince!))),
        ],
    };

    // A finger on the ring swaps the verdict for what happened then.
    final at = scrub;
    if (at != null) {
      final time = MaterialLocalizations.of(context).formatTimeOfDay(
        slots[at].isEmpty
            ? TimeOfDay(hour: at ~/ 4, minute: at % 4 * 15)
            : TimeOfDay.fromDateTime(slots[at]
                .map((e) => e.timestamp)
                .reduce((a, b) => a.isAfter(b) ? a : b)),
        // The dial is a 24-hour clock, so its readout is too.
        alwaysUse24HourFormat: true,
      );
      final byApp = <String, int>{};
      for (final e in slots[at]) {
        byApp[e.packageName] = (byApp[e.packageName] ?? 0) + 1;
      }
      // Only the ones that were down long enough to say so.
      final slotStart = clockStart(now).add(
          Duration(minutes: ((at - clockSlot(now) - 1) % clockSlotCount) * 15));
      final wasDown = <String, Duration>{};
      for (final o in outages) {
        if (o.matters &&
            o.from.isBefore(slotStart.add(const Duration(minutes: 15))) &&
            o.to.isAfter(slotStart)) {
          final longest = wasDown[o.packageName];
          if (longest == null || o.length > longest) {
            wasDown[o.packageName] = o.length;
          }
        }
      }
      final names = [
        for (final MapEntry(:key, :value) in wasDown.entries)
          '${appName(key)}, ${l10n.downFor(durationText(l10n, value))}',
        for (final a
            in byApp.entries.where((a) => !wasDown.containsKey(a.key)).take(3))
          a.value > 1 ? '${appName(a.key)} ×${a.value}' : appName(a.key),
        if (byApp.length > 3) '+${byApp.length - 3}',
      ];
      final what = names.isEmpty ? l10n.watchNoRestartHere : names.join('\n');
      title = time;
      note = what;
      noteIsBad =
          slots[at].any((e) => e.eventType == AuditEventType.restartFailed);
      button = null;
      // Nothing can have been restarted while Service Keeper was off.
      if (names.isEmpty) {
        final age = slotAge(at, now);
        for (final g in today) {
          final (from, to) = g.ages(now);
          if (age < from - 0.006 || age > to + 0.006) continue;
          note = '${l10n.keeperWasOff}\n'
              '${durationText(l10n, g.length)}, ${gapReason(l10n, g.reason)}';
        }
      }
    }

    // In the ring these are the words under the verdict. They become cards as it
    // opens, unless something more urgent was said there.
    final morphs = at == null && note != null && note == factsText;
    final answer = at == null ? null : note?.replaceAll('\n', ', ');

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final radius = diameter / 2 - 30;
      final centre = Offset(width / 2, top + gap + diameter / 2);
      DialShape shape(Offset stretch) => DialShape(
            now: now,
            center: centre,
            radius: radius,
            lineMid: Offset(width / 2, top + 90),
            lineWidth: width - 40,
            t: t,
            zoom: stretch.dx,
            focus: stretch.dy,
          );
      // The words leave the ring, then arrive as a title, so they never cross
      // the arc while it is opening.
      final move = t < 0.3 ? 0.0 : 1.0;
      final shown = t < 0.3
          ? (1 - t / 0.25).clamp(0.0, 1.0)
          : ((t - 0.35) / 0.2).clamp(0.0, 1.0);
      final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
      final spread = textScale.clamp(1.0, 1.35);

      // Where the words sit inside the ring, measured from its centre.
      final hasNote = note != null;
      final hasButton = button != null;
      final titleDy = spread *
          (hasNote ? (hasButton ? -30.0 : -12.0) : (hasButton ? -20.0 : 0.0));
      final noteDy = titleDy + 28 * spread;
      final buttonDy = spread * (hasNote ? 32.0 : 24.0);

      final style = titleStyle(theme.textTheme, cs.onSurface);
      // Larger in the ring than as a title, so it is scaled between the two.
      const ringScale = 1.3;
      final scale = lerpDouble(ringScale, 1, move)!;
      final maxTitle = lerpDouble((radius * 2 - 36) / ringScale,
          width - 20 - 116 - (hasButton ? 104 * spread : 0), move)!;
      final titleAt = Offset(
        lerpDouble(centre.dx, 20, move)!,
        lerpDouble(centre.dy + titleDy, top + 28, move)!,
      );
      final buttonAt = Offset(
        lerpDouble(centre.dx, width - 116, move)!,
        lerpDouble(centre.dy + buttonDy, top + 28, move)!,
      );

      // Ticks make way while the words are passing through the ring.
      final painter = TextPainter(
        text: TextSpan(text: title, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final measured = painter.size;
      painter.dispose();
      final shrink =
          measured.width > maxTitle ? maxTitle / measured.width : 1.0;
      final titleSize = measured * (shrink * scale);
      final clear = [
        Rect.fromLTWH(
            titleAt.dx - titleSize.width * (1 - move) / 2,
            titleAt.dy - titleSize.height / 2,
            titleSize.width,
            titleSize.height),
        if (hasButton)
          Rect.fromCenter(
              center: buttonAt - Offset(48 * move, 0), width: 104, height: 40),
      ];

      Widget swap(String key, Widget child) => AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            // The old words leave before the new ones arrive.
            switchInCurve: const Interval(0.4, 1, curve: settleCurve),
            switchOutCurve: const Interval(0.6, 1),
            child: KeyedSubtree(key: ValueKey(key), child: child),
          );

      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const Wash(),
                  TweenAnimationBuilder<Offset>(
                    tween: Tween(end: Offset(view.zoom, view.focus)),
                    duration:
                        view.moving || MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 320),
                    curve: settleCurve,
                    builder: (context, stretch, _) => WatchDial(
                      slots: slots,
                      appColors: appColors,
                      shape: shape(stretch),
                      onPan: onView == null
                          ? null
                          : (ages, done) => onView!(_within(
                              view.zoom, view.focus + ages,
                              moving: !done)),
                      scrub: scrub,
                      onScrub: onScrub,
                      highlight: highlightApps == null
                          ? null
                          : {
                              for (var i = 0; i < slots.length; i++)
                                if (slots[i].any((e) =>
                                    highlightApps!.contains(e.packageName)))
                                  i
                            },
                      watching: ready,
                      busy: busy,
                      alarm: state == WatchState.stopped,
                      semanticLabel: spoken,
                      clear: clear,
                      clearing: shown,
                      // Large text needs the room the hours would take.
                      ringLabels: textScale <= 1.15,
                      gaps: [for (final g in today) g.ages(now)],
                      outages: [
                        for (final o in outages)
                          if (o.matters) o.ages(now)
                      ].nonNulls.toList(),
                    ),
                  ),
                  if (footnote.isNotEmpty && t < 0.3)
                    Positioned(
                      left: 40,
                      right: 40,
                      top: centre.dy + diameter / 2 + 6,
                      child: Opacity(
                        opacity: (1 - t * 4).clamp(0.0, 1.0),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 14,
                          children: [
                            for (final phrase in footnote)
                              BalancedText(
                                phrase,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall!.copyWith(
                                    fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (t > 0.55 && onView != null)
                    Positioned(
                      right: 12,
                      top: top + 108,
                      child: Opacity(
                        opacity: ((t - 0.7) / 0.3).clamp(0.0, 1.0),
                        child: _Zoom(
                            view: view,
                            now: now,
                            scrub: scrub,
                            onView: onView!),
                      ),
                    ),
                  if (answer != null && t > 0.5)
                    Positioned(
                      left: 20,
                      right: 116,
                      top: top + 114,
                      height: 36,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          answer,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall!.copyWith(
                              fontSize: 13,
                              height: 1.25,
                              color: noteIsBad ? cs.error : cs.onSurface),
                        ),
                      ),
                    )
                  else if (at == null && !loading && (morphs || t > 0.5))
                    _Facts(
                      facts: facts,
                      t: morphs ? ((t - 0.1) / 0.75).clamp(0.0, 1.0) : 1,
                      opacity: morphs ? 1 : shown,
                      from: Offset(centre.dx, centre.dy + noteDy),
                      to: Offset(12, top + 132),
                      floor: math.min(
                          shape(Offset(view.zoom, view.focus)).at(0.04).$1.dy +
                              44,
                          constraints.maxHeight - 22),
                      room: width - 12 - 123,
                      style: theme.textTheme.bodySmall!
                          .copyWith(fontSize: 12, height: 1.3),
                      onTap: [
                        for (final fact in facts)
                          fact.bad && lastFailed != null && onShowFailed != null
                              ? () => onShowFailed!(lastFailed!.packageName)
                              : onShowHistory,
                      ],
                    ),
                  if (note != null && !morphs && t < 0.15)
                    Positioned(
                      left: centre.dx - radius + 8,
                      width: radius * 2 - 16,
                      top: centre.dy + noteDy - 8,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: lastFailed == null || onShowFailed == null
                            ? null
                            : () => onShowFailed!(lastFailed!.packageName),
                        child: ExcludeSemantics(
                          child: Opacity(
                            // Gone before the button rises through it.
                            opacity: (1 - t * 7).clamp(0.0, 1.0),
                            child: swap(
                              note,
                              Text(
                                note,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall!.copyWith(
                                  fontSize: 12,
                                  height: 1.3,
                                  fontWeight:
                                      noteIsBad ? FontWeight.w600 : null,
                                  color: noteIsBad
                                      ? cs.error
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: titleAt.dx,
                    top: titleAt.dy,
                    child: FractionalTranslation(
                      translation: Offset(-0.5 * (1 - move), -0.5),
                      child: Opacity(
                        opacity: shown,
                        child: Transform.scale(
                          scale: scale,
                          alignment: Alignment.lerp(
                              Alignment.center, Alignment.centerLeft, move)!,
                          child: ExcludeSemantics(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: maxTitle),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: swap(
                                  title,
                                  Text(title,
                                      textAlign: TextAlign.center,
                                      style: style),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (button != null)
                    Positioned(
                      left: buttonAt.dx,
                      top: buttonAt.dy,
                      child: FractionalTranslation(
                        translation: Offset(-lerpDouble(0.5, 1, move)!, -0.5),
                        child: IgnorePointer(
                          ignoring: shown < 0.5,
                          child: Opacity(opacity: shown, child: button),
                        ),
                      ),
                    ),
                  if (leading != null && t == 0)
                    Positioned(
                        left: width / 2 - 24, top: top - 6, child: leading!),
                  Positioned(
                    right: 12,
                    top: top + 4,
                    child: Row(children: actions),
                  ),
                ],
              ),
            ),
          ),
          // Cards fade as they slide under the pinned timeline.
          Positioned(
            left: 0,
            right: 0,
            bottom: -16,
            height: 16,
            child: IgnorePointer(
              child: Opacity(
                opacity: t,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black, Colors.transparent],
                  ).createShader(bounds),
                  child: const Wash(),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

/// A number and the words it only needs in the ring.
typedef _Fact = ({String text, String tail, bool bad});

/// The day's numbers: plain words in the ring, cards on the line. Each one
/// travels, so it is seen to be the same thing.
class _Facts extends StatelessWidget {
  const _Facts({
    required this.facts,
    required this.t,
    required this.opacity,
    required this.from,
    required this.to,
    required this.floor,
    required this.room,
    required this.style,
    required this.onTap,
  });

  final List<_Fact> facts;
  final double t, opacity, room;

  /// Middle of the first line in the ring, and left middle of the first card.
  final Offset from, to;

  /// The line's lower end while it straightens. They stay under it.
  final double floor;
  final TextStyle style;
  final List<VoidCallback?> onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    var line = 0.0;
    double measure(String text) {
      final p = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      line = math.max(line, p.height);
      final width = p.width;
      p.dispose();
      return width;
    }

    final widths = [for (final fact in facts) measure(fact.text) + 1];
    final tails = [
      for (final fact in facts) fact.tail.isEmpty ? 0.0 : measure(fact.tail)
    ];
    const pad = 12.0, gap = 6.0;
    final all = widths.fold(0.0, (sum, w) => sum + w + pad * 2) +
        gap * (facts.length - 1);
    // Large text shrinks to fit instead of running under the zoom buttons.
    final fit = math.min(1.0, room / all);

    // They part sideways first and only then grow into cards on one line, so
    // they never cross.
    final part = Curves.easeInOutCubic.transform((t / 0.7).clamp(0.0, 1.0));
    final grow =
        Curves.easeInOutCubic.transform(((t - 0.45) / 0.55).clamp(0.0, 1.0));

    final children = <Widget>[];
    var x = to.dx;
    for (final (i, fact) in facts.indexed) {
      final card = (widths[i] + pad * 2) * fit;
      final width = lerpDouble(widths[i] + tails[i], card, grow)!;
      final height = lerpDouble(line, 36, grow)!;
      final at = Offset(lerpDouble(from.dx, x + card / 2, part)!,
          lerpDouble(from.dy + i * line, math.max(to.dy, floor), grow)!);
      x += card + gap * fit;
      final surfaces = Surfaces.of(context);
      final fill = surfaces.buttonFill(cs.surfaceContainerHigh);
      final ink = fact.bad ? cs.error : cs.onSurface;
      final words =
          style.copyWith(color: Color.lerp(cs.onSurfaceVariant, ink, t));
      children.add(Positioned(
        left: at.dx - width / 2,
        top: at.dy - height / 2,
        width: width,
        height: height,
        child: Material(
            color: fill.withValues(alpha: fill.a * grow),
            borderRadius:
                BorderRadius.circular(math.min(height / 2, surfaces.outer)),
            clipBehavior: Clip.antiAlias,
            child: Glass(
              on: surfaces.liquid && grow > 0,
              raised: true,
              words: true,
              strength: grow.clamp(0.0, 1.0),
              radius:
                  BorderRadius.circular(math.min(height / 2, surfaces.outer)),
              child: InkWell(
                onTap: i < onTap.length ? onTap[i] : null,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: pad * fit * grow),
                    child: FittedBox(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(fact.text, style: words),
                          if (fact.tail.isNotEmpty && grow < 1)
                            ClipRect(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                widthFactor: 1 - grow,
                                child: Text(fact.tail,
                                    softWrap: false, style: words),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )),
      ));
    }
    return Positioned.fill(
      child: Opacity(opacity: opacity, child: Stack(children: children)),
    );
  }
}

/// Stretches the timeline in steps, from the whole day down to three hours.
class _Zoom extends StatelessWidget {
  const _Zoom({
    required this.view,
    required this.now,
    required this.scrub,
    required this.onView,
  });

  final TimelineView view;
  final DateTime now;
  final int? scrub;
  final ValueChanged<TimelineView> onView;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    void go(double zoom) {
      Haptics.tick();
      final at = scrub;
      // Towards what was tapped, or else the latest hours.
      final focus = at != null
          ? slotAge(at, now)
          : view.focus >= 1 - 0.5 / view.zoom - 0.001 || view.zoom == 1
              ? 1.0
              : view.focus;
      onView(_within(zoom, focus));
    }

    final s = Surfaces.of(context);
    final fill = s.buttonFill(cs.surfaceContainerHigh);
    Widget button(IconData icon, String tip, bool left, VoidCallback? tap) =>
        IconButton(
          tooltip: tip,
          onPressed: tap,
          icon: Icon(icon, size: 20),
          style: IconButton.styleFrom(
            minimumSize: const Size(44, 36),
            maximumSize: const Size(44, 36),
            padding: EdgeInsets.zero,
            backgroundColor: fill,
            disabledBackgroundColor: fill.withValues(alpha: fill.a * 0.5),
            foregroundColor: cs.onSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(left || s.liquid ? 18 : 6),
                right: Radius.circular(left && !s.liquid ? 6 : 18),
              ),
            ),
          ).copyWith(backgroundBuilder: s.buttonSheen),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      button(Icons.remove, l10n.zoomOut, true,
          view.zoom <= 1 ? null : () => go(view.zoom / 2)),
      const SizedBox(width: 3),
      button(Icons.add, l10n.zoomIn, false,
          view.zoom >= 8 ? null : () => go(view.zoom * 2)),
    ]);
  }
}

/// As short as it goes: "3s", "26m", "1h 5m".
String durationText(AppLocalizations l10n, Duration d) {
  if (d.inDays > 0) {
    return l10n.durationDaysHoursMinutes('${d.inDays}',
        '${d.inHours.remainder(24)}', '${d.inMinutes.remainder(60)}');
  }
  if (d.inHours > 0) {
    return l10n.durationHoursMinutes(
        '${d.inHours}', '${d.inMinutes.remainder(60)}');
  }
  if (d.inMinutes > 0) return l10n.durationMinutes('${d.inMinutes}');
  return l10n.durationSeconds(d.inSeconds);
}

/// Since when [packageName] has had something down, if it still has.
DateTime? downSince(List<Outage> outages, String packageName) {
  for (final o in outages) {
    if (o.open && o.packageName == packageName) return o.from;
  }
  return null;
}

String gapReason(AppLocalizations l10n, String reason) => switch (reason) {
      'stopped' => l10n.gapStopped,
      'memory' => l10n.gapMemory,
      'crash' => l10n.gapCrash,
      'update' => l10n.gapUpdate,
      'off' => l10n.gapPhoneOff,
      _ => l10n.gapSystem,
    };
