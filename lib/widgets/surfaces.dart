import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../look.dart';
import 'glass_rim.dart';

/// The nine-bump "cookie" of FilePipe, Remember and ObtainX.
const cookieShape = StarBorder(
  points: 9,
  innerRadiusRatio: 0.86,
  pointRounding: 0.5,
  valleyRounding: 0.4,
);

/// What cards and buttons are made of and how they are shaped. Part of the
/// theme, so everything follows when it changes.
@immutable
class Surfaces extends ThemeExtension<Surfaces> {
  const Surfaces({
    this.style = AppStyle.expressive,
    this.cards = Finish.solid,
    this.buttons = Finish.solid,
    this.muted = false,
    this.fade = false,
    this.opacity = 1,
    this.border = true,
    this.appBorder = false,
    this.borderOpacity = 0.07,
    this.stripe = true,
    this.compact = false,
    this.native = false,
  });

  Surfaces.from(Look look)
      : style = look.style,
        cards = look.cards,
        buttons = look.buttons,
        muted = look.mutedCards,
        fade = look.fadeCards,
        opacity = look.cardOpacity,
        border = look.cardBorder,
        appBorder = look.appBorder,
        borderOpacity = look.borderOpacity,
        stripe = look.statusStripe,
        compact = look.compactCards,
        native = look.usesStyleColour;

  static Surfaces of(BuildContext context) => ofTheme(Theme.of(context));

  static Surfaces ofTheme(ThemeData theme) =>
      theme.extension<Surfaces>() ?? const Surfaces();

  final AppStyle style;
  final Finish cards, buttons;

  /// Coloured cards use a soft version of their app's colour.
  final bool muted;

  /// Open coloured cards fade towards the bottom.
  final bool fade;

  /// Of a card's background, 1 being all there.
  final double opacity;

  /// The line round a card, whether it takes its app's colour, and how strong.
  final bool border, appBorder;
  final double borderOpacity;

  /// Cards carry their state as a line down the left.
  final bool stripe;

  /// One row of buttons at the top of an open card.
  final bool compact;

  /// The accent is the system's own.
  final bool native;

  /// Copies a system with controls unlike Material 3's.
  bool get platform => style.isPlatform;

  /// Corners at the ends of a run of cards, and between its cards.
  double get outer => switch (style) {
        AppStyle.expressive => 24,
        AppStyle.ios => 26,
        AppStyle.frosted => 22,
        AppStyle.material => 12,
        AppStyle.oreo || AppStyle.kitkat => 0,
      };
  double get inner => switch (style) {
        AppStyle.expressive => 4,
        AppStyle.frosted => 8,
        AppStyle.material => 12,
        _ => 0,
      };
  double get gap => switch (style) {
        AppStyle.expressive => 3,
        AppStyle.frosted => 4,
        AppStyle.material => 8,
        _ => 0,
      };

  /// Between the rows inside a card.
  double get rowGap => platform ? 1 : 3;

  /// Names on cards and rows.
  FontWeight get titleWeight => style.isOld ? FontWeight.w400 : FontWeight.w600;

  /// The hairline that sets a card off from a page of nearly the same colour.
  /// A share of the ink over the card itself, so it is equally faint in every
  /// palette. The scheme's own outline is much darker in some than in others.
  /// Null where cards touch and have a [divider] instead.
  BorderSide? edge(ColorScheme cs, [Color? app]) => platform || !border
      ? null
      : BorderSide(
          // An app's colour on a card of that colour needs some ink to show.
          color:
              (app == null ? cs.onSurface : Color.lerp(app, cs.onSurface, 0.3)!)
                  .withValues(alpha: _edgeStrength(app)),
          width: app == null ? 0.8 : 1.4);

  double _edgeStrength(Color? app) {
    // The strength is meant for the apps' colours. In grey it is harsh.
    final strength = appBorder && app == null ? 0.07 : borderOpacity;
    // Glass has a lit edge, which the usual faint line would only muddy.
    return app == null && cards == Finish.liquid
        ? math.max(0, strength - 0.07)
        : strength;
  }

  /// Behind a run of cards that paint themselves. Two see-through layers would
  /// add up.
  Color runFill(ColorScheme cs) =>
      opacity < 1 && cards == Finish.solid ? Colors.transparent : cardFill(cs);

  /// Extra room round an open card.
  double get openGap => switch (style) {
        AppStyle.ios => 16,
        AppStyle.oreo || AppStyle.kitkat => 0,
        _ => 5,
      };

  /// Buttons, switches, chips and whatever floats are liquid glass. It has the
  /// same shape in every style.
  bool get liquid => buttons == Finish.liquid;

  /// Corners of buttons, menus and dialogs.
  double get button => switch (style) {
        _ when liquid => 28,
        AppStyle.oreo || AppStyle.kitkat => 2,
        _ => 28,
      };
  double get menu => switch (style) {
        _ when liquid => 26,
        AppStyle.oreo || AppStyle.kitkat => 2,
        AppStyle.material => 8,
        AppStyle.ios => 26,
        _ => 22,
      };
  double get dialog => switch (style) {
        _ when liquid => 34,
        AppStyle.oreo || AppStyle.kitkat => 2,
        AppStyle.ios => 34,
        _ => 28,
      };

  /// Where connected buttons meet.
  double get joint => switch (style) {
        // The light on glass follows a pill.
        _ when liquid => 22,
        AppStyle.frosted => 12,
        _ => 8,
      };

  /// The line under a card. Oreo only had one at the end of each group.
  Color? divider(ColorScheme cs, {required bool last}) =>
      platform && last == (style == AppStyle.oreo)
          ? cs.onSurface.withValues(alpha: 0.13)
          : null;

  /// How far that line starts from the left.
  double get dividerInset => switch (style) {
        AppStyle.ios => 56,
        AppStyle.kitkat => 8,
        _ => 0,
      };

  /// Holo's bright blue is too light for words, so only marks use it.
  Color mark(ColorScheme cs) =>
      native && style == AppStyle.kitkat ? const Color(0xFF33B5E5) : cs.primary;

  /// Switches on iOS are green whatever the app's colour, unless it has its own.
  /// KitKat's were a deeper blue than its marks.
  Color switchColor(ColorScheme cs) => switch (style) {
        AppStyle.ios when native => cs.brightness == Brightness.dark
            ? const Color(0xFF30D158)
            : const Color(0xFF34C759),
        AppStyle.kitkat when native => const Color(0xFF0882A9),
        _ => mark(cs),
      };

  /// An app's colour as its card shows it.
  Color? appColor(ThemeData theme, Color? app) {
    if (app == null || !muted) return app;
    return theme.brightness == Brightness.dark
        ? Color.lerp(theme.colorScheme.surfaceContainerHigh, app, 0.34)
        : Color.lerp(Colors.white, app, 0.34);
  }

  /// The page is a smooth wash of colour, so a see-through card looks just like
  /// one that blurs it, without the cost of a blur for every card.
  Color cardFill(ColorScheme cs, [Color? app]) {
    final dark = cs.brightness == Brightness.dark;
    final fill = switch (cards) {
      // Their lists have no cards, only rows on the page.
      Finish.solid when style.isOld => app ?? Colors.transparent,
      Finish.solid => app ?? cs.surfaceContainerHigh,
      Finish.frosted => app?.withValues(alpha: 0.62) ??
          (dark ? Colors.white : cs.surfaceContainerHigh)
              .withValues(alpha: dark ? 0.12 : 0.62),
      Finish.liquid => app?.withValues(alpha: 0.4) ??
          (dark ? Colors.white : cs.surfaceContainerHigh)
              .withValues(alpha: dark ? 0.05 : 0.24),
    };
    return opacity == 1 ? fill : fill.withValues(alpha: fill.a * opacity);
  }

  /// Lets the card show through a button on it.
  Color buttonFill(Color color) => switch (buttons) {
        Finish.solid => color,
        Finish.frosted => color.withValues(alpha: color.a * 0.7),
        Finish.liquid => color.withValues(alpha: color.a * 0.32),
      };

  /// The chosen one among glass buttons. Its words need most of the colour.
  Color chosenFill(Color color) =>
      liquid ? color.withValues(alpha: color.a * 0.86) : color;

  /// For the tonal icon buttons in headers. Null leaves them as they are.
  ButtonStyle? iconButton(ColorScheme cs) {
    if (buttons != Finish.solid) {
      final fill = style == AppStyle.ios
          ? cs.surfaceContainerHigh.withValues(alpha: 0.7)
          : buttonFill(cs.secondaryContainer);
      return IconButton.styleFrom(
        backgroundColor: fill,
        foregroundColor:
            style == AppStyle.ios ? cs.onSurface : cs.onSecondaryContainer,
      ).copyWith(
        side: glassSide(cs.brightness),
        backgroundBuilder: buttonSheen,
      );
    }
    // Action bar icons had no background then.
    return style.isOld
        ? IconButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: cs.onSurfaceVariant)
        : null;
  }

  WidgetStateProperty<BorderSide?> glassSide(Brightness brightness) =>
      // Liquid glass draws its own rim, where the light falls.
      WidgetStatePropertyAll(buttons == Finish.liquid
          ? BorderSide.none
          : BorderSide(
              color: Colors.white
                  .withValues(alpha: brightness == Brightness.dark ? 0.2 : 0.6),
              width: 0.8));

  /// The light on a button of liquid glass.
  ButtonLayerBuilder? get buttonSheen => buttons != Finish.liquid
      ? null
      : (context, states, child) => Glass(
            raised: true,
            words: true,
            strength: states.contains(WidgetState.disabled) ? 0.4 : 1,
            child: child ?? const SizedBox.shrink(),
          );

  @override
  Surfaces copyWith() => this;

  @override
  Surfaces lerp(Surfaces? other, double t) => t < 0.5 ? this : other ?? this;

  @override
  bool operator ==(Object other) =>
      other is Surfaces &&
      style == other.style &&
      cards == other.cards &&
      buttons == other.buttons &&
      muted == other.muted &&
      fade == other.fade &&
      opacity == other.opacity &&
      border == other.border &&
      appBorder == other.appBorder &&
      borderOpacity == other.borderOpacity &&
      stripe == other.stripe &&
      compact == other.compact &&
      native == other.native;

  @override
  int get hashCode => Object.hash(style, cards, buttons, muted, fade, stripe,
      native, opacity, border, appBorder, borderOpacity, compact);
}
