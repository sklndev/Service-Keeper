import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'glass_rim.dart';
import 'surfaces.dart';

/// An "i" that explains the setting beside it when tapped.
class InfoTip extends StatelessWidget {
  const InfoTip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = Surfaces.of(context);
    final corners = BorderRadius.circular(math.min(s.menu, 20));
    return Tooltip(
      message: text,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 20),
      constraints: const BoxConstraints(maxWidth: 300),
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      textStyle: theme.textTheme.bodyMedium
          ?.copyWith(color: cs.onSurfaceVariant, height: 1.4),
      decoration: ShapeDecoration(
        color:
            cs.surfaceContainerHighest.withValues(alpha: s.liquid ? 0.94 : 1),
        shape: s.liquid
            ? GlassShape(
                borderRadius: corners,
                dark: theme.brightness == Brightness.dark)
            : RoundedRectangleBorder(
                borderRadius: corners,
                side: BorderSide(color: cs.onSurface.withValues(alpha: 0.08))),
        shadows: const [
          BoxShadow(
              color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Icon(Icons.info_outline, size: 18, color: cs.onSurfaceVariant),
      ),
    );
  }
}
