import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/services/app_info_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const native = MethodChannel('me.skln.servicekeeper/shizuku');
  const paths = MethodChannel('plugins.flutter.io/path_provider');

  tearDown(() {
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(paths, null);
  });

  test('icons are fetched once, then read from the cache folder', () async {
    final cache = await Directory.systemTemp.createTemp('icons');
    addTearDown(() => cache.delete(recursive: true));
    messenger.setMockMethodCallHandler(paths, (_) async => cache.path);
    var fetches = 0;
    messenger.setMockMethodCallHandler(native, (_) async {
      fetches++;
      return Uint8List.fromList([1, 2, 3]);
    });

    expect(await AppInfoService().getAppIcon('com.example.app'), [1, 2, 3]);
    expect(await AppInfoService().getAppIcon('com.example.app'), [1, 2, 3]);
    expect(fetches, 1);
  });

  test('icons still load without a cache folder', () async {
    messenger.setMockMethodCallHandler(
        paths, (_) async => throw PlatformException(code: 'none'));
    messenger.setMockMethodCallHandler(
        native, (_) async => Uint8List.fromList([1]));
    expect(await AppInfoService().getAppIcon('com.example.app'), [1]);
  });

  test('saved app colours are reported once, and known ones not again',
      () async {
    SharedPreferences.setMockInitialValues(
        {'app_color_v1_a': 0xFF112233, 'app_color_v1_b': 0xFF445566});
    final known = {'b': const Color(0xFF445566)};
    final reported = <String>[];
    await AppInfoService().loadAppColors({'a': null, 'b': null, 'c': null},
        known, (pkg, color) => reported.add('$pkg ${color.toARGB32()}'));
    expect(reported, ['a ${0xFF112233}']);
  });
}
