import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_settings_notifier.dart';
import '../l10n/l10n.dart';
import '../look.dart';
import '../theme.dart';
import '../services/app_info_service.dart';
import 'colour_picker.dart';
import 'connected_choice.dart';
import 'info_tip.dart';
import 'setting_choice.dart';
import 'setting_slider.dart';
import 'setting_switch.dart';
import 'style_picker.dart';
import 'smooth_size.dart';
import 'keeper_dialog.dart';

/// Colours to start from. Null is the app's own.
/// A colour needs more than the grey line to show.
const _appBorderOpacity = 0.6;

const _seeds = <int?>[
  null,
  0xFF3E7D34, // forest
  0xFFC0522B, // ember
  0xFFB98A00, // honey
  0xFF0284C7, // ocean
  0xFF5B5BD6, // iris
  0xFFA83279, // berry
  0xFF6B7280, // slate
];

/// Everything about how the app looks, as rows for three settings sections.
/// [picking] shows the maker of new colours.
({List<Widget> style, List<Widget> cards, List<Widget> effects}) lookRows(
    BuildContext context, Look look,
    {required bool picking, required VoidCallback onPick}) {
  final l10n = context.l10n;
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final native = look.usesStyleColour;
  final wallpaper = materialYouNotifier.value && !native;
  final dark = theme.brightness == Brightness.dark;
  final black = dark && look.pureBlack;
  void blocked() => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(l10n.lookNotInBlack)));

  Widget block(String title, Widget child, {String? tip}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Flexible(child: Text(title, style: theme.textTheme.bodyLarge)),
              if (tip != null) InfoTip(tip),
            ]),
            SizedBox(height: tip == null ? 10 : 2),
            child,
          ],
        ),
      );

  Future<void> pickSeed(int? seed) async {
    await _setWallpaper(false);
    await saveLook(
        lookNotifier.value.copyWith(seed: () => seed, styleColour: false));
  }

  Future<void> forget(int seed) async {
    final ok = await showKeeperDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.lookForgetColour),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.remove)),
        ],
      ),
    );
    if (ok != true) return;
    final now = lookNotifier.value;
    await saveLook(now.copyWith(
      savedSeeds: [
        for (final s in now.savedSeeds)
          if (s != seed) s
      ],
      seed: now.seed == seed ? () => null : null,
    ));
  }

  Widget finish(
          IconData icon, String title, Finish value, Look Function(Finish) set,
          {String? tip, String? note}) =>
      SettingChoice<Finish>(
        icon: icon,
        title: title,
        tip: tip,
        note: note,
        value: value,
        options: [
          (Finish.solid, l10n.finishSolid, null),
          (Finish.frosted, l10n.navFrosted, l10n.finishFrostedShort),
          (Finish.liquid, l10n.navLiquid, l10n.finishLiquidShort),
        ],
        onChanged: (v) => saveLook(set(v)),
      );

  return (
    style: [
      block(
        l10n.lookStyle,
        StylePicker(
            look: look, onPicked: (style) => saveLook(look.withStyle(style))),
      ),
      block(
        l10n.lookTheme,
        ConnectedChoice(
          value: ThemeMode.values.indexOf(look.themeMode),
          options: [
            (Icons.brightness_auto_outlined, l10n.lookSystem),
            (Icons.light_mode_outlined, l10n.lookLight),
            (Icons.dark_mode_outlined, l10n.lookDark),
          ],
          onChanged: (i) =>
              saveLook(look.copyWith(themeMode: ThemeMode.values[i])),
        ),
      ),
      // Nothing to see in a light theme.
      if (look.themeMode != ThemeMode.light)
        SettingSwitch(
          icon: Icons.contrast,
          title: l10n.lookBlack,
          tip: l10n.lookBlackTip,
          value: look.pureBlack,
          onChanged: (v) => saveLook(look.copyWith(pureBlack: v)),
        ),
      block(
        l10n.lookColour,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Swatch(
                  icon: Icons.wallpaper,
                  label: l10n.lookWallpaper,
                  selected: wallpaper,
                  onTap: () async {
                    await _setWallpaper(true);
                    await saveLook(
                        lookNotifier.value.copyWith(styleColour: false));
                  },
                ),
                if (look.style.isPlatform)
                  _Swatch(
                    icon: Icons.smartphone,
                    label: l10n.lookStyleColour,
                    selected: native,
                    onTap: () => saveLook(look.copyWith(styleColour: true)),
                  ),
                for (final seed in [..._seeds, ...look.savedSeeds])
                  _Swatch(
                    scheme: seedScheme(seed == null ? brandSeed : Color(seed),
                        theme.brightness, look.palette),
                    label: seed == null
                        ? l10n.lookOwnColour
                        : '#${seed.toRadixString(16).substring(2)}',
                    selected: !wallpaper && !native && look.seed == seed,
                    onTap: () => pickSeed(seed),
                    onLongPress: look.savedSeeds.contains(seed)
                        ? () => forget(seed!)
                        : null,
                  ),
                _Swatch(
                  icon: picking ? Icons.expand_less : Icons.add,
                  label: l10n.lookCustomColour,
                  selected: false,
                  onTap: onPick,
                ),
              ],
            ),
            SmoothSize(
              child: !picking
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: ColourPicker(
                        seed: look.seed ?? brandSeed.toARGB32(),
                        onPicked: pickSeed,
                        onSaved: (seed) async {
                          await pickSeed(seed);
                          final now = lookNotifier.value;
                          if (![..._seeds, ...now.savedSeeds].contains(seed)) {
                            await saveLook(now.copyWith(
                                savedSeeds: [...now.savedSeeds, seed]));
                          }
                          onPick();
                        },
                      ),
                    ),
            ),
            const SizedBox(height: 14),
            _Preview(cs),
          ],
        ),
      ),
      block(
        l10n.lookPalette,
        Wrap(
          spacing: 8,
          children: [
            for (final (variant, label) in [
              (DynamicSchemeVariant.tonalSpot, l10n.lookTonal),
              (DynamicSchemeVariant.neutral, l10n.lookNeutral),
              (DynamicSchemeVariant.vibrant, l10n.lookVibrant),
              (DynamicSchemeVariant.expressive, l10n.lookExpressive),
              (DynamicSchemeVariant.rainbow, l10n.lookRainbow),
              (DynamicSchemeVariant.monochrome, l10n.lookMonochrome),
            ])
              ChoiceChip(
                label: Text(label),
                selected: look.palette == variant,
                onSelected: (_) {
                  Haptics.tick();
                  saveLook(look.copyWith(palette: variant));
                },
              ),
          ],
        ),
        tip: l10n.lookPaletteTip,
      ),
      SettingSlider(
        icon: Icons.tonality,
        title: l10n.lookShading,
        tip: l10n.lookShadingNote,
        value: look.shading,
        max: 2,
        divisions: 20,
        live: true,
        enabled: !black,
        onBlocked: blocked,
        onChanged: (v) => saveLook(lookNotifier.value.copyWith(shading: v)),
      ),
      SettingChoice<AppFont>(
        icon: Icons.font_download_outlined,
        title: l10n.lookFont,
        tip: l10n.lookFontTip,
        value: look.font,
        options: [
          (AppFont.inter, 'Inter', null),
          (AppFont.system, l10n.lookFontSystem, null),
          (AppFont.oreo, 'Roboto', null),
          (AppFont.kitkat, 'Roboto 2013', null),
          (AppFont.custom, l10n.lookFontOwn, l10n.lookFontOwnShort),
        ],
        onChanged: (font) async {
          if (font == AppFont.custom && !await _pickFont(context)) return;
          await saveLook(lookNotifier.value.copyWith(font: font));
        },
      ),
      SettingSlider(
        icon: Icons.format_size,
        title: l10n.lookScale,
        tip: l10n.lookScaleTip,
        value: look.scale,
        min: 0.8,
        max: 1.2,
        divisions: 8,
        onChanged: (v) => saveLook(lookNotifier.value.copyWith(scale: v)),
      ),
    ],
    cards: [
      finish(Icons.view_agenda_outlined, l10n.lookCards, look.cards,
          (v) => look.copyWith(cards: v),
          tip: l10n.lookCardsTip,
          note: look.cards == Finish.liquid ? l10n.lookCardsCost : null),
      SettingSlider(
        icon: Icons.opacity,
        title: l10n.lookCardOpacity,
        value: look.cardOpacity,
        min: 0.1,
        max: 1,
        divisions: 18,
        live: true,
        onChanged: (v) => saveLook(lookNotifier.value.copyWith(cardOpacity: v)),
      ),
      // The styles that copy a system have rows instead of cards.
      if (!look.style.isPlatform) ...[
        SettingSwitch(
          icon: Icons.border_style,
          title: l10n.lookBorder,
          value: look.cardBorder,
          onChanged: (v) => saveLook(look.copyWith(cardBorder: v)),
        ),
        if (look.cardBorder) ...[
          SettingChoice<bool>(
            icon: Icons.border_color_outlined,
            title: l10n.lookBorderColour,
            value: look.appBorder,
            note: look.appBorder && !colorfulCardsNotifier.value
                ? l10n.lookBorderNeedsColour
                : null,
            options: [
              (false, l10n.lookBorderNormal, null),
              (true, l10n.lookBorderApp, l10n.lookBorderAppNote),
            ],
            // A colour as faint as the grey line would not show.
            onChanged: (v) => saveLook(look.copyWith(
                appBorder: v,
                borderOpacity: v
                    ? math.max(look.borderOpacity, _appBorderOpacity)
                    : math.min(
                        look.borderOpacity, const Look().borderOpacity))),
          ),
          SettingSlider(
            icon: Icons.line_weight,
            title: l10n.lookBorderOpacity,
            value: look.borderOpacity,
            resetTo:
                look.appBorder ? _appBorderOpacity : const Look().borderOpacity,
            max: 1,
            divisions: 100,
            live: true,
            onChanged: (v) =>
                saveLook(lookNotifier.value.copyWith(borderOpacity: v)),
          ),
        ],
      ],
      ValueListenableBuilder<bool>(
        valueListenable: colorfulCardsNotifier,
        builder: (context, on, _) => SettingSwitch(
          icon: Icons.style_outlined,
          title: l10n.colorfulAppCards,
          tip: l10n.colorfulCardsInfo,
          value: on,
          onChanged: _setColourful,
        ),
      ),
      if (colorfulCardsNotifier.value)
        SettingSwitch(
          icon: Icons.opacity,
          title: l10n.lookMuted,
          note: l10n.lookMutedNote,
          value: look.mutedCards,
          onChanged: (v) => saveLook(look.copyWith(mutedCards: v)),
        ),
      if (colorfulCardsNotifier.value)
        SettingSwitch(
          icon: Icons.gradient,
          title: l10n.lookFade,
          note: l10n.lookFadeNote,
          value: look.fadeCards,
          onChanged: (v) => saveLook(look.copyWith(fadeCards: v)),
        ),
      SettingSwitch(
        icon: Icons.vertical_split_outlined,
        title: l10n.lookStripe,
        note: l10n.lookStripeNote,
        value: look.statusStripe,
        onChanged: (v) => saveLook(look.copyWith(statusStripe: v)),
      ),
      SettingSwitch(
        icon: Icons.view_compact_outlined,
        title: l10n.lookCompact,
        note: l10n.lookCompactNote,
        value: look.compactCards,
        onChanged: (v) => saveLook(look.copyWith(compactCards: v)),
      ),
    ],
    effects: [
      finish(Icons.smart_button_outlined, l10n.lookButtons, look.buttons,
          (v) => look.copyWith(buttons: v)),
      SettingChoice<Backdrop>(
        icon: Icons.gradient,
        title: l10n.lookBackdrop,
        tip: l10n.lookBackdropTip,
        value: black ? Backdrop.plain : look.backdrop,
        options: [
          (Backdrop.plain, l10n.lookBackdropPlain, null),
          (Backdrop.gradient, l10n.lookBackdropGradient, null),
          (Backdrop.mesh, l10n.lookBackdropMesh, l10n.lookBackdropMeshShort),
          (
            Backdrop.moving,
            l10n.lookBackdropMoving,
            l10n.lookBackdropMovingShort
          ),
        ],
        note: black || look.backdrop != Backdrop.moving
            ? null
            : look.heavy
                ? l10n.lookHeavy
                : l10n.lookMovingCost,
        enabled: !black,
        onBlocked: blocked,
        onChanged: (v) => saveLook(look.copyWith(backdrop: v)),
      ),
      SettingSwitch(
        icon: Icons.blur_on,
        title: l10n.lookBlur,
        note: l10n.lookBlurNote,
        value: look.blur,
        onChanged: (v) => saveLook(look.copyWith(blur: v)),
      ),
      if (look.cards == Finish.liquid ||
          look.buttons == Finish.liquid ||
          look.nav == NavStyle.liquid)
        SettingSwitch(
          icon: Icons.screen_rotation_alt_outlined,
          title: l10n.lookTilt,
          note: look.heavyOn(dark: dark) ? l10n.lookHeavy : l10n.lookTiltNote,
          value: look.glassTilt,
          onChanged: (v) => saveLook(look.copyWith(glassTilt: v)),
        ),
    ],
  );
}

/// Everything a look consists of, back to how the app came.
Future<void> resetLook() async {
  await _setWallpaper(false);
  await _setColourful(false);
  await saveLook(Look(savedSeeds: lookNotifier.value.savedSeeds));
}

Future<void> _setColourful(bool on) async {
  colorfulCardsNotifier.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('use_app_colors', on);
}

Future<void> _setWallpaper(bool on) async {
  if (on) {
    wallpaperSeedNotifier.value = await AppInfoService.getWallpaperSeedColor();
  }
  materialYouNotifier.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('use_material_you', on);
}

Future<bool> _pickFont(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.l10n.lookFontFailed;
  final picked = await FilePicker.platform.pickFiles(withData: true);
  final bytes = picked?.files.single.bytes;
  if (bytes == null) return false;
  if (await importFont(bytes)) return true;
  messenger.showSnackBar(SnackBar(content: Text(failed)));
  return false;
}

/// A colour as the three it makes, like a slice of its palette.
class _Swatch extends StatelessWidget {
  const _Swatch({
    this.scheme,
    this.icon,
    this.onLongPress,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  /// Either a colour or an icon.
  final ColorScheme? scheme;
  final IconData? icon;
  final VoidCallback? onLongPress;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final colours = scheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                width: 2.5, color: selected ? cs.primary : Colors.transparent),
          ),
          child: colours == null
              ? CircleAvatar(
                  backgroundColor: cs.secondaryContainer,
                  foregroundColor: cs.onSecondaryContainer,
                  child: Icon(icon, size: 18))
              : ClipOval(
                  child: Column(children: [
                    Expanded(
                        child: ColoredBox(
                            color: colours.primary,
                            child: const SizedBox.expand())),
                    Expanded(
                      child: Row(children: [
                        Expanded(
                            child: ColoredBox(
                                color: colours.primaryContainer,
                                child: const SizedBox.expand())),
                        Expanded(
                            child: ColoredBox(
                                color: colours.tertiary,
                                child: const SizedBox.expand())),
                      ]),
                    ),
                  ]),
                ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview(this.cs);

  final ColorScheme cs;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Row(
          children: [
            for (final (i, (fill, ink)) in [
              (cs.primary, cs.onPrimary),
              (cs.primaryContainer, cs.onPrimaryContainer),
              (cs.secondaryContainer, cs.onSecondaryContainer),
              (cs.tertiaryContainer, cs.onTertiaryContainer),
              (cs.error, cs.onError),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(i == 0 ? 16 : 4),
                      right: Radius.circular(i == 4 ? 16 : 4),
                    ),
                  ),
                  child: Text('Aa',
                      style:
                          TextStyle(color: ink, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ],
        ),
      );
}
