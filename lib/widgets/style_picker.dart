import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../theme.dart';
import 'run_card.dart';
import 'surfaces.dart';
import 'keeper_switch.dart';

/// What a style is called. Systems keep their own names.
String styleName(AppStyle style, AppLocalizations l10n) => switch (style) {
      AppStyle.expressive => l10n.styleExpressive,
      AppStyle.material => l10n.styleMaterial,
      AppStyle.ios => 'iOS 26',
      AppStyle.frosted => l10n.styleFrosted,
      AppStyle.oreo => 'Android 8 Oreo',
      AppStyle.kitkat => 'Android 4.4 KitKat',
    };

/// The looks of the app, each shown as a small piece of itself.
class StylePicker extends StatelessWidget {
  const StylePicker({super.key, required this.look, required this.onPicked});

  final Look look;
  final ValueChanged<AppStyle> onPicked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget tile(AppStyle style) => Expanded(
          child: _Tile(
            style: style,
            name: styleName(style, l10n),
            selected: look.style == style,
            onTap: () {
              Haptics.tick();
              onPicked(style);
            },
          ),
        );
    Widget pair(Widget a, Widget b) =>
        Row(children: [a, const SizedBox(width: 10), b]);
    return Column(children: [
      pair(tile(AppStyle.expressive), tile(AppStyle.material)),
      const SizedBox(height: 10),
      pair(tile(AppStyle.ios), tile(AppStyle.frosted)),
      const SizedBox(height: 10),
      pair(tile(AppStyle.oreo), tile(AppStyle.kitkat)),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.style,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final AppStyle style;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  static final _themes = <(AppStyle, Brightness), ThemeData>{};

  @override
  Widget build(BuildContext context) {
    final outer = Theme.of(context);
    // As it would look, and KitKat goes dark by itself.
    final brightness = style == AppStyle.kitkat &&
            lookNotifier.value.themeMode == ThemeMode.system
        ? Brightness.dark
        : outer.brightness;
    final theme = _themes[(style, brightness)] ??=
        (brightness == Brightness.dark ? buildDarkTheme : buildLightTheme)(
            null, null, const Look().withStyle(style));
    final cs = theme.colorScheme;
    final surfaces = Surfaces.ofTheme(theme);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
              width: selected ? 2.5 : 1,
              color: selected
                  ? outer.colorScheme.primary
                  : outer.colorScheme.onSurface.withValues(alpha: 0.12)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(children: [
            Container(
              height: 92,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: surfaces.cards == Finish.solid
                      ? [
                          theme.scaffoldBackgroundColor,
                          style == AppStyle.kitkat &&
                                  brightness == Brightness.dark
                              ? const Color(0xFF272D33)
                              : theme.scaffoldBackgroundColor
                        ]
                      : [
                          cs.primaryContainer,
                          cs.tertiaryContainer,
                          cs.secondaryContainer
                        ],
                ),
              ),
              child: Theme(
                data: theme,
                child: Column(children: [
                  for (var i = 0; i < 2; i++) ...[
                    if (i > 0) SizedBox(height: surfaces.gap * 0.6),
                    Expanded(
                      child: RunCard(
                        first: i == 0,
                        last: i == 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(children: [
                            CircleAvatar(
                                radius: 6, backgroundColor: cs.primary),
                            const SizedBox(width: 8),
                            Container(
                              width: i == 0 ? 44 : 32,
                              height: 5,
                              decoration: ShapeDecoration(
                                  shape: const StadiumBorder(),
                                  color: cs.onSurface.withValues(alpha: 0.35)),
                            ),
                            const Spacer(),
                            SizedBox(
                              height: 18,
                              child: FittedBox(
                                child: IgnorePointer(
                                  child: KeeperSwitch(
                                      value: i == 0, onChanged: (_) {}),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected) ...[
                    Icon(Icons.check,
                        size: 16, color: outer.colorScheme.primary),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: outer.textTheme.labelLarge?.copyWith(
                            color: selected
                                ? outer.colorScheme.primary
                                : outer.colorScheme.onSurface)),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
