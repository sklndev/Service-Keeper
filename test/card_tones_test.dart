import 'package:dynamic_color/dynamic_color.dart';
import 'package:dynamic_color/samples.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/main.dart';

void main() {
  testWidgets('cards stand out from the page in wallpaper colours', (_) async {
    for (final brightness in Brightness.values) {
      final wallpaper =
          SampleCorePalettes.green.toColorScheme(brightness: brightness);
      final theme = brightness == Brightness.dark
          ? buildDarkTheme(wallpaper, null)
          : buildLightTheme(wallpaper, null);
      final card = theme.colorScheme.surfaceContainerHigh.computeLuminance();
      final page = theme.scaffoldBackgroundColor.computeLuminance();
      final (hi, lo) = card > page ? (card, page) : (page, card);
      expect((hi + 0.05) / (lo + 0.05), greaterThan(1.15));
    }
  });
}
