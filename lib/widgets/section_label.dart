import 'package:flutter/material.dart';

import '../look.dart';
import 'surfaces.dart';

/// Heads a run of cards, with how many there are. Tap to fold the run away.
class SectionLabel extends StatelessWidget {
  const SectionLabel({
    super.key,
    required this.label,
    required this.count,
    required this.onTap,
    this.color,
    this.folded = false,
  });

  final String label;
  final int count;
  final VoidCallback onTap;
  final Color? color;
  final bool folded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = Surfaces.of(context).style;
    final holo = style == AppStyle.kitkat;
    final tint = style == AppStyle.ios
        ? theme.colorScheme.onSurface
        : holo
            ? theme.colorScheme.onSurfaceVariant
            : style == AppStyle.oreo
                ? theme.colorScheme.primary
                : color ?? theme.colorScheme.primary;
    return Semantics(
      header: true,
      expanded: !folded,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: !holo
              ? null
              : BoxDecoration(
                  border: Border(
                      bottom: BorderSide(
                          width: 2, color: tint.withValues(alpha: 0.3)))),
          // The arrow sits on the same line as the cards' arrows.
          padding: const EdgeInsets.fromLTRB(8, 14, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  holo ? label.toUpperCase() : '$label · $count',
                  style: theme.textTheme.titleSmall?.copyWith(
                    // iOS 26 heads its lists with a title.
                    fontSize: style == AppStyle.ios ? 17 : 13,
                    fontWeight: FontWeight.w600,
                    color: tint,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              AnimatedRotation(
                turns: folded ? -0.25 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeInOutCubic,
                child: Icon(Icons.expand_more, size: 20, color: tint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A heading and what is under it, as slivers. Tapping the heading folds it away.
List<Widget> foldingSection(
  BuildContext context, {
  required String id,
  required String label,
  required int count,
  required Color color,
  required bool labelled,
  required bool folded,
  required VoidCallback onToggle,
  required WidgetBuilder builder,
}) =>
    [
      if (labelled)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SectionLabel(
              label: label,
              count: count,
              color: color,
              folded: folded,
              onTap: onToggle,
            ),
          ),
        ),
      SliverToBoxAdapter(
        key: ValueKey(id),
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: settleCurve,
          alignment: Alignment.topCenter,
          child: labelled && folded
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: EdgeInsets.fromLTRB(12, labelled ? 0 : 8, 12, 0),
                  child: builder(context),
                ),
        ),
      ),
    ];
