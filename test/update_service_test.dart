import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/services/update_service.dart';

const _base = 'https://github.com/sklndev/Service-Keeper/releases/download/v1/';

Map<String, dynamic> _release(String tag, {String base = _base}) => {
      'tag_name': tag,
      'body': 'Notes',
      'assets': [
        for (final name in [
          'app-arm64-v8a-release.apk',
          'app-release.apk',
          'app-x86_64-release.apk'
        ])
          {'name': name, 'size': 5, 'browser_download_url': '$base$name'}
      ],
    };

void main() {
  test('compares versions by number', () {
    expect(UpdateService.isNewer('1.1.10', '1.1.9'), isTrue);
    expect(UpdateService.isNewer('1.2', '1.1.9'), isTrue);
    expect(UpdateService.isNewer('1.1.5', '1.1.5'), isFalse);
    expect(UpdateService.isNewer('1.1.5', '1.1.5+10'), isFalse);
    expect(UpdateService.isNewer('1.1.4', '1.1.5'), isFalse);
  });

  test('picks the file for this phone, else the one for all', () {
    UpdateInfo? pick(List<String> abis, {String base = _base}) =>
        UpdateService.pick(_release('v2.0.0', base: base),
            installed: '1.1.5', abis: abis);
    expect(pick(['arm64-v8a', 'armeabi-v7a'])!.url,
        endsWith('app-arm64-v8a-release.apk'));
    expect(pick(['armeabi-v7a'])!.url, endsWith('/app-release.apk'));
    expect(pick(['arm64-v8a'], base: 'https://example.com/'), isNull);
    expect(
        UpdateService.pick(_release('v1.1.5'),
            installed: '1.1.5', abis: ['arm64-v8a']),
        isNull);
  });
}
