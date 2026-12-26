import 'dart:async';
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
    this.outages = const [],
    this.appColors,
    this.onPan,
  });

  /// Moves a stretched line by a share of the day. True once the finger lifts.
  final void Function(double ages, bool done)? onPan;

  /// Paints each spike in the colours of the apps that restarted then, with a
  /// red dot at its end if one failed. Null paints them all alike.
  final Map<String, Color>? appColors;

  /// Stretches, as ages, when Service Keeper itself was not running.
  final List<(double, double)> gaps;

  /// Stretches, as ages, when something was down.
  final List<(double, double)> outages;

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
    _linger?.cancel();
    _intro.dispose();
    _sweep.dispose();
    _grow.dispose();
    _alarm.dispose();
    super.dispose();
  }

  bool _onTicks(Offset p) => widget.shape.nearest(p).$2 < 26;

  void _scrubTo(Offset p) {
    _linger?.cancel();
    var slot = widget.shape.nearest(p).$1;
    // Snap to a nearby spike, because a quarter hour is only a few pixels wide.
    final reach = widget.shape.stretch > 3 ? 1 : 5;
    for (final step in const [0, -1, 1, -2, 2].take(reach)) {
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

  Timer? _linger;

  void _release() {
    _linger?.cancel();
    widget.onScrub(null);
  }

  /// A tap leaves its answer up long enough to read.
  void _tapped() {
    _linger?.cancel();
    _linger = Timer(const Duration(seconds: 4), () {
      if (mounted) widget.onScrub(null);
    });
  }

  DateTime _downAt = DateTime.now();

  void _lift() => DateTime.now().difference(_downAt).inMilliseconds < 250
      ? _tapped()
      : _release();

  bool get _onLine => widget.shape.t >= 0.5;

  bool _onStrip(Offset p) =>
      _onLine && (p.dy - widget.shape.lineMid.dy + 4).abs() < 28;

  bool get _pans => widget.shape.stretch > 1 && widget.onPan != null;

  double _ages(double dx) =>
      -dx / (widget.shape.lineWidth * widget.shape.stretch);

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
              ..allows = ((p) => !_onLine && _onTicks(p))
              ..onDown = ((d) {
                _downAt = DateTime.now();
                _scrubTo(d.localPosition);
              })
              ..onUpdate = ((d) => _scrubTo(d.localPosition))
              ..onEnd = ((_) => _lift())
              ..onCancel = _lift,
          ),
          _StripTap: GestureRecognizerFactoryWithHandlers<_StripTap>(
            () => _StripTap(),
            (r) => r
              ..allows = _onStrip
              ..onTapUp = ((d) {
                _scrubTo(d.localPosition);
                _tapped();
              }),
          ),
          _StripDrag: GestureRecognizerFactoryWithHandlers<_StripDrag>(
            () => _StripDrag(),
            (r) => r
              ..allows = _onStrip
              // Moves less than the page needs, so the tabs don't take it. A
              // vertical drag still scrolls the list.
              ..gestureSettings = const DeviceGestureSettings(touchSlop: 7)
              ..onStart = ((d) {
                if (!_pans) _scrubTo(d.localPosition);
              })
              ..onUpdate = ((d) {
                _pans
                    ? widget.onPan!(_ages(d.delta.dx), false)
                    : _scrubTo(d.localPosition);
              })
              ..onEnd = ((d) {
                // Coasts on, as far as the flick would carry it.
                _pans
                    ? widget.onPan!(
                        _ages(d.velocity.pixelsPerSecond.dx * 0.2), true)
                    : _release();
              }),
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
                outages: widget.outages,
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

  @override
  bool isPointerAllowed(PointerEvent event) =>
      allows(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _StripTap extends TapGestureRecognizer {
  bool Function(Offset local) allows = (_) => false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      allows(event.localPosition) && super.isPointerAllowed(event);
}

class _StripDrag extends HorizontalDragGestureRecognizer {
  bool Function(Offset local) allows = (_) => false;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      allows(event.localPosition) && super.isPointerAllowed(event);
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
    required this.outages,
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
  final List<(double, double)> gaps, outages;
  final ColorScheme colors;
  final TextStyle labelStyle;

  /// Fades what would sit under the words. A number goes completely, because
  /// half of one looks like dirt.
  double _clearance(Offset p, {bool number = false}) {
    var near = 1.0;
    for (final rect in clear) {
      final dx = math.max(0.0, math.max(rect.left - p.dx, p.dx - rect.right));
      final dy = math.max(0.0, math.max(rect.top - p.dy, p.dy - rect.bottom));
      near = math.min(near, math.sqrt(dx * dx + dy * dy) / 14);
    }
    final shown =
        number ? (near * 2 - 1).clamp(0.0, 1.0) : near.clamp(0.08, 1.0);
    return 1 - (1 - shown) * clearing;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = shape.k;
    final shrink = 1 - 0.28 * k;
    final wide = shape.stretch;
    final hourStep = wide >= 4 ? 1 : (wide >= 2 ? 3 : 6);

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
      final major = i % (hourStep * 4) == 0;

      var color = spike
          ? (failed[i] ? colors.error : colors.primary)
          : colors.outline.withValues(alpha: major ? 1 : 0.8);
      if (!watching) color = colors.outlineVariant;
      // Not the restart colour, so a check doesn't read as new restarts.
      if (lit > 0) color = Color.lerp(color, colors.onSurface, lit)!;

      final (foot, out) = shape.at(age);
      final inView = shape.inView(foot);
      if (inView == 0) continue;
      final length =
          (spike ? 7 + 4.6 * level : (major ? 10.0 : 7.0)) * shrink * p +
              3 * lit;
      final start = major && !spike ? foot - out * (3 * shrink) : foot;
      if (!spike && gaps.any((g) => age >= g.$1 && age <= g.$2)) {
        continue; // Nothing was being counted then.
      }
      final quiet = spike && highlight != null && !highlight!.contains(i);
      final strength = fade *
          inView *
          p *
          (watching ? 1 : 0.85) *
          (quiet ? 0.25 : 1) *
          _clearance(foot + out * (length / 2));
      final pen = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = spike ? 3.5 - 0.6 * k : (major ? 2 : 1.5 - 0.35 * k);
      // Told by its shape as well, for eyes that can't tell the colours apart.
      void endDot() {
        if (!failed[i]) return;
        canvas.drawCircle(start + out * (length + 5.5 * shrink), 1.9 - 0.3 * k,
            Paint()..color = colors.error.withValues(alpha: strength));
      }

      final apps = spike && watching ? bands?.elementAt(i) : null;
      if (apps == null || apps.isEmpty) {
        canvas.drawLine(start, start + out * length,
            pen..color = color.withValues(alpha: color.a * strength));
        endDot();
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
      endDot();
    }

    // Outside the ring is what Service Keeper did. Inside it, and as long as it
    // took, is the time without protection.
    final inside = 8 - 2.5 * k; // On the ring, in line with the hand's end.
    for (final (from, to) in outages) {
      final mid = (from + to) / 2;
      final half = math.max((to - from) / 2, 0.0015);
      final end = math.min(mid + half, intro);
      var age = math.max(0.0, mid - half);
      final step = 0.004 / wide;
      final path = Path();
      var down = false;
      while (age <= end) {
        final (foot, out) = shape.at(age);
        final at = foot - out * inside;
        if (shape.inView(foot) == 0) {
          down = false;
        } else if (down) {
          path.lineTo(at.dx, at.dy);
        } else {
          // A point this short would draw nothing.
          path
            ..moveTo(at.dx, at.dy)
            ..relativeLineTo(0.01, 0);
          down = true;
        }
        if (age == end) break;
        age = math.min(age + step, end);
      }
      final (foot, out) = shape.at(mid);
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 3.5
            ..color = colors.error.withValues(
                alpha: (watching ? 1 : 0.5) * _clearance(foot - out * inside)));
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
        if (shape.inView(foot) == 0) continue;
        canvas.drawCircle(
          at,
          1.7 - 0.3 * k,
          Paint()..color = colors.tertiary.withValues(alpha: _clearance(at)),
        );
      }
    }

    // A small dial keeps only top and bottom, to leave room for the words.
    final hours = k >= 0.5
        ? [for (var h = 0; h < 24; h += hourStep) h]
        : !ringLabels
            ? const <int>[]
            : shape.radius < 90
                ? const [0, 12]
                : const [0, 6, 12, 18];
    for (final hour in hours) {
      final age = shape.ageOfSlot(hour * 4);
      // A label gives way while the hand passes over it.
      if (watching && (age < 0.035 / wide || age > 1 - 0.035 / wide)) continue;
      final (foot, out) = shape.at(age);
      if (shape.inView(foot) < 1) continue;
      // Further in at the sides, where numbers reach towards the outages.
      final at = foot - out * (16.5 - 3.5 * k + 3 * out.dx.abs());
      final text = TextPainter(
        text: TextSpan(
          text: hour.toString().padLeft(2, '0'),
          style: labelStyle.copyWith(
              color: labelStyle.color!
                  .withValues(alpha: intro * _clearance(at, number: true))),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }

    void hand(double age, Color color) {
      final (foot, out) = shape.at(age);
      if (shape.inView(foot) == 0) return;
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
