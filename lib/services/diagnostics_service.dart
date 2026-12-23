import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/audit_event.dart';
import '../models/monitored_service.dart';
import 'database_service.dart';
import 'shizuku_service.dart';
import 'storage_service.dart';

class DiagnosticsReportService {
  final String displayLabel;
  final String serviceClass;
  final bool isMonitored;
  final bool isEnabled;
  final bool notificationsEnabled;
  final DateTime? lastRestarted;

  const DiagnosticsReportService({
    required this.displayLabel,
    required this.serviceClass,
    required this.isMonitored,
    required this.isEnabled,
    required this.notificationsEnabled,
    this.lastRestarted,
  });
}

class DiagnosticsService {
  static const _githubIssueUrl =
      'https://github.com/shaunkleyn/Service-Keeper/issues/new';
  static const _prefillSoftLimit = 6500;

  final ShizukuService _shizuku;
  final DatabaseService _db;

  DiagnosticsService(this._shizuku, this._db);

  Future<String> buildServiceReport(
      MonitoredService service, String appName) async {
    final buf = StringBuffer();

    buf.writeln('## Service Issue Report');
    buf.writeln();
    _appendIntro(buf);

    buf.writeln('### Service Details');
    buf.writeln('| Field | Value |');
    buf.writeln('|---|---|');
    buf.writeln('| App | $appName |');
    buf.writeln('| Package | `${service.packageName}` |');
    buf.writeln('| Service | ${service.displayLabel} |');
    buf.writeln('| Class | `${service.serviceClass}` |');
    final status = service.wasRunning == null
        ? 'Unknown'
        : (service.wasRunning! ? '✅ Running' : '❌ Not Running');
    buf.writeln('| Last Known Status | $status |');
    buf.writeln('| Check Interval | Every ${service.intervalMinutes}m |');
    buf.writeln(
        '| App Restart Enabled | ${service.appRestartEnabled ? 'Yes' : 'No'} |');
    buf.writeln('| Monitoring Enabled | ${service.enabled ? 'Yes' : 'No'} |');
    if (service.lastChecked != null) {
      buf.writeln(
          '| Last Checked | ${service.lastChecked!.toIso8601String()} |');
    }
    if (service.lastRestarted != null) {
      buf.writeln(
          '| Last Restarted | ${service.lastRestarted!.toIso8601String()} |');
    }
    buf.writeln();

    await _appendDeviceInfo(buf, service.packageName);

    await _appendDiagnostics(buf, service.packageName, service.serviceClass);

    return buf.toString();
  }

  Future<String> buildAppReport(
      String pkg, String appName, List<MonitoredService> services) async {
    final buf = StringBuffer();

    buf.writeln('## App Issue Report');
    buf.writeln();
    _appendIntro(buf);

    buf.writeln('### App: $appName');
    buf.writeln('**Package:** `$pkg`  ');
    buf.writeln('**Services monitored:** ${services.length}');
    buf.writeln();

    await _appendDeviceInfo(buf, pkg);

    buf.writeln('### Monitored Services');
    for (final s in services) {
      final dot = s.wasRunning == null ? '⚪' : (s.wasRunning! ? '🟢' : '🔴');
      buf.writeln('- $dot **${s.displayLabel}**');
      buf.writeln('  `${s.serviceClass}`');
      if (s.lastRestarted != null) {
        buf.writeln('  Last restarted: ${s.lastRestarted!.toIso8601String()}');
      }
    }
    buf.writeln();

    await _appendDiagnostics(buf, pkg);

    return buf.toString();
  }

  Future<String> buildExternalServiceReport({
    required String reportType,
    required String packageName,
    required String appName,
    required String serviceClass,
    required bool isMonitored,
    required bool isEnabled,
    required bool notificationsEnabled,
  }) async {
    final buf = StringBuffer();
    final label = serviceClass.split('.').last;

    buf.writeln('## $reportType Issue Report');
    buf.writeln();
    _appendIntro(buf);

    buf.writeln('### Service Details');
    buf.writeln('| Field | Value |');
    buf.writeln('|---|---|');
    buf.writeln('| App | $appName |');
    buf.writeln('| Package | `$packageName` |');
    buf.writeln('| Service | $label |');
    buf.writeln('| Class | `$serviceClass` |');
    buf.writeln('| Monitoring Enabled | ${isMonitored ? 'Yes' : 'No'} |');
    buf.writeln(
        '| Service State | ${isEnabled ? 'Enabled/Active' : 'Disabled/Inactive'} |');
    buf.writeln(
        '| Notifications Enabled | ${notificationsEnabled ? 'Yes' : 'No'} |');
    buf.writeln();

    await _appendDeviceInfo(buf, packageName);

    await _appendDiagnostics(buf, packageName, serviceClass);

    return buf.toString();
  }

  Future<String> buildExternalAppReport({
    required String reportType,
    required String packageName,
    required String appName,
    required List<DiagnosticsReportService> services,
  }) async {
    final buf = StringBuffer();

    buf.writeln('## $reportType App Issue Report');
    buf.writeln();
    _appendIntro(buf);

    buf.writeln('### App: $appName');
    buf.writeln('**Package:** `$packageName`  ');
    buf.writeln('**Services monitored:** ${services.length}');
    buf.writeln();

    await _appendDeviceInfo(buf, packageName);

    buf.writeln('### Services');
    for (final s in services) {
      final state = s.isEnabled ? 'Enabled/Active' : 'Disabled/Inactive';
      buf.writeln('- **${s.displayLabel}** (`${s.serviceClass}`)');
      buf.writeln('  - Monitored: ${s.isMonitored ? 'Yes' : 'No'}');
      buf.writeln('  - State: $state');
      buf.writeln(
          '  - Notifications: ${s.notificationsEnabled ? 'Enabled' : 'Disabled'}');
      if (s.lastRestarted != null) {
        buf.writeln(
            '  - Last restarted: ${s.lastRestarted!.toIso8601String()}');
      }
    }
    buf.writeln();

    await _appendDiagnostics(buf, packageName);

    return buf.toString();
  }

  void _appendIntro(StringBuffer buf) {
    buf.writeln('> Auto-generated by Service Keeper. This will be public, so '
        'please check it for anything private before submitting.');
    buf.writeln();
    buf.writeln('### What went wrong?');
    buf.writeln('- What happened, and what did you expect? ');
    buf.writeln('- Does it stay stopped, or come back after a while? ');
    buf.writeln('- Does restarting it from Service Keeper work? ');
    buf.writeln();
  }

  Future<void> _appendDeviceInfo(StringBuffer buf, String packageName) async {
    try {
      final app = await PackageInfo.fromPlatform();
      final self = app.packageName;
      final idleMode = await StorageService().getRelaunchIdleMode();
      final commands = {
        'android': 'getprop ro.build.version.release',
        'api': 'getprop ro.build.version.sdk',
        'manufacturer': 'getprop ro.product.manufacturer',
        'model': 'getprop ro.product.model',
        'build': 'getprop ro.build.display.id',
        'appVersion':
            'dumpsys package $packageName | grep -m1 versionName= | cut -d= -f2',
        'whitelist': 'dumpsys deviceidle whitelist',
        'background': 'cmd appops get $packageName RUN_ANY_IN_BACKGROUND',
        'bucket': 'am get-standby-bucket $packageName',
        'saver': 'settings get global low_power',
        'watcher': 'dumpsys activity services $self',
        // MIUI/HyperOS "Autostart" permission; other systems have no such op.
        'autostartSelf': 'cmd appops get $self 10008',
        'autostartApp': 'cmd appops get $packageName 10008',
      };
      final outputs = await Future.wait(commands.values.map(_shizuku.exec));
      final result = {
        for (final (i, key) in commands.keys.indexed)
          key: outputs[i]?.trim() ?? '',
      };
      String cell(String key) => result[key]!.isEmpty
          ? 'Unknown'
          : result[key]!
              .replaceAll(RegExp(r'\s*\n\s*'), '; ')
              .replaceAll('|', r'\|');
      String battery(String pkg) => result['whitelist']!.isEmpty
          ? 'Unknown'
          : result['whitelist']!.contains(',$pkg,')
              ? 'Unrestricted'
              : 'Optimized';

      buf.writeln('### Environment');
      buf.writeln('| Field | Value |');
      buf.writeln('|---|---|');
      buf.writeln('| Service Keeper | ${app.version}+${app.buildNumber} |');
      buf.writeln('| Android | ${cell('android')} (API ${cell('api')}) |');
      buf.writeln('| Device | ${cell('manufacturer')} ${cell('model')} |');
      buf.writeln('| OS Build | ${cell('build')} |');
      buf.writeln('| App Version | ${cell('appVersion')} |');
      buf.writeln('| Battery (Service Keeper) | ${battery(self)} |');
      buf.writeln('| Battery (App) | ${battery(packageName)} |');
      buf.writeln('| App Background Access | ${cell('background')} |');
      buf.writeln('| App Standby Bucket | ${cell('bucket')} |');
      final saver = switch (result['saver']) {
        '0' || 'null' => 'Off',
        '1' => 'On',
        _ => 'Unknown',
      };
      buf.writeln('| Battery Saver | $saver |');
      final watcher = result['watcher']!.isEmpty
          ? 'Unknown'
          : result['watcher']!.contains('KeeperForegroundService')
              ? 'Running'
              : 'Not running';
      buf.writeln('| Real-time Watcher | $watcher |');
      buf.writeln('| App Relaunch Mode | $idleMode |');
      if (result['manufacturer']!.toLowerCase() == 'xiaomi') {
        buf.writeln(
            '| Autostart (Service Keeper) | ${cell('autostartSelf')} |');
        buf.writeln('| Autostart (App) | ${cell('autostartApp')} |');
      }
      buf.writeln();
    } catch (_) {}
  }

  /// Sections shared by every report. The log goes last: it is trimmed first.
  Future<void> _appendDiagnostics(StringBuffer buf, String packageName,
      [String? serviceClass]) async {
    final [exits, services, log] = await Future.wait([
      'dumpsys activity exit-info $packageName',
      'dumpsys activity services $packageName',
      // Filtered on the device: the full log is large and covers other apps.
      "logcat -d -b system -v time -s ActivityManager:I | grep -F '$packageName' | tail -n 200",
    ].map(_shizuku.exec));
    final events = await _db.getEvents(
        packageName: packageName, serviceClass: serviceClass, limit: 20);

    _appendAuditEvents(buf, events, includeServiceCol: serviceClass == null);
    _appendCodeBlock(
        buf, 'Recent Process Exits', parseExitReasons(exits ?? ''));
    _appendCodeBlock(buf, 'dumpsys activity services $packageName',
        _serviceRecords(services ?? ''));
    _appendCodeBlock(
        buf, _logTitle, filterSystemLog(log ?? '', packageName, serviceClass));
  }

  static const _logTitle = 'System Log';

  static void _appendCodeBlock(
      StringBuffer buf, String title, List<String> lines) {
    if (lines.isEmpty) return;
    buf.writeln('### $title');
    buf.writeln('```');
    lines.map(_redact).forEach(buf.writeln);
    buf.writeln('```');
    buf.writeln();
  }

  /// Intent data can hold private links or phone numbers.
  static String _redact(String line) =>
      line.replaceAll(RegExp(r'dat=\S+'), 'dat=[removed]');

  /// Android's own record of why the app's processes ended.
  @visibleForTesting
  static List<String> parseExitReasons(String output) => RegExp(
          r'timestamp=(\S+ \S+).*?process=(\S+) reason=(.*?) status=.*?description=([^\n]*)',
          dotAll: true)
      .allMatches(output)
      .take(8)
      .map((m) => '${m[1]}  ${m[2]}  ${m[3]}  ${m[4]!.trim()}')
      .toList();

  /// The last 40 lines about [packageName]. With [serviceClass], drops lines about
  /// the app's other services but keeps process-level lines, which name no service.
  @visibleForTesting
  static List<String> filterSystemLog(String output, String packageName,
      [String? serviceClass]) {
    final pkg = RegExp.escape(packageName);
    // Whole names only, so com.app does not match com.app.beta, a different app.
    final mentionsApp = RegExp('(?<![\\w.])$pkg(?!\\w|\\.\\w)');
    final service = RegExp(
        'service (?:ServiceRecord\\{\\S+ u\\d+ )?$pkg/([^\\s}]+)',
        caseSensitive: false);
    final lines = output.split('\n').where((l) {
      if (!mentionsApp.hasMatch(l)) return false;
      final cls = service.firstMatch(l)?.group(1);
      if (serviceClass == null || cls == null) return true;
      return (cls.startsWith('.') ? '$packageName$cls' : cls) == serviceClass;
    }).map((l) {
      final safe = _redact(l.trimRight());
      return safe.length > 220 ? '${safe.substring(0, 220)}...' : safe;
    }).toList();
    return lines.length > 40 ? lines.sublist(lines.length - 40) : lines;
  }

  void _appendAuditEvents(StringBuffer buf, List<AuditEvent> events,
      {required bool includeServiceCol}) {
    if (events.isEmpty) return;
    buf.writeln('### Recent Events (${events.length})');
    if (includeServiceCol) {
      buf.writeln('| Time | Service | Event | Notes |');
      buf.writeln('|---|---|---|---|');
    } else {
      buf.writeln('| Time | Event | Notes |');
      buf.writeln('|---|---|---|');
    }
    for (final e in events) {
      final ts = e.timestamp.toIso8601String().substring(0, 19);
      final notes = (e.notes ?? '').replaceAll('|', '\\|');
      if (includeServiceCol) {
        buf.writeln(
            '| $ts | ${e.displayLabel} | ${e.eventType.label} | $notes |');
      } else {
        buf.writeln('| $ts | ${e.eventType.label} | $notes |');
      }
    }
    buf.writeln();
  }

  static List<String> _serviceRecords(String output) {
    final lines = output.trimRight().split('\n');
    final relevant = lines
        .where((l) =>
            l.contains('ServiceRecord') || l.trimLeft().startsWith('app='))
        .take(25)
        .toList();
    if (relevant.isNotEmpty) return relevant;
    return output.trim().isEmpty ? [] : lines.take(20).toList();
  }

  static Future<void> openGitHubIssue(
    BuildContext context, {
    required String title,
    required String body,
    bool preferAttachment = true,
    Uint8List? screenshotBytes,
  }) async {
    final payload = '**Title:** $title\n\n$body';
    final prefillEncodedLength = Uri.encodeQueryComponent(body).length;
    final tooLarge = prefillEncodedLength > _prefillSoftLimit;
    final attachment = await _writeAttachmentFile(title, body);

    final Uri uri;
    if (tooLarge) {
      await Clipboard.setData(ClipboardData(text: payload));
      final fallbackBody = [
        'Full diagnostics were too large for URL prefill and were copied to clipboard.',
        '',
        'Please paste the diagnostics below this line before submitting.',
        '',
        '---',
        '',
        fitForPrefill(body, _prefillSoftLimit - 400),
      ].join('\n');

      uri = Uri.parse(_githubIssueUrl).replace(
        queryParameters: {
          'title': title,
          'body': fallbackBody,
        },
      );
    } else {
      uri = Uri.parse(_githubIssueUrl).replace(
        queryParameters: {'title': title, 'body': body},
      );
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Could not open browser. Diagnostics were copied to clipboard.'),
          ),
        );
      }
      await Clipboard.setData(ClipboardData(text: payload));
      return;
    }

    if (preferAttachment && tooLarge && attachment != null) {
      await Share.shareXFiles(
        [XFile(attachment.path, mimeType: 'text/markdown')],
        subject: 'Service Keeper diagnostics attachment',
        text: 'Attach this diagnostics file to the GitHub issue.',
      );
    } else if (screenshotBytes != null) {
      await _shareScreenshot(screenshotBytes, title);
    }

    if (context.mounted) {
      final message = tooLarge
          ? 'Opened GitHub issue. Full diagnostics were copied to clipboard.'
          : 'Opened GitHub issue with diagnostics pre-filled.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  static Future<void> _shareScreenshot(Uint8List bytes, String title) async {
    try {
      final now = DateTime.now();
      final ts =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final safeTitle = title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'_+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/screenshot_${safeTitle}_$ts.png');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        subject: 'Service Keeper screenshot',
        text: 'Attach this screenshot to the GitHub issue.',
      );
    } catch (_) {}
  }

  /// Shortens [body] until its encoded length fits [limit]: oldest log lines first,
  /// then whole sections from the end.
  @visibleForTesting
  static String fitForPrefill(String body, int limit) {
    const note = '\n\n...(shortened, full diagnostics copied to clipboard)';
    bool fits(String b) => Uri.encodeQueryComponent('$b$note').length <= limit;
    var text = body;
    final logStart = body.indexOf('\n### $_logTitle\n');
    if (logStart > 0) {
      final log = body.substring(logStart).trimRight().split('\n');
      // log is: '', heading, opening fence, lines..., closing fence.
      while (!fits(text) && log.length > 5) {
        log.removeAt(3);
        text = body.substring(0, logStart) + log.join('\n');
      }
    }
    while (!fits(text)) {
      final cut = text.lastIndexOf('\n### ');
      if (cut <= 0) break;
      text = text.substring(0, cut);
    }
    while (!fits(text)) {
      text = text.characters.take(text.characters.length * 3 ~/ 4).string;
    }
    return '${text.trimRight()}$note';
  }

  static Future<File?> _writeAttachmentFile(String title, String body) async {
    try {
      final now = DateTime.now();
      final ts =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final safeTitle = title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'_+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/diagnostics_${safeTitle}_$ts.md');
      await file.writeAsString('**Title:** $title\n\n$body');
      return file;
    } catch (_) {
      return null;
    }
  }
}
