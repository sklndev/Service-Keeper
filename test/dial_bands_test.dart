import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/audit_event.dart';
import 'package:service_keeper/widgets/watch_dial.dart';

AuditEvent _event(String pkg) => AuditEvent(
      timestamp: DateTime(2026),
      packageName: pkg,
      serviceClass: 'S',
      displayLabel: 'S',
      eventType: AuditEventType.restartSuccess,
    );

void main() {
  test('a spike is shared between the apps that restarted', () {
    const yellow = Color(0xFFFFEB3B);
    final cs = ColorScheme.fromSeed(seedColor: Colors.teal);
    final bands = dialBands([
      [],
      [_event('b'), _event('a'), _event('b'), _event('b')],
    ], {
      'a': yellow
    }, cs);

    expect(bands[0], isEmpty);
    expect(bands[1].map((b) => b.$2), [0.25, 1.0]);
    // Yellow is darkened on a light page. An app without a colour gets the
    // theme's.
    expect(
        bands[1][0].$1.computeLuminance(), lessThan(yellow.computeLuminance()));
    expect(HSLColor.fromColor(bands[1][1].$1).hue,
        closeTo(HSLColor.fromColor(cs.primary).hue, 2));
  });
}
