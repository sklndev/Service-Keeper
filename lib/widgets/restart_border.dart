import 'package:flutter/material.dart';

import '../look.dart';

/// Runs a light round a card while its services restart. The solid part of the
/// border is how many are done.
class RestartBorder extends StatefulWidget {
  const RestartBorder({
    super.key,
    required this.progress,
    required this.corners,
    required this.child,
  });

  /// From 0 to 1, or null when nothing is restarting.
  final double? progress;
  final BorderRadius corners;
  final Widget child;

  @override
  State<RestartBorder> createState() => _RestartBorderState();
}

class _RestartBorderState extends State<RestartBorder>
    with TickerProviderStateMixin {
  late final _lap = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  late final _done = AnimationController(vsync: this);
  late final _shown = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow(null);
  }

  @override
  void didUpdateWidget(RestartBorder old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) _follow(old.progress);
  }

  void _follow(double? before) {
    final still = MediaQuery.disableAnimationsOf(context);
    final to = widget.progress;
    if (to == null) {
      if (_shown.value > 0) {
        // Close the ring before it fades, so it ends finished.
        _done.animateTo(1, duration: const Duration(milliseconds: 250));
        _shown.reverse().whenComplete(() {
          if (mounted && widget.progress == null) _lap.stop();
        });
      }
      return;
    }
    if (before == null) _done.value = 0;
    _shown.forward();
    _done.animateTo(to,
        duration: Duration(milliseconds: still ? 0 : 450),
        curve: settleCurve);
    if (still) {
      _lap.stop();
    } else if (!_lap.isAnimating) {
      _lap.repeat();
    }
  }

  @override
  void dispose() {
    _lap.dispose();
    _done.dispose();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _BorderPainter(
          lap: _lap,
          done: _done,
          shown: _shown,
          moving: !MediaQuery.disableAnimationsOf(context),
          corners: widget.corners,
          color: Theme.of(context).colorScheme.primary,
          light: Theme.of(context).colorScheme.onSurface,
        ),
        child: widget.child,
      );
}

class _BorderPainter extends CustomPainter {
  _BorderPainter({
    required this.lap,
    required this.done,
    required this.shown,
    required this.moving,
    required this.corners,
    required this.color,
    required this.light,
  }) : super(repaint: Listenable.merge([lap, done, shown]));

  final Animation<double> lap, done, shown;
  final bool moving;
  final BorderRadius corners;
  final Color color, light;

  static const _width = 3.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (shown.value == 0) return;
    final path = Path()
      ..addRRect(corners.toRRect(Offset.zero & size).deflate(_width / 2));
    final metric = path.computeMetrics().first;
    final length = metric.length;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _width;
    Color fade(Color c, double a) => c.withValues(alpha: a * shown.value);

    canvas.drawPath(path, pen..color = fade(color, 0.25));
    if (done.value > 0) {
      canvas.drawPath(metric.extractPath(0, length * done.value),
          pen..color = fade(color, 1));
    }
    if (!moving) return;
    // A comet: short pieces, brighter towards its head.
    const pieces = 14;
    final tail = length * 0.2;
    for (var i = 0; i < pieces; i++) {
      final from = (length * lap.value - tail + tail * i / pieces) % length;
      final to = from + tail / pieces + 1;
      pen.color = fade(
          Color.lerp(color, light, i / pieces)!, ((i + 1) / pieces) * 0.95);
      canvas.drawPath(metric.extractPath(from, to), pen);
      if (to > length) {
        canvas.drawPath(metric.extractPath(0, to - length), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_BorderPainter old) =>
      old.color != color || old.corners != corners || old.moving != moving;
}
