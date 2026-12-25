import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Blurs what scrolls towards the bottom edge, more the closer it gets.
/// Draws nothing where the renderer can't run the shader: stacked plain blurs
/// would each show their edge as a line.
class EdgeBlur extends StatefulWidget {
  const EdgeBlur({super.key});

  @override
  State<EdgeBlur> createState() => _EdgeBlurState();
}

class _EdgeBlurState extends State<EdgeBlur> {
  static ui.FragmentProgram? _program;
  ui.FragmentShader? _across, _down;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _program ??= await ui.FragmentProgram.fromAsset('shaders/edge_blur.frag');
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _across = _program!.fragmentShader();
      _down = _program!.fragmentShader();
    });
  }

  @override
  void dispose() {
    _across?.dispose();
    _down?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final across = _across, down = _down;
    if (across == null || down == null) return const SizedBox.shrink();
    final view = View.of(context);
    final dpr = view.devicePixelRatio;
    // The interface can be scaled in settings, the shader works in real pixels.
    final scale = view.physicalSize.width / MediaQuery.sizeOf(context).width;

    Widget pass(ui.FragmentShader shader, Offset direction, double height) {
      // 0 and 1 are the backdrop's size, which the engine fills in.
      shader
        ..setFloat(2, direction.dx)
        ..setFloat(3, direction.dy)
        ..setFloat(4, view.physicalSize.height)
        ..setFloat(5, height * scale)
        ..setFloat(6, 17 * dpr);
      return Positioned.fill(
        child: BackdropFilter(
          filter: ui.ImageFilter.shader(shader),
          child: const SizedBox.expand(),
        ),
      );
    }

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) => ClipRect(
          child: Stack(children: [
            pass(across, const Offset(1, 0), constraints.maxHeight),
            pass(down, const Offset(0, 1), constraints.maxHeight),
          ]),
        ),
      ),
    );
  }
}
