import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.url,
    required this.fileName,
    required this.size,
  });

  final String version, notes, url, fileName;
  final int size;
}

/// Looks for a newer release on GitHub. The only thing in the app that goes
/// online, and only when the user asks for it or turned on automatic checks.
class UpdateService {
  static const _channel = MethodChannel('me.skln.servicekeeper/shizuku');
  static const _repo = 'sklndev/Service-Keeper';
  static const releasesPage = 'https://github.com/$_repo/releases/latest';
  static const scheduleKey = 'update_schedule';
  static const notifyKey = 'update_notify';
  static const keepFileKey = 'update_keep_file';
  static const _skippedKey = 'update_skipped';
  static const _notifiedKey = 'update_notified';

  static final available = ValueNotifier<UpdateInfo?>(null);

  /// Throws when GitHub can't be reached.
  static Future<UpdateInfo?> check() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'service-keeper';
    try {
      final request = await client.getUrl(
          Uri.parse('https://api.github.com/repos/$_repo/releases/latest'));
      request.headers.set('Accept', 'application/vnd.github+json');
      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('GitHub answered ${response.statusCode}');
      }
      final release = jsonDecode(await response.transform(utf8.decoder).join());
      final info = pick(
        release as Map<String, dynamic>,
        installed: (await PackageInfo.fromPlatform()).version,
        abis: await _channel.invokeListMethod<String>('abis') ?? const [],
      );
      return available.value = info;
    } finally {
      client.close(force: true);
    }
  }

  @visibleForTesting
  static UpdateInfo? pick(Map<String, dynamic> release,
      {required String installed, required List<String> abis}) {
    final version =
        (release['tag_name'] as String).replaceFirst(RegExp('^v'), '');
    if (!isNewer(version, installed)) return null;
    final assets = (release['assets'] as List).cast<Map<String, dynamic>>();
    for (final name in [
      for (final abi in abis) 'app-$abi-release.apk',
      'app-release.apk',
    ]) {
      for (final asset in assets) {
        final url = asset['browser_download_url'] as String;
        if (asset['name'] == name &&
            url.startsWith('https://github.com/$_repo/')) {
          return UpdateInfo(
            version: version,
            notes: release['body'] as String? ?? '',
            url: url,
            fileName: 'service-keeper-$version.apk',
            size: asset['size'] as int,
          );
        }
      }
    }
    return null;
  }

  @visibleForTesting
  static bool isNewer(String remote, String installed) {
    List<int> parts(String v) => [
          for (final p in v.split(RegExp(r'[+-]')).first.split('.'))
            int.tryParse(p) ?? 0
        ];
    final a = parts(remote), b = parts(installed);
    for (var i = 0; i < a.length || i < b.length; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Whether a file from GitHub can replace this install. Stores sign their own
  /// builds, and a test build is a different app.
  static Future<bool> canInstall() async {
    final info = await PackageInfo.fromPlatform();
    final store = info.installerStore ?? '';
    return info.packageName == 'me.skln.servicekeeper' &&
        store != 'com.android.vending' &&
        !store.contains('droid.fdroid') &&
        !store.contains('droidify') &&
        !store.contains('neostore');
  }

  static Future<void> downloadAndInstall(
      UpdateInfo info, ValueChanged<double> onProgress) async {
    final folder = Directory('${(await getTemporaryDirectory()).path}/updates');
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create();
    final file = File('${folder.path}/${info.fileName}');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'service-keeper';
    try {
      final response = await (await client.getUrl(Uri.parse(info.url))).close();
      if (response.statusCode != 200) {
        throw HttpException('GitHub answered ${response.statusCode}');
      }
      final out = file.openWrite();
      var done = 0;
      try {
        await for (final chunk
            in response.timeout(const Duration(seconds: 30))) {
          out.add(chunk);
          done += chunk.length;
          onProgress((done / info.size).clamp(0, 1));
        }
      } finally {
        await out.close();
      }
      if (done != info.size) throw const HttpException('Incomplete download');
    } finally {
      client.close(force: true);
    }
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(keepFileKey) ?? false) {
      try {
        await _channel.invokeMethod(
            'saveToDownloads', {'path': file.path, 'name': info.fileName});
      } on PlatformException {
        // The update itself is what matters.
      }
    }
    await _channel.invokeMethod('installApk', {'path': file.path});
  }

  static Future<void> skip(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skippedKey, version);
  }

  /// "start", "daily", "weekly" or "never".
  static Future<void> setSchedule(String every) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(scheduleKey, every);
    await _channel
        .invokeMethod('scheduleTask', {'task': 'updates', 'every': every});
  }

  /// A check nobody is waiting for. Null if there is nothing worth saying.
  static Future<UpdateInfo?> checkQuietly() async {
    try {
      final info = await check();
      final prefs = await SharedPreferences.getInstance();
      return info?.version == prefs.getString(_skippedKey) ? null : info;
    } catch (_) {
      return null;
    }
  }

  static Future<void> checkAtStart(ValueChanged<UpdateInfo> onFound) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(scheduleKey) != 'start') return;
    final info = await checkQuietly();
    if (info != null) onFound(info);
  }

  /// The daily or weekly check, while the app is closed. One notification for
  /// each version.
  static Future<void> checkInBackground() async {
    final info = await checkQuietly();
    final prefs = await SharedPreferences.getInstance();
    if (info == null ||
        !(prefs.getBool(notifyKey) ?? true) ||
        prefs.getString(_notifiedKey) == info.version) return;
    await _channel.invokeMethod('notifyUpdate', {'version': info.version});
    await prefs.setString(_notifiedKey, info.version);
  }
}
