import 'watch_summary.dart';

/// A stretch when Service Keeper itself was not running, written natively by
/// KeeperGaps.kt.
class KeeperGap {
  const KeeperGap(this.from, this.to, this.reason);

  final DateTime from, to;

  /// "stopped", "memory", "crash", "update", "off", "system" or "unknown".
  final String reason;

  Duration get length => to.difference(from);

  static List<KeeperGap> parse(String? raw) => [
        for (final line in (raw ?? '').split('\n'))
          if (line.split(',') case [final from, final to, final reason])
            if ((int.tryParse(from), int.tryParse(to))
                case (final f?, final t?))
              KeeperGap(DateTime.fromMillisecondsSinceEpoch(f),
                  DateTime.fromMillisecondsSinceEpoch(t), reason),
      ];

  /// The part inside the 24 hours up to [now], or null.
  KeeperGap? within(DateTime now) {
    final start = clockStart(now);
    if (!to.isAfter(start) || !from.isBefore(now)) return null;
    return KeeperGap(from.isBefore(start) ? start : from,
        to.isAfter(now) ? now : to, reason);
  }

  /// Where it sits on the dial, as ages from 0, a day ago, to 1, now.
  (double, double) ages(DateTime now) {
    final start = clockStart(now);
    double age(DateTime at) =>
        (at.difference(start).inSeconds / (clockSlotCount * 900)).clamp(0, 1);
    return (age(from), age(to));
  }
}
