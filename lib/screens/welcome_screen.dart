import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../models/audit_event.dart';
import '../models/dial_shape.dart';
import '../models/watch_summary.dart';
import '../services/app_info_service.dart';
import '../services/shizuku_service.dart';
import '../services/system_service.dart';
import '../theme.dart';
import '../widgets/balanced_text.dart';
import '../widgets/connected_choice.dart';
import '../widgets/keeper_mark.dart';
import '../widgets/language_toggle.dart';
import '../widgets/plain_run.dart';
import '../widgets/surfaces.dart';
import '../widgets/wash.dart';
import '../widgets/watch_dial.dart';
import '../widgets/watch_header.dart';
import '../widgets/smooth_size.dart';

/// Shown once, on the first start, before [next]. One dial stays on screen all
/// the way: it draws itself, an app gets thrown off it and comes back, and it
/// wakes once Shizuku is allowed. By then it is where the Services tab has it.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.next});

  final Widget next;

  static const _seenKey = 'welcome_seen';

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    // Someone who already watches apps has updated, and needs no welcome.
    return !(prefs.getBool(_seenKey) ?? false) &&
        !prefs.containsKey('monitored_services');
  }

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

const _last = 2;
const _demoApp = 'Family Locator';

/// The buttons' height, and what the words of the pages need above them. The
/// dial gets the rest.
const _controlsHeight = 80.0;

/// Kept clear for the language button.
const _topHeight = 36.0;
const _wordsHeight = 215.0;
const _permissionsHeight = 400.0;

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _pages = PageController();
  int _page = 0;

  /// Shizuku is allowed, so the app can do its job.
  bool _ready = false;

  /// Off, monitor or notify, for the app on the second page.
  int _mode = 2;

  /// That app is off the dial, or held past its edge.
  bool _gone = false, _leaving = false;

  /// Its restarts, all of them the user's own doing.
  final _restarts = <AuditEvent>[];
  bool _notice = false;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _go(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(page,
          duration: const Duration(milliseconds: 420), curve: settleCurve);
    }
  }

  Future<void> _finish() async {
    final navigator = Navigator.of(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WelcomeScreen._seenKey, true);
    // The dial is in the same place on both, so it stays put in the fade.
    navigator.pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => widget.next,
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ));
  }

  void _onBack() {
    setState(() {
      _gone = false;
      _restarts.add(AuditEvent(
        timestamp: DateTime.now(),
        packageName: 'demo',
        serviceClass: 'demo.Service',
        displayLabel: _demoApp,
        eventType: AuditEventType.restartSuccess,
      ));
      _notice = _mode == 2;
    });
    _noticeTimer?.cancel();
    if (_notice) {
      _noticeTimer = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _notice = false);
      });
    }
  }

  static bool _large(Size size) => size.shortestSide >= 600;

  /// Centre and size of the dial on [page]. On a phone the last page has it
  /// where the Services tab does.
  (Offset, double) _dialOn(int page, Size size, EdgeInsets safe, double scale) {
    final height = size.height - safe.vertical;
    if (size.width > size.height) {
      return (
        Offset(size.width / 4, safe.top + height / 2),
        math.min(size.width / 2, height) - 24
      );
    }
    if (page == _last && !_large(size)) {
      final d = WatchHeader.diameterFor(size, scale);
      return (Offset(size.width / 2, safe.top + 24 + d / 2), d);
    }
    final words = page == _last ? _permissionsHeight : _wordsHeight;
    final room = height - _topHeight - _controlsHeight - words * scale;
    final d = math.min(size.width - 24, room - 16).clamp(170.0, 620.0);
    return (
      Offset(size.width / 2, safe.top + _topHeight + math.max(room, d) / 2),
      d
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(Theme.of(context)),
        child: PopScope(
          canPop: _page == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _go(_page - 1);
          },
          child: Scaffold(
            body: LayoutBuilder(
                builder: (context, box) => _layout(context, box.biggest)),
          ),
        ),
      );

  Widget _layout(BuildContext context, Size size) {
    final safe = MediaQuery.paddingOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final beside = size.width > size.height;
    // The permissions need the whole of a small screen.
    final roomy = beside || size.height / scale >= 720;
    final left = beside ? size.width / 2 : 0.0;

    Widget page(int page, Widget words) {
      final (centre, d) = _dialOn(page, size, safe, scale);
      return Padding(
        padding: EdgeInsets.only(
          left: left,
          top: beside || (page == _last && !roomy)
              ? safe.top + 8
              : centre.dy + d / 2 + 8,
          bottom: safe.bottom + _controlsHeight,
        ),
        child: Align(
          alignment: page == _last && !beside && !_large(size)
              ? Alignment.topCenter
              : Alignment.bottomCenter,
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: words,
              ),
            ),
          ),
        ),
      );
    }

    // Large enough to fill the line on any phone, so each sentence gets one.
    final title = titleStyle(
        Theme.of(context).textTheme,
        Theme.of(context).colorScheme.onSurface,
        math.min(32, ((beside ? size.width / 2 : size.width) - 48) * 0.0885));

    return Stack(
      children: [
        const Positioned.fill(child: Wash()),
        Positioned.fill(
          child: _moving((p) => _dial(context, p, size, safe, scale, roomy)),
        ),
        Positioned.fill(
          child: PageView(
            controller: _pages,
            onPageChanged: (page) => setState(() => _page = page),
            children: [
              page(0, _Hello(title: title)),
              page(
                1,
                _TryIt(
                  title: title,
                  mode: _mode,
                  gone: _gone,
                  tried: _restarts.isNotEmpty,
                  onMode: (mode) {
                    Haptics.tick();
                    setState(() => _mode = mode);
                  },
                ),
              ),
              page(
                _last,
                _Permissions(
                  title: title,
                  onReady: (ready) {
                    if (ready != _ready) setState(() => _ready = ready);
                  },
                ),
              ),
            ],
          ),
        ),
        _moving((p) => _app(p, size, safe, scale)),
        Positioned(
          top: safe.top + 4,
          right: 12,
          child: _moving((p) => IgnorePointer(
                ignoring: _page != 0,
                child: Opacity(
                    opacity: (1 - p * 2).clamp(0.0, 1.0),
                    child: const LanguageToggle()),
              )),
        ),
        Positioned(
          left: left,
          right: 0,
          bottom: safe.bottom,
          height: _controlsHeight,
          child: _controls(context),
        ),
        AnimatedPositioned(
          duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 340),
          curve: settleCurve,
          left: 12,
          right: 12,
          top: _notice && _page == 1 ? safe.top + 4 : -140 * scale,
          child: const ExcludeSemantics(child: _Notice()),
        ),
      ],
    );
  }

  /// Rebuilds with how far the pages have been turned.
  Widget _moving(Widget Function(double p) builder) => AnimatedBuilder(
        animation: _pages,
        builder: (context, _) => builder(
            _pages.hasClients && _pages.position.haveDimensions
                ? _pages.page!.clamp(0, _last).toDouble()
                : _page.toDouble()),
      );

  /// Where the dial is part way between two pages.
  (Offset, double) _dialAt(double p, Size size, EdgeInsets safe, double scale) {
    final from = _dialOn(p.floor(), size, safe, scale);
    final to = _dialOn(p.ceil(), size, safe, scale);
    final t = p - p.floor();
    return (Offset.lerp(from.$1, to.$1, t)!, lerpDouble(from.$2, to.$2, t)!);
  }

  Widget _dial(BuildContext context, double p, Size size, EdgeInsets safe,
      double scale, bool roomy) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (centre, d) = _dialAt(p, size, safe, scale);
    final radius = d / 2 - 30;
    final end = (p - 1).clamp(0.0, 1.0);
    final now = DateTime.now();

    Widget dial({required bool awake}) => WatchDial(
          // Drawn afresh when Shizuku wakes it.
          key: ValueKey(awake ? 'awake $_ready' : 'asleep'),
          slots: clockSlots(end < 0.5 ? _restarts : const [], now),
          shape: DialShape(
            now: now,
            center: centre,
            radius: radius,
            lineMid: centre,
            lineWidth: d,
            t: 0,
          ),
          onScrub: (_) {},
          semanticLabel: '',
          clear: awake
              ? const []
              : [
                  Rect.fromCenter(
                      center: centre, width: radius * 2 - 24, height: 24)
                ],
          clearing: 1,
          watching: awake,
          // The light that goes looking for it.
          busy: awake && _gone && _mode != 0 && end < 0.5,
          alarm: end < 0.5 && (_gone || _leaving),
          ringLabels: scale <= 1.15,
        );

    Widget word(String text, Color color, double opacity) => Center(
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Text(text, style: titleStyle(theme.textTheme, color, 28)),
          ),
        );

    final restarts = _restarts.length;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(
          opacity: roomy ? 1 : 1 - end,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (end > 0) Opacity(opacity: end, child: dial(awake: false)),
              Opacity(opacity: _ready ? 1 : 1 - end, child: dial(awake: true)),
              Positioned.fromRect(
                rect: Rect.fromCircle(center: centre, radius: radius),
                child: Stack(
                  children: [
                    if (p < 0.5)
                      Center(
                        child: Opacity(
                          opacity: 1 - p * 2,
                          child: Transform.scale(
                            scale: 1 - p * 0.6,
                            child: KeeperMark(
                                size: radius * 0.92, color: cs.primary),
                          ),
                        ),
                      ),
                    if (end > 0.5)
                      word(_ready ? l10n.sectionWatched : l10n.watchNotWatching,
                          cs.onSurface, end * 2 - 1),
                  ],
                ),
              ),
              if (restarts > 0)
                Positioned(
                  left: 0,
                  right: size.width - centre.dx * 2,
                  top: centre.dy + radius + 36,
                  child: Opacity(
                    opacity: (1 - end * 2).clamp(0.0, 1.0),
                    child: Text(
                      l10n.cardRestarts(restarts),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The app on the dial, over everything it may be thrown across.
  Widget _app(double p, Size size, EdgeInsets safe, double scale) {
    final (centre, d) = _dialAt(p, size, safe, scale);
    final radius = d / 2 - 30;
    final here = (1 - (p - 1).abs() * 2).clamp(0.0, 1.0);
    final side = radius * 0.66;
    return Positioned.fromRect(
      rect: Rect.fromCircle(center: centre, radius: radius),
      child: Visibility(
        visible: here > 0,
        maintainState: true,
        child: _Runaway(
          size: side,
          reach: radius * 0.85,
          active: _page == 1,
          watched: _mode != 0,
          here: here,
          onEdge: (past) => setState(() => _leaving = past),
          onStop: () => setState(() => _gone = true),
          onBack: _onBack,
          child: DecoratedBox(
            decoration: const ShapeDecoration(
                color: Color(0xFF6B34C4), shape: cookieShape),
            child:
                Icon(Icons.location_on, size: side * 0.46, color: Colors.white),
          ),
        ),
      ),
    );
  }

  /// One button, always in the same place.
  Widget _controls(BuildContext context) {
    final l10n = context.l10n;
    final still = MediaQuery.disableAnimationsOf(context);
    final label = switch (_page) {
      0 => l10n.welcomeStart,
      _last => _ready ? l10n.onboardFinish : l10n.onboardFinishWithout,
      _ => l10n.onboardNext,
    };
    final words = AnimatedSwitcher(
      duration: Duration(milliseconds: still ? 0 : 260),
      switchInCurve: const Interval(0.4, 1),
      switchOutCurve: const Interval(0.6, 1),
      child: FittedBox(
        key: ValueKey(label),
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            const Icon(Icons.arrow_forward, size: 20),
          ],
        ),
      ),
    );
    void next() => _page == _last ? _finish() : _go(_page + 1);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Row(
            children: [
              SmoothSize(
                alignment: Alignment.center,
                child: _page == 0
                    ? const SizedBox(height: 48)
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: IconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          onPressed: () => _go(_page - 1),
                          icon: const Icon(Icons.arrow_back),
                        ),
                      ),
              ),
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: _page == _last && !_ready
                      ? OutlinedButton(onPressed: next, child: words)
                      : FilledButton(onPressed: next, child: words),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An app that can be thrown off the dial. It springs back if it is [watched].
class _Runaway extends StatefulWidget {
  const _Runaway({
    required this.size,
    required this.reach,
    required this.active,
    required this.watched,
    required this.here,
    required this.onEdge,
    required this.onStop,
    required this.onBack,
    required this.child,
  });

  final double size;

  /// How far from its place it counts as gone.
  final double reach;

  /// Its page is open.
  final bool active;
  final bool watched;

  /// How much of it has arrived, from 0 to 1, while its page turns.
  final double here;
  final ValueChanged<bool> onEdge;
  final VoidCallback onStop, onBack;
  final Widget child;

  @override
  State<_Runaway> createState() => _RunawayState();
}

class _RunawayState extends State<_Runaway> with TickerProviderStateMixin {
  // The navigation bar's spring, so things bounce alike.
  static final _bounce =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 200, ratio: 0.5);
  static final _away =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 60);

  late final _x = AnimationController.unbounded(vsync: this)
    ..addListener(_onMove);
  late final _y = AnimationController.unbounded(vsync: this)
    ..addListener(_onMove);
  Timer? _timer;
  bool _held = false, _edge = false, _gone = false, _returning = false;
  int _nudges = 0;

  Offset get _at => Offset(_x.value, _y.value);

  @override
  void didUpdateWidget(_Runaway old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active || widget.watched != old.watched) _wait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  /// Comes back if someone is watching it. Until it has been touched, it jumps
  /// now and then to show that it moves.
  void _wait() {
    _timer?.cancel();
    if (!widget.active || _held) return;
    if (_gone) {
      if (!widget.watched || _returning) return;
      _timer = Timer(const Duration(milliseconds: 850), _comeBack);
    } else if (_nudges < 3 && !MediaQuery.disableAnimationsOf(context)) {
      _timer = Timer(const Duration(milliseconds: 1500), () {
        _nudges++;
        _y.animateWith(SpringSimulation(_bounce, _y.value, 0, -340));
        _wait();
      });
    }
  }

  void _spring(SpringDescription spring, Offset to, Offset speed) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _x.value = to.dx;
      _y.value = to.dy;
      return;
    }
    _x.animateWith(SpringSimulation(spring, _x.value, to.dx, speed.dx));
    _y.animateWith(SpringSimulation(spring, _y.value, to.dy, speed.dy));
  }

  void _comeBack([Offset speed = Offset.zero]) {
    _returning = true;
    _spring(_bounce, Offset.zero, speed);
  }

  void _onMove() {
    if (!_returning || _held || _at.distance > 10) return;
    _returning = false;
    if (!_gone) return;
    _gone = false;
    Haptics.thud();
    widget.onBack();
  }

  void _grab() {
    _timer?.cancel();
    _nudges = 3;
    _x.stop();
    _y.stop();
    setState(() => _held = true);
  }

  void _setEdge(bool past) {
    if (past == _edge) return;
    _edge = past;
    widget.onEdge(past);
  }

  void _drag(Offset delta) {
    _x.value += delta.dx;
    _y.value += delta.dy;
    final past = _at.distance > widget.reach;
    if (past != _edge) Haptics.tick();
    _setEdge(past);
  }

  void _drop(Offset speed) {
    setState(() => _held = false);
    // Where it would coast to decides, so a short flick is enough.
    final ahead = _at + speed * 0.12;
    if (ahead.distance > widget.reach) {
      _throw(ahead, speed);
    } else if (_at.distance < 4) {
      _stop();
    } else {
      _comeBack(speed);
    }
  }

  void _letBe() {
    setState(() => _held = false);
    _comeBack();
  }

  /// For a tap, and for screen readers.
  void _stop() => _throw(const Offset(0, -1), Offset.zero);

  void _throw(Offset way, Offset speed) {
    final direction = way / way.distance;
    _returning = false;
    _spring(_away, direction * (widget.reach * 2 + 200),
        direction * math.max(speed.distance, 1100));
    if (!_gone) {
      _gone = true;
      widget.onStop();
    }
    _setEdge(false);
    _wait();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = Semantics(
      button: true,
      label: context.l10n.onboardDemoStop(_demoApp),
      onTap: _stop,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanDown: (_) => _grab(),
        onPanUpdate: (d) => _drag(d.delta),
        onPanEnd: (d) => _drop(d.velocity.pixelsPerSecond),
        onPanCancel: _letBe,
        child: AnimatedScale(
          scale: _held ? 1.08 : 1,
          duration: const Duration(milliseconds: 120),
          child: SizedBox.square(dimension: widget.size, child: widget.child),
        ),
      ),
    );
    final word = Text(context.l10n.sectionStopped,
        style: titleStyle(theme.textTheme, theme.colorScheme.error, 28));

    return AnimatedBuilder(
      animation: Listenable.merge([_x, _y]),
      builder: (context, _) {
        final far = _at.distance / widget.reach;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Uncovered as the app leaves, covered again as it returns.
            IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                    opacity: widget.here * ((far - 0.8) * 2).clamp(0.0, 1.0),
                    child: word),
              ),
            ),
            Transform.translate(
              offset: _at,
              child: Opacity(
                // Whole up to the dial's edge, then it thins out.
                opacity: widget.here * (3.2 - far).clamp(0.0, 1.0),
                child: Transform.rotate(
                  angle: _at.dx / 420,
                  child: Transform.scale(
                      scale: 0.7 + 0.3 * widget.here, child: app),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What Android shows after a restart, as it comes in.
class _Notice extends StatelessWidget {
  const _Notice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: cs.surfaceContainerHighest,
          elevation: 6,
          shadowColor: Colors.black54,
          borderRadius: BorderRadius.circular(28),
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: cs.primary,
              child: KeeperMark(size: 22, color: cs.onPrimary),
            ),
            title: Text(_demoApp,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600)),
            subtitle: Text(context.l10n.onboardDemoNotice,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant)),
          ),
        ),
      ),
    );
  }
}

class _Hello extends StatelessWidget {
  const _Hello({required this.title});

  final TextStyle title;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final small = theme.textTheme.bodySmall
        ?.copyWith(fontSize: 13, color: cs.onSurfaceVariant);
    final dot = Text('  ·  ', style: small);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
            header: true, child: Text(l10n.welcomeHeadline, style: title)),
        const SizedBox(height: 10),
        BalancedText(l10n.welcomeAccess,
            style: theme.textTheme.bodyLarge
                ?.copyWith(height: 1.45, color: cs.onSurfaceVariant)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(children: [
            Text(l10n.welcomeFreeTitle, style: small),
            dot,
            InkWell(
              onTap: () => launchUrl(
                  Uri.parse('https://github.com/sklndev/Service-Keeper'),
                  mode: LaunchMode.externalApplication),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(l10n.welcomeSourceTitle,
                    style: small?.copyWith(
                        color: cs.primary, fontWeight: FontWeight.w600)),
              ),
            ),
            dot,
            Text(l10n.welcomeTrackingTitle, style: small),
            dot,
            Text(l10n.welcomeDeviceTitle, style: small),
          ]),
        ),
      ],
    );
  }
}

/// What each mode does, learned by throwing the app off the dial.
class _TryIt extends StatelessWidget {
  const _TryIt({
    required this.title,
    required this.mode,
    required this.gone,
    required this.tried,
    required this.onMode,
  });

  final TextStyle title;
  final int mode;
  final bool gone, tried;
  final ValueChanged<int> onMode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final words = gone && mode == 0
        ? l10n.onboardGone
        : tried
            ? l10n.onboardBack
            : l10n.onboardSwipe;

    Widget swap(String text, TextStyle? style) => AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 260),
          switchInCurve: const Interval(0.4, 1, curve: settleCurve),
          switchOutCurve: const Interval(0.6, 1),
          layoutBuilder: (now, before) => Stack(
              alignment: AlignmentDirectional.topStart,
              children: [...before, if (now != null) now]),
          child: Text(text, key: ValueKey(text), style: style),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, liveRegion: true, child: swap(words, title)),
        const SizedBox(height: 18),
        ConnectedChoice(
          value: mode,
          options: [
            (Icons.block_outlined, l10n.off),
            (Icons.visibility, l10n.monitor),
            (Icons.campaign_outlined, l10n.notify),
          ],
          onChanged: onMode,
        ),
        const SizedBox(height: 14),
        swap(
          [
            l10n.onboardModeOff,
            l10n.onboardModeMonitor,
            l10n.onboardModeNotify
          ][mode],
          theme.textTheme.bodyLarge?.copyWith(
              height: 1.45, color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _Permissions extends StatefulWidget {
  const _Permissions({required this.title, required this.onReady});

  final TextStyle title;
  final ValueChanged<bool> onReady;

  @override
  State<_Permissions> createState() => _PermissionsState();
}

class _PermissionsState extends State<_Permissions>
    with WidgetsBindingObserver {
  final _shizuku = ShizukuService();
  final _system = SystemService();
  static const _shizukuApp = 'moe.shizuku.privileged.api';
  ShizukuStatus? _status;
  bool _installed = false;
  bool _battery = false;
  bool _notifications = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android's own screens grant these, so look again on the way back.
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final status = await _shizuku.checkStatus();
    final battery = await _system.isBatteryOptimizationExempt();
    final notifications = await _system.isNotificationPermissionGranted();
    final installed = status == ShizukuStatus.ready ||
        status == ShizukuStatus.permissionDenied ||
        await AppInfoService().getAppName(_shizukuApp) != null;
    if (!mounted) return;
    setState(() {
      _status = status;
      _installed = installed;
      _battery = battery;
      _notifications = notifications;
    });
    widget.onReady(status == ShizukuStatus.ready);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final shizuku = _status == ShizukuStatus.ready;

    Widget row(IconData icon, String title, String body, bool granted,
            Future<void> Function() grant,
            [String? label]) =>
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
          leading: Container(
            width: 40,
            height: 40,
            decoration:
                ShapeDecoration(color: cs.primaryContainer, shape: cookieShape),
            child: Icon(granted ? Icons.check : icon,
                size: 20, color: cs.onPrimaryContainer),
          ),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: BalancedText(body),
          trailing: granted
              ? Text(l10n.onboardAllowed,
                  style:
                      TextStyle(color: cs.primary, fontWeight: FontWeight.w600))
              : FilledButton(
                  onPressed: () async {
                    await grant();
                    await _check();
                  },
                  child: Text(label ?? l10n.onboardAllow),
                ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
            header: true,
            child: Text(l10n.onboardPermTitle, style: widget.title)),
        const SizedBox(height: 6),
        Text(l10n.onboardPermBody,
            style: theme.textTheme.bodyLarge
                ?.copyWith(height: 1.45, color: cs.onSurfaceVariant)),
        const SizedBox(height: 16),
        PlainRun([
          row(Icons.bolt, 'Shizuku', l10n.onboardPermShizuku, shizuku,
              () async {
            if (!_installed) {
              await launchUrl(Uri.parse('https://shizuku.rikka.app/download/'),
                  mode: LaunchMode.externalApplication);
            } else if (_status == ShizukuStatus.permissionDenied) {
              await _shizuku.requestPermission();
            } else {
              await _system.openApp(_shizukuApp);
            }
          },
              !_installed
                  ? l10n.onboardGet
                  : _status == ShizukuStatus.permissionDenied
                      ? null
                      : l10n.onboardOpen),
          row(
              Icons.battery_charging_full,
              l10n.onboardPermBatteryTitle,
              l10n.onboardPermBattery,
              _battery,
              () => _system.requestBatteryOptimizationExemption()),
          row(
              Icons.notifications,
              l10n.notifications,
              l10n.onboardPermNotifications,
              _notifications,
              () => _system.requestNotificationPermission()),
        ]),
        if (_status != null &&
            _status != ShizukuStatus.permissionDenied &&
            !shizuku)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: BalancedText(
                _installed ? l10n.onboardStartHint : l10n.onboardGetHint,
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
