import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      final dir = await Directory('${cache.path}/icons_144').create();
      return File('${dir.path}/$packageName.png');
    } on Exception {
      return null;
    }
  }

  static String _colorKey(String pkg) => 'app_color_v1_$pkg';

  /// Colours taken from the icons, once each while the app runs.
  static final _fromIcons = <String, Future<Color?>>{};

  Future<Color?> savedAppColor(String pkg) async {
    final saved =
        (await SharedPreferences.getInstance()).getInt(_colorKey(pkg));
    return saved == null ? null : Color(saved);
  }

  /// Reports the saved colours first, then the ones taken from [icons] if they
  /// differ from those in [known]. [onColor] is expected to update [known].
  Future<void> loadAppColors(Map<String, Uint8List?> icons,
      Map<String, Color> known, void Function(String, Color) onColor) async {
    final all = [...icons.entries];
    for (final MapEntry(key: pkg) in all) {
      if (known.containsKey(pkg)) continue;
      final saved = await savedAppColor(pkg);
      if (saved != null) onColor(pkg, saved);
    }
    for (final MapEntry(key: pkg, value: icon) in all) {
      if (icon == null) continue;
      final color = await (_fromIcons[pkg] ??= _fromIcon(pkg, icon));
      if (color == null) {
        // Tried again next time.
        _fromIcons.remove(pkg);
      } else if (known[pkg] != color) {
        onColor(pkg, color);
      }
    }
  }

  static Future<Color?> _fromIcon(String pkg, Uint8List icon) async {
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        MemoryImage(icon),
        maximumColorCount: 16,
      );
      final color = palette.vibrantColor?.color ??
          palette.lightVibrantColor?.color ??
          palette.dominantColor?.color;
      if (color == null) return null;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getInt(_colorKey(pkg)) != color.toARGB32()) {
        await prefs.setInt(_colorKey(pkg), color.toARGB32());
      }
      return color;
    } catch (_) {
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
