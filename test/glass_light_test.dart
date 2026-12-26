import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/widgets/tilt.dart';

void main() {
  test('the light stays in the room while the phone turns', () {
    // Held as usual, it rests at the top left.
    final rest = GlassLight.lightFor(0, 0.65);
    expect((rest - GlassLight.rest / GlassLight.rest.distance).distance,
        lessThan(0.01));
    // Leaning to either side moves it along the top.
    expect(GlassLight.lightFor(0.5, 0.65).dx, greaterThan(0.2));
    expect(GlassLight.lightFor(-0.5, 0.65).dx, lessThan(rest.dx));
    for (final (x, y) in [(1.0, 0.0), (0.0, -1.0), (-1.0, 0.5)]) {
      expect(GlassLight.lightFor(x, y).distance, closeTo(1, 0.2));
    }
  });
}
