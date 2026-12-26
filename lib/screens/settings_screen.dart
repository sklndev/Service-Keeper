import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/l10n.dart';
import '../app_settings_notifier.dart';
import '../services/database_service.dart';
import '../services/storage_service.dart';
import '../services/system_service.dart';
import '../look.dart';
import '../widgets/backup_section.dart';
import '../widgets/card_run.dart';
import '../widgets/expressive_nav_bar.dart';
import '../widgets/language_toggle.dart';
import '../widgets/look_section.dart';
import '../widgets/setting_choice.dart';
import '../widgets/setting_row.dart';
import '../widgets/setting_switch.dart';
import '../widgets/settings_section.dart';
import '../widgets/update_section.dart';
import '../widgets/wash_page.dart';
import '../widgets/surfaces.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  final _storage = StorageService();
  final _system = SystemService();

  bool _globalIntervalEnabled = true;
  int _defaultInterval = 15;
  String _relaunchIdleMode = 'inactivity';
  int _relaunchInactivitySeconds = 60;
  bool _relaunchWaitForMedia = false;
  int _historyDays = 0;
  bool _notifications = true;
  bool _askAccess = true;

  List<({String label, int minutes})> get _intervalPresets => [
        (label: context.l10n.duration5Minutes, minutes: 5),
        (label: context.l10n.duration10Minutes, minutes: 10),
        (label: context.l10n.duration15Minutes, minutes: 15),
        (label: context.l10n.duration30Minutes, minutes: 30),
        (label: context.l10n.duration1Hour, minutes: 60),
        (label: context.l10n.duration2Hours, minutes: 120),
        (label: context.l10n.duration4Hours, minutes: 240),
      ];

  List<({String label, int seconds})> get _inactivitySecondsPresets => [
        (label: context.l10n.duration15Seconds, seconds: 15),
        (label: context.l10n.duration30Seconds, seconds: 30),
        (label: context.l10n.duration1Minute, seconds: 60),
        (label: context.l10n.duration2Minutes, seconds: 120),
        (label: context.l10n.duration5Minutes, seconds: 300),
      ];

  /// Whether the costly mix was already on, so it is said once as it turns on.
  bool _heavy = lookNotifier.value.heavy;

  void _warnIfHeavy() {
    final look = lookNotifier.value;
    final heavy =
        look.heavyOn(dark: Theme.of(context).brightness == Brightness.dark);
    if (heavy && !_heavy) _say(context.l10n.lookHeavy);
    _heavy = heavy;
  }

  @override
  void initState() {
    super.initState();
    lookNotifier.addListener(_warnIfHeavy);
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final relaunchIdleMode = await _storage.getRelaunchIdleMode();
    final relaunchInactivitySeconds =
        await _storage.getRelaunchInactivitySeconds();
    final relaunchWaitForMedia = await _storage.getRelaunchWaitForMedia();
    final intervalEnabled = await _storage.getGlobalIntervalEnabled();
    final interval = await _storage.getDefaultCheckInterval();
    final notifications = await _system.isNotificationPermissionGranted();
    if (!mounted) return;
    setState(() {
      _notifications = notifications;
      _askAccess = prefs.getBool('ask_new_access') ?? true;
      _historyDays = prefs.getInt(DatabaseService.historyDaysKey) ?? 0;
      _globalIntervalEnabled = intervalEnabled;
      _defaultInterval = interval;
      _relaunchIdleMode = relaunchIdleMode;
      _relaunchInactivitySeconds = relaunchInactivitySeconds;
      _relaunchWaitForMedia = relaunchWaitForMedia;
    });
  }

  Future<void> _setGlobalIntervalEnabled(bool value) async {
    await _storage.setGlobalIntervalEnabled(value);
    setState(() => _globalIntervalEnabled = value);
  }

  Future<void> _resetBanners() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in const [
      'app_restart_tip_dismissed',
      'monitoring_explainer_dismissed',
      'toggle_explainer_dismissed',
      'a11y_perm_info_dismissed',
      'a11y_revoke_banner_dismissed',
      'notif_perm_info_dismissed',
      'notif_revoke_banner_dismissed',
    ]) {
      await prefs.remove(key);
    }
    if (mounted) _say(context.l10n.resetBannersDone);
  }

  Future<void> _setDefaultInterval(int minutes) async {
    await _storage.setDefaultCheckInterval(minutes);
    setState(() => _defaultInterval = minutes);
  }

  Future<void> _setRelaunchIdleMode(String mode) async {
    await _storage.setRelaunchIdleMode(mode);
    setState(() => _relaunchIdleMode = mode);
  }

  Future<void> _setRelaunchInactivitySeconds(int seconds) async {
    await _storage.setRelaunchInactivitySeconds(seconds);
    setState(() => _relaunchInactivitySeconds = seconds);
  }

  Future<void> _setRelaunchWaitForMedia(bool wait) async {
    await _storage.setRelaunchWaitForMedia(wait);
    setState(() => _relaunchWaitForMedia = wait);
  }

  Future<void> _setHistoryDays(int days) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(DatabaseService.historyDaysKey, days);
    setState(() => _historyDays = days);
    await DatabaseService().dropOldEvents(days);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Notifications are Android's to switch, so this only shows the way.
  Future<void> _setNotifications(bool on) async {
    if (on && await _system.requestNotificationPermission()) {
      setState(() => _notifications = true);
    } else {
      await _system.openNotificationSettings();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  @override
  void dispose() {
    lookNotifier.removeListener(_warnIfHeavy);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final _open = <String>{'monitor'};
  bool _picking = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget section(String key, IconData icon, String title,
            {List<Widget> children = const [], Widget? child}) =>
        SettingsSection(
          icon: icon,
          title: title,
          open: _open.contains(key),
          onToggle: () => setState(() {
            if (!_open.remove(key)) _open.add(key);
          }),
          children: children,
          child: child,
        );

    return ListenableBuilder(
      listenable: Listenable.merge([
        lookNotifier,
        materialYouNotifier,
        appLanguageNotifier,
        colorfulCardsNotifier
      ]),
      builder: (context, _) {
        final look = lookNotifier.value;
        const keys = [
          'monitor',
          'relaunch',
          'look',
          'cards',
          'effects',
          'nav',
          'feel',
          'backup',
          'updates',
          'more'
        ];
        final rows = lookRows(context, look,
            picking: _picking,
            onPick: () => setState(() => _picking = !_picking));
        Widget group(String title) => Padding(
              padding: const EdgeInsets.fromLTRB(28, 18, 28, 2),
              child: Semantics(
                header: true,
                child: Text(title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
            );
        final all = _open.length == keys.length;
        return WashPage(
          child: Scaffold(
            appBar: AppBar(
              title: Text(l10n.settings),
              actions: [
                IconButton.filledTonal(
                  style: Surfaces.of(context)
                      .iconButton(Theme.of(context).colorScheme),
                  tooltip: all ? l10n.collapseAll : l10n.expandAll,
                  onPressed: () => setState(() {
                    _open.clear();
                    if (!all) _open.addAll(keys);
                  }),
                  icon: Icon(all ? Icons.unfold_less : Icons.unfold_more),
                ),
                const SizedBox(width: 12),
              ],
            ),
            body: ListView(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: CardRun(children: [
                    SettingChoice<AppLanguage>(
                      icon: Icons.translate,
                      title: l10n.language,
                      value: appLanguageNotifier.value,
                      options: [
                        (AppLanguage.system, l10n.followSystem, null),
                        (AppLanguage.english, 'English', null),
                        (AppLanguage.simplifiedChinese, '简体中文', null),
                      ],
                      onChanged: (v) => changeAppLanguage(context, v),
                    ),
                  ]),
                ),
                group(l10n.settingsWatching),
                section('monitor', Icons.visibility_outlined,
                    l10n.sectionMonitoring,
                    children: [
                      SettingSwitch(
                        icon: Icons.notifications_outlined,
                        title: l10n.notifications,
                        note: l10n.notificationsNote,
                        value: _notifications,
                        onChanged: _setNotifications,
                      ),
                      SettingSwitch(
                        icon: Icons.person_add_alt_outlined,
                        title: l10n.askAccess,
                        note: l10n.askAccessNote,
                        value: _askAccess,
                        onChanged: (v) async {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool('ask_new_access', v);
                          if (mounted) setState(() => _askAccess = v);
                        },
                      ),
                      SettingSwitch(
                        icon: Icons.update,
                        title: l10n.enableIntervalChecking,
                        tip: l10n.intervalCheckingInfo,
                        note: _globalIntervalEnabled
                            ? l10n.scheduledChecksEnabledInfo
                            : l10n.scheduledChecksDisabledInfo,
                        value: _globalIntervalEnabled,
                        onChanged: _setGlobalIntervalEnabled,
                      ),
                      SettingChoice<int>(
                        icon: Icons.timer_outlined,
                        title: l10n.defaultCheckInterval,
                        tip: l10n.defaultIntervalInfo,
                        note: _defaultInterval < 15
                            ? l10n.shortIntervalBatteryWarning
                            : null,
                        value: _defaultInterval,
                        enabled: _globalIntervalEnabled,
                        onBlocked: () => _say(l10n.defaultIntervalDisabledInfo),
                        options: [
                          for (final p in _intervalPresets)
                            (p.minutes, p.label, null),
                          // Set in an older version, or by a backup.
                          if (!_intervalPresets
                              .any((p) => p.minutes == _defaultInterval))
                            (
                              _defaultInterval,
                              l10n.durationMinutes('$_defaultInterval'),
                              null
                            ),
                        ],
                        onChanged: _setDefaultInterval,
                      ),
                    ]),
                section('relaunch', Icons.restart_alt, l10n.appRelaunch,
                    children: [
                      SettingChoice<String>(
                        icon: Icons.open_in_browser,
                        title: l10n.relaunchWhen,
                        tip: l10n.appRelaunchInfo,
                        note: switch (_relaunchIdleMode) {
                          'always' => l10n.relaunchAlwaysInfo,
                          'no_foreground_app' => l10n.relaunchHomeInfo,
                          'locked' => l10n.relaunchLockedInfo,
                          _ => l10n.relaunchIdleInfo,
                        },
                        value: _relaunchIdleMode,
                        options: [
                          ('always', l10n.always, null),
                          ('no_foreground_app', l10n.noAppOpen, null),
                          (
                            'inactivity',
                            l10n.noActivityForAWhile,
                            l10n.relaunchIdleShort
                          ),
                          ('locked', l10n.whenLocked, null),
                        ],
                        onChanged: _setRelaunchIdleMode,
                      ),
                      if (_relaunchIdleMode == 'inactivity')
                        SettingChoice<int>(
                          icon: Icons.hourglass_empty,
                          title: l10n.relaunchIdleFor,
                          value: _relaunchInactivitySeconds,
                          options: [
                            for (final p in _inactivitySecondsPresets)
                              (p.seconds, p.label, null),
                          ],
                          onChanged: _setRelaunchInactivitySeconds,
                        ),
                      SettingSwitch(
                        icon: Icons.music_note_outlined,
                        title: l10n.relaunchWaitForMedia,
                        tip: l10n.relaunchWaitForMediaInfo,
                        value: _relaunchWaitForMedia,
                        onChanged: _setRelaunchWaitForMedia,
                      ),
                    ]),
                group(l10n.settingsLook),
                section('look', Icons.palette_outlined, l10n.sectionStyle,
                    children: rows.style),
                section('cards', Icons.dashboard_outlined, l10n.sectionCards,
                    children: rows.cards),
                section(
                    'effects', Icons.auto_awesome_outlined, l10n.sectionEffects,
                    children: rows.effects),
                section('nav', Icons.space_bar, l10n.navBar, children: [
                  for (final (style, title, text) in [
                    (
                      NavStyle.expressive,
                      l10n.navExpressive,
                      l10n.navExpressiveNote
                    ),
                    (NavStyle.liquid, l10n.navLiquid, l10n.navLiquidNote),
                    (NavStyle.frosted, l10n.navFrosted, l10n.navFrostedNote),
                    (NavStyle.material, l10n.navMaterial, l10n.navMaterialNote),
                    (NavStyle.oreo, 'Android 8 Oreo', l10n.navOreoNote),
                    (NavStyle.kitkat, 'Android 4.4 KitKat', l10n.navKitkatNote),
                  ])
                    _NavChoice(
                      style: style,
                      title: title,
                      note: text,
                      selected: look.nav == style,
                      onTap: () => saveLook(look.copyWith(nav: style)),
                    ),
                ]),
                section('feel', Icons.touch_app_outlined, l10n.interaction,
                    children: [
                      _swipe(l10n.swipeRight, Icons.swipe_right_outlined,
                          look.swipeRight, (c) => look.copyWith(swipeRight: c)),
                      _swipe(l10n.swipeLeft, Icons.swipe_left_outlined,
                          look.swipeLeft, (c) => look.copyWith(swipeLeft: c)),
                      SettingSwitch(
                        icon: Icons.vibration,
                        title: l10n.haptics,
                        note: l10n.hapticsNote,
                        value: look.haptics,
                        onChanged: (v) => saveLook(look.copyWith(haptics: v)),
                      ),
                    ]),
                group(l10n.settingsApp),
                section(
                    'backup', Icons.settings_backup_restore, l10n.backupSection,
                    child: BackupSection(onRestored: _load)),
                section('updates', Icons.system_update, l10n.updates,
                    child: const UpdateSection()),
                section('more', Icons.tune, l10n.sectionGeneral, children: [
                  SettingRow(
                    icon: Icons.widgets_outlined,
                    title: l10n.widgetAdd,
                    note: l10n.widgetAddNote,
                    onTap: () async {
                      if (!await _system.pinWidget() && mounted) {
                        _say(l10n.widgetByHand);
                      }
                    },
                  ),
                  SettingChoice<int>(
                    icon: Icons.history,
                    title: l10n.historyKeep,
                    note: l10n.historyKeepNote,
                    value: _historyDays,
                    options: [
                      for (final days in const [7, 30, 90, 365])
                        (days, l10n.historyDays(days), null),
                      (0, l10n.historyForever, null),
                    ],
                    onChanged: _setHistoryDays,
                  ),
                  SettingRow(
                    icon: Icons.info_outline,
                    title: l10n.resetDismissedBanners,
                    note: l10n.resetDismissedBannersInfo,
                    onTap: _resetBanners,
                  ),
                  SettingRow(
                    icon: Icons.format_paint_outlined,
                    title: l10n.resetLook,
                    note: l10n.resetLookNote,
                    onTap: () async {
                      await resetLook();
                      if (mounted) _say(l10n.resetLookDone);
                    },
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _swipe(String title, IconData icon, SwipeChoice value,
      Look Function(SwipeChoice) change) {
    final l10n = context.l10n;
    return SettingChoice<SwipeChoice>(
      icon: icon,
      title: title,
      value: value,
      options: [
        (SwipeChoice.restart, l10n.restartAll, null),
        (SwipeChoice.history, l10n.history, null),
        (SwipeChoice.settings, l10n.appSettings, null),
        (SwipeChoice.off, l10n.swipeOff, null),
        (SwipeChoice.remove, l10n.removeApp, null),
        (SwipeChoice.none, l10n.swipeNone, null),
      ],
      onChanged: (c) => saveLook(change(c)),
    );
  }
}

/// A navigation bar style, shown as the bar itself.
class _NavChoice extends StatelessWidget {
  const _NavChoice({
    required this.style,
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
  });

  final NavStyle style;
  final String title, note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.bodyLarge),
                    Text(note,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Something for the glass to bend.
              ExcludeSemantics(
                child: IgnorePointer(
                  child: Container(
                    width: 132,
                    height: 60,
                    alignment: Alignment.center,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        colors: [
                          cs.primaryContainer,
                          cs.tertiaryContainer,
                          cs.secondaryContainer,
                        ],
                      ),
                    ),
                    child: FittedBox(
                      child: SizedBox(
                        width: 330,
                        child: MediaQuery.removePadding(
                          context: context,
                          removeBottom: true,
                          child: ExpressiveNavBar(
                            style: style,
                            selectedIndex: 0,
                            onDestinationSelected: (_) {},
                            destinations: [
                              ExpressiveNavDestination(
                                  icon: Icons.apps,
                                  label: context.l10n.services),
                              ExpressiveNavDestination(
                                  icon: Icons.accessibility_outlined,
                                  label: context.l10n.accessibility),
                              ExpressiveNavDestination(
                                  icon: Icons.notifications_outlined,
                                  label: context.l10n.notifications),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
