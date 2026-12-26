import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import 'widgets/slider_thumbs.dart';
import 'widgets/surfaces.dart';
import 'widgets/glass_rim.dart';

// Midpoint of the icon's cyan-teal gradient
const brandSeed = Color(0xFF00C4A8);

final _schemes = <(int, Brightness, DynamicSchemeVariant), ColorScheme>{};

/// Settings and both themes ask for the same few schemes on every change.
ColorScheme seedScheme(Color seed, Brightness brightness,
    [DynamicSchemeVariant variant = DynamicSchemeVariant.tonalSpot]) {
  // Dragging the colour picker makes a new one for each step.
  if (_schemes.length > 60) _schemes.clear();
  return _schemes[(seed.toARGB32(), brightness, variant)] ??=
      ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          dynamicSchemeVariant: variant);
}

/// For screens with no app bar to match the system bars to the page.
SystemUiOverlayStyle systemBars(ThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  return (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
      .copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: theme.scaffoldBackgroundColor,
    systemNavigationBarIconBrightness:
        dark ? Brightness.light : Brightness.dark,
  );
}

/// A screen's title and the dial's verdict: Inter's cut for large sizes.
TextStyle titleStyle(TextTheme text, Color color, [double size = 22]) =>
    text.titleLarge!.copyWith(
      fontSize: size,
      height: 1.15,
      letterSpacing: size * -0.02,
      color: color,
      fontWeight: FontWeight.w600,
      fontVariations: const [
        FontVariation('opsz', 32),
        FontVariation('wght', 640),
      ],
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// For taking something away, or a problem to fix.
ButtonStyle dangerButton(ColorScheme cs) => FilledButton.styleFrom(
    backgroundColor: cs.error, foregroundColor: cs.onError);

/// The same, on a card's row.
ButtonStyle smallDangerButton(ColorScheme cs) => dangerButton(cs).copyWith(
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    padding:
        const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)));

const _subThemes = FlexSubThemesData(
  interactionEffects: true,
  defaultRadius: 10,
  elevatedButtonRadius: 10,
  outlinedButtonRadius: 10,
  textButtonRadius: 10,
  filledButtonRadius: 10,
  cardRadius: 10,
  inputDecoratorRadius: 8,
  inputDecoratorUnfocusedHasBorder: true,
  dialogRadius: 16,
  bottomSheetRadius: 16,
  chipRadius: 8,
  switchSchemeColor: SchemeColor.primary,
  checkboxSchemeColor: SchemeColor.primary,
  radioSchemeColor: SchemeColor.primary,
  navigationBarSelectedLabelSchemeColor: SchemeColor.primary,
  navigationBarSelectedIconSchemeColor: SchemeColor.primary,
  navigationBarIndicatorSchemeColor: SchemeColor.primaryContainer,
);

/// The controls of the chosen style.
ThemeData _styled(ThemeData theme, Look look) {
  final surfaces = Surfaces.from(look);
  final cs = theme.colorScheme;
  final style = look.style;
  final ios = style == AppStyle.ios;
  final holo = style == AppStyle.kitkat;
  final old = style.isOld;
  final dark = cs.brightness == Brightness.dark;
  final mark = surfaces.mark(cs);
  final text = theme.textTheme;

  final shape = WidgetStateProperty.resolveWith<OutlinedBorder>((states) =>
      RoundedRectangleBorder(
          // Material 3 Expressive buttons square off while pressed.
          borderRadius: BorderRadius.circular(style == AppStyle.expressive &&
                  look.buttons != Finish.liquid &&
                  states.contains(WidgetState.pressed)
              ? 12
              : surfaces.button)));
  ButtonStyle morph(ButtonStyle? style) =>
      (style ?? const ButtonStyle()).copyWith(shape: shape);
  final glass = look.buttons != Finish.solid;
  final liquid = surfaces.liquid;
  final rounded = liquid
      ? GlassShape(
          borderRadius: BorderRadius.circular(surfaces.dialog), dark: dark)
      : RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(surfaces.dialog));

  return theme.copyWith(
    extensions: [surfaces],
    // The sparkle ripple reads as grain on these tones.
    splashFactory:
        ios || holo ? NoSplash.splashFactory : InkRipple.splashFactory,
    highlightColor: holo ? mark.withValues(alpha: 0.4) : null,
    filledButtonTheme: FilledButtonThemeData(
        style: morph(theme.filledButtonTheme.style).copyWith(
      elevation: style == AppStyle.oreo && !glass
          ? const WidgetStatePropertyAll<double>(2)
          : null,
      side: glass ? surfaces.glassSide(theme.brightness) : null,
      backgroundBuilder: glass ? surfaces.buttonSheen : null,
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: morph(theme.outlinedButtonTheme.style).copyWith(
      side: glass ? surfaces.glassSide(theme.brightness) : null,
      backgroundBuilder: surfaces.buttonSheen,
    )),
    textButtonTheme:
        TextButtonThemeData(style: morph(theme.textButtonTheme.style)),
    // Icon buttons were always round.
    iconButtonTheme: IconButtonThemeData(
        style: old && !liquid
            ? theme.iconButtonTheme.style
            : morph(theme.iconButtonTheme.style)),
    dialogTheme: theme.dialogTheme.copyWith(
      // The screen behind is blurred, or it has to be hidden.
      backgroundColor: liquid
          ? cs.surfaceContainerHigh.withValues(alpha: look.blur ? 0.66 : 0.97)
          : null,
      elevation: liquid ? 0 : null,
      shape: rounded,
      titleTextStyle: holo
          ? text.titleLarge?.copyWith(color: mark)
          : ios
              ? text.titleMedium?.copyWith(fontWeight: FontWeight.w600)
              : null,
    ),
    appBarTheme: !surfaces.platform
        ? theme.appBarTheme
            .copyWith(titleTextStyle: titleStyle(text, cs.onSurface))
        : theme.appBarTheme.copyWith(
            centerTitle: ios,
            titleTextStyle: ios
                ? text.titleMedium?.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface)
                : text.titleLarge?.copyWith(
                    fontSize: holo ? 18 : 20,
                    fontWeight: holo ? FontWeight.w400 : FontWeight.w500,
                    color: holo ? cs.onSurface : cs.primary),
            backgroundColor: !old
                ? null
                : holo
                    ? (dark ? const Color(0xFF222222) : const Color(0xFFDDDDDD))
                    : (dark
                        ? const Color(0xFF212121)
                        : const Color(0xFFEFEFEF)),
            foregroundColor: style == AppStyle.oreo ? cs.primary : null,
            iconTheme: style == AppStyle.oreo
                ? IconThemeData(color: cs.primary)
                : null,
            scrolledUnderElevation: 0,
          ),
    actionIconTheme: !ios && !holo
        ? null
        : ActionIconThemeData(
            backButtonIconBuilder: (_) =>
                const Icon(Icons.arrow_back_ios_new, size: 20)),
    chipTheme: switch (style) {
      _ when liquid => theme.chipTheme.copyWith(
          shape: GlassShape(dark: dark, raised: true),
          side: BorderSide.none,
          showCheckmark: false,
          backgroundColor: surfaces.buttonFill(cs.surface),
          selectedColor: surfaces.chosenFill(cs.primary),
          secondaryLabelStyle: TextStyle(color: cs.onPrimary),
        ),
      AppStyle.ios => theme.chipTheme.copyWith(
          shape: const StadiumBorder(),
          side: BorderSide.none,
          showCheckmark: false,
          backgroundColor: cs.onSurface.withValues(alpha: 0.08),
          selectedColor: cs.primary,
          secondaryLabelStyle: TextStyle(color: cs.onPrimary),
        ),
      AppStyle.oreo => theme.chipTheme.copyWith(
          shape: const StadiumBorder(),
          side: BorderSide.none,
          showCheckmark: false,
          backgroundColor: cs.surfaceContainerHighest,
          selectedColor: cs.primary,
          secondaryLabelStyle: TextStyle(color: cs.onPrimary),
        ),
      AppStyle.kitkat => theme.chipTheme.copyWith(
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(2))),
          side: BorderSide.none,
          showCheckmark: false,
          backgroundColor: cs.onSurface.withValues(alpha: 0.1),
          selectedColor: mark,
          secondaryLabelStyle:
              const TextStyle(color: Colors.black, fontWeight: FontWeight.w600),
        ),
      _ => null,
    },
    sliderTheme: switch (style) {
      _ when ios || liquid => theme.sliderTheme.copyWith(
          trackHeight: 6,
          activeTrackColor: cs.primary,
          inactiveTrackColor: cs.onSurface.withValues(alpha: 0.12),
          activeTickMarkColor: Colors.transparent,
          inactiveTickMarkColor: Colors.transparent,
          thumbShape: CapsuleThumb(glass: liquid, dark: dark),
          // Unseen, but it keeps the slider easy to grab.
          overlayColor: Colors.transparent,
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
          showValueIndicator: ShowValueIndicator.never,
        ),
      AppStyle.oreo => theme.sliderTheme.copyWith(
          trackHeight: 2,
          activeTrackColor: cs.primary,
          thumbColor: cs.primary,
          inactiveTrackColor: cs.onSurface.withValues(alpha: 0.26),
          trackShape: const RectangularSliderTrackShape(),
          thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 7, elevation: 0, pressedElevation: 0),
          activeTickMarkColor: Colors.transparent,
          inactiveTickMarkColor: Colors.transparent,
        ),
      AppStyle.kitkat => theme.sliderTheme.copyWith(
          trackHeight: 2,
          activeTrackColor: mark,
          thumbColor: mark,
          disabledThumbColor: cs.outline,
          inactiveTrackColor: cs.onSurface.withValues(alpha: 0.2),
          trackShape: const RectangularSliderTrackShape(),
          thumbShape: const HaloThumb(),
          // Unseen, but it keeps the slider easy to grab.
          overlayColor: Colors.transparent,
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
          activeTickMarkColor: Colors.transparent,
          inactiveTickMarkColor: Colors.transparent,
          showValueIndicator: ShowValueIndicator.never,
        ),
      AppStyle.material => theme.sliderTheme.copyWith(
          // Material 3's current slider: a thick track cut by a bar.
          trackHeight: 16,
          activeTrackColor: cs.primary,
          inactiveTrackColor: cs.secondaryContainer,
          thumbColor: cs.primary,
          trackShape: const GappedSliderTrackShape(),
          thumbShape: const HandleThumbShape(),
          thumbSize: const WidgetStatePropertyAll(Size(4, 36)),
          trackGap: 6,
        ),
      _ => null,
    },
    inputDecorationTheme: switch (style) {
      _ when ios || liquid => InputDecorationTheme(
          filled: true,
          fillColor: cs.onSurface.withValues(alpha: 0.07),
          border: const OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.all(Radius.circular(22))),
        ),
      AppStyle.oreo || AppStyle.kitkat => InputDecorationTheme(
          focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: mark, width: 2)),
          border: const UnderlineInputBorder(),
        ),
      _ => null,
    },
    snackBarTheme: liquid
        ? theme.snackBarTheme.copyWith(
            elevation: 0,
            backgroundColor: cs.inverseSurface.withValues(alpha: 0.9),
            shape: GlassShape(
                borderRadius: BorderRadius.circular(26), dark: !dark))
        : !old
            ? null
            : theme.snackBarTheme.copyWith(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(2))),
    pageTransitionsTheme: switch (style) {
      AppStyle.ios => const PageTransitionsTheme(builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        }),
      // What Android 8 did.
      AppStyle.oreo || AppStyle.kitkat => const PageTransitionsTheme(builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        }),
      _ => null,
    },
  );
}

/// The accent and greys of the system a style copies.
Color _nativeAccent(AppStyle style, bool dark) => switch (style) {
      AppStyle.ios => dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF),
      // Android 8.1's Settings.
      AppStyle.oreo => dark ? const Color(0xFF80CBC4) : const Color(0xFF00897B),
      // Holo's blue, dark enough on a light page to read as text.
      _ => dark ? const Color(0xFF33B5E5) : const Color(0xFF007FAB),
    };

(ColorScheme, Color) _native(ColorScheme cs, AppStyle style) {
  final dark = cs.brightness == Brightness.dark;
  final (page, card, on, highest, ink, soft) = switch ((style, dark)) {
    (AppStyle.ios, false) => (
        0xFFF2F2F7,
        0xFFFFFFFF,
        0xFFF2F2F7,
        0xFFE5E5EA,
        0xFF000000,
        0xFF6C6C70
      ),
    (AppStyle.ios, true) => (
        0xFF000000,
        0xFF1C1C1E,
        0xFF2C2C2E,
        0xFF3A3A3C,
        0xFFFFFFFF,
        0xFFAEAEB2
      ),
    (AppStyle.oreo, false) => (
        0xFFFAFAFA,
        0xFFFFFFFF,
        0xFFF5F5F5,
        0xFFE0E0E0,
        0xFF212121,
        0xFF666666
      ),
    (AppStyle.oreo, true) => (
        0xFF303030,
        0xFF424242,
        0xFF383838,
        0xFF616161,
        0xFFFFFFFF,
        0xFFC0C0C0
      ),
    (_, false) => (
        0xFFF3F3F3,
        0xFFFFFFFF,
        0xFFFFFFFF,
        0xFFDDDDDD,
        0xFF000000,
        0xFF4C4C4C
      ),
    (_, true) => (
        0xFF000000,
        0xFF282828,
        0xFF1B1B1B,
        0xFF3A3A3A,
        0xFFF3F3F3,
        0xFFB2B2B2
      ),
  };
  return (
    cs.copyWith(
      surface: Color(on),
      surfaceDim: Color(page),
      surfaceBright: Color(card),
      surfaceContainerLowest: Color(card),
      surfaceContainerLow: Color(page),
      surfaceContainer: Color(card),
      surfaceContainerHigh: Color(card),
      surfaceContainerHighest: Color(highest),
      onSurface: Color(ink),
      onSurfaceVariant: Color(soft),
    ),
    Color(page),
  );
}

ThemeData buildLightTheme(ColorScheme? dynamic, Color? seed,
        [Look look = const Look()]) =>
    _build(Brightness.light, dynamic, seed, look);

ThemeData buildDarkTheme(ColorScheme? dynamic, Color? seed,
        [Look look = const Look()]) =>
    _build(Brightness.dark, dynamic, seed, look);

/// The wallpaper scheme comes without Material's container tones, and Flutter
/// then gives every card the page's own colour.
ColorScheme _withCardTones(ColorScheme scheme) {
  final tones = seedScheme(scheme.primary, scheme.brightness);
  return scheme.copyWith(
    surfaceDim: tones.surfaceDim,
    surfaceBright: tones.surfaceBright,
    surfaceContainerLowest: tones.surfaceContainerLowest,
    surfaceContainerLow: tones.surfaceContainerLow,
    surfaceContainer: tones.surfaceContainer,
    surfaceContainerHigh: tones.surfaceContainerHigh,
    surfaceContainerHighest: tones.surfaceContainerHighest,
  );
}

/// Blends every surface towards the accent. From FilePipe (GPLv3).
ColorScheme _shaded(ColorScheme cs, double shading) {
  final dark = cs.brightness == Brightness.dark;
  final accent = Color.lerp(cs.primary, cs.primaryContainer, dark ? 0.4 : 0.3)!;
  Color tint(Color surface) =>
      Color.lerp(surface, accent, (dark ? 0.22 : 0.10) * shading)!;
  return cs.copyWith(
    surface: tint(cs.surface),
    surfaceDim: tint(cs.surfaceDim),
    surfaceBright: tint(cs.surfaceBright),
    surfaceContainerLowest: tint(cs.surfaceContainerLowest),
    surfaceContainerLow: tint(cs.surfaceContainerLow),
    surfaceContainer: tint(cs.surfaceContainer),
    surfaceContainerHigh: tint(cs.surfaceContainerHigh),
    surfaceContainerHighest: tint(cs.surfaceContainerHighest),
  );
}

/// Black pages, with cards just light enough to see. From FilePipe (GPLv3).
ColorScheme _onBlack(ColorScheme cs) => cs.copyWith(
      surface: const Color(0xFF050505),
      surfaceDim: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF111111),
      surfaceContainer: const Color(0xFF1A1A1A),
      surfaceContainerHigh: const Color(0xFF242424),
      surfaceContainerHighest: const Color(0xFF303030),
    );

ThemeData _build(
    Brightness brightness, ColorScheme? dynamic, Color? seed, Look look) {
  final dark = brightness == Brightness.dark;
  final native = look.usesStyleColour;
  if (native) dynamic = null;
  final own = native
      ? _nativeAccent(look.style, false)
      : look.seed == null
          ? brandSeed
          : Color(look.seed!);
  // Wallpaper colours come as a finished scheme, so another palette style has
  // to start again from its main colour.
  var scheme = dynamic != null && look.palette == DynamicSchemeVariant.tonalSpot
      ? _withCardTones(dynamic)
      : seedScheme(dynamic?.primary ?? (native ? own : seed ?? own), brightness,
          look.palette);
  if (native) {
    final accent = _nativeAccent(look.style, dark);
    scheme = scheme.copyWith(
      primary: accent,
      onPrimary:
          ThemeData.estimateBrightnessForColor(accent) == Brightness.dark ||
                  look.style == AppStyle.ios
              ? Colors.white
              : Colors.black,
    );
  }
  final black = dark && look.pureBlack;
  final ColorScheme cs;
  final Color page;
  if (black) {
    (cs, page) = (_onBlack(scheme), Colors.black);
  } else if (look.style.isPlatform) {
    // These systems have plain grey surfaces, so tint them only a little.
    final (plain, plainPage) = _native(scheme, look.style);
    (cs, page) = (_shaded(plain, look.shading * 0.2), plainPage);
  } else {
    cs = _shaded(scheme, look.shading);
    page = Color.lerp(
        scheme.surface, dark ? Colors.black : Colors.white, dark ? 0.3 : 0.6)!;
  }
  // The surfaces are finished here. Flex only blends the ones cards don't use.
  final base = (dark
          ? FlexColorScheme.dark(
              colorScheme: cs,
              scaffoldBackground: page,
              subThemesData: _subThemes)
          : FlexColorScheme.light(
              colorScheme: cs,
              scaffoldBackground: page,
              subThemesData: _subThemes))
      .toTheme;
  final text = (dark ? ThemeData.dark() : ThemeData.light()).textTheme;
  final type = base.typography;
  return _styled(
      base.copyWith(
        // Material's letter spacing is made for Roboto and leaves others gappy.
        typography: look.font != AppFont.inter && look.font != AppFont.custom
            ? type
            : type.copyWith(
                englishLike: type.englishLike.apply(letterSpacingFactor: 0),
                dense: type.dense.apply(letterSpacingFactor: 0)),
        colorScheme: cs,
        scaffoldBackgroundColor: page,
        textTheme: switch (look.font) {
          AppFont.inter => text.apply(fontFamily: 'Inter'),
          AppFont.custom => text.apply(
              fontFamily: customFontFamily,
              fontFamilyFallback: const ['Inter']),
          AppFont.kitkat => text.apply(fontFamily: 'RobotoKitKat'),
          AppFont.oreo => text.apply(fontFamily: 'RobotoOreo'),
          AppFont.system => text,
        },
        snackBarTheme: base.snackBarTheme.copyWith(
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      look);
}
