import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/keeper_gap.dart';

void main() {
  test('reads what the native side writes and skips damage', () {
    final gaps = KeeperGap.parse('1000,61000,off\nrubbish\n5,x,off\n');
    expect(gaps, hasLength(1));
    expect(gaps.single.length, const Duration(minutes: 1));
    expect(gaps.single.reason, 'off');
    expect(KeeperGap.parse(null), isEmpty);
  });

  test('only the last day counts, placed where the dial puts it', () {
    final now = DateTime(2026, 5, 2, 12, 5);
    KeeperGap gap(DateTime a, DateTime b) => KeeperGap(a, b, 'off');

    expect(gap(DateTime(2026, 5, 1, 1), DateTime(2026, 5, 1, 2)).within(now),
        isNull);
    final cut = gap(DateTime(2026, 5, 1, 1), DateTime(2026, 5, 2, 0, 15))
        .within(now)!;
    expect(cut.from, DateTime(2026, 5, 1, 12, 15));
    final (from, to) = cut.ages(now);
    expect(from, 0);
    expect(to, closeTo(0.5, 0.001));
  });
}
