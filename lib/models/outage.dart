import 'audit_event.dart';
import 'keeper_gap.dart';

/// A stretch in which a service was down, from when that was noticed until it
/// ran again. It may have stopped a little earlier.
class Outage {
  const Outage(this.packageName, this.serviceClass, this.from, this.to,
      {this.open = false});

  final String packageName, serviceClass;
  final DateTime from, to;

  /// It is still down.
  final bool open;

  Duration get length => to.difference(from);

  /// Shorter than this it was only a restart.
  bool get matters => length.inSeconds >= 60;

  /// Where it sits on the dial that ends at [now], or null.
  (double, double)? ages(DateTime now) =>
      KeeperGap(from, to, '').within(now)?.ages(now);
}

/// Reads [events] for the times services were down. [stopped] holds the ones
/// that are down right now, as "package/class".
///
/// Nothing records a service that came back by itself, so an outage never
/// claims more than was seen: it ends at the last sighting unless a restart
/// followed within [patience], the longest time between two checks.
List<Outage> outagesIn(Iterable<AuditEvent> events,
    {required DateTime now,
    Set<String> stopped = const {},
    Duration patience = const Duration(hours: 1)}) {
  final perService = <String, List<AuditEvent>>{};
  for (final e in events) {
    (perService['${e.packageName}/${e.serviceClass}'] ??= []).add(e);
  }
  final outages = <Outage>[];
  for (final MapEntry(:key, :value) in perService.entries) {
    value.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    DateTime? from;
    var seen = now;
    void end(DateTime to, {bool open = false}) {
      final e = value.first;
      outages.add(Outage(e.packageName, e.serviceClass, from!, to, open: open));
      from = null;
    }

    for (final e in value) {
      final late = from != null && e.timestamp.difference(seen) > patience;
      if (late) end(seen);
      switch (e.eventType) {
        case AuditEventType.detectedStopped:
          from ??= e.timestamp;
          seen = e.timestamp;
        case AuditEventType.restartFailed:
          seen = e.timestamp;
        case AuditEventType.restartSuccess ||
              AuditEventType.disabled ||
              AuditEventType.removed:
          if (from != null) end(e.timestamp);
        default:
      }
    }
    if (from != null) {
      final down = stopped.contains(key);
      end(down ? now : seen, open: down);
    }
  }
  return outages..sort((a, b) => a.from.compareTo(b.from));
}

/// How long anything was down, counting services that were down together once.
Duration downtime(Iterable<Outage> outages) {
  var total = Duration.zero;
  DateTime? until;
  for (final o in outages.where((o) => o.matters).toList()
    ..sort((a, b) => a.from.compareTo(b.from))) {
    final from = until != null && until.isAfter(o.from) ? until : o.from;
    if (o.to.isAfter(from)) total += o.to.difference(from);
    if (until == null || o.to.isAfter(until)) until = o.to;
  }
  return total;
}
