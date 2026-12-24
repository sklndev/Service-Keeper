import 'package:flutter/material.dart';
import '../l10n/l10n.dart';
import '../models/audit_event.dart';
import '../models/monitored_service.dart';
import '../services/database_service.dart';

/// Counts midnights, not periods of 24 hours. UTC keeps clock changes out of it.
@visibleForTesting
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

enum AuditCategory { service, accessibility, notification }

enum AuditFilter { all, restarts, settings, notifications, lifecycle }

class ServiceAuditScreen extends StatefulWidget {
  final String _packageName;
  final String? _serviceClass;
  final String _appLabel;
  final AuditCategory _category;

  ServiceAuditScreen({super.key, required MonitoredService service})
      : _packageName = service.packageName,
        _serviceClass = service.serviceClass,
        _appLabel = service.displayLabel,
        _category = AuditCategory.service;

  const ServiceAuditScreen.forApp({
    super.key,
    required String packageName,
    required String appName,
  })  : _packageName = packageName,
        _serviceClass = null,
        _appLabel = appName,
        _category = AuditCategory.service;

  const ServiceAuditScreen.forAccessibility({
    super.key,
    required String packageName,
    required String serviceClass,
    required String appName,
  })  : _packageName = packageName,
        _serviceClass = serviceClass,
        _appLabel = appName,
        _category = AuditCategory.accessibility;

  const ServiceAuditScreen.forNotification({
    super.key,
    required String packageName,
    required String serviceClass,
    required String appName,
  })  : _packageName = packageName,
        _serviceClass = serviceClass,
        _appLabel = appName,
        _category = AuditCategory.notification;

  @override
  State<ServiceAuditScreen> createState() => _ServiceAuditScreenState();
}

class _ServiceAuditScreenState extends State<ServiceAuditScreen> {
  final _db = DatabaseService();
  List<AuditEvent> _events = [];
  bool _loading = true;
  AuditFilter _filter = AuditFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _db.importPendingEvents();
    final events = await _db.getEvents(
      packageName: widget._packageName,
      serviceClass: widget._serviceClass,
    );
    setState(() {
      _events = events;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _events.where(_matchesFilter).toList();
    return Scaffold(
      appBar: AppBar(
          title: Text(switch (widget._category) {
        AuditCategory.service => context.l10n.historyFor(widget._appLabel),
        AuditCategory.accessibility =>
          context.l10n.accessibilityHistory(widget._appLabel),
        AuditCategory.notification =>
          context.l10n.notificationHistory(widget._appLabel),
      })),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _events.isEmpty
              ? Center(child: Text(context.l10n.noEventsRecordedYet))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _filterChip(AuditFilter.all, context.l10n.all),
                            _filterChip(
                                AuditFilter.restarts, context.l10n.restarts),
                            _filterChip(
                                AuditFilter.settings, context.l10n.settings),
                            _filterChip(AuditFilter.notifications,
                                context.l10n.notifications),
                            _filterChip(
                                AuditFilter.lifecycle, context.l10n.lifecycle),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(context.l10n.noEventsMatchThisFilter))
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (ctx, i) =>
                                  _buildEventTile(filtered[i]),
                            ),
                    ),
                  ],
                ),
    );
  }

  Widget _filterChip(AuditFilter value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  bool _matchesFilter(AuditEvent e) {
    if (_filter == AuditFilter.all) return true;
    return switch (_filter) {
      AuditFilter.all => true,
      AuditFilter.restarts => e.eventType == AuditEventType.detectedStopped ||
          e.eventType == AuditEventType.restartAttempted ||
          e.eventType == AuditEventType.restartSuccess ||
          e.eventType == AuditEventType.restartFailed,
      AuditFilter.settings => e.eventType == AuditEventType.intervalChanged ||
          e.eventType == AuditEventType.configChanged,
      AuditFilter.notifications =>
        e.eventType == AuditEventType.notificationsEnabled ||
            e.eventType == AuditEventType.notificationsDisabled,
      AuditFilter.lifecycle => e.eventType == AuditEventType.added ||
          e.eventType == AuditEventType.removed ||
          e.eventType == AuditEventType.enabled ||
          e.eventType == AuditEventType.disabled,
    };
  }

  String _serviceEventLabel(AuditEventType type) => switch (type) {
        AuditEventType.detectedStopped => context.l10n.detectedStopped,
        AuditEventType.restartAttempted => context.l10n.restartAttempted,
        AuditEventType.restartSuccess => context.l10n.restartedSuccessfully,
        AuditEventType.restartFailed => context.l10n.restartFailed,
        AuditEventType.added => context.l10n.addedToMonitoring,
        AuditEventType.removed => context.l10n.removedFromMonitoring,
        AuditEventType.enabled => context.l10n.monitoringEnabled,
        AuditEventType.disabled => context.l10n.monitoringDisabled,
        AuditEventType.notificationsEnabled =>
          context.l10n.notificationsEnabled,
        AuditEventType.notificationsDisabled =>
          context.l10n.notificationsDisabled,
        AuditEventType.intervalChanged => context.l10n.checkIntervalChanged,
        AuditEventType.configChanged => context.l10n.configChanged,
      };

  String _eventLabel(AuditEventType t) {
    if (widget._category == AuditCategory.service) return _serviceEventLabel(t);
    return switch (t) {
      AuditEventType.detectedStopped => context.l10n.accessRevoked,
      AuditEventType.restartAttempted => context.l10n.reEnableAttempted,
      AuditEventType.restartSuccess => context.l10n.accessReEnabled,
      AuditEventType.restartFailed => context.l10n.reEnableFailed,
      _ => _serviceEventLabel(t),
    };
  }

  Widget _buildEventTile(AuditEvent e) {
    final (icon, color) = _iconAndColor(e.eventType);
    final usedBroadcastFallback =
        e.eventType == AuditEventType.restartSuccess &&
            (e.notes ?? '').toLowerCase().contains('broadcast fallback');
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(icon, size: 16, color: color),
      ),
      title: Text(_eventLabel(e.eventType),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(_formatTs(e.timestamp), style: const TextStyle(fontSize: 11)),
            if (usedBroadcastFallback) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  context.l10n.fallback,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal.shade700,
                  ),
                ),
              ),
            ],
            if (e.trigger != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: e.trigger == AuditTrigger.automatic
                      ? Colors.blue.shade50
                      : Colors.purple.shade50,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  e.trigger == AuditTrigger.automatic
                      ? context.l10n.auto
                      : context.l10n.manual,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: e.trigger == AuditTrigger.automatic
                        ? Colors.blue.shade700
                        : Colors.purple.shade700,
                  ),
                ),
              ),
            ],
          ]),
          if (widget._serviceClass == null)
            Text(e.displayLabel,
                style: const TextStyle(fontSize: 10, color: Colors.grey)),
          if (e.notes != null &&
              e.notes!.isNotEmpty &&
              (e.eventType == AuditEventType.restartFailed ||
                  e.eventType == AuditEventType.restartSuccess ||
                  e.eventType == AuditEventType.restartAttempted ||
                  e.eventType == AuditEventType.intervalChanged ||
                  e.eventType == AuditEventType.configChanged ||
                  e.eventType == AuditEventType.notificationsEnabled ||
                  e.eventType == AuditEventType.notificationsDisabled))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                e.notes!,
                style: TextStyle(
                  fontSize: 10,
                  color: e.eventType == AuditEventType.restartFailed
                      ? Colors.red.shade700
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
      trailing: null,
    );
  }

  (IconData, Color) _iconAndColor(AuditEventType t) => switch (t) {
        AuditEventType.detectedStopped => (
            Icons.stop_circle_outlined,
            Colors.orange
          ),
        AuditEventType.restartAttempted => (Icons.refresh, Colors.blue),
        AuditEventType.restartSuccess => (
            Icons.check_circle_outline,
            Colors.green
          ),
        AuditEventType.restartFailed => (Icons.error_outline, Colors.red),
        AuditEventType.added => (Icons.add_circle_outline, Colors.teal),
        AuditEventType.removed => (Icons.remove_circle_outline, Colors.red),
        AuditEventType.enabled => (Icons.toggle_on_outlined, Colors.green),
        AuditEventType.disabled => (Icons.toggle_off_outlined, Colors.grey),
        AuditEventType.notificationsEnabled => (
            Icons.notifications_active_outlined,
            Colors.green
          ),
        AuditEventType.notificationsDisabled => (
            Icons.notifications_off_outlined,
            Colors.grey
          ),
        AuditEventType.intervalChanged => (
            Icons.schedule_outlined,
            Colors.blue
          ),
        AuditEventType.configChanged => (Icons.tune_outlined, Colors.purple),
      };

  String _formatTs(DateTime dt) {
    final days = calendarDaysBetween(dt, DateTime.now());
    final time =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    if (days == 0) return context.l10n.today((time).toString());
    if (days == 1) return context.l10n.yesterday((time).toString());
    return '${dt.day}/${dt.month}/${dt.year} $time';
  }
}
