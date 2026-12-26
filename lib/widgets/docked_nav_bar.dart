import 'package:flutter/material.dart';

import '../look.dart';
import 'expressive_nav_bar.dart';
import 'surfaces.dart';

/// The bars from before they floated: Material 1's bottom navigation, and
/// Holo's tabs with their action at the end.
class DockedNavBar extends StatelessWidget {
  const DockedNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.holo,
    this.trailing,
  });

  final List<ExpressiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool holo;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final fill = holo
        ? (dark ? const Color(0xFF222222) : const Color(0xFFDDDDDD))
        : (dark ? const Color(0xFF424242) : Colors.white);
    final bar = Material(
      color: fill,
      elevation: holo ? 0 : 8,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: SizedBox(
          height: holo ? 48 : 56,
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(child: _tab(context, i)),
              if (holo && trailing != null) ...[
                SizedBox(
                    height: 24,
                    child: VerticalDivider(
                        width: 1, color: cs.onSurface.withValues(alpha: 0.25))),
                SizedBox(width: 56, child: trailing),
              ],
            ],
          ),
        ),
      ),
    );
    if (holo || trailing == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Padding(padding: const EdgeInsets.all(16), child: trailing),
        bar,
      ],
    );
  }

  Widget _tab(BuildContext context, int i) {
    final cs = Theme.of(context).colorScheme;
    final d = destinations[i];
    final on = i == selectedIndex;
    final ink = on ? (holo ? cs.onSurface : cs.primary) : cs.onSurfaceVariant;
    void tap() {
      Haptics.tick();
      onSelected(i);
    }

    final label = Text(
      holo ? d.label.toUpperCase() : d.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          color: ink,
          fontSize: holo ? 12 : (on ? 13 : 12),
          fontWeight: holo ? FontWeight.w700 : FontWeight.w400),
    );
    return Semantics(
      button: true,
      selected: on,
      label: d.badge > 0 ? '${d.label}, ${d.badge}' : d.label,
      onTap: tap,
      excludeSemantics: true,
      child: InkWell(
        onTap: tap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: !holo
              ? null
              : BoxDecoration(
                  border: Border(
                      bottom: BorderSide(
                          width: on ? 4 : 1,
                          color: Surfaces.of(context)
                              .mark(cs)
                              .withValues(alpha: on ? 1 : 0.6)))),
          child: holo
              ? Badge.count(
                  count: d.badge,
                  isLabelVisible: d.badge > 0,
                  offset: const Offset(8, -11),
                  child: label)
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Badge.count(
                      count: d.badge,
                      isLabelVisible: d.badge > 0,
                      child: Icon(on ? (d.selectedIcon ?? d.icon) : d.icon,
                          size: 24, color: ink),
                    ),
                    const SizedBox(height: 2),
                    label,
                  ],
                ),
        ),
      ),
    );
  }
}
