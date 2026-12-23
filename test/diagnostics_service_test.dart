import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/services/diagnostics_service.dart';

const _pkg = 'com.example.app';

void main() {
  test('parses process exit reasons', () {
    const output = '''
        ApplicationExitInfo #0:
          timestamp=2026-12-23 07:07:40.587 pid=13157 realUid=10494 user=0
          process=com.example.app reason=10 (USER REQUESTED) subreason=24 (KILL BACKGROUND) status=0
          importance=400 pss=0.00 rss=126MB state=empty trace=null
          description=kill background
          anrInfo=null
        ApplicationExitInfo #1:
          timestamp=2026-12-22 18:56:21.105 pid=15916 realUid=10494 user=0
          process=com.example.app:remote reason=13 (OTHER KILLS BY SYSTEM) subreason=2011 (UNKNOWN) status=0
          description=o-kill(11)
''';
    expect(DiagnosticsService.parseExitReasons(output), [
      '2026-12-23 07:07:40.587  com.example.app  10 (USER REQUESTED) subreason=24 (KILL BACKGROUND)  kill background',
      '2026-12-22 18:56:21.105  com.example.app:remote  13 (OTHER KILLS BY SYSTEM) subreason=2011 (UNKNOWN)  o-kill(11)',
    ]);
  });

  group('filterSystemLog', () {
    const kill = 'I/ActivityManager: Killing 1:$_pkg/u0a1 (adj 706): cached';
    const mine =
        'I/ActivityManager: Force stopping service ServiceRecord{5c u0 $_pkg/.BarService c:x}';
    const other =
        'W/ActivityManager: Permission Denial: Accessing service $_pkg/.IabService from pid=1';

    test('keeps the reported service and process lines only', () {
      expect(
          DiagnosticsService.filterSystemLog(
              [kill, mine, other, 'unrelated'].join('\n'),
              _pkg,
              '$_pkg.BarService'),
          [kill, mine]);
    });

    test('keeps every service for an app report, newest 40 lines', () {
      expect(DiagnosticsService.filterSystemLog('$mine\n$other', _pkg),
          [mine, other]);
      final many = [for (var i = 0; i < 50; i++) '$i $_pkg'].join('\n');
      final log = DiagnosticsService.filterSystemLog(many, _pkg);
      expect(log, hasLength(40));
      expect(log.last, '49 $_pkg');
    });

    test('ignores other apps whose name starts with this package', () {
      expect(
          DiagnosticsService.filterSystemLog(
              '$kill\nKilling 2:$_pkg.beta/u0a2 (adj 9): x\nKilling 3:my.$_pkg/u0a3 (adj 9): x\nstopped $_pkg.',
              _pkg),
          [kill, 'stopped $_pkg.']);
    });

    test('removes intent data', () {
      expect(
          DiagnosticsService.filterSystemLog(
              'Intent { dat=tel:0123456789 pkg=$_pkg }', _pkg),
          ['Intent { dat=[removed] pkg=$_pkg }']);
    });
  });

  test('fitForPrefill keeps the newest log lines, then drops sections', () {
    final log = [for (var i = 0; i < 40; i++) 'line $i ${'x' * 30}'].join('\n');
    final body =
        '## Report\n### Environment\nok\n### System Log\n```\n$log\n```\n';
    final fitted = DiagnosticsService.fitForPrefill(body, 1000);
    expect(fitted, contains('### Environment\nok\n### System Log\n```\nline '));
    expect(fitted, contains('line 39'));
    expect(fitted, isNot(contains('line 0 ')));
    expect(Uri.encodeQueryComponent(fitted).length, lessThanOrEqualTo(1000));

    final tiny = DiagnosticsService.fitForPrefill(body, 180);
    expect(tiny, contains('### Environment\nok'));
    expect(tiny, isNot(contains('### System Log')));

    final flat = DiagnosticsService.fitForPrefill('🔥' * 5000, 1000);
    expect(Uri.encodeQueryComponent(flat).length, lessThanOrEqualTo(1000));
  });
}
