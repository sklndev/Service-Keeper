import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/look.dart';

void main() {
  test('survives saving', () {
    const look = Look(
      themeMode: ThemeMode.dark,
      pureBlack: true,
      palette: DynamicSchemeVariant.vibrant,
      seed: 0xFF123456,
      shading: 0.5,
      scale: 1.1,
      backdrop: Backdrop.moving,
      savedSeeds: [0xFF112233],
      blur: false,
      font: AppFont.system,
      nav: NavStyle.liquid,
      style: AppStyle.ios,
      cards: Finish.liquid,
      buttons: Finish.frosted,
      mutedCards: true,
      fadeCards: true,
      cardOpacity: 0.6,
      cardBorder: false,
      appBorder: true,
      borderOpacity: 0.4,
      glassTilt: false,
      compactCards: true,
      statusStripe: false,
      styleColour: true,
      haptics: false,
      swipeRight: SwipeChoice.history,
      swipeLeft: SwipeChoice.none,
    );
    expect(Look.decode(look.encode()).encode(), look.encode());
    expect(look.copyWith(seed: () => null).seed, isNull);
  });

  test('damage falls back to the defaults, and sizes stay usable', () {
    expect(Look.decode(null).encode(), const Look().encode());
    expect(Look.decode('[]').encode(), const Look().encode());
    final odd = Look.decode('{"nav":"gone","scale":9,"shading":-4}');
    expect(odd.nav, NavStyle.expressive);
    expect(odd.scale, 1.2);
    expect(odd.shading, 0);
  });

  test('a file that is not a font is refused', () async {
    expect(await importFont(UriData.fromString('hello world').contentAsBytes()),
        isFalse);
  });

  test('iOS keeps glass to what floats, and any style can be undone', () {
    const mine = Look(seed: 0xFF123456, backdrop: Backdrop.gradient);
    final ios = mine.withStyle(AppStyle.ios);
    expect((ios.nav, ios.cards, ios.buttons),
        (NavStyle.liquid, Finish.liquid, Finish.liquid));
    expect((ios.backdrop, ios.glassTilt), (Backdrop.mesh, true));
    expect(ios.usesStyleColour, isTrue);
    for (final style in AppStyle.values) {
      final back = mine.withStyle(style).withStyle(AppStyle.expressive);
      expect((back.seed, back.font, back.usesStyleColour),
          (mine.seed, mine.font, false));
    }
    expect(mine.withStyle(AppStyle.frosted).backdrop, Backdrop.mesh);
    final kitkat = mine.withStyle(AppStyle.kitkat);
    expect(kitkat.font, AppFont.kitkat);
    expect(kitkat.withStyle(AppStyle.oreo).font, AppFont.oreo);
    const chosen = Look(font: AppFont.system);
    expect(chosen.withStyle(AppStyle.kitkat).font, AppFont.system);
  });
}
