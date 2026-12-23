import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/services/app_info_service.dart';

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
}
