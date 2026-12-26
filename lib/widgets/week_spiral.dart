import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/audit_event.dart';
import '../models/watch_summary.dart';

/// Restarts at one quarter hour of one day.
typedef WeekMark = ({double age, int count, bool failed, Color? color});

/// The last week on one line that winds inwards, a turn for each day with today
/// outermost. Every turn has the dial's hours, so what happens at the same time
/// each day lines up as a spoke.
///
/// Ages are in days: 0 is now, 7 a week ago. [wound] 0 is the dial's own ring.
class WeekSpiral extends CustomPainter {
  WeekSpiral({
    required this.now,
    required this.centre,
    required this.radius,
    required this.wound,
    required this.marks,
    required this.outages,
    required this.gaps,
    required this.spoke,
    required this.picked,
    required this.colors,
    required this.labels,
    required this.weekdays,
  });

  final DateTime now;
  final Offset centre;
  final double radius, wound;
  final List<WeekMark> marks;
  final List<(double, double)> outages, gaps;

  /// Minutes from midnight to light up, or null.
  final int? spoke;

  /// The age under a finger.
  final double? picked;
  final ColorScheme colors;
  final TextStyle labels;

  /// One letter each, from Sunday.
  final List<String> weekdays;

  static const turns = 7;

  double get pitch => (radius - 24) / turns;

  static double angleOf(int minute) =>
      minute / 1440 * 2 * math.pi - math.pi / 2;

  Offset _at(double age, [double off = 0]) {
    final angle = angleOf(now.hour * 60 + now.minute) - age * 2 * math.pi;
    return centre +
        Offset(math.cos(angle), math.sin(angle)) *
            (radius - pitch * age * wound + off);
  }

  /// The mark nearest to [p], if a finger there could mean it.
  WeekMark? markAt(Offset p) {
    WeekMark? best;
    var distance = 26.0;
    for (final m in marks) {
      final d = (_at(m.age) - p).distance;
      if (d < distance) {
        distance = d;
        best = m;
      }
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (wound == 0) return;
    // The ring is the first turn. The rest winds in behind it.
    final shown = 1 + (turns - 1) * wound;
    final arrive = (wound * 3 - 1).clamp(0.0, 1.0);

    Path along(double from, double to) {
      final path = Path();
      final steps = math.max(1, ((to - from) * 120).ceil());
      for (var i = 0; i <= steps; i++) {
        final p = _at(from + (to - from) * i / steps);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      return path;
    }

    // It lights up once the turns are in place.
    final lit = ((wound - 0.7) / 0.3).clamp(0.0, 1.0);
    if (spoke case final minute? when lit > 0) {
      const half = math.pi / 24 + 0.03;
      final rect = Rect.fromCircle(center: centre, radius: radius + 12);
      canvas.drawPath(
        Path()
          ..moveTo(centre.dx, centre.dy)
          ..arcTo(rect, angleOf(minute) - half, half * 2, false)
          ..close(),
        Paint()
          ..shader = RadialGradient(colors: [
            colors.primary.withValues(alpha: 0.05 * lit),
            colors.primary.withValues(alpha: 0.3 * lit),
          ]).createShader(rect),
      );
    }

    // No line where nobody was watching.
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = colors.outline.withValues(alpha: 0.5 * arrive);
    var from = 0.0;
    for (final (start, end) in [...gaps, (shown, shown)]) {
      if (start > from) {
        canvas.drawPath(along(from, math.min(start, shown)), track);
      }
      from = math.max(from, end);
      if (from >= shown) break;
    }

    final down = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..color = colors.error.withValues(alpha: arrive);
    for (final (start, end) in outages) {
      if (start < shown) {
        canvas.drawPath(
            along(start, math.min(math.max(end, start + 0.002), shown)), down);
      }
    }

    for (final m in marks) {
      // Each pops up as the line reaches it, a little too large at first.
      final p = ((shown - m.age) * 5).clamp(0.0, 1.0) * arrive;
      if (p == 0) continue;
      final size = (2 + 0.45 * math.min(m.count, 5)) *
          Curves.easeOutBack.transform(p.toDouble());
      final at = _at(m.age);
      final color = m.failed ? colors.error : m.color ?? colors.primary;
      // What the spoke is about steps forward, or what a finger is on.
      final minute = (now.hour * 60 + now.minute - m.age * 1440) % 1440;
      final off =
          spoke == null ? 0.0 : ((minute - spoke! + 720) % 1440 - 720).abs();
      final faint = picked != null ? picked != m.age : off > 40 && lit > 0;
      // Sits on the line without touching it.
      canvas
        ..drawCircle(at, size + 1.4, Paint()..color = colors.surface)
        ..drawCircle(
            at,
            size,
            Paint()
              ..color = color.withValues(
                  alpha: faint && !m.failed
                      ? 1 - 0.45 * (picked != null ? 1 : lit)
                      : 1));
      if (m.failed) {
        // Hollow, for eyes that can't tell the colours apart.
        canvas.drawCircle(at, size * 0.45, Paint()..color = colors.surface);
      }
      if (picked == m.age) {
        canvas.drawCircle(
            at,
            size + 4,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = colors.onSurface);
      }
    }

    // Each turn's day, where it begins.
    for (var day = 0; day < turns; day++) {
      final midnight = DateTime(now.year, now.month, now.day - day);
      final age = now.difference(midnight).inMinutes / 1440 - 0.012;
      final shownDay = ((shown - age) * 4).clamp(0.0, 1.0) * arrive;
      if (age < 0.05 || shownDay == 0) continue;
      final letter = TextPainter(
        text: TextSpan(
            text: weekdays[midnight.weekday % 7],
            style: labels.copyWith(
                fontWeight: FontWeight.w700,
                color: labels.color!.withValues(alpha: shownDay))),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = _at(age);
      canvas.drawCircle(at, letter.height / 2,
          Paint()..color = colors.surface.withValues(alpha: shownDay));
      letter.paint(canvas, at - Offset(letter.width / 2, letter.height / 2));
      letter.dispose();
    }

    // Now, at the outer end.
    final end = _at(0);
    final hand = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = colors.onSurface.withValues(alpha: arrive);
    canvas
      ..drawLine(_at(0, 4), _at(0, 13), hand)
      ..drawCircle(end + (_at(0, 4) - end), 3, hand);

    for (final hour in const [0, 6, 12, 18]) {
      final text = TextPainter(
        text: TextSpan(
            text: '$hour'.padLeft(2, '0'),
            style: labels.copyWith(
                color: labels.color!.withValues(alpha: arrive))),
        textDirection: TextDirection.ltr,
      )..layout();
      final angle = angleOf(hour * 60);
      final at =
          centre + Offset(math.cos(angle), math.sin(angle)) * (radius + 20);
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(WeekSpiral old) => true;
}

/// Restarts of the week up to [now], by quarter hour.
List<WeekMark> weekMarks(Iterable<AuditEvent> events, DateTime now,
    {Map<String, Color>? appColors}) {
  final slots = <int, List<AuditEvent>>{};
  for (final e in events) {
    if (e.eventType != AuditEventType.restartSuccess &&
        e.eventType != AuditEventType.restartFailed) {
      continue;
    }
    final age = now.difference(e.timestamp).inMinutes;
    if (age < 0 || age >= WeekSpiral.turns * 1440) continue;
    (slots[age * clockSlotCount ~/ 1440] ??= []).add(e);
  }
  return [
    for (final e in slots.values)
      (
        age: now.difference(e.first.timestamp).inSeconds / 86400,
        count: e.length,
        failed: e.any((e) => e.eventType == AuditEventType.restartFailed),
        color: appColors?[e.first.packageName]
      )
  ];
}
