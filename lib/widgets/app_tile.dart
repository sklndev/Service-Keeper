import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../look.dart';
import 'surfaces.dart';

/// An app in a grid. Its icon gets the cookie's edge once it is watched.
class AppTile extends StatefulWidget {
  const AppTile({
    super.key,
    required this.name,
    required this.icon,
    required this.watched,
    required this.onTap,
    this.onHold,
  });

  final String name;
  final Uint8List? icon;
  final bool watched;

  /// Gets where the icon is on the screen, for it to fly from.
  final ValueChanged<Rect> onTap;
  final VoidCallback? onHold;

  /// Height of a tile, for grids. Two lines of name fit.
  static double heightFor(BuildContext context) =>
      82 + MediaQuery.textScalerOf(context).scale(30);

  @override
  State<AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<AppTile> {
  final _iconKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final AppTile(:name, :icon, :watched, :onHold) = widget;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: watched,
      label: name,
      excludeSemantics: true,
      onTap: _tap,
      onLongPress: onHold,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _tap,
        onLongPress: onHold,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
          child: Column(
            children: [
              SizedBox.square(
                key: _iconKey,
                dimension: 62,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedContainer(
                      duration: Duration(milliseconds: still ? 0 : 320),
                      // No overshoot: the shape can't be rounder than a circle.
                      curve: settleCurve,
                      padding: EdgeInsets.all(watched ? 9 : 4),
                      decoration: ShapeDecoration(
                        color: cs.primary.withValues(alpha: watched ? 1 : 0),
                        shape: watched ? cookieShape : const CircleBorder(),
                      ),
                      child: AppAvatar(name: name, icon: icon),
                    ),
                    if (watched)
                      Align(
                        alignment: AlignmentDirectional.bottomEnd,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.primary,
                            border: Border.all(color: cs.surface, width: 2),
                          ),
                          child:
                              Icon(Icons.check, size: 12, color: cs.onPrimary),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.25,
                      color: watched ? cs.onSurface : cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _tap() {
    final box = _iconKey.currentContext!.findRenderObject()! as RenderBox;
    widget.onTap(box.localToGlobal(Offset.zero) & box.size);
  }
}

/// An app's icon, or its first letter until there is one.
class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, required this.name, required this.icon});

  final String name;
  final Uint8List? icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bytes = icon;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bytes == null ? cs.surfaceContainerHighest : null,
        image: bytes == null
            ? null
            : DecorationImage(image: MemoryImage(bytes), fit: BoxFit.cover),
      ),
      child: bytes != null || name.isEmpty
          ? null
          : Center(
              child: Text(name.characters.first.toUpperCase(),
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ),
    );
  }
}
