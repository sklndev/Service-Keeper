import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../look.dart';
import 'glass_rim.dart';
import 'surfaces.dart';
import 'm3e_dismissable/m3e_dismissible.dart';

/// Cards and their rows share one swipe: right for the helpful action, left for
/// the one that takes something away. Each side is an icon and a word.
M3EDismissibleCardStyle swipeStyle(
  BuildContext context, {
  required Color color,
  double? outer,
  bool rows = false,
  (IconData, String)? right,
  (IconData, String)? left,
  Color? leftFill,
  Color? leftInk,
}) {
  final cs = Theme.of(context).colorScheme;
  final s = Surfaces.of(context);

  Widget backdrop(
          (IconData, String) what, Color fill, Color ink, Alignment side) =>
      ColoredBox(
        color: fill,
        child: Align(
          alignment: side,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(what.$1, color: ink),
                  const SizedBox(height: 4),
                  Text(what.$2,
                      style: TextStyle(
                          color: ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      );

  final start = right == null
      ? null
      : backdrop(right, cs.secondaryContainer, cs.onSecondaryContainer,
          Alignment.centerLeft);
  final end = left == null
      ? null
      : backdrop(left, leftFill ?? cs.errorContainer,
          leftInk ?? cs.onErrorContainer, Alignment.centerRight);

  return M3EDismissibleCardStyle(
    outerRadius: BorderRadius.circular(math.min(outer ?? s.outer, s.outer)),
    innerRadius: BorderRadius.circular(rows ? math.min(s.inner, 8) : s.inner),
    gap: rows ? s.rowGap : s.gap,
    openGap: s.openGap,
    foreground: rows || s.cards == Finish.solid
        ? null
        : (radius, card) => GlassRim(
            box: card,
            radius: radius,
            finish: s.cards,
            dark: cs.brightness == Brightness.dark),
    padding: EdgeInsets.zero,
    color: color,
    // In an app's colour the card draws it.
    border: s.appBorder && !rows ? null : s.edge(cs),
    direction: switch ((right, left)) {
      (null, null) => DismissDirection.none,
      (null, _) => DismissDirection.endToStart,
      (_, null) => DismissDirection.startToEnd,
      _ => DismissDirection.horizontal,
    },
    background: start ?? end,
    secondaryBackground: end ?? start,
    dismissThreshold: 0.35,
    hapticOnTap: M3EHapticFeedback.none,
    hapticOnThreshold: lookNotifier.value.haptics
        ? M3EHapticFeedback.light
        : M3EHapticFeedback.none,
    neighbourPull: MediaQuery.disableAnimationsOf(context) ? 0 : 8,
  );
}
