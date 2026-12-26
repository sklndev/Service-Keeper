import 'package:flutter/material.dart';

import '../look.dart';
import 'glass_rim.dart';
import 'surfaces.dart';

/// One card in a run: round where the run ends, and made of what the theme says.
class RunCard extends StatelessWidget {
  const RunCard({
    super.key,
    required this.first,
    required this.last,
    this.part,
    required this.child,
  });

  final bool first, last;

  /// Which of how many, in a list that builds its cards as it scrolls.
  final (int, int)? part;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = Surfaces.of(context);
    final radius = BorderRadius.vertical(
      top: Radius.circular(first ? s.outer : s.inner),
      bottom: Radius.circular(last ? s.outer : s.inner),
    );
    final line = s.divider(cs, last: last);
    final body = line == null
        ? child
        : Stack(children: [
            child,
            PositionedDirectional(
              start: s.dividerInset,
              end: s.style == AppStyle.kitkat ? 8 : 0,
              bottom: 0,
              height: 1,
              child: ColoredBox(color: line),
            ),
          ]);
    return Material(
      color: s.cardFill(cs),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          side: s.edge(cs) ?? BorderSide.none, borderRadius: radius),
      child: s.cards == Finish.solid
          ? body
          : Builder(
              builder: (context) => DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: GlassRim(
                        box: context,
                        part: part,
                        radius: radius,
                        finish: s.cards,
                        dark: cs.brightness == Brightness.dark),
                    child: body,
                  )),
    );
  }
}
