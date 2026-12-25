import 'package:flutter/material.dart';

import '../look.dart';

/// Apps whose icons the splash is still flying to their cards, which leave the
/// place empty until then.
final iconsInFlight = ValueNotifier<Set<String>>(const {});

/// Rises into place once, a moment after the one before it. Waits while the
/// splash covers the page.
class Arrive extends StatefulWidget {
  const Arrive({super.key, required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  static const _move = 460, _apart = 55;
  late final int _wait = widget.order.clamp(0, 8) * _apart;
  late final _time = AnimationController(
      vsync: this, duration: Duration(milliseconds: _wait + _move));
  late final _in = CurvedAnimation(
      parent: _time,
      curve: Interval(_wait / (_wait + _move), 1, curve: settleCurve));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _time.value = 1 : _time.forward();
  }

  @override
  void dispose() {
    _in.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _in,
        child: AnimatedBuilder(
          animation: _in,
          child: widget.child,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 44 * (1 - _in.value)),
            child:
                Transform.scale(scale: 0.94 + 0.06 * _in.value, child: child),
          ),
        ),
      );
}
