import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum NavStyle {
  expressive,
  liquid,
  frosted,
  material,
  oreo,
  kitkat;

  /// Sits on the screen's edge instead of floating.
  bool get isDocked => this == oreo || this == kitkat;
}

/// How things that move or resize in place arrive.
const settleCurve = Cubic(0.32, 0.72, 0, 1);

/// A whole look at once. Sets the bar, cards, buttons and their shapes.
enum AppStyle {
  expressive,
  material,
  ios,
  frosted,
  oreo,
  kitkat;

  /// Copies another system, with its own controls, greys and accent.
  bool get isPlatform => this == ios || isOld;

  /// From before Material 3: square, flat, with a solid app bar.
  bool get isOld => this == oreo || this == kitkat;
}

enum Finish { solid, frosted, liquid }

enum Backdrop { plain, gradient, mesh, moving }

enum AppFont { inter, system, custom, kitkat, oreo }

/// The face a style comes with. iOS's own may only ship on Apple's systems.
AppFont _ownFont(AppStyle style) => switch (style) {
      AppStyle.kitkat => AppFont.kitkat,
      AppStyle.oreo => AppFont.oreo,
      _ => AppFont.inter,
    };

/// What a swipe on an app's card does.
enum SwipeChoice { restart, history, settings, off, remove, none }

/// How the app looks and feels. Changed in settings, applied at once.
@immutable
class Look {
  const Look({
    this.themeMode = ThemeMode.system,
    this.pureBlack = false,
    this.palette = DynamicSchemeVariant.tonalSpot,
    this.seed,
    this.shading = 1,
    this.scale = 1,
    this.backdrop = Backdrop.gradient,
    this.savedSeeds = const [],
    this.blur = true,
    this.font = AppFont.inter,
    this.nav = NavStyle.expressive,
    this.style = AppStyle.expressive,
    this.cards = Finish.solid,
    this.buttons = Finish.solid,
    this.mutedCards = false,
    this.fadeCards = false,
    this.cardOpacity = 1,
    this.cardBorder = true,
    this.appBorder = false,
    this.borderOpacity = 0.07,
    this.glassTilt = true,
    this.compactCards = false,
    this.statusStripe = true,
    this.styleColour = false,
    this.haptics = true,
    this.swipeRight = SwipeChoice.restart,
    this.swipeLeft = SwipeChoice.remove,
  });

  final ThemeMode themeMode;
  final bool pureBlack;
  final DynamicSchemeVariant palette;

  /// Null is the app's own teal.
  final int? seed;

  /// How strongly the colour tints surfaces, from 0 to 2.
  final double shading;

  /// Size of the whole interface.
  final double scale;
  final Backdrop backdrop;

  /// Colours the user made and kept.
  final List<int> savedSeeds;
  final bool blur, haptics;
  final AppFont font;
  final NavStyle nav;
  final AppStyle style;
  final Finish cards, buttons;

  /// Coloured cards in a soft version of their app's colour.
  final bool mutedCards;

  /// An open coloured card loses its colour towards the bottom.
  final bool fadeCards;

  /// How much of a card's own background shows, on top of what its finish does.
  final double cardOpacity;

  /// The hairline round cards, in the colour of the card's app if [appBorder].
  final bool cardBorder, appBorder;
  final double borderOpacity;

  /// The light on glass follows the phone's tilt.
  final bool glassTilt;

  /// An open card has one row of buttons at its top, not two apart.
  final bool compactCards;

  bool get liquid =>
      cards == Finish.liquid ||
      buttons == Finish.liquid ||
      nav == NavStyle.liquid;

  /// Glass that is redrawn all the time, from both ends.
  bool get heavy => liquid && glassTilt && backdrop == Backdrop.moving;

  /// [heavy] as seen: pure black hides the background in the dark.
  bool heavyOn({required bool dark}) => heavy && !(dark && pureBlack);

  /// The state's colour down the left of each card.
  final bool statusStripe;

  /// Use the accent of the copied system instead of [seed] or the wallpaper,
  /// which stay as they were for when the style changes back.
  final bool styleColour;

  /// KitKat was dark, so it only is light when that is asked for.
  ThemeMode get shownMode =>
      style == AppStyle.kitkat && themeMode == ThemeMode.system
          ? ThemeMode.dark
          : themeMode;

  bool get usesStyleColour => styleColour && style.isPlatform;
  final SwipeChoice swipeRight, swipeLeft;

  Look copyWith({
    ThemeMode? themeMode,
    bool? pureBlack,
    DynamicSchemeVariant? palette,
    int? Function()? seed,
    double? shading,
    double? scale,
    Backdrop? backdrop,
    List<int>? savedSeeds,
    bool? blur,
    AppFont? font,
    NavStyle? nav,
    AppStyle? style,
    Finish? cards,
    Finish? buttons,
    bool? mutedCards,
    bool? fadeCards,
    double? cardOpacity,
    bool? cardBorder,
    bool? appBorder,
    double? borderOpacity,
    bool? glassTilt,
    bool? compactCards,
    bool? statusStripe,
    bool? styleColour,
    bool? haptics,
    SwipeChoice? swipeRight,
    SwipeChoice? swipeLeft,
  }) =>
      Look(
        themeMode: themeMode ?? this.themeMode,
        pureBlack: pureBlack ?? this.pureBlack,
        palette: palette ?? this.palette,
        seed: seed == null ? this.seed : seed(),
        shading: shading ?? this.shading,
        scale: scale ?? this.scale,
        backdrop: backdrop ?? this.backdrop,
        savedSeeds: savedSeeds ?? this.savedSeeds,
        blur: blur ?? this.blur,
        font: font ?? this.font,
        nav: nav ?? this.nav,
        style: style ?? this.style,
        cards: cards ?? this.cards,
        buttons: buttons ?? this.buttons,
        mutedCards: mutedCards ?? this.mutedCards,
        fadeCards: fadeCards ?? this.fadeCards,
        cardOpacity: cardOpacity ?? this.cardOpacity,
        cardBorder: cardBorder ?? this.cardBorder,
        appBorder: appBorder ?? this.appBorder,
        borderOpacity: borderOpacity ?? this.borderOpacity,
        glassTilt: glassTilt ?? this.glassTilt,
        compactCards: compactCards ?? this.compactCards,
        statusStripe: statusStripe ?? this.statusStripe,
        styleColour: styleColour ?? this.styleColour,
        haptics: haptics ?? this.haptics,
        swipeRight: swipeRight ?? this.swipeRight,
        swipeLeft: swipeLeft ?? this.swipeLeft,
      );

  Look withStyle(AppStyle style) {
    const solid = Finish.solid;
    final (nav, cards, buttons) = switch (style) {
      AppStyle.expressive => (NavStyle.expressive, solid, solid),
      AppStyle.material => (NavStyle.material, solid, solid),
      AppStyle.ios => (NavStyle.liquid, Finish.liquid, Finish.liquid),
      AppStyle.frosted => (NavStyle.frosted, Finish.frosted, Finish.frosted),
      AppStyle.oreo => (NavStyle.oreo, solid, solid),
      AppStyle.kitkat => (NavStyle.kitkat, solid, solid),
    };
    final colourful = backdrop == Backdrop.mesh || backdrop == Backdrop.moving;
    return copyWith(
      style: style,
      nav: nav,
      cards: cards,
      buttons: buttons,
      glassTilt: true,
      styleColour: style.isPlatform,
      // A font the user chose stays. 2.0.0 gave the old styles the system's.
      font: font == _ownFont(this.style) ||
              this.style.isOld && font == AppFont.system
          ? _ownFont(style)
          : font,
      backdrop: switch (style) {
        // Glass only shows with colour behind it.
        AppStyle.ios => Backdrop.mesh,
        AppStyle.kitkat => Backdrop.gradient,
        AppStyle.oreo => Backdrop.plain,
        _ when colourful => backdrop,
        // Frosted cards only show with colour behind them.
        AppStyle.frosted => Backdrop.mesh,
        _ => Backdrop.gradient,
      },
    );
  }

  String encode() => jsonEncode({
        'themeMode': themeMode.name,
        'pureBlack': pureBlack,
        'palette': palette.name,
        'seed': seed,
        'shading': shading,
        'scale': scale,
        'backdrop': backdrop.name,
        'savedSeeds': savedSeeds,
        'blur': blur,
        'font': font.name,
        'nav': nav.name,
        'style': style.name,
        'cards': cards.name,
        'buttons': buttons.name,
        'mutedCards': mutedCards,
        'fadeCards': fadeCards,
        'cardOpacity': cardOpacity,
        'cardBorder': cardBorder,
        'appBorder': appBorder,
        'borderOpacity': borderOpacity,
        'glassTilt': glassTilt,
        'compactCards': compactCards,
        'statusStripe': statusStripe,
        'styleColour': styleColour,
        'haptics': haptics,
        'swipeRight': swipeRight.name,
        'swipeLeft': swipeLeft.name,
      });

  /// Anything missing or unknown keeps its default.
  static Look decode(String? raw) {
    const base = Look();
    final Map<String, dynamic> m;
    try {
      m = jsonDecode(raw ?? '') as Map<String, dynamic>;
    } catch (_) {
      return base;
    }
    T pick<T extends Enum>(List<T> values, String key, T fallback) =>
        values.asNameMap()[m[key]] ?? fallback;
    bool flag(String key, bool fallback) =>
        m[key] is bool ? m[key] as bool : fallback;
    double number(String key, double low, double high, [double or = 1]) =>
        m[key] is num ? (m[key] as num).toDouble().clamp(low, high) : or;
    return Look(
      themeMode: pick(ThemeMode.values, 'themeMode', base.themeMode),
      pureBlack: flag('pureBlack', base.pureBlack),
      palette: pick(DynamicSchemeVariant.values, 'palette', base.palette),
      seed: m['seed'] is int ? m['seed'] as int : null,
      shading: number('shading', 0, 2),
      scale: number('scale', 0.8, 1.2),
      // Before there were several, this was a switch.
      backdrop: pick(Backdrop.values, 'backdrop',
          flag('gradient', true) ? base.backdrop : Backdrop.plain),
      savedSeeds: [
        if (m['savedSeeds'] case final List<dynamic> seeds)
          for (final seed in seeds)
            if (seed is int) seed
      ],
      blur: flag('blur', base.blur),
      font: pick(AppFont.values, 'font', base.font),
      nav: pick(NavStyle.values, 'nav', base.nav),
      style: pick(AppStyle.values, 'style', base.style),
      cards: pick(Finish.values, 'cards', base.cards),
      buttons: pick(Finish.values, 'buttons', base.buttons),
      mutedCards: flag('mutedCards', base.mutedCards),
      fadeCards: flag('fadeCards', base.fadeCards),
      cardOpacity: number('cardOpacity', 0.1, 1),
      cardBorder: flag('cardBorder', base.cardBorder),
      appBorder: flag('appBorder', base.appBorder),
      borderOpacity: number('borderOpacity', 0, 1, base.borderOpacity),
      glassTilt: flag('glassTilt', base.glassTilt),
      compactCards: flag('compactCards', base.compactCards),
      statusStripe: flag('statusStripe', base.statusStripe),
      styleColour: flag('styleColour', base.styleColour),
      haptics: flag('haptics', base.haptics),
      swipeRight: pick(SwipeChoice.values, 'swipeRight', base.swipeRight),
      swipeLeft: pick(SwipeChoice.values, 'swipeLeft', base.swipeLeft),
    );
  }
}

const _lookKey = 'look';
const customFontFamily = 'KeeperCustom';

final lookNotifier = ValueNotifier<Look>(const Look());

Future<void> loadLook(SharedPreferences prefs) async {
  var look = Look.decode(prefs.getString(_lookKey));
  if (look.font == AppFont.custom && !await _loadCustomFont()) {
    look = look.copyWith(font: AppFont.inter);
  }
  lookNotifier.value = look;
}

Future<void> saveLook(Look look) async {
  lookNotifier.value = look;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_lookKey, look.encode());
}

Future<File> _fontFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/custom_font');

Future<bool> _loadCustomFont() async {
  try {
    final bytes = await (await _fontFile()).readAsBytes();
    await (FontLoader(customFontFamily)
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
    return true;
  } catch (_) {
    return false;
  }
}

/// Keeps a copy of [bytes] as the app's font. False if it isn't a font.
Future<bool> importFont(Uint8List bytes) async {
  if (bytes.length < 4) return false;
  // TrueType, OpenType and TrueType collection signatures. The engine accepts
  // anything without complaint, then shows boxes.
  final head = ByteData.sublistView(bytes).getUint32(0);
  if (!const [0x00010000, 0x4F54544F, 0x74727565, 0x74746366].contains(head)) {
    return false;
  }
  await (await _fontFile()).writeAsBytes(bytes);
  return _loadCustomFont();
}

/// Vibration, unless it is turned off in settings.
abstract final class Haptics {
  static void tick() {
    if (lookNotifier.value.haptics) HapticFeedback.selectionClick();
  }

  static void thud() {
    if (lookNotifier.value.haptics) HapticFeedback.mediumImpact();
  }
}
