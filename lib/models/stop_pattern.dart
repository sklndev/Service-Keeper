import 'dart:math' as math;

import 'audit_event.dart';
import 'watch_summary.dart';

/// An app that keeps being stopped at about the same time of day.
class StopPattern {
  const StopPattern(this.packageName, this.minute, this.days, this.of);

  final String packageName;

  /// Minutes from midnight, to the nearest five.
  final int minute;

  /// On how many days, and of how many looked at.
  final int days, of;
}

/// The clearest one in the week up to [now], or null. An app that stops all day
/// long has none: the hour has to stand out.
StopPattern? findPattern(Iterable<AuditEvent> events, DateTime now) {
  // Local midnights, so that a clock change does not shift the days before it.
  double minutes(DateTime t) =>
      calendarDaysBetween(now, t) * 1440.0 + t.hour * 60 + t.minute;

  final until = minutes(now);
  final stops = <String, Set<int>>{};
  var first = until;
  for (final e in events) {
    final at = minutes(e.timestamp);
    if (at > until || at <= until - 7 * 1440) continue;
    first = math.min(first, at);
    if (e.eventType != AuditEventType.detectedStopped) continue;
    // An app's services stop together, which is one stop.
    (stops[e.packageName] ??= {}).add((at / 5).round() * 5);
  }
  final of = ((until - first) / 1440).ceil().clamp(1, 7);

  StopPattern? best;
  var bestShare = 0.0;
  for (final MapEntry(:key, :value) in stops.entries) {
    for (var start = 0; start < 1440; start += 15) {
      final inside = [
        for (final at in value)
          if ((at - start) % 1440 < 60) at
      ];
      final days = {for (final at in inside) ((at - start) / 1440).floor()};
      if (days.length < 3 || days.length * 2 < of) continue;
      // One hour of the day would get a 24th by chance.
      final share = inside.length / value.length;
      if (share < 4 / 24) continue;
      if (days.length > (best?.days ?? 0) ||
          days.length == best?.days && share > bestShare) {
        final offsets = [for (final at in inside) (at - start) % 1440]..sort();
        best = StopPattern(key, (start + offsets[offsets.length ~/ 2]) % 1440,
            days.length, of);
        bestShare = share;
      }
    }
  }
  return best;
}
