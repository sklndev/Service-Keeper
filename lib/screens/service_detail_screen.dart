import 'package:flutter/material.dart';
import '../l10n/l10n.dart';
import '../models/monitored_service.dart';
import '../widgets/wash_page.dart';

class ServiceDetailScreen extends StatefulWidget {
  final MonitoredService service;
  final bool globalIntervalEnabled;
  final int globalIntervalMinutes;

  const ServiceDetailScreen({
    super.key,
    required this.service,
    this.globalIntervalEnabled = true,
    this.globalIntervalMinutes = 15,
  });

  @override
  State<ServiceDetailScreen> createState() => _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends State<ServiceDetailScreen> {
  int? _customIntervalMinutes;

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
    _customIntervalMinutes = widget.service.customIntervalMinutes;
  }

  int get _effectiveMinutes =>
      _customIntervalMinutes ?? widget.globalIntervalMinutes;

  MonitoredService _buildUpdatedService() {
    final effectiveMinutes =
        _customIntervalMinutes ?? widget.globalIntervalMinutes;
    return widget.service.copyWith(
      customIntervalMinutes: _customIntervalMinutes,
      intervalMinutes: effectiveMinutes,
    );
  }

  bool get _hasChanges =>
      _customIntervalMinutes != widget.service.customIntervalMinutes;

  Future<bool> _handleBackNavigation() async {
    if (_hasChanges) {
      Navigator.pop(context, _buildUpdatedService());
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
            title: Text(context.l10n.configureService),
            actions: [
              TextButton(
                onPressed: _save,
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
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.l10n.serviceInfo,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      _infoRow(context.l10n.label, widget.service.displayLabel),
                      _infoRow(
                          context.l10n.package, widget.service.packageName),
                      _infoRow(context.l10n.serviceClass,
                          widget.service.serviceClass),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(context.l10n.checkInterval,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                context.l10n.checkIntervalInfo,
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
              // Global value option
              RadioListTile<int>(
                title: Text(context.l10n.defaultIntervalValue(
                    (widget.globalIntervalMinutes).toString())),
                subtitle: Text(
                    widget.globalIntervalEnabled
                        ? context.l10n.useDefaultInterval
                        : context.l10n.disabledGlobally,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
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

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 100,
              child: Text(label,
                  style: const TextStyle(
                      fontWeight: FontWeight.w500, fontSize: 13)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(fontSize: 13, color: Colors.grey)),
            ),
          ],
        ),
      );

  void _save() {
    Navigator.pop(context, _buildUpdatedService());
  }
}
