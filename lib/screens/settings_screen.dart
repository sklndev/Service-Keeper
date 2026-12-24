import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/l10n.dart';
import '../app_settings_notifier.dart';
import '../services/storage_service.dart';
import '../widgets/language_toggle.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _storage = StorageService();

  bool _useAppColors = false;
  bool _globalIntervalEnabled = true;
  int _defaultInterval = 15;
  String _relaunchIdleMode = 'inactivity';
  int _relaunchInactivitySeconds = 60;
  bool _relaunchWaitForMedia = false;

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final relaunchIdleMode = await _storage.getRelaunchIdleMode();
    final relaunchInactivitySeconds =
        await _storage.getRelaunchInactivitySeconds();
    final relaunchWaitForMedia = await _storage.getRelaunchWaitForMedia();
    if (!mounted) return;
    setState(() {
      _useAppColors = prefs.getBool('use_app_colors') ?? false;
      _globalIntervalEnabled = prefs.getBool('global_interval_enabled') ?? true;
      _defaultInterval = prefs.getInt('default_check_interval') ?? 15;
      _relaunchIdleMode = relaunchIdleMode;
      _relaunchInactivitySeconds = relaunchInactivitySeconds;
      _relaunchWaitForMedia = relaunchWaitForMedia;
    });
  }

  String _languageLabel(AppLanguage language) => switch (language) {
        AppLanguage.system => context.l10n.followSystem,
        AppLanguage.english => 'English',
        AppLanguage.simplifiedChinese => '简体中文',
      };

  Future<void> _chooseLanguage() async {
    final selected = await showDialog<AppLanguage>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(context.l10n.language),
        children: [
          for (final language in AppLanguage.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, language),
              child: Row(
                children: [
                  Expanded(child: Text(_languageLabel(language))),
                  if (language == appLanguageNotifier.value)
                    const Icon(Icons.check),
                ],
              ),
            ),
        ],
      ),
    );

    if (selected == null || !mounted) return;
    await changeAppLanguage(context, selected);
  }

  Future<void> _setAppColors(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('use_app_colors', value);
    colorfulCardsNotifier.value = value;
    setState(() => _useAppColors = value);
  }

  Future<void> _setGlobalIntervalEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('global_interval_enabled', value);
    setState(() => _globalIntervalEnabled = value);
  }

  Future<void> _resetBanners() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.resetBanners),
        content: Text(
          context.l10n.resetBannersConfirmation,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.l10n.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.l10n.reset)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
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
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _setDefaultInterval(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('default_check_interval', minutes);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.settings)),
      body: ListView(
        children: [
          _sectionHeader(context, context.l10n.appearance),
          ValueListenableBuilder<AppLanguage>(
            valueListenable: appLanguageNotifier,
            builder: (context, language, _) => ListTile(
              title: Text(context.l10n.language),
              subtitle: Text(_languageLabel(language)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _chooseLanguage,
            ),
          ),
          SwitchListTile(
            title: Text(context.l10n.colorfulAppCards),
            subtitle: Text(
              context.l10n.colorfulCardsInfo,
            ),
            value: _useAppColors,
            onChanged: _setAppColors,
          ),
          // DynamicColorBuilder(
          //   builder: (lightDynamic, darkDynamic) {
          //     final nativeAvailable = lightDynamic != null && darkDynamic != null;
          //     return SwitchListTile(
          //       title: const Text('Material You theme'),
          //       subtitle: Text(
          //         nativeAvailable
          //             ? 'Uses colors from your wallpaper.'
          //             : 'Uses your wallpaper\'s primary color as the theme seed (Android 8.1+).',
          //       ),
          //       value: _useMaterialYou,
          //       onChanged: _setMaterialYou,
          //     );
          //   },
          // ),
          const Divider(height: 1),
          _sectionHeader(context, context.l10n.intervalChecking),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.info_outline,
                        color: theme.colorScheme.onSurfaceVariant, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.intervalCheckingInfo,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SwitchListTile(
            title: Text(context.l10n.enableIntervalChecking),
            subtitle: Text(
              _globalIntervalEnabled
                  ? context.l10n.scheduledChecksEnabledInfo
                  : context.l10n.scheduledChecksDisabledInfo,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            value: _globalIntervalEnabled,
            onChanged: _setGlobalIntervalEnabled,
          ),
          if (_globalIntervalEnabled) ...[
            if (_defaultInterval < 15)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.battery_alert,
                          color: theme.colorScheme.onErrorContainer, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.l10n.shortIntervalBatteryWarning,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Divider(height: 1),
            _sectionHeader(context, context.l10n.defaultCheckInterval),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                context.l10n.defaultIntervalInfo,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            ..._intervalPresets.map((p) => RadioListTile<int>(
                  title: Text(p.label),
                  subtitle: p.minutes < 15
                      ? Text(
                          context.l10n.aggressiveSchedulingBatteryWarning,
                          style: theme.textTheme.bodySmall,
                        )
                      : null,
                  value: p.minutes,
                  groupValue: _defaultInterval,
                  onChanged: (v) => _setDefaultInterval(v!),
                )),
            if (_defaultInterval < 15)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: theme.colorScheme.onTertiaryContainer,
                          size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.l10n.shortIntervalDozeWarning,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onTertiaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.schedule_outlined,
                        color: theme.colorScheme.onSurfaceVariant, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.defaultIntervalDisabledInfo,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Divider(height: 1),
          _sectionHeader(context, context.l10n.appRelaunch),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.info_outline,
                        color: theme.colorScheme.onSurfaceVariant, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.appRelaunchInfo,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
          RadioListTile<String>(
            title: Text(context.l10n.always),
            subtitle: Text(context.l10n.relaunchAlwaysInfo),
            value: 'always',
            groupValue: _relaunchIdleMode,
            onChanged: (v) => _setRelaunchIdleMode(v!),
          ),
          RadioListTile<String>(
            title: Text(context.l10n.noAppOpen),
            subtitle: Text(context.l10n.relaunchHomeInfo),
            value: 'no_foreground_app',
            groupValue: _relaunchIdleMode,
            onChanged: (v) => _setRelaunchIdleMode(v!),
          ),
          RadioListTile<String>(
            title: Text(context.l10n.noActivityForAWhile),
            subtitle: Text(context.l10n.relaunchIdleInfo),
            value: 'inactivity',
            groupValue: _relaunchIdleMode,
            onChanged: (v) => _setRelaunchIdleMode(v!),
          ),
          if (_relaunchIdleMode == 'inactivity')
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 16, 8),
              child: Wrap(
                spacing: 8,
                children: _inactivitySecondsPresets
                    .map((p) => ChoiceChip(
                          label: Text(p.label),
                          selected: _relaunchInactivitySeconds == p.seconds,
                          onSelected: (_) =>
                              _setRelaunchInactivitySeconds(p.seconds),
                        ))
                    .toList(),
              ),
            ),
          RadioListTile<String>(
            title: Text(context.l10n.whenLocked),
            subtitle: Text(context.l10n.relaunchLockedInfo),
            value: 'locked',
            groupValue: _relaunchIdleMode,
            onChanged: (v) => _setRelaunchIdleMode(v!),
          ),
          SwitchListTile(
            title: Text(context.l10n.relaunchWaitForMedia),
            subtitle: Text(context.l10n.relaunchWaitForMediaInfo),
            value: _relaunchWaitForMedia,
            onChanged: _setRelaunchWaitForMedia,
          ),
          const Divider(height: 1),
          _sectionHeader(context, context.l10n.banners),
          ListTile(
            leading: Icon(Icons.info_outline,
                color: theme.colorScheme.onSurfaceVariant),
            title: Text(context.l10n.resetDismissedBanners),
            subtitle: Text(
              context.l10n.resetDismissedBannersInfo,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _resetBanners,
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(
          title,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
        ),
      );
}
