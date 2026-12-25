import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../look.dart';
import 'surfaces.dart';

/// Opens a menu at [context]'s widget, with the screen behind it dimmed and,
/// if blurring is on, softly blurred.
Future<T?> showChoiceMenu<T>(
  BuildContext context, {
  required T value,
  required List<(T, String)> options,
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
  final T value;
  final List<(T, String)> options;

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
    final shown = still
        ? const AlwaysStoppedAnimation(1.0)
        : CurvedAnimation(
            parent: animation,
            curve: settleCurve,
            reverseCurve: Curves.easeIn);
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
                      sigmaX: 4 * shown.value, sigmaY: 4 * shown.value),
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
    final filled = !s.platform;
    final inner = BorderRadius.circular(filled ? 16 : (s.menu > 8 ? 20 : 0));
    return Material(
      // The screen behind is blurred already, so glass only has to let it in.
      color: cs.surfaceContainerHigh
          .withValues(alpha: glass && lookNotifier.value.blur ? 0.78 : 1),
      elevation: 6,
      shadowColor: Colors.black54,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(s.menu),
        side: BorderSide(
            color: glass
                ? Colors.white.withValues(alpha: 0.3)
                : cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: IntrinsicWidth(
        child: SingleChildScrollView(
          padding:
              EdgeInsets.symmetric(vertical: 6, horizontal: s.menu > 8 ? 6 : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (option, name) in options)
                Semantics(
                  selected: option == value,
                  inMutuallyExclusiveGroup: true,
                  child: Material(
                    color: option != value
                        ? Colors.transparent
                        : filled
                            ? cs.secondaryContainer
                            : s.style.isOld
                                ? cs.onSurface.withValues(alpha: 0.08)
                                : Colors.transparent,
                    borderRadius: inner,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context, option),
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(minHeight: 48, minWidth: 176),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 18, 8),
                          child: Row(
                            children: [
                              // They had no ticks.
                              if (!s.style.isOld)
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
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                        color: option == value && filled
                                            ? cs.onSecondaryContainer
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
          ),
        ),
      ),
    );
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
