import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../look.dart';
import '../l10n/l10n.dart';
import '../models/audit_event.dart';
import '../models/dial_shape.dart';
import '../models/keeper_gap.dart';
import '../models/monitored_service.dart';
import '../models/watch_summary.dart';
import '../services/shizuku_service.dart';
import 'wash.dart';
import 'watch_dial.dart';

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

/// The top of the Services screen: is everything running, the day's restarts,
/// and the one thing to do about it. At [t] 0 the words sit inside the 24-hour
/// ring. At 1 they are the screen's title, above the same day as a timeline.
class WatchHeader extends StatelessWidget {
  const WatchHeader({
    super.key,
    required this.t,
    required this.top,
    required this.diameter,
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
    this.highlightApps,
    this.busy = false,
    this.loading = false,
    this.leading,
    this.revoked = 0,
    this.onShowRevoked,
    this.onShowFailed,
    this.gaps = const [],
    this.appColors,
    this.restarting,
  });

  /// Each app's colour, while cards are coloured.
  final Map<String, Color>? appColors;

  /// When Service Keeper itself was off.
  final List<KeeperGap> gaps;

  /// Services back and services to do, while a restart runs.
  final (int, int)? restarting;

  /// Permissions revoked elsewhere in the app, which "All running" must not
  /// paper over.
  final int revoked;
  final VoidCallback? onShowRevoked;

  /// Opens the history of the app whose restart failed last.
  final void Function(String packageName)? onShowFailed;

  final double t;

  /// The status bar's height.
  final double top;
  final double diameter;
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

  static double expandedHeight(double top, double diameter, double textScale) =>
      top + 24 + diameter + 40 * math.max(1.0, textScale);

  static double collapsedHeight(double top) => top + 112;

  String _uptime(BuildContext context, Duration d) {
    final l10n = context.l10n;
    if (d.inDays > 0) {
      return l10n.durationDaysHoursMinutes('${d.inDays}',
          '${d.inHours.remainder(24)}', '${d.inMinutes.remainder(60)}');
    }
    if (d.inHours > 0) {
      return l10n.durationHoursMinutes(
          '${d.inHours}', '${d.inMinutes.remainder(60)}');
    }
    if (d.inMinutes > 0) return l10n.durationMinutes('${d.inMinutes}');
    return l10n.justNow;
  }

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
    final count = events
        .where((e) => e.eventType == AuditEventType.restartSuccess)
        .length;
    final failed =
        events.where((e) => e.eventType == AuditEventType.restartFailed).length;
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
        button =
            FilledButton(onPressed: onFixShizuku, child: Text(l10n.watchFix));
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
            ? appName(apps.first)
            : l10n.watchAppCount(apps.length);
        noteIsBad = true;
        button = FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: cs.error, foregroundColor: cs.onError),
            onPressed: busy ? null : () => onRestart(stopped),
            child: Text(l10n.watchRestart));
      case WatchState.checking:
        title = loading ? '' : l10n.watchChecking;
      case WatchState.allRunning when revoked > 0:
        title = l10n.accessRevokedCount(revoked);
        note = l10n.watchServicesFine;
        noteIsBad = false;
        button = FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: cs.error, foregroundColor: cs.onError),
            onPressed: onShowRevoked,
            child: Text(l10n.accessFix));
      case WatchState.allRunning:
        // "All" would not be true with some of them out of reach.
        title = unstartable == 0
            ? l10n.watchAllRunning
            : l10n.watchRunning(running);
        note = [
          count == 0 ? l10n.watchNoRestarts : l10n.watchRestarts(count),
          if (failed > 0) l10n.watchFailed(failed),
        ].join('\n');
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
                    _uptime(context, now.difference(checkedAt))),
          if (unstartable > 0) l10n.cardUnstartable(unstartable),
          if (asleep.inMinutes > 0)
            l10n.keeperOff(_uptime(context, asleep))
          else if (shizukuSince != null)
            l10n.watchShizukuUp(
                _uptime(context, now.difference(shizukuSince!))),
        ],
    };

    // A finger on the ring swaps the verdict for what happened then.
    final at = scrub;
    if (at != null) {
      final time = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay(hour: at ~/ 4, minute: at % 4 * 15),
        // The dial is a 24-hour clock, so its readout is too.
        alwaysUse24HourFormat: true,
      );
      final byApp = <String, int>{};
      for (final e in slots[at]) {
        byApp[e.packageName] = (byApp[e.packageName] ?? 0) + 1;
      }
      final names = [
        for (final a in byApp.entries.take(3))
          a.value > 1 ? '${appName(a.key)} ×${a.value}' : appName(a.key),
        if (byApp.length > 3) '+${byApp.length - 3}',
      ];
      final what = names.isEmpty ? l10n.watchNoRestartHere : names.join('\n');
      title = t < 0.5 ? time : '$time · ${names.isEmpty ? what : names.first}';
      note = what;
      noteIsBad =
          slots[at].any((e) => e.eventType == AuditEventType.restartFailed);
      button = null;
      // Nothing can have been restarted while Service Keeper was off.
      if (names.isEmpty) {
        final slotAge =
            ((at - clockSlot(now) - 1) % clockSlotCount + 0.5) / clockSlotCount;
        for (final g in today) {
          final (from, to) = g.ages(now);
          if (slotAge < from - 0.006 || slotAge > to + 0.006) continue;
          title = t < 0.5 ? time : '$time · ${l10n.keeperWasOff}';
          note = '${l10n.keeperWasOff}\n'
              '${_uptime(context, g.length)}, ${gapReason(l10n, g.reason)}';
        }
      }
    }

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final radius = diameter / 2 - 30;
      final centre = Offset(width / 2, top + 24 + diameter / 2);
      final shape = DialShape(
        now: now,
        center: centre,
        radius: radius,
        lineMid: Offset(width / 2, top + 90),
        lineWidth: width - 40,
        t: t,
      );
      // The words leave the ring, then arrive as a title, so they never cross
      // the arc while it is opening.
      final move = t < 0.4 ? 0.0 : 1.0;
      final shown = t < 0.4
          ? (1 - t / 0.25).clamp(0.0, 1.0)
          : ((t - 0.55) / 0.3).clamp(0.0, 1.0);
      final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
      final spread = textScale.clamp(1.0, 1.35);

      // Where the words sit inside the ring, measured from its centre.
      final hasNote = note != null;
      final hasButton = button != null;
      final titleDy = spread *
          (hasNote ? (hasButton ? -30.0 : -12.0) : (hasButton ? -20.0 : 0.0));
      final noteDy = titleDy + 28 * spread;
      final buttonDy = spread * (hasNote ? 32.0 : 24.0);

      final titleStyle = theme.textTheme.headlineSmall!.copyWith(
        fontSize: 22,
        height: 1.15,
        letterSpacing: -0.4,
        color: cs.onSurface,
        fontWeight: FontWeight.w600,
        fontVariations: const [
          FontVariation('opsz', 32),
          FontVariation('wght', 640),
        ],
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      // Larger in the ring than as a title, so it is scaled between the two.
      const ringScale = 1.3;
      final scale = lerpDouble(ringScale, 1, move)!;
      final maxTitle = lerpDouble((radius * 2 - 36) / ringScale,
          width - 20 - 116 - (hasButton ? 104 : 0), move)!;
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
        text: TextSpan(text: title, style: titleStyle),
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
            switchInCurve:
                const Interval(0.4, 1, curve: settleCurve),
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
                  WatchDial(
                    slots: slots,
                    appColors: appColors,
                    shape: shape,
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
                              Text(
                                phrase,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall!.copyWith(
                                    fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (note != null && t < 0.15)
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
                                      style: titleStyle),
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

String gapReason(AppLocalizations l10n, String reason) => switch (reason) {
      'stopped' => l10n.gapStopped,
      'memory' => l10n.gapMemory,
      'crash' => l10n.gapCrash,
      'update' => l10n.gapUpdate,
      'off' => l10n.gapPhoneOff,
      _ => l10n.gapSystem,
    };
