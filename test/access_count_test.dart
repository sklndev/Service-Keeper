import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/models/access_count.dart';

void main() {
  test('counts watched keys that lost access, ignoring removed apps', () {
    expect(
        revokedCount({'a/x', 'b/x', 'gone/x'}, {'a/x'},
            installed: (p) => p != 'gone'),
        1);
  });
}
