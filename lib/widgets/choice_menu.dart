import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../look.dart';
import 'surfaces.dart';
import 'glass_rim.dart';

class MenuOption<T> {
  const MenuOption(this.value, this.name,
      {this.icon, this.gap = false, this.danger = false});

  final T value;
  final String name;

  /// Null for a choice, which has a tick when it is the current one.
  final IconData? icon;

  /// A line above it.
  final bool gap;

  /// It takes something away.
  final bool danger;
}

/// Opens a menu at [context]'s widget, with the screen behind it dimmed and,
/// if blurring is on, softly blurred.
Future<T?> showChoiceMenu<T>(
  BuildContext context, {
  T? value,
  required List<MenuOption<T>> options,
}) {
  final navigator = Navigator.of(context);
  final box = context.findRenderObject()! as RenderBox;
  final anchor = box.localToGlobal(Offset.zero,
          ancestor: navigator.context.findRenderObject()) &
      box.size;
  return navigator.push(_MenuRoute<T>(
    anchor: anchor,
    value: value,
    options: options,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  ));
}

class _MenuRoute<T> extends PopupRoute<T> {
  _MenuRoute({
    required this.anchor,
    required this.value,
    required this.options,
    required this.barrierLabel,
  });

  final Rect anchor;
  final T? value;
  final List<MenuOption<T>> options;

  @override
  final String barrierLabel;

  // Painted below instead, so it can blur as it fades in.
  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation) {
    final still = MediaQuery.disableAnimationsOf(context);
    final blur = lookNotifier.value.blur;
    final sigma = Surfaces.of(context).liquid ? 9.0 : 4.0;
    final shown = still
        ? const AlwaysStoppedAnimation(1.0)
        : CurvedAnimation(
            parent: animation, curve: settleCurve, reverseCurve: Curves.easeIn);
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: shown,
              builder: (context, _) {
                final dim = ColoredBox(
                    color: Colors.black.withValues(alpha: 0.32 * shown.value));
                if (!blur) return dim;
                return BackdropFilter(
                  filter: ui.ImageFilter.blur(
                      sigmaX: sigma * shown.value, sigmaY: sigma * shown.value),
                  child: dim,
                );
              },
            ),
          ),
        ),
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _Beside(anchor, MediaQuery.paddingOf(context)),
            child: FadeTransition(
              opacity: shown,
              child: ScaleTransition(
                alignment: Alignment.topRight,
                scale: Tween(begin: 0.92, end: 1.0).animate(shown),
                child: _panel(context),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _panel(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = Surfaces.of(context);
    // Menus float, so they are glass where buttons are.
    final glass = s.buttons != Finish.solid;
    final filled = !s.platform || s.liquid;
    final chosen = s.liquid
        ? cs.secondaryContainer.withValues(alpha: 0.6)
        : cs.secondaryContainer;
    final inner = BorderRadius.circular(filled ? 16 : (s.menu > 8 ? 20 : 0));
    return Glass(
        on: s.liquid,
        radius: BorderRadius.circular(s.menu),
        child: Material(
          // The screen behind is blurred already, so glass only has to let it in.
          color: cs.surfaceContainerHigh.withValues(
              alpha: glass && lookNotifier.value.blur
                  ? (s.liquid ? 0.6 : 0.78)
                  : 1),
          elevation: s.liquid ? 0 : 6,
          shadowColor: Colors.black54,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(s.menu),
            side: s.liquid
                ? BorderSide.none
                : BorderSide(
                    color: glass
                        ? Colors.white.withValues(alpha: 0.3)
                        : cs.onSurface.withValues(alpha: 0.08)),
          ),
          child: IntrinsicWidth(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                  vertical: 6, horizontal: s.menu > 8 ? 6 : 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final MenuOption(
                        value: option,
                        :name,
                        :icon,
                        :gap,
                        :danger
                      ) in options) ...[
                    if (gap)
                      Divider(
                          height: 9,
                          indent: 8,
                          endIndent: 8,
                          color: cs.onSurface.withValues(alpha: 0.12)),
                    Semantics(
                      selected: option == value,
                      inMutuallyExclusiveGroup: icon == null,
                      child: Material(
                        color: option != value
                            ? Colors.transparent
                            : filled
                                ? chosen
                                : s.style.isOld
                                    ? cs.onSurface.withValues(alpha: 0.08)
                                    : Colors.transparent,
                        borderRadius: inner,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.pop(context, option),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                minHeight: 48, minWidth: 176),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 8, 18, 8),
                              child: Row(
                                children: [
                                  if (icon != null) ...[
                                    Icon(icon,
                                        size: 20,
                                        color:
                                            danger ? cs.error : cs.onSurface),
                                    const SizedBox(width: 14),
                                  ]
                                  // They had no ticks.
                                  else if (!s.style.isOld || s.liquid)
                                    SizedBox(
                                      width: 32,
                                      child: option == value
                                          ? Align(
                                              alignment: Alignment.centerLeft,
                                              child: Icon(Icons.check,
                                                  size: 20,
                                                  color: filled
                                                      ? cs.onSecondaryContainer
                                                      : cs.primary),
                                            )
                                          : null,
                                    ),
                                  Flexible(
                                    child: Text(name,
                                        style:
                                            theme.textTheme.bodyLarge?.copyWith(
                                                color: option == value && filled
                                                    ? cs.onSecondaryContainer
                                                    : danger
                                                        ? cs.error
                                                        : cs.onSurface)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ));
  }
}

/// Below the button and flush with its right side, or above it where there is
/// no room below.
class _Beside extends SingleChildLayoutDelegate {
  _Beside(this.anchor, this.padding);

  final Rect anchor;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(constraints.maxWidth - 24,
          constraints.maxHeight - padding.vertical - 24));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final low = padding.top + 12;
    final high = size.height - padding.bottom - 12 - child.height;
    final below = anchor.bottom + 6;
    final y = below <= high ? below : anchor.top - 6 - child.height;
    return Offset(
      (anchor.right - child.width).clamp(12, size.width - 12 - child.width),
      y.clamp(low, high < low ? low : high),
    );
  }

  @override
  bool shouldRelayout(_Beside old) =>
      anchor != old.anchor || padding != old.padding;
}
