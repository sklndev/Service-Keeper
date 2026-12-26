import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../look.dart';
import 'liquid_glass.dart';
import 'surfaces.dart';
import 'docked_nav_bar.dart';
import 'glass_rim.dart';

class ExpressiveNavDestination {
  const ExpressiveNavDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.badge = 0,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;

  /// Problems waiting on this tab.
  final int badge;
}

/// A floating navigation pill whose active tab opens to show its name.
///
/// The spring is the one in bikram-agarwal/Remember and FilePipe (GPLv3): the
/// whole tab's width bounces, so the closing one squeezes in as the opening one
/// overshoots.
class ExpressiveNavBar extends StatelessWidget {
  const ExpressiveNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.style = NavStyle.expressive,
    this.trailing,
  });

  final List<ExpressiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final NavStyle style;

  /// The tab's one action, floating beside the pill.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      // It floats, so nothing would lift it above the keyboard.
      return const SizedBox.shrink();
    }
    if (style.isDocked) {
      return DockedNavBar(
        destinations: destinations,
        selectedIndex: selectedIndex,
        onSelected: onDestinationSelected,
        holo: style == NavStyle.kitkat,
        trailing: trailing,
      );
    }
    final cs = Theme.of(context).colorScheme;
    // iOS names every tab and marks the open one with a grey capsule.
    final ios =
        style == NavStyle.liquid && Surfaces.of(context).style == AppStyle.ios;
    final ink = switch (style) {
      _ when ios => (
          cs.onSurface,
          cs.onSurface.withValues(alpha: 0.1),
          cs.primary
        ),
      NavStyle.expressive => (cs.onPrimary, cs.surface, cs.primary),
      NavStyle.material => (
          cs.onSurfaceVariant,
          cs.secondaryContainer,
          cs.onSecondaryContainer
        ),
      _ => (cs.onSurface, cs.primaryContainer, cs.onPrimaryContainer),
    };

    final row = Padding(
      padding: EdgeInsets.all(ios ? 4 : 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < destinations.length; i++)
            _NavItem(
              destination: destinations[i],
              selected: i == selectedIndex,
              stacked: style == NavStyle.material || ios,
              whole: ios,
              ink: ink.$1,
              activeFill: ink.$2,
              glass: style == NavStyle.liquid,
              activeInk: ink.$3,
              onTap: () {
                Haptics.tick();
                onDestinationSelected(i);
              },
            ),
        ],
      ),
    );

    Widget solid(Color color, double elevation) => Material(
          color: color,
          elevation: elevation,
          shadowColor: Colors.black54,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: row,
        );
    Widget glass(Widget pill) =>
        CustomPaint(painter: const GlassShadow(), child: pill);
    final onGlass = Material(type: MaterialType.transparency, child: row);
    final pill = switch (style) {
      NavStyle.expressive => solid(cs.primary, 3),
      NavStyle.material ||
      NavStyle.oreo ||
      NavStyle.kitkat =>
        solid(cs.surfaceContainer, 3),
      NavStyle.frosted => glass(FrostedGlass(
          tint: cs.surfaceContainerHighest.withValues(alpha: 0.6),
          child: onGlass)),
      NavStyle.liquid => glass(LiquidGlass(
          tint: cs.surface.withValues(alpha: 0.26), child: onGlass)),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
          12, 8, 12, 10 + MediaQuery.paddingOf(context).bottom),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Long labels or large text shrink the pill instead of overflowing.
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: pill)),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.stacked,
    this.whole = false,
    required this.ink,
    required this.activeFill,
    this.glass = false,
    required this.activeInk,
    required this.onTap,
  });

  final ExpressiveNavDestination destination;
  final bool selected;

  /// Icon above name, always shown, as in a plain Material bar.
  final bool stacked;

  /// The mark goes behind the name as well.
  final bool whole;
  final Color ink, activeFill, activeInk;

  /// The bar is liquid glass, and so is the mark on it.
  final bool glass;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem>
    with SingleTickerProviderStateMixin {
  // DampingRatioMediumBouncy and StiffnessLow.
  static final _spring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 200, ratio: 0.5);

  // Unbounded, or the controller would cut the bounce off at 0 and 1.
  late final _open = AnimationController.unbounded(
      vsync: this, value: widget.selected ? 1 : 0);

  @override
  void didUpdateWidget(_NavItem old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    final target = widget.selected ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = target;
    } else {
      // Carries on from its current speed, so quick taps never jump.
      _open.animateWith(
          SpringSimulation(_spring, _open.value, target, _open.velocity));
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: d.badge > 0 ? '${d.label}, ${d.badge}' : d.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _open,
          builder: (context, _) =>
              widget.stacked ? _stacked(context) : _expanding(context),
        ),
      ),
    );
  }

  Widget _mark(double shown, Widget child) => Glass(
        on: widget.glass && shown > 0,
        raised: true,
        strength: shown.clamp(0.0, 1.0),
        child: child,
      );

  Widget _icon(double t) {
    final d = widget.destination;
    return Icon(
      widget.selected ? (d.selectedIcon ?? d.icon) : d.icon,
      size: 24,
      color: Color.lerp(widget.ink, widget.activeInk, t),
    );
  }

  /// The count sits off the icon's shoulder, so both can be read. Outside the
  /// tab's own clip, which would cut it.
  Widget _badged(Widget tab, {required double start, required double top}) {
    final count = widget.destination.badge;
    if (count == 0) return tab;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        tab,
        PositionedDirectional(
          start: start,
          top: top,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Badge.count(count: count),
          ),
        ),
      ],
    );
  }

  Widget _expanding(BuildContext context) {
    final v = _open.value;
    final t = v.clamp(0.0, 1.0);
    final style = TextStyle(
        fontSize: 14, fontWeight: FontWeight.w700, color: widget.activeInk);
    final painter = TextPainter(
      text: TextSpan(
          text: widget.destination.label,
          style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // Room between the count and the name.
    final apart = widget.destination.badge > 0 ? 14.0 : 8.0;
    final extra = painter.width + 12 + apart;
    painter.dispose();
    final width = (48 + extra * v).clamp(30.0, double.infinity);

    // Centred while closed, even as the tab squeezes.
    final start = (width < 48 ? (width - 24) / 2 : 12) + 2 * t;
    final tab = Container(
      width: width,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        // Not while it only swings past closed.
        color: widget.activeFill
            .withValues(alpha: ((t - 0.15) * 2.4).clamp(0.0, 1.0)),
      ),
      child: OverflowBox(
        alignment: AlignmentDirectional.centerStart,
        maxWidth: double.infinity,
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: start),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _icon(t),
              SizedBox(width: apart),
              Opacity(
                  opacity: t,
                  child: Text(widget.destination.label,
                      maxLines: 1, style: style)),
            ],
          ),
        ),
      ),
    );
    return _badged(_mark(t, tab), start: start + 17, top: 2);
  }

  Widget _stacked(BuildContext context) {
    final v = _open.value;
    final t = v.clamp(0.0, 1.0);
    final tab = Container(
      width: 92,
      height: 52,
      decoration: !widget.whole
          ? null
          : ShapeDecoration(
              shape: const StadiumBorder(),
              color:
                  widget.activeFill.withValues(alpha: widget.activeFill.a * t),
            ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: (28 + 28 * v).clamp(20.0, 64.0),
            height: 30,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color:
                  widget.whole ? null : widget.activeFill.withValues(alpha: t),
            ),
            child: OverflowBox(maxWidth: 60, maxHeight: 40, child: _icon(t)),
          ),
          const SizedBox(height: 2),
          Text(
            widget.destination.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
              color: widget.whole
                  ? Color.lerp(widget.ink, widget.activeInk, t)
                  : widget.ink,
            ),
          ),
        ],
      ),
    );
    return _badged(widget.whole ? _mark(t, tab) : tab, start: 51, top: 0);
  }
}
