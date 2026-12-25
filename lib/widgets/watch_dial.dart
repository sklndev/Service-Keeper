import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../look.dart';
import '../models/audit_event.dart';
import '../models/dial_shape.dart';
import '../models/watch_summary.dart';

const _overshoot = Cubic(0.34, 1.45, 0.64, 1);

/// The last day's restarts round a 24-hour clock: each spike is a restart, at
/// the time it happened. The ring unrolls into a timeline as [shape] says.
/// Drag along it to read the spikes.
class WatchDial extends StatefulWidget {
  const WatchDial({
    super.key,
    required this.slots,
    required this.shape,
    required this.onScrub,
    required this.semanticLabel,
    this.scrub,
    this.highlight,
    this.watching = true,
    this.busy = false,
    this.alarm = false,
    this.clear = const [],
    this.clearing = 0,
    this.ringLabels = true,
    this.gaps = const [],
    this.appColors,
  });

  /// Paints each spike in the colours of the apps that restarted then, with a
  /// red dot at its end if one failed. Null paints them all alike.
  final Map<String, Color>? appColors;

  /// Stretches, as ages, when Service Keeper itself was not running.
  final List<(double, double)> gaps;

  /// From [clockSlots].
  final List<List<AuditEvent>> slots;
  final DialShape shape;

  /// The quarter hour under a finger, or null when it lifts.
  final ValueChanged<int?> onScrub;
  final String semanticLabel;
  final int? scrub;

  /// Spikes to keep lit while the others step back.
  final Set<int>? highlight;
  final bool watching;

  /// A check is running: a light travels round.
  final bool busy;

  /// Something is stopped.
  final bool alarm;

  /// Ticks near these make way for the words passing over them, by as much as
  /// [clearing], from 0 to 1.
  final List<Rect> clear;
  final double clearing;

  /// Whether the ring shows its hours. The timeline always does.
  final bool ringLabels;

  @override
  State<WatchDial> createState() => _WatchDialState();
}

class _WatchDialState extends State<WatchDial> with TickerProviderStateMixin {
  late final _intro = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700));
  late final _sweep = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  late final _grow = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450), value: 1);
  late final _alarm = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      value: widget.alarm ? 1 : 0);
  late List<double> _from = _levels(widget.slots);
  bool _started = false;

  static List<double> _levels(List<List<AuditEvent>> slots) =>
      [for (final s in slots) math.min(s.length, 5).toDouble()];

  List<double> get _shown {
    final to = _levels(widget.slots);
    final t = _overshoot.transform(_grow.value);
    return [
      for (var i = 0; i < to.length; i++) _from[i] + (to[i] - _from[i]) * t
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
    if (widget.busy) _sweep.repeat();
  }

  @override
  void didUpdateWidget(WatchDial old) {
    super.didUpdateWidget(old);
    final still = MediaQuery.disableAnimationsOf(context);
    final before = _levels(old.slots);
    final after = _levels(widget.slots);
    for (var i = 0; i < after.length; i++) {
      if (before[i] != after[i]) {
        final t = _overshoot.transform(_grow.value);
        _from = [
          for (var j = 0; j < before.length; j++)
            _from[j] + (before[j] - _from[j]) * t
        ];
        if (still) {
          _grow.value = 1;
        } else {
          _grow.forward(from: 0);
        }
        break;
      }
    }
    if (widget.alarm != old.alarm) {
      if (still) {
        _alarm.value = widget.alarm ? 1 : 0;
      } else {
        _alarm.animateTo(widget.alarm ? 1 : 0);
      }
    }
    if (widget.busy && !old.busy) {
      _sweep.repeat();
    } else if (!widget.busy && old.busy) {
      // Finish the turn, so the light lands back on the hand.
      _sweep.forward().whenComplete(() {
        if (mounted && !widget.busy) _sweep.value = 0;
      });
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _sweep.dispose();
    _grow.dispose();
    _alarm.dispose();
    super.dispose();
  }

  bool _onTicks(Offset p) => widget.shape.nearest(p).$2 < 26;

  void _scrubTo(Offset p) {
    var slot = widget.shape.nearest(p).$1;
    // Snap to a nearby spike, because a quarter hour is only a few pixels wide.
    for (final step in const [0, -1, 1, -2, 2]) {
      final near = (slot + step) % clockSlotCount;
      if (widget.slots[near].isNotEmpty) {
        slot = near;
        break;
      }
    }
    if (slot == widget.scrub) return;
    if (widget.slots[slot].isNotEmpty) Haptics.tick();
    widget.onScrub(slot);
  }

  void _release() => widget.onScrub(null);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.labelSmall!.copyWith(
      fontSize: 10,
      letterSpacing: 0.6,
      color: cs.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // Worked out here, not in the builder, which runs for every frame.
    final failed = [
      for (final s in widget.slots)
        s.any((e) => e.eventType == AuditEventType.restartFailed)
    ];
    final bands = widget.appColors == null
        ? null
        : dialBands(widget.slots, widget.appColors!, cs);

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.semanticLabel,
      child: RawGestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.translucent,
        gestures: {
          _TickDrag: GestureRecognizerFactoryWithHandlers<_TickDrag>(
            () => _TickDrag(),
            (r) => r
              ..allows = _onTicks
              // On the ring every direction scrubs. On the line a vertical
              // drag still scrolls the list.
              ..eager = widget.shape.t < 0.5
              ..onDown = ((d) => _scrubTo(d.localPosition))
              ..onUpdate = ((d) => _scrubTo(d.localPosition))
              ..onEnd = ((_) => _release())
              ..onCancel = _release,
          ),
        },
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([_intro, _sweep, _grow, _alarm]),
            builder: (context, _) => CustomPaint(
              size: Size.infinite,
              painter: _DialPainter(
                shape: widget.shape,
                levels: _shown,
                failed: failed,
                bands: bands,
                intro: settleCurve.transform(_intro.value),
                sweep: _sweep.value == 0 && !_sweep.isAnimating
                    ? null
                    : _sweep.value,
                alarm: _alarm.value,
                scrub: widget.scrub,
                highlight: widget.highlight,
                watching: widget.watching,
                clear: widget.clear,
                clearing: widget.clearing,
                ringLabels: widget.ringLabels,
                gaps: widget.gaps,
                colors: cs,
                labelStyle: labelStyle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// For every quarter hour, its apps' colours and the share of the spike each
/// ends at, from the ring outwards.
@visibleForTesting
List<List<(Color, double)>> dialBands(List<List<AuditEvent>> slots,
    Map<String, Color> appColors, ColorScheme cs) {
  final dark = cs.brightness == Brightness.dark;
  // Yellow on white or navy on black would be lost at this size.
  Color legible(Color c) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness(dark
            ? math.max(hsl.lightness, 0.62)
            : math.min(hsl.lightness, 0.46))
        .toColor();
  }

  List<(Color, double)> bands(List<AuditEvent> events) {
    final counts = <String, int>{};
    for (final e in events) {
      counts.update(e.packageName, (n) => n + 1, ifAbsent: () => 1);
    }
    var sum = 0;
    return [
      for (final app in counts.keys.toList()..sort())
        (
          legible(appColors[app] ?? cs.primary),
          (sum += counts[app]!) / events.length
        )
    ];
  }

  return [for (final events in slots) bands(events)];
}

/// Claims a touch on the ticks. Touches anywhere else still scroll.
class _TickDrag extends PanGestureRecognizer {
  bool Function(Offset local) allows = (_) => false;
  bool eager = true;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      allows(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (eager) resolve(GestureDisposition.accepted);
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.shape,
    required this.levels,
    required this.failed,
    required this.bands,
    required this.intro,
    required this.sweep,
    required this.alarm,
    required this.scrub,
    required this.highlight,
    required this.watching,
    required this.clear,
    required this.clearing,
    required this.ringLabels,
    required this.gaps,
    required this.colors,
    required this.labelStyle,
  });

  final DialShape shape;
  final List<double> levels;
  final List<bool> failed;
  final List<List<(Color, double)>>? bands;
  final double intro;
  final double? sweep;
  final double alarm;
  final int? scrub;
  final Set<int>? highlight;
  final bool watching;
  final List<Rect> clear;
  final double clearing;
  final bool ringLabels;
  final List<(double, double)> gaps;
  final ColorScheme colors;
  final TextStyle labelStyle;

  /// Fades what would sit under the words.
  double _clearance(Offset p) {
    var near = 1.0;
    for (final rect in clear) {
      final dx = math.max(0.0, math.max(rect.left - p.dx, p.dx - rect.right));
      final dy = math.max(0.0, math.max(rect.top - p.dy, p.dy - rect.bottom));
      near = math.min(near, math.sqrt(dx * dx + dy * dy) / 14);
    }
    return 1 - (1 - near.clamp(0.08, 1.0)) * clearing;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = shape.k;
    final shrink = 1 - 0.28 * k;

    for (var i = 0; i < clockSlotCount; i++) {
      final age = shape.ageOfSlot(i);
      // The ring draws itself from yesterday round to now.
      final p = ((intro * 1.25 - age) / 0.25).clamp(0.0, 1.0);
      if (p == 0) continue;
      // The oldest three hours fade out ahead of the hand.
      final fade = 0.35 + 0.65 * (age / 0.125).clamp(0.0, 1.0);
      final behind = sweep == null ? 1.0 : (sweep! - age) % 1;
      final lit = behind < 0.16 ? 1 - behind / 0.16 : 0.0;
      final level = levels[i];
      final spike = level > 0.01;
      final major = i % 24 == 0;

      var color = spike
          ? (failed[i] ? colors.error : colors.primary)
          // Only the hours up to now turn red while something is stopped. The
          // rest of the day is history.
          : Color.lerp(
              colors.outline.withValues(alpha: major ? 1 : 0.8),
              colors.error.withValues(alpha: 0.75),
              alarm * ((age - 0.9) / 0.1).clamp(0.0, 1.0),
            )!;
      if (!watching) color = colors.outlineVariant;
      // Not the restart colour, so a check doesn't read as new restarts.
      if (lit > 0) color = Color.lerp(color, colors.onSurface, lit)!;

      final (foot, out) = shape.at(age);
      final length =
          (spike ? 7 + 4.6 * level : (major ? 10.0 : 7.0)) * shrink * p +
              3 * lit;
      final start = major && !spike ? foot - out * (3 * shrink) : foot;
      if (!spike && gaps.any((g) => age >= g.$1 && age <= g.$2)) {
        continue; // Nothing was being counted then.
      }
      final quiet = spike && highlight != null && !highlight!.contains(i);
      final strength = fade *
          p *
          (watching ? 1 : 0.6) *
          (quiet ? 0.25 : 1) *
          _clearance(foot + out * (length / 2));
      final pen = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = spike ? 3.5 - 0.6 * k : (major ? 2 : 1.5 - 0.35 * k);
      final apps = spike && watching ? bands?.elementAt(i) : null;
      if (apps == null || apps.isEmpty) {
        canvas.drawLine(start, start + out * length,
            pen..color = color.withValues(alpha: color.a * strength));
        continue;
      }
      // One line per app, the longest first so the shorter ones cover it. They
      // would show through each other if faded, so blend their colours instead.
      for (final (appColor, end) in apps.reversed) {
        final shown =
            lit > 0 ? Color.lerp(appColor, colors.onSurface, lit)! : appColor;
        canvas.drawLine(
            start,
            start + out * (length * end),
            pen
              ..strokeWidth = 4 - 0.6 * k
              ..color = Color.lerp(colors.surface, shown, strength)!);
      }
      if (failed[i]) {
        canvas.drawCircle(start + out * (length + 5.5 * shrink), 1.9 - 0.3 * k,
            Paint()..color = colors.error.withValues(alpha: strength));
      }
    }

    // Where the ticks stop, a dotted track says nobody was watching.
    for (final (from, to) in gaps) {
      final mid = (from + to) / 2;
      // Short ones still have to be findable.
      final half = math.max((to - from) / 2, 0.006);
      final start = math.max(0.0, mid - half);
      final end = math.min(1.0, mid + half);
      final dots = math.max(2, ((end - start) * clockSlotCount * 1.6).round());
      for (var i = 0; i <= dots; i++) {
        final age = start + (end - start) * i / dots;
        if (age > intro) break;
        final (foot, out) = shape.at(age);
        final at = foot + out * (3.5 * shrink);
        canvas.drawCircle(
          at,
          1.7 - 0.3 * k,
          Paint()..color = colors.tertiary.withValues(alpha: _clearance(at)),
        );
      }
    }

    // A small dial keeps only top and bottom, to leave room for the words.
    final hours = k >= 0.5
        ? const [0, 6, 12, 18]
        : !ringLabels
            ? const <int>[]
            : shape.radius < 90
                ? const [0, 12]
                : const [0, 6, 12, 18];
    for (final hour in hours) {
      final age = shape.ageOfTime(hour * 60);
      // A label gives way while the hand passes over it.
      if (watching && (age < 0.035 || age > 0.965)) continue;
      final (foot, out) = shape.at(age);
      final at = foot - out * 13;
      final text = TextPainter(
        text: TextSpan(
          text: hour.toString().padLeft(2, '0'),
          style: labelStyle.copyWith(
              color:
                  labelStyle.color!.withValues(alpha: intro * _clearance(at))),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }

    void hand(double age, Color color) {
      final (foot, out) = shape.at(age);
      final paint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2
        ..color =
            color.withValues(alpha: color.a * _clearance(foot - out * 12));
      // Inside the ring, so it never hides a new spike.
      // Shorter when large text crowds the middle.
      final reach = ringLabels || k > 0.5 ? 19 - 10 * k : 11.0;
      canvas.drawLine(foot - out * reach, foot - out * 8, paint);
      canvas.drawCircle(foot - out * 8, 3, paint);
    }

    if (scrub != null) hand(shape.ageOfSlot(scrub!), colors.onSurface);
    if (watching) {
      // Sweeps a full turn during the intro and lands on now.
      final now = shape.ageOfTime(shape.now.hour * 60 + shape.now.minute);
      hand(
          now - (1 - intro),
          Color.lerp(colors.onSurface, colors.error, alarm)!
              .withValues(alpha: scrub == null ? 1 : 0.35));
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) => true;
}
