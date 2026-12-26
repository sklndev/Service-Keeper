import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../look.dart';

/// Where the light on glass comes from, as a direction on the screen. The light
/// stays put in the room, so it moves round the glass as the phone tilts. The
/// sensor only runs while some glass is on screen.
class GlassLight extends ChangeNotifier with WidgetsBindingObserver {
  GlassLight._() {
    lookNotifier.addListener(_update);
  }

  static final instance = GlassLight._();
  static const _channel = EventChannel('me.skln.servicekeeper/tilt');

  /// Over the left shoulder, for a phone that is held still.
  static const rest = Offset(-0.55, -0.84);

  Offset _to = rest;
  Offset _shown = rest;
  StreamSubscription<dynamic>? _sensor;

  /// Points at the light. Its length is 1.
  Offset get direction => _shown;

  void _update() {
    final state = WidgetsBinding.instance.lifecycleState;
    final run = hasListeners &&
        lookNotifier.value.glassTilt &&
        !WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
            .disableAnimations &&
        (state == null || state == AppLifecycleState.resumed);
    if (run) {
      _sensor ??= _channel.receiveBroadcastStream().listen(_onTilt,
          onError: (_) {}); // No sensor, so the light stays where it is.
    } else {
      _sensor?.cancel();
      _sensor = null;
      if (!lookNotifier.value.glassTilt && _shown != rest) {
        _shown = rest;
        notifyListeners();
      }
    }
  }

  void _onTilt(dynamic event) {
    final [double x, double y] = (event as List).cast<double>();
    _to = lightFor(x, y);
    // Eases towards it, or a trembling hand would make it flicker.
    final next = Offset.lerp(_shown, _to, 0.22)!;
    final length = next.distance;
    if (length < 0.05 || (next - _shown).distance < 0.012) return;
    _shown = next / length;
    notifyListeners();
  }

  /// [x] and [y] are gravity's share along the screen's width and height, from
  /// -1 to 1. A phone in the hand leans back, which is y about 0.65.
  @visibleForTesting
  static Offset lightFor(double x, double y) {
    final at = Offset(rest.dx + x * 1.9, rest.dy - (y - 0.65) * 1.1);
    return at / math.max(at.distance, 0.05);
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
