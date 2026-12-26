import 'package:flutter/material.dart';
import '../l10n/l10n.dart';
import '../widgets/wash_page.dart';

class AppSettingsResult {
  final int? customIntervalMinutes;
  final bool appRestartEnabled;

  const AppSettingsResult({
    required this.customIntervalMinutes,
    required this.appRestartEnabled,
  });
}

class AppSettingsScreen extends StatefulWidget {
  final String appName;
  final bool globalIntervalEnabled;
  final int globalIntervalMinutes;
  final int? customIntervalMinutes;
  final bool appRestartEnabled;

  const AppSettingsScreen({
    super.key,
    required this.appName,
    required this.globalIntervalEnabled,
    required this.globalIntervalMinutes,
    required this.customIntervalMinutes,
    required this.appRestartEnabled,
  });

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  int? _customIntervalMinutes;
  late bool _appRestartEnabled;

  List<({String label, int minutes})> get _presets => [
        (label: context.l10n.duration5Minutes, minutes: 5),
        (label: context.l10n.duration10Minutes, minutes: 10),
        (label: context.l10n.duration15Minutes, minutes: 15),
        (label: context.l10n.duration30Minutes, minutes: 30),
        (label: context.l10n.duration1Hour, minutes: 60),
        (label: context.l10n.duration2Hours, minutes: 120),
        (label: context.l10n.duration4Hours, minutes: 240),
      ];

  @override
  void initState() {
    super.initState();
    _customIntervalMinutes = widget.customIntervalMinutes;
    _appRestartEnabled = widget.appRestartEnabled;
  }

  int get _effectiveMinutes =>
      _customIntervalMinutes ?? widget.globalIntervalMinutes;

  AppSettingsResult _buildResult() => AppSettingsResult(
        customIntervalMinutes: _customIntervalMinutes,
        appRestartEnabled: _appRestartEnabled,
      );

  bool get _hasChanges =>
      _customIntervalMinutes != widget.customIntervalMinutes ||
      _appRestartEnabled != widget.appRestartEnabled;

  Future<bool> _handleBackNavigation() async {
    if (_hasChanges) {
      Navigator.pop(context, _buildResult());
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return WillPopScope(
      onWillPop: _handleBackNavigation,
      child: WashPage(
        child: Scaffold(
          appBar: AppBar(
            title:
                Text(context.l10n.appSettingsFor((widget.appName).toString())),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, _buildResult()),
                child: Text(context.l10n.done),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline,
                        color: theme.colorScheme.onSurfaceVariant, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.autoSaveInfo,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(context.l10n.restartBehavior,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.restartAppIfAServiceCannotBeStarted),
                subtitle: Text(
                  context.l10n.appRestartFallbackInfo,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                value: _appRestartEnabled,
                onChanged: (v) => setState(() => _appRestartEnabled = v),
              ),
              const SizedBox(height: 24),
              Text(context.l10n.checkInterval,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                context.l10n.appCheckIntervalInfo,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              if (!widget.globalIntervalEnabled)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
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
                          context.l10n.intervalCheckingDisabledInfo,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              RadioListTile<int>(
                title: Text(context.l10n.defaultIntervalValue(
                    (widget.globalIntervalMinutes).toString())),
                subtitle: Text(
                  widget.globalIntervalEnabled
                      ? context.l10n.useDefaultInterval
                      : context.l10n.disabledGlobally,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                value: 0,
                groupValue: _customIntervalMinutes ?? 0,
                onChanged: widget.globalIntervalEnabled
                    ? (_) => setState(() => _customIntervalMinutes = null)
                    : null,
              ),
              ..._presets.map((p) => RadioListTile<int>(
                    title: Text(p.label),
                    subtitle: p.minutes < 15
                        ? Text(
                            context.l10n.aggressiveScheduling,
                            style: theme.textTheme.bodySmall,
                          )
                        : null,
                    value: p.minutes,
                    groupValue: _customIntervalMinutes ?? 0,
                    onChanged: widget.globalIntervalEnabled
                        ? (v) => setState(() => _customIntervalMinutes = v!)
                        : null,
                  )),
              if (_effectiveMinutes < 15 && widget.globalIntervalEnabled)
                Container(
                  margin: const EdgeInsets.only(top: 8),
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
            ],
          ),
        ),
      ),
    );
  }
}
