import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'tilt.dart';
import 'glass_rim.dart';

/// A pill of glass that bends what scrolls behind it. Plain frosted glass where
/// the renderer can't run the shader.
class LiquidGlass extends StatefulWidget {
  const LiquidGlass({super.key, required this.tint, required this.child});

  /// Mixed into the glass by its opacity, so what is on it stays readable.
  final Color tint;
  final Widget child;

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass> {
  static ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _program ??=
          await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    } catch (_) {
      return; // Frosted glass stays.
    }
    if (mounted) setState(() => _shader = _program!.fragmentShader());
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) {
      return FrostedGlass(tint: widget.tint, child: Glass(child: widget.child));
    }
    return _GlassLayer(
      shader: shader,
      tint: widget.tint,
      dark: Theme.of(context).brightness == Brightness.dark,
      dpr: View.of(context).devicePixelRatio,
      child: widget.child,
    );
  }
}

class FrostedGlass extends StatelessWidget {
  const FrostedGlass({super.key, required this.tint, required this.child});

  final Color tint;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: tint,
              shape: StadiumBorder(
                side: BorderSide(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.12)),
              ),
            ),
            child: child,
          ),
        ),
      );
}

/// A shadow around the pill but not under it, where it would darken the glass.
/// BlurStyle.outer can't do this: it leaves out the shadow's own shape, so with an
/// offset it shows a clean strip below the pill that looks like more glass.
class GlassShadow extends CustomPainter {
  const GlassShadow();

  static const _shadow =
      BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6));

  @override
  void paint(Canvas canvas, Size size) {
    final pill = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.height / 2));
    canvas
      ..save()
      ..clipPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(48))
        ..addRRect(pill))
      ..drawRRect(pill.shift(_shadow.offset), _shadow.toPaint())
      ..restore();
  }

  @override
  bool shouldRepaint(GlassShadow old) => false;
}

class _GlassLayer extends SingleChildRenderObjectWidget {
  const _GlassLayer({
    required this.shader,
    required this.tint,
    required this.dark,
    required this.dpr,
    super.child,
  });

  final ui.FragmentShader shader;
  final Color tint;
  final bool dark;
  final double dpr;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlass(shader, tint, dark, dpr);

  @override
  void updateRenderObject(BuildContext context, _RenderGlass renderObject) {
    renderObject
      ..shader = shader
      ..tint = tint
      ..dark = dark
      ..dpr = dpr
      ..markNeedsPaint();
  }
}

/// The shader works in screen pixels, so it has to know where on the screen the
/// pill is at the moment it paints.
class _RenderGlass extends RenderProxyBox {
  _RenderGlass(this.shader, this.tint, this.dark, this.dpr);

  ui.FragmentShader shader;
  Color tint;
  bool dark;
  double dpr;

  final _clip = LayerHandle<ClipRRectLayer>();
  final _backdrop = LayerHandle<BackdropFilterLayer>();

  Rect? _painted;

  Rect get _onScreen =>
      MatrixUtils.transformRect(getTransformTo(null), Offset.zero & size);

  /// A page sliding over this one moves it without repainting it, so its place
  /// is compared after every frame. This never asks for frames by itself.
  void _watch(Duration _) {
    if (!attached) return;
    if (_painted != null && hasSize && _onScreen != _painted) markNeedsPaint();
    SchedulerBinding.instance.addPostFrameCallback(_watch);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    GlassLight.instance.addListener(markNeedsPaint);
    SchedulerBinding.instance.addPostFrameCallback(_watch);
  }

  @override
  void detach() {
    GlassLight.instance.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final onScreen = _painted = _onScreen;
    final values = [
      onScreen.left * dpr,
      onScreen.top * dpr,
      onScreen.width * dpr,
      onScreen.height * dpr,
      tint.r,
      tint.g,
      tint.b,
      tint.a,
      onScreen.height * dpr / 2,
      dark ? 1.0 : 0.0,
      dpr,
      GlassLight.instance.direction.dx,
      GlassLight.instance.direction.dy,
    ];
    // 0 and 1 are the backdrop's size, which the engine fills in.
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(i + 2, values[i]);
    }
    final layer = _backdrop.layer ??= BackdropFilterLayer();
    layer.filter = ui.ImageFilter.shader(shader);
    _clip.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      RRect.fromRectAndRadius(
          Offset.zero & size, Radius.circular(size.height / 2)),
      (context, offset) => context.pushLayer(layer, super.paint, offset),
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    _backdrop.layer = null;
    super.dispose();
  }
}
