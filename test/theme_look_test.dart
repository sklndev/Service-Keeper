import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/look.dart';
import 'package:service_keeper/main.dart';

void main() {
  const wallpaper = Color(0xFF3355AA);
  final schemes = {
    for (final b in Brightness.values)
      b: ColorScheme.fromSeed(seedColor: wallpaper, brightness: b)
  };
  ThemeData theme(Brightness b, Look look, {bool dynamic = true}) =>
      (b == Brightness.dark ? buildDarkTheme : buildLightTheme)(
          dynamic ? schemes[b] : null, null, look);

  test('surface shading tints the cards, with and without wallpaper colours',
      () {
    for (final b in Brightness.values) {
      for (final dynamic in [true, false]) {
        Color card(double shading) =>
            theme(b, Look(shading: shading), dynamic: dynamic)
                .colorScheme
                .surfaceContainerHigh;
        double saturation(double s) => HSLColor.fromColor(card(s)).saturation;
        expect({card(0), card(0.5), card(1), card(2)}, hasLength(4));
        expect(saturation(2), greaterThan(saturation(0)));
      }
    }
  });

  test('cards stand out from the page at every shading', () {
    for (final b in Brightness.values) {
      for (final look in [
        const Look(shading: 0),
        const Look(),
        const Look(shading: 2),
        const Look(pureBlack: true),
      ]) {
        final t = theme(b, look);
        final card = t.colorScheme.surfaceContainerHigh.computeLuminance();
        final page = t.scaffoldBackgroundColor.computeLuminance();
        final (hi, lo) = card > page ? (card, page) : (page, card);
        expect((hi + 0.05) / (lo + 0.05), greaterThan(1.15),
            reason: '$b ${look.encode()}');
      }
    }
  });

  test('pure black only changes the dark theme', () {
    const look = Look(pureBlack: true);
    expect(theme(Brightness.dark, look).scaffoldBackgroundColor, Colors.black);
    expect(theme(Brightness.light, look).scaffoldBackgroundColor,
        isNot(Colors.black));
  });

  test('palette, colour and font reach the theme', () {
    ThemeData own(Look look) => theme(Brightness.light, look, dynamic: false);
    final base = own(const Look());
    expect(own(const Look(seed: 0xFFC0522B)).colorScheme.primary,
        isNot(base.colorScheme.primary));
    expect(
        own(const Look(palette: DynamicSchemeVariant.monochrome))
            .colorScheme
            .primary,
        isNot(base.colorScheme.primary));
    expect(base.textTheme.bodyMedium!.fontFamily, 'Inter');
    expect(
        own(const Look(font: AppFont.system)).textTheme.bodyMedium!.fontFamily,
        isNot('Inter'));
  });

  test('the old gradient switch becomes a background', () {
    expect(Look.decode('{"gradient":false}').backdrop, Backdrop.plain);
    expect(Look.decode('{"gradient":true}').backdrop, Backdrop.gradient);
    expect(Look.decode('{"gradient":true,"backdrop":"mesh"}').backdrop,
        Backdrop.mesh);
  });
}
