import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class AppInfoService {
  static const _channel = MethodChannel('me.skln.servicekeeper/shizuku');

  static Future<Color?> getWallpaperSeedColor() async {
    try {
      final argb = await _channel.invokeMethod<int>('getWallpaperSeedColor');
      return argb != null ? Color(argb) : null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> getAppName(String packageName) async {
    try {
      return await _channel
          .invokeMethod<String>('getAppName', {'packageName': packageName});
    } on PlatformException {
      return null;
    }
  }

  /// Icons are cached as files, not preferences: preferences load as one block
  /// at startup, and icons made that block too large for memory (#11).
  Future<Uint8List?> getAppIcon(String packageName) async {
    final file = await _iconFile(packageName);
    try {
      if (file != null && await file.exists()) return await file.readAsBytes();
    } on FileSystemException {
      // Unreadable cache entry: ask Android again.
    }
    final Uint8List? bytes;
    try {
      bytes = await _channel
          .invokeMethod<Uint8List>('getAppIcon', {'packageName': packageName});
    } on PlatformException {
      return null;
    }
    if (file != null && bytes != null) {
      try {
        // Renaming keeps a half-written icon from ever being read.
        final temp = File('${file.path}.${identityHashCode(bytes)}');
        await temp.writeAsBytes(bytes);
        await temp.rename(file.path);
      } on FileSystemException {
        // Without a cache entry the icon is just fetched again next time.
      }
    }
    return bytes;
  }

  static Future<File?> _iconFile(String packageName) async {
    try {
      final cache = await getTemporaryDirectory();
      final dir = await Directory('${cache.path}/app_icons').create();
      return File('${dir.path}/$packageName.png');
    } on Exception {
      return null;
    }
  }

  /// Returns all declared services from installed non-system apps.
  /// Each entry has keys: p (packageName), c (serviceClass), n (appName), e (exported), pm (permission).
  Future<
      List<
          ({
            String packageName,
            String serviceClass,
            String appName,
            bool exported,
            String permission
          })>> getInstalledServices({bool includeSystem = false}) async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getInstalledServices',
        {'includeSystem': includeSystem},
      );
      if (raw == null) return [];
      return raw
          .map((item) {
            final m = Map<String, dynamic>.from(item as Map);
            return (
              packageName: (m['p'] as String?) ?? '',
              serviceClass: (m['c'] as String?) ?? '',
              appName: (m['n'] as String?) ?? '',
              exported: (m['e'] as bool?) ?? false,
              permission: (m['pm'] as String?) ?? '',
            );
          })
          .where((e) => e.packageName.isNotEmpty && e.serviceClass.isNotEmpty)
          .toList();
    } on PlatformException {
      return [];
    }
  }
}
