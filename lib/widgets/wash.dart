import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../look.dart';
import 'surfaces.dart';

/// The page's background, as chosen in settings. It is fixed to the screen, so a
/// pinned header that paints its own piece matches the page around it.
class Wash extends StatelessWidget {
  const Wash({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<Look>(
      valueListenable: lookNotifier,
      builder: (context, look, _) {
        // Colour on black would undo the point of a black theme.
        final black = theme.brightness == Brightness.dark && look.pureBlack;
        final style = black ? Backdrop.plain : look.backdrop;
        final dark = theme.brightness == Brightness.dark;
        return _Wash(
          style: style,
          page: theme.scaffoldBackgroundColor,
          // Holo's own backgrounds, from Android's source.
          fall: Surfaces.of(context).style != AppStyle.kitkat
              ? null
              : dark
                  ? const Color(0xFF272D33)
                  : const Color(0xFFE8E8E8),
          colors: [
            theme.colorScheme.primaryContainer,
            theme.colorScheme.tertiaryContainer,
            theme.colorScheme.secondaryContainer,
          ],
          strength: theme.brightness == Brightness.dark ? 0.45 : 0.6,
          moving: style == Backdrop.moving &&
              TickerMode.valuesOf(context).enabled &&
              !MediaQuery.disableAnimationsOf(context),
        );
      },
    );
  }
}

/// Where the moving mesh is, shared so every piece of it agrees. It only runs
/// while something shows it and the app is on screen.
class _Drift extends ChangeNotifier with WidgetsBindingObserver {
  static final instance = _Drift();

  // The blobs move under a pixel per step, so more would only use battery.
  static const _step = Duration(milliseconds: 50);
  Timer? _timer;
  double seconds = 0;

  void _update() {
    final state = WidgetsBinding.instance.lifecycleState;
    final run =
        hasListeners && (state == null || state == AppLifecycleState.resumed);
    if (!run) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(_step, (_) {
        seconds += _step.inMilliseconds / 1000;
        notifyListeners();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _update();

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) WidgetsBinding.instance.addObserver(this);
    super.addListener(listener);
    _update();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) WidgetsBinding.instance.removeObserver(this);
    _update();
  }
}

class _Wash extends LeafRenderObjectWidget {
  const _Wash({
    required this.style,
    required this.page,
    this.fall,
    required this.colors,
    required this.strength,
    required this.moving,
  });

  final Backdrop style;
  final Color page;

  /// What the gradient falls to at the bottom, instead of tinting the top.
  final Color? fall;
  final List<Color> colors;
  final double strength;
  final bool moving;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWash(this, MediaQuery.sizeOf(context));

  @override
  void updateRenderObject(BuildContext context, _RenderWash renderObject) =>
      renderObject.update(this, MediaQuery.sizeOf(context));
}

class _RenderWash extends RenderBox {
  _RenderWash(this._look, this._screen);

  _Wash _look;
  Size _screen;
  Offset? _painted;

  void update(_Wash look, Size screen) {
    if (attached && look.moving != _look.moving) {
      look.moving
          ? _Drift.instance.addListener(markNeedsPaint)
          : _Drift.instance.removeListener(markNeedsPaint);
    }
    _look = look;
    _screen = screen;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_look.moving) _Drift.instance.addListener(markNeedsPaint);
    SchedulerBinding.instance.addPostFrameCallback(_watch);
  }

  @override
  void detach() {
    if (_look.moving) _Drift.instance.removeListener(markNeedsPaint);
    super.detach();
  }

  Offset get _origin => globalToLocal(Offset.zero);

  /// A page that slides moves this without repainting it. Never asks for frames
  /// by itself.
  void _watch(Duration _) {
    if (!attached) return;
    if (_painted != null && hasSize && _origin != _painted) markNeedsPaint();
    SchedulerBinding.instance.addPostFrameCallback(_watch);
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final origin = _painted = _origin;
    final whole = (offset + origin) & _screen;
    canvas
      ..save()
      ..clipRect(offset & size)
      ..drawRect(offset & size, Paint()..color = _look.page);
    switch (_look.style) {
      case Backdrop.plain:
        break;
      case Backdrop.gradient when _look.fall != null:
        canvas.drawRect(
            whole,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_look.page, _look.fall!],
              ).createShader(whole));
      case Backdrop.gradient:
        final top = Rect.fromLTWH(whole.left, whole.top, whole.width, 420);
        final tint = _look.colors.first;
        canvas.drawRect(
            top,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  tint.withValues(alpha: _look.strength),
                  tint.withValues(alpha: 0),
                ],
              ).createShader(top));
      case Backdrop.mesh || Backdrop.moving:
        _mesh(canvas, whole);
    }
    canvas.restore();
  }

  // Resting place, reach (of the screen's width), colour and pace of each blob.
  static const _blobs = [
    (0.08, 0.04, 1.05, 0, 0.17),
    (0.98, 0.20, 0.95, 1, 0.13),
    (0.10, 0.52, 0.90, 2, 0.11),
    (0.95, 0.74, 1.00, 0, 0.15),
    (0.30, 1.02, 0.95, 1, 0.12),
  ];

  void _mesh(Canvas canvas, Rect whole) {
    final time = _look.moving ? _Drift.instance.seconds : 0.0;
    for (final (i, (x, y, reach, colour, pace)) in _blobs.indexed) {
      final angle = time * pace;
      final centre = Offset(
        whole.left + whole.width * (x + 0.22 * math.sin(angle + i * 1.7)),
        whole.top + whole.height * (y + 0.09 * math.sin(angle * 0.8 + i * 2.3)),
      );
      final radius = math.min(whole.width, whole.height) * reach;
      final color = _look.colors[colour];
      canvas.drawCircle(
          centre,
          radius,
          Paint()
            ..shader = RadialGradient(
              // A bell curve, so no blob shows where it ends.
              colors: [
                for (final a in const [1.0, 0.86, 0.56, 0.25, 0.07, 0.0])
                  color.withValues(alpha: _look.strength * a),
              ],
              stops: const [0, 0.2, 0.4, 0.62, 0.82, 1],
            ).createShader(Rect.fromCircle(center: centre, radius: radius)));
    }
  }
}
