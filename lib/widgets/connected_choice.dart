import 'package:flutter/material.dart';

import '../look.dart';
import 'surfaces.dart';
import 'glass_rim.dart';

/// One of a few options, as the chosen style shows them: Material 3 Expressive
/// connected buttons, or what that system had in their place.
class ConnectedChoice extends StatelessWidget {
  const ConnectedChoice({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.selectedColor,
    this.onSelectedColor,
    this.color,
    this.onColor,
  });

  final int value;
  final List<(IconData, String)> options;
  final ValueChanged<int> onChanged;
  final Color? selectedColor, onSelectedColor, color, onColor;

  @override
  Widget build(BuildContext context) {
    final s = Surfaces.of(context);
    // In liquid glass they are separate pills, except iOS's sliding one.
    return s.style == AppStyle.ios ||
            !s.liquid && (s.platform || s.style == AppStyle.material)
        ? _segments(context, s)
        : _connected(context, s);
  }

  Widget _content(int i, {bool upper = false, bool icon = true}) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon) ...[
              Icon(options[i].$1, size: 18),
              const SizedBox(width: 6),
            ],
            Text(upper ? options[i].$2.toUpperCase() : options[i].$2,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  /// One control divided in parts: iOS's sliding capsule, Material 3's outlined
  /// segments, Material 1's toggle buttons or Holo's, underlined when on.
  Widget _segments(BuildContext context, Surfaces s) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final ios = s.style == AppStyle.ios;
    final holo = s.style == AppStyle.kitkat;
    final outlined = s.style == AppStyle.material;
    final radius = BorderRadius.circular(ios || outlined ? 22 : 2);
    final ink = onColor ?? (ios ? cs.onSurface : cs.onSurfaceVariant);
    // iOS slides a white capsule and Holo draws a line, on any colour.
    final own = !ios && !holo;
    final chosenInk = (own ? onSelectedColor : (ios ? null : onColor)) ??
        switch (s.style) {
          AppStyle.material => cs.onSecondaryContainer,
          AppStyle.oreo => cs.primary,
          _ => cs.onSurface,
        };
    final chosen = (own ? selectedColor : null) ??
        switch (s.style) {
          AppStyle.ios => dark ? const Color(0xFF636366) : Colors.white,
          AppStyle.material => cs.secondaryContainer,
          AppStyle.oreo => cs.primary.withValues(alpha: 0.16),
          _ => Colors.transparent,
        };
    final track = color ??
        switch (s.style) {
          AppStyle.ios => cs.onSurface.withValues(alpha: 0.08),
          AppStyle.material => Colors.transparent,
          AppStyle.oreo => cs.onSurface.withValues(alpha: 0.06),
          _ => cs.onSurface.withValues(alpha: 0.1),
        };

    final parts = Row(
      children: [
        for (var i = 0; i < options.length; i++)
          Expanded(
            child: Semantics(
              selected: i == value,
              inMutuallyExclusiveGroup: true,
              button: true,
              child: InkWell(
                onTap: () => onChanged(i),
                borderRadius: ios ? radius : null,
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: ios
                      ? null
                      : BoxDecoration(
                          color: i == value ? chosen : null,
                          border: Border(
                            left: i == 0 || holo
                                ? BorderSide.none
                                : BorderSide(
                                    color: outlined
                                        ? cs.outline
                                        : cs.onSurface.withValues(alpha: 0.12)),
                            bottom: holo
                                ? BorderSide(
                                    width: 3,
                                    color: i == value
                                        ? selectedColor ?? s.mark(cs)
                                        : cs.onSurface.withValues(alpha: 0.12))
                                : BorderSide.none,
                          ),
                        ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: i == value ? chosenInk : ink),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: i == value ? chosenInk : ink),
                      child: outlined && i == value
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(children: [
                                const Icon(Icons.check, size: 18),
                                const SizedBox(width: 6),
                                _content(i, icon: false),
                              ]),
                            )
                          // iOS puts words or icons in a segment, not both.
                          : _content(i, icon: !ios, upper: !ios && !outlined),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return Glass(
        on: s.liquid,
        child: Material(
          color: track,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: outlined
                  ? BorderSide(color: onColor ?? cs.outline)
                  : BorderSide.none),
          child: SizedBox(
            height: ios ? 36 : 44,
            child: !ios
                ? parts
                : Stack(children: [
                    AnimatedAlign(
                      duration: Duration(
                          milliseconds: MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : 260),
                      curve: settleCurve,
                      alignment: AlignmentDirectional(
                          options.length < 2
                              ? 0
                              : value / (options.length - 1) * 2 - 1,
                          0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / options.length,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Glass(
                            on: s.liquid,
                            raised: true,
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: s.liquid
                                    ? chosen.withValues(alpha: 0.6)
                                    : chosen,
                                shape: const StadiumBorder(),
                                shadows: s.liquid
                                    ? null
                                    : const [
                                        BoxShadow(
                                            color: Color(0x24000000),
                                            blurRadius: 6,
                                            offset: Offset(0, 2))
                                      ],
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    parts,
                  ]),
          ),
        ));
  }

  /// The chosen one is a pill and the others stay squared off where they meet.
  Widget _connected(BuildContext context, Surfaces surfaces) {
    final cs = Theme.of(context).colorScheme;
    const round = Radius.circular(22);
    final inner = Radius.circular(surfaces.joint);

    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: Semantics(
              selected: i == value,
              inMutuallyExclusiveGroup: true,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  backgroundColor: i == value
                      ? surfaces.chosenFill(selectedColor ?? cs.primary)
                      : surfaces.buttonFill(color ?? cs.surface),
                  foregroundColor: i == value
                      ? onSelectedColor ?? cs.onPrimary
                      : onColor ?? cs.onSurfaceVariant,
                ).copyWith(
                  shape: WidgetStateProperty.resolveWith((states) {
                    final BorderRadius radius;
                    if (states.contains(WidgetState.pressed)) {
                      radius = BorderRadius.all(inner);
                    } else if (i == value) {
                      radius = const BorderRadius.all(round);
                    } else {
                      radius = BorderRadius.horizontal(
                        left: i == 0 ? round : inner,
                        right: i == options.length - 1 ? round : inner,
                      );
                    }
                    return RoundedRectangleBorder(borderRadius: radius);
                  }),
                ),
                onPressed: () => onChanged(i),
                child: _content(i),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One of [ConnectedActions]. [onTap] gets the button's place, to hang a menu
/// from.
class ConnectedAction {
  const ConnectedAction(this.icon, this.label, this.onTap,
      {this.arrow = false, this.dim = false, this.fill, this.ink});

  final IconData icon;
  final String label;
  final void Function(BuildContext button) onTap;

  /// It opens a choice, so it says so.
  final bool arrow;
  final bool dim;

  /// Instead of the run's, for one that shows a state.
  final Color? fill, ink;
}

/// Buttons that each do something, side by side, in the style of
/// [ConnectedChoice].
class ConnectedActions extends StatelessWidget {
  const ConnectedActions({
    super.key,
    required this.actions,
    required this.fill,
    required this.ink,
  });

  final List<ConnectedAction> actions;
  final Color fill, ink;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = Surfaces.of(context);
    // Flat buttons with nothing but their words, as they were then.
    final flat = s.style.isOld && !s.liquid;
    final apart = s.style == AppStyle.ios || s.style == AppStyle.material;
    const round = Radius.circular(22);
    final inner = apart ? round : Radius.circular(s.joint);
    final tinted =
        s.style == AppStyle.ios && !s.liquid && ink == cs.onSecondaryContainer;
    final onPlain = ink == cs.onSecondaryContainer;
    Widget button(int i) {
      final a = actions[i];
      final plain = tinted || onPlain && flat;
      final filled = a.fill != null && !flat;
      // A flat button has no fill to put a state's ink on.
      final colour = (flat ? null : a.ink) ??
          (plain
              ? (s.style == AppStyle.kitkat ? cs.onSurface : cs.primary)
              : ink);
      return Builder(
        builder: (context) => FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            elevation: 0,
            backgroundColor: filled
                ? a.fill
                : flat
                    ? Colors.transparent
                    : tinted
                        ? cs.primary.withValues(alpha: 0.13)
                        : s.buttonFill(fill),
            foregroundColor: colour,
          ).copyWith(
            shape: WidgetStateProperty.resolveWith(
              (states) => RoundedRectangleBorder(
                borderRadius: flat
                    ? BorderRadius.circular(2)
                    : states.contains(WidgetState.pressed)
                        ? const BorderRadius.all(round)
                        : BorderRadius.horizontal(
                            left: i == 0 ? round : inner,
                            right: i == actions.length - 1 ? round : inner),
              ),
            ),
          ),
          onPressed: () => a.onTap(context),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!flat) ...[
                  Icon(a.icon, size: 18),
                  const SizedBox(width: 6),
                ],
                Text(flat ? a.label.toUpperCase() : a.label,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
                if (a.arrow) const Icon(Icons.arrow_drop_down, size: 20),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0)
            flat && s.style == AppStyle.kitkat
                ? SizedBox(
                    height: 24,
                    child: VerticalDivider(
                        width: 1, color: ink.withValues(alpha: 0.25)))
                : SizedBox(width: apart ? 8 : (flat ? 0 : 3)),
          Expanded(
            child: Opacity(
              opacity: actions[i].dim ? 0.45 : 1,
              child: button(i),
            ),
          ),
        ],
      ],
    );
  }
}
