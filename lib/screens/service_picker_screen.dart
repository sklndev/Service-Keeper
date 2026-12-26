import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../models/app_choice.dart';
import '../models/monitored_service.dart';
import '../services/app_info_service.dart';
import '../services/service_manager.dart';
import '../theme.dart';
import '../widgets/app_tile.dart';
import '../widgets/balanced_text.dart';
import '../widgets/connected_choice.dart';
import '../widgets/dial_ring.dart';
import '../widgets/expressive_loader.dart';
import '../widgets/expressive_refresh.dart';
import '../widgets/keeper_mark.dart';
import '../widgets/panes.dart';
import '../widgets/service_list.dart';
import '../widgets/services_sheet.dart';
import '../widgets/surfaces.dart';
import '../widgets/wash_page.dart';
import '../widgets/smooth_size.dart';

/// Every app on the phone as an icon. Tapping one sends it to the dial, which
/// is where watched apps are.
class ServicePickerScreen extends StatefulWidget {
  const ServicePickerScreen({
    super.key,
    required this.alreadyMonitored,
    required this.manager,
    required this.onServiceAdded,
    required this.onServiceRemoved,
  });

  final List<MonitoredService> alreadyMonitored;
  final ServiceManager manager;
  final Future<void> Function(MonitoredService) onServiceAdded;
  final Future<void> Function(MonitoredService) onServiceRemoved;

  @override
  State<ServicePickerScreen> createState() => _ServicePickerScreenState();
}

/// Whether the apps are listed with their services, not shown as icons.
const _listKey = 'picker_list';

/// More would not fit round the logo.
const _mostOnDial = 14;

class _ServicePickerScreenState extends State<ServicePickerScreen>
    with SingleTickerProviderStateMixin {
  final _appInfo = AppInfoService();
  final _search = TextEditingController();
  final _stack = GlobalKey();

  /// Its own, so that "Choose" does not outlive this screen.
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _dial = GlobalKey();
  late final _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 460), value: 1);
  final _now = DateTime.now();

  List<AppChoice> _apps = [];
  bool _asList = false;
  bool _loading = true;
  String? _error;

  /// By "package/class".
  late final _watched = {
    for (final m in widget.alreadyMonitored) m.fullServiceName: m
  };

  /// Watched apps in the order they came, and those still on their way with
  /// where they started from.
  late final _onDial = {for (final m in widget.alreadyMonitored) m.packageName};
  final _flying = <String, Offset>{};
  double? _landed;
  final _icons = <String, Uint8List>{};
  final _iconsAsked = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _showAs(bool list) async {
    setState(() => _asList = list);
    (await SharedPreferences.getInstance()).setBool(_listKey, list);
  }

  bool _isWatched(RunningService s) =>
      _watched.containsKey('${s.packageName}/${s.serviceClass}');

  @override
  void dispose() {
    _search.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// [quiet] keeps what is on screen until the new answer is in.
  Future<void> _load({bool quiet = false}) async {
    setState(() {
      _loading = !quiet;
      _error = null;
    });
    try {
      // Read before the apps show, or icons flash up for someone who lists them.
      _asList =
          (await SharedPreferences.getInstance()).getBool(_listKey) ?? false;
      final all = await widget.manager.listAllServices();
      _apps = AppChoice.group(all);
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Called for each icon as it scrolls in. All of them at once, with hundreds
  /// of apps, made this screen stutter (#10).
  Uint8List? _icon(String pkg) {
    if (_iconsAsked.add(pkg)) {
      _appInfo.getAppIcon(pkg).then((icon) {
        if (mounted && icon != null) setState(() => _icons[pkg] = icon);
      });
    }
    return _icons[pkg];
  }

  Future<void> _set(RunningService s, bool on) async {
    final key = '${s.packageName}/${s.serviceClass}';
    if (on) {
      final service = s.toMonitored();
      _watched[key] = service;
      if (mounted) setState(() => _onDial.add(s.packageName));
      await widget.onServiceAdded(service);
    } else if (_watched.remove(key) case final service?) {
      if (mounted) {
        setState(() {
          if (!_watched.values.any((m) => m.packageName == s.packageName)) {
            _onDial.remove(s.packageName);
          }
        });
      }
      await widget.onServiceRemoved(service);
    }
  }

  void _choose(AppChoice app) => showServicesSheet(
        context,
        app: app,
        icon: _icons[app.packageName],
        isWatched: _isWatched,
        onChanged: _set,
      );

  Future<void> _tap(AppChoice app, Rect from) async {
    final suggested = app.suggested;
    if (_onDial.contains(app.packageName) || suggested.isEmpty) {
      return _choose(app);
    }
    Haptics.tick();
    final stack = _stack.currentContext!.findRenderObject()! as RenderBox;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 1;
    } else {
      setState(
          () => _flying[app.packageName] = stack.globalToLocal(from.center));
    }
    final l10n = context.l10n;
    _messenger.currentState!
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l10n.pickerWatching(app.name, suggested.length)),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
            label: l10n.pickerChoose, onPressed: () => _choose(app)),
      ));
    for (final s in suggested) {
      await _set(s, true);
    }
  }

  void _land(String pkg) {
    if (!mounted) return;
    Haptics.thud();
    final apps = _onDial.take(_mostOnDial).toList();
    setState(() {
      _flying.remove(pkg);
      _landed = math.max(0, apps.indexOf(pkg)) / math.max(1, apps.length);
    });
    _pulse.forward(from: 0);
  }

  // ── The dial ────────────────────────────────────────────────────────────

  static double _ringOf(double diameter) => diameter / 2 - 22;

  /// The middle of the [i]th of [n] apps, from the dial's own middle.
  static Offset _spot(int i, int n, double ring) {
    final angle = i / n * 2 * math.pi - math.pi / 2;
    return Offset(math.cos(angle), math.sin(angle)) * (ring * 0.72);
  }

  static double _iconSize(int n) => n <= 8 ? 40 : 30;

  Widget _dialWith(double diameter) {
    final cs = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final apps = _onDial.take(_mostOnDial).toList();
    final ring = _ringOf(diameter);
    final centre = Offset(diameter / 2, diameter / 2);
    final size = _iconSize(apps.length);
    return ExcludeSemantics(
      child: SizedBox.square(
        key: _dial,
        dimension: diameter,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) => CustomPaint(
                  painter: DialRing(
                    color: cs.onSurface,
                    now: _now,
                    centre: centre,
                    radius: ring,
                    wound: 1,
                    pulse: _pulse.value,
                    source: _landed,
                  ),
                ),
              ),
            ),
            Center(
              // On once there is something to keep.
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _onDial.length > _flying.length ? 1 : 0),
                duration: Duration(milliseconds: still ? 0 : 280),
                curve: Curves.easeOutBack,
                builder: (context, on, _) =>
                    KeeperMark(size: ring * 0.72, color: cs.primary, on: on),
              ),
            ),
            for (final (i, pkg) in apps.indexed)
              AnimatedPositioned(
                key: ValueKey(pkg),
                duration: Duration(milliseconds: still ? 0 : 420),
                curve: settleCurve,
                left: centre.dx + _spot(i, apps.length, ring).dx - size / 2,
                top: centre.dy + _spot(i, apps.length, ring).dy - size / 2,
                width: size,
                height: size,
                child: Visibility.maintain(
                  visible: !_flying.containsKey(pkg),
                  child: AppAvatar(name: _nameOf(pkg), icon: _icon(pkg)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _nameOf(String pkg) {
    for (final app in _apps) {
      if (app.packageName == pkg) return app.name;
    }
    return pkg.split('.').last;
  }

  /// Up and over to its place on the dial.
  Widget _flight(String pkg, Offset from) {
    final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
    final dial = _dial.currentContext?.findRenderObject() as RenderBox?;
    final apps = _onDial.take(_mostOnDial).toList();
    final i = apps.indexOf(pkg);
    final Offset to;
    if (stack == null || dial == null || !dial.attached) {
      to = Offset(from.dx, -60); // The dial is scrolled away or hidden.
    } else {
      final middle =
          dial.localToGlobal(dial.size.center(Offset.zero), ancestor: stack);
      to = middle +
          (i < 0
              ? Offset.zero
              : _spot(i, apps.length, _ringOf(dial.size.width)));
    }
    final end = _iconSize(apps.length);
    return TweenAnimationBuilder<double>(
      key: ValueKey('flight $pkg'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      onEnd: () => _land(pkg),
      builder: (context, t, child) {
        final move = Curves.easeInOutCubic.transform(t);
        // A throw: it swells as it leaves and bends on the way.
        final bend =
            Offset((to.dx - from.dx).sign * -46, 0) * math.sin(move * math.pi);
        final at = Offset.lerp(from, to, move)! + bend;
        final size = 54 + (end - 54) * move + 14 * math.sin(t * math.pi);
        return Positioned(
          left: at.dx - size / 2,
          top: at.dy - size / 2,
          width: size,
          height: size,
          child: IgnorePointer(child: child),
        );
      },
      child: AppAvatar(name: _nameOf(pkg), icon: _icon(pkg)),
    );
  }

  Widget _intro(double diameter) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        _dialWith(diameter),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
          child: Column(children: [
            BalancedText(l10n.pickerTitle,
                textAlign: TextAlign.center,
                style: titleStyle(theme.textTheme, cs.onSurface)),
            const SizedBox(height: 4),
            BalancedText(l10n.pickerBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
      ],
    );
  }

  // ── The apps ────────────────────────────────────────────────────────────

  List<Widget> _group(String label, List<AppChoice> apps) => apps.isEmpty
      ? const []
      : [
          SliverToBoxAdapter(
            child: Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Text('$label · ${apps.length}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary)),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 104,
                  mainAxisExtent: AppTile.heightFor(context)),
              itemCount: apps.length,
              itemBuilder: (context, i) {
                final app = apps[i];
                return AppTile(
                  key: ValueKey(app.packageName),
                  name: app.name,
                  icon: _icon(app.packageName),
                  watched: _onDial.contains(app.packageName),
                  onTap: (from) => _tap(app, from),
                  onHold: () => _choose(app),
                );
              },
            ),
          ),
        ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final surfaces = Surfaces.of(context);
    final wide = Panes.fit(context);
    final query = _search.text.trim();
    final found = [
      for (final app in _asList ? const <AppChoice>[] : _apps)
        if (query.isEmpty || app.matches(query)) app
    ];
    final size = MediaQuery.sizeOf(context);

    Widget apps({required bool intro}) => ExpressiveRefresh(
        onRefresh: () => _load(quiet: true),
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          // A short list must still pull.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: ConnectedChoice(
                  value: _asList ? 1 : 0,
                  options: [
                    (Icons.apps, l10n.pickerAsIcons),
                    (Icons.view_list_outlined, l10n.pickerAsList),
                  ],
                  onChanged: (i) => _showAs(i == 1),
                ),
              ),
            ),
            if (intro && !_asList)
              SliverToBoxAdapter(
                child: SmoothSize(
                  alignment: Alignment
                      .bottomCenter, // What was searched for matters more.
                  child: query.isEmpty
                      ? _intro((size.height * 0.2).clamp(128.0, 190.0))
                      : const SizedBox(width: double.infinity),
                ),
              ),
            if (_asList)
              ServiceList(
                apps: _apps,
                query: query,
                icon: _icon,
                isWatched: _isWatched,
                onChanged: _set,
              )
            else ...[
              if (found.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                      child: Text(_apps.isEmpty
                          ? l10n.noServicesDetected
                          : l10n.noMatchingApps)),
                ),
              ..._group(
                  l10n.pickerRunning, found.where((a) => a.isRunning).toList()),
              ..._group(
                  l10n.pickerOthers, found.where((a) => !a.isRunning).toList()),
            ],
            SliverToBoxAdapter(
                child: SizedBox(
                    height: MediaQuery.paddingOf(context).bottom + 24)),
          ],
        ));

    return WashPage(
      maxWidth: 1200,
      child: ScaffoldMessenger(
        key: _messenger,
        child: Scaffold(
          appBar: AppBar(
            title: Text(l10n.pickerApps),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: l10n.refreshServices,
                onPressed: _loading ? null : () => _load(),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: l10n.searchAppPackageOrService,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .deleteButtonTooltip,
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(_search.clear),
                          ),
                    isDense: true,
                    // The older styles only draw a line under it.
                    filled: !surfaces.style.isOld,
                    border: surfaces.style.isOld
                        ? null
                        : OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(surfaces.button),
                            borderSide: BorderSide.none),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
          ),
          body: _loading
              ? const Center(child: ExpressiveLoader(size: 48))
              : _error != null
                  ? _failed(l10n)
                  : Stack(
                      key: _stack,
                      fit: StackFit.expand,
                      children: [
                        if (wide && !_asList)
                          Panes(
                            left: Center(
                              child: SingleChildScrollView(
                                child: _intro(math
                                    .min(Panes.leftWidth(context) - 40,
                                        size.height - 250)
                                    .clamp(150.0, 340.0)),
                              ),
                            ),
                            right: apps(intro: false),
                          )
                        else
                          apps(intro: !wide),
                        for (final MapEntry(:key, :value) in _flying.entries)
                          _flight(key, value),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _failed(AppLocalizations l10n) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.error_outline,
              size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(l10n.loadingServicesFailed(_error!),
              textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => _load(), child: Text(l10n.retry)),
        ]),
      );
}
