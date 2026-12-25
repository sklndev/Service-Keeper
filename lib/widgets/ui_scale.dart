import 'package:flutter/material.dart';

/// Lays the app out for a larger or smaller screen, then fits it to this one,
/// so everything changes size together.
class UiScale extends StatelessWidget {
  const UiScale({super.key, required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size / scale;
    return MediaQuery(
      data: media.copyWith(
        size: size,
        padding: media.padding / scale,
        viewPadding: media.viewPadding / scale,
        viewInsets: media.viewInsets / scale,
      ),
      // Same tree at every scale, so changing it keeps the open screens.
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    );
  }
}
