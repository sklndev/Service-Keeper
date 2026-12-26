import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../look.dart';
import 'expressive_loader.dart';

/// Pull to refresh, Material 3 Expressive style: a badge with the morphing
/// shape follows the finger down, turning and growing, and stays while the work
/// runs. The loader is the current style's own.
class ExpressiveRefresh extends StatefulWidget {
  const ExpressiveRefresh(
      {super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<ExpressiveRefresh> createState() => _ExpressiveRefreshState();
}

/// How far below the top the badge rests, and its size.
const _rest = 16.0;
const _badge = 48.0;

class _ExpressiveRefreshState extends State<ExpressiveRefresh> {
  double _dragged = 0;

  /// 0 is hidden, 1 is far enough to refresh.
  double _pull = 0;
  bool _busy = false;
  bool _finger = false;

  void _to(double dragged, double viewport) {
    _dragged = math.max(0, dragged);
    // The distance at which RefreshIndicator arms: a quarter of the list, /1.5.
    final pull = math.min(1.0, _dragged / (viewport / 6));
    if (pull != _pull) setState(() => _pull = pull);
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || _busy) return false;
    final m = n.metrics;
    _finger = switch (n) {
      OverscrollNotification(:final dragDetails) => dragDetails != null,
      ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
      _ => false,
    };
    if (n is OverscrollNotification && n.overscroll < 0 && _finger) {
      _to(_dragged - n.overscroll, m.viewportDimension);
    } else if (n is ScrollUpdateNotification) {
      // Bouncing lists go past the top, clamping ones report it above.
      if (m.pixels < m.minScrollExtent) {
        _to(m.minScrollExtent - m.pixels, m.viewportDimension);
      } else if (_dragged > 0) {
        _to(_dragged - (n.scrollDelta ?? 0), m.viewportDimension);
      }
    } else if (n is ScrollEndNotification) {
      _to(0, m.viewportDimension);
    }
    return false;
  }

  Future<void> _refresh() async {
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _dragged = 0;
          _pull = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator.noSpinner(
      onRefresh: _refresh,
      onStatusChange: (status) {
        if (status == RefreshIndicatorStatus.armed) Haptics.tick();
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            widget.child,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _busy ? 1 : _pull),
                  // Under the finger it follows at once.
                  duration: _finger && !_busy
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  curve: settleCurve,
                  builder: (context, t, _) => t == 0
                      ? const SizedBox.shrink()
                      : Transform.translate(
                          offset: Offset(0, lerpDouble(-_badge / 2, _rest, t)!),
                          child: Center(
                            child: Transform.scale(
                              scale: t,
                              child: Material(
                                shape: const CircleBorder(),
                                color: cs.surfaceContainerHighest,
                                elevation: 3,
                                child: SizedBox.square(
                                  dimension: _badge,
                                  child: Center(
                                    child: Transform.rotate(
                                      angle: _busy ? 0 : t * math.pi,
                                      child: const ExpressiveLoader(size: 30),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
