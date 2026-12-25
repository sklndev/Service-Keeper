import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../models/dial_shape.dart';
import '../models/watch_summary.dart';
import '../services/app_info_service.dart';
import '../theme.dart';
import '../widgets/app_group_card.dart';
import '../widgets/arrive.dart';
import '../widgets/keeper_mark.dart';
import '../widgets/watch_dial.dart';

const _length = 1900;

Interval _between(int from, int to, Curve curve) =>
    Interval(from / _length, to / _length, curve: curve);

final _logo = _between(0, 380, settleCurve);
final _wind = _between(60, 780, const Cubic(0.45, 0, 0.2, 1));
final _name = _between(300, 620, settleCurve);
final _switch = _between(720, 900, Curves.easeOutBack);
final _pulse = _between(820, 1160, Curves.easeOut);
const _burstAt = 780;
const _liftAt = 1240;
final _lift = _between(_liftAt, 1740, const Cubic(0.77, 0, 0.175, 1));
final _logoOut = _between(1410, 1550, Curves.easeOut);
final _leave = _between(1600, _length, Curves.easeOut);

/// Covers [next] on a cold start while it loads, then becomes its dial.
///
///    0 ms  the logo settles in, its switch off
///   60 ms  the hand winds round once, dropping the day's ticks into place
///  300 ms  the name follows
///  720 ms  back at now, the hand throws the switch
///  780 ms  the user's own apps spring out from behind the logo
///  820 ms  and a ripple runs through the ticks
/// 1240 ms  each app flies to its card, and the page shrinks, and its ring lands on the dial behind it
/// 1410 ms  the logo goes, so it never shares the dial with the verdict
/// 1900 ms  the page is gone too
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});

  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
      vsync: this, duration: const Duration(milliseconds: _length))
    ..addListener(_onTime);
  final _now = DateTime.now();
  final _next = GlobalKey();
  bool _lifting = false;
  bool _gone = false;

  /// Up to eight apps with something watched, and their icons.
  List<(String, Uint8List)> _apps = const [];

  /// The middle of each one's icon in the list, once that is there.
  Map<String, Offset> _homes = const {};

  /// Centre and radius of the dial on the next screen.
  (Offset, double)? _dial;

  @override
  void initState() {
    super.initState();
    _loadApps();
    _time.forward().whenComplete(() {
      if (mounted) setState(() => _gone = true);
    });
  }

  @override
  void dispose() {
    iconsInFlight.value = const {};
    _time.dispose();
    super.dispose();
  }

  static double _landsAt(int i) => _liftAt + 20 + i * 22 + 430;

  void _onTime() {
    final ms = _time.value * _length;
    if (_homes.isNotEmpty && !MediaQuery.disableAnimationsOf(context)) {
      final flying = {
        for (final (i, (pkg, _)) in _apps.indexed)
          if (_homes.containsKey(pkg) && ms < _landsAt(i)) pkg
      };
      if (!setEquals(flying, iconsInFlight.value)) {
        iconsInFlight.value = flying;
      }
    }
    // The list may still be loading when the page starts to lift.
    if (_lifting && _homes.isEmpty && _apps.isNotEmpty && ms < _liftAt + 220) {
      _homes = _findCards();
    }
    if (_lifting || ms < _liftAt) return;
    setState(() {
      _dial = _findDial();
      _homes = _findCards();
      _lifting = true;
    });
  }

  Future<void> _loadApps() async {
    // From the preferences, which are in memory. The database takes longer.
    final prefs = await SharedPreferences.getInstance();
    final packages = <String>{};
    try {
      for (final s in jsonDecode(prefs.getString('monitored_services') ?? '[]')
          as List) {
        if (s['enabled'] != false) packages.add(s['packageName'] as String);
      }
    } catch (_) {
      return; // Only decoration.
    }
    final icons = await Future.wait([
      for (final pkg in packages.take(8))
        AppInfoService().getAppIcon(pkg).then((icon) => (pkg, icon))
    ]);
    if (!mounted) return;
    setState(() => _apps = [
          for (final (pkg, icon) in icons)
            if (icon != null) (pkg, icon)
        ]);
  }

  /// Where the list shows each app's icon. Cards below the screen don't count.
  Map<String, Offset> _findCards() {
    final size = MediaQuery.sizeOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    // As AppGroupCard lays it out.
    final icon = Offset(36, 36 + math.max(0.0, scale - 1) * 40);
    final homes = <String, Offset>{};
    void visit(Element element, RenderBox? slot, (Widget, RenderBox?)? inside) {
      final widget = element.widget;
      if (widget is Arrive) {
        slot = element.findRenderObject() as RenderBox?;
        inside = (widget.child, null);
      } else if (inside != null &&
          inside.$2 == null &&
          identical(widget, inside.$1)) {
        inside = (widget, element.findRenderObject() as RenderBox?);
      }
      if (widget is AppGroupCard) {
        final card = element.findRenderObject() as RenderBox?;
        final content = inside?.$2;
        if (card == null || slot == null || content == null) return;
        // Arrive still holds the card lower, so skip what it adds.
        final at = slot.localToGlobal(
            MatrixUtils.transformPoint(card.getTransformTo(content), icon));
        if (at.dy < size.height - 100) homes[widget.packageName] = at;
        return;
      }
      element.visitChildren((child) => visit(child, slot, inside));
    }

    _next.currentContext
        ?.visitChildElements((child) => visit(child, null, null));
    return homes;
  }

  /// Wherever the next screen has put it, on any size of screen.
  (Offset, double)? _findDial() {
    (Offset, double)? found;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is WatchDial) {
        final box = element.renderObject! as RenderBox;
        found ??= (
          box.localToGlobal(widget.shape.center),
          widget.shape.radius,
        );
      }
      if (found == null) element.visitChildren(visit);
    }

    _next.currentContext?.visitChildElements(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          TickerMode(
            // Whatever moves on arrival waits until it can be seen.
            enabled: _lifting,
            child: KeyedSubtree(key: _next, child: widget.next),
          ),
          if (!_gone)
            Positioned.fill(
              child: AbsorbPointer(
                child: AnimatedBuilder(
                  animation: _time,
                  builder: (context, _) => Stack(
                    fit: StackFit.expand,
                    children: [_cover(context), ..._flyingApps(context)],
                  ),
                ),
              ),
            ),
        ],
      );

  static double _ringOn(Size size) => math.min(size.shortestSide / 2 - 48, 170);

  /// Out from behind the logo, a slow turn round it, then home to their cards.
  List<Widget> _flyingApps(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const [];
    final size = MediaQuery.sizeOf(context);
    final middle = size.center(Offset.zero);
    final ms = _time.value * _length;
    final hand = (_now.hour * 60 + _now.minute) / (24 * 60) * 2 * math.pi;
    double part(double from, double length) =>
        ((ms - from) / length).clamp(0.0, 1.0);

    return [
      for (final (i, (pkg, icon)) in _apps.indexed)
        () {
          final out =
              Curves.easeOutBack.transform(part(_burstAt + i * 28.0, 300));
          final fly = Curves.easeInOutCubic
              .transform(part(_liftAt + 20 + i * 22.0, 430));
          final angle = hand +
              i / _apps.length * 2 * math.pi +
              0.5 * part(_burstAt.toDouble(), _length * 1.0 - _burstAt);
          final orbit = middle +
              Offset(math.sin(angle), -math.cos(angle)) *
                  (_ringOn(size) * 0.72 * out);
          final home = _homes[pkg];
          final end = home ?? _dial?.$1 ?? middle;
          // Bends outwards on the way, as a thrown thing does.
          final way = end - orbit;
          final bend = Offset(-way.dy, way.dx) *
              (0.22 * (orbit.dx < middle.dx ? 1 : -1)) *
              math.sin(fly * math.pi);
          final at = Offset.lerp(orbit, end, fly)! + bend;
          // No card to land on: into the dial instead.
          final shown = home == null ? 1 - fly : 1.0;
          return Positioned(
            left: at.dx - 20,
            top: at.dy - 20,
            child: Opacity(
              opacity: (out * 3).clamp(0.0, 1.0) * shown,
              child: Transform.scale(
                scale: out.clamp(0.0, 1.2) * (home == null ? 1 - 0.6 * fly : 1),
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.transparent,
                  backgroundImage: MemoryImage(icon),
                ),
              ),
            ),
          );
        }(),
    ];
  }

  Widget _cover(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final top = dark ? const Color(0xFF155E4E) : const Color(0xFF1E9880);
    final bottom = dark ? const Color(0xFF0A3D31) : const Color(0xFF0D6658);
    final still = MediaQuery.disableAnimationsOf(context);
    final v = _time.value;
    final lift = _lift.transform(v);
    final logo = _logo.transform(v);
    final name = _name.transform(v);

    final size = MediaQuery.sizeOf(context);
    final middle = size.center(Offset.zero);
    final whole = middle.distance;
    final dial = still ? null : _dial;
    final centre = dial == null ? middle : Offset.lerp(middle, dial.$1, lift)!;
    // The ring of ticks, and the page round it with room for their length.
    final big = _ringOn(size);
    final ring = dial == null ? big : lerpDouble(big, dial.$2, lift)!;
    final radius =
        dial == null ? whole : lerpDouble(whole, dial.$2 + 14, lift)!;
    final mark = dial == null ? 132.0 : lerpDouble(132, dial.$2 * 0.8, lift)!;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent, systemNavigationBarColor: bottom),
      child: Opacity(
        opacity: 1 - (dial == null ? lift : _leave.transform(v)),
        child: ClipOval(
          clipper: _Circle(centre, radius),
          child: Material(
            type: MaterialType.transparency,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [top, bottom],
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _Winding(
                        now: _now,
                        centre: centre,
                        radius: ring,
                        wound: still ? 1 : _wind.transform(v),
                        pulse: still ? 1 : _pulse.transform(v),
                      ),
                    ),
                  ),
                  Positioned(
                    left: centre.dx - mark / 2,
                    top: centre.dy - mark / 2,
                    child: Opacity(
                      opacity: logo * (1 - _logoOut.transform(v)),
                      child: Transform.scale(
                        scale: still ? 1 : 0.92 + 0.08 * logo,
                        child: KeeperMark(
                          size: mark,
                          color: Colors.white,
                          on: still ? 1 : _switch.transform(v),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: middle.dy + big + 26 + (still ? 0 : 8 * (1 - name)),
                    child: Opacity(
                      opacity: name * (1 - lift * 5).clamp(0.0, 1.0),
                      child: Text(
                        context.l10n.appName,
                        textAlign: TextAlign.center,
                        style: titleStyle(
                            Theme.of(context).textTheme, Colors.white, 26),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dial's own ticks, dropped into place by the hand as it goes round.
class _Winding extends CustomPainter {
  _Winding({
    required this.now,
    required this.centre,
    required this.radius,
    required this.wound,
    required this.pulse,
  });

  final DateTime now;
  final Offset centre;
  final double radius, wound, pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = DialShape(
      now: now,
      center: centre,
      radius: radius,
      lineMid: centre,
      lineWidth: 0,
      t: 0,
    );
    for (var i = 0; i < clockSlotCount; i++) {
      final age = shape.ageOfSlot(i);
      // Behind the hand, over the last eighth of its turn.
      final p = ((wound * 1.12 - age) / 0.12).clamp(0.0, 1.0);
      if (p == 0) continue;
      final (foot, out) = shape.at(age);
      final major = i % 24 == 0;
      // Falls in from outside, a little too far, and settles.
      final drop = 34 * (1 - Curves.easeOutBack.transform(p));
      // The ripple starts where the hand stopped and runs both ways.
      final away = math.min(age, 1 - age) * 2;
      final wave = pulse <= 0 || pulse >= 1
          ? 0.0
          : math.exp(-math.pow((away - pulse * 1.25) / 0.16, 2));
      canvas.drawLine(
        foot + out * (drop - (major ? 3 : 0)),
        foot + out * (drop + (major ? 10 : 7) + 13 * wave),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (major ? 2 : 1.5) + 1.5 * wave
          ..color = Colors.white.withValues(
              alpha: p * (0.62 + 0.38 * math.max(wave, major ? 1 : 0))),
      );
    }
    if (wound <= 0) return;
    final (foot, out) = shape.at(wound);
    final hand = Paint()
      ..color = Colors.white.withValues(alpha: (wound * 8).clamp(0.0, 1.0))
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    canvas
      ..drawLine(foot - out * 19, foot - out * 8, hand)
      ..drawCircle(foot - out * 8, 3, hand);
  }

  @override
  bool shouldRepaint(_Winding old) =>
      old.wound != wound ||
      old.pulse != pulse ||
      old.radius != radius ||
      old.centre != centre;
}

class _Circle extends CustomClipper<Rect> {
  const _Circle(this.centre, this.radius);

  final Offset centre;
  final double radius;

  @override
  Rect getClip(Size size) => Rect.fromCircle(center: centre, radius: radius);

  @override
  bool shouldReclip(_Circle old) =>
      old.centre != centre || old.radius != radius;
}
