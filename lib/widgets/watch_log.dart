import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/audit_event.dart';
import '../models/watch_summary.dart';

/// The dial's day in words, newest first, for the room under it on a large
/// screen. A finger on a row points the dial's hand at it.
class WatchLog extends StatelessWidget {
  const WatchLog({
    super.key,
    required this.slots,
    required this.now,
    required this.appName,
    required this.scrub,
    required this.onScrub,
    required this.onOpen,
  });

  /// From [clockSlots].
  final List<List<AuditEvent>> slots;
  final DateTime now;
  final String Function(String packageName) appName;
  final int? scrub;
  final ValueChanged<int?> onScrub;
  final void Function(String packageName) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rows = [
      for (var back = 0; back < clockSlotCount; back++)
        for (final MapEntry(:key, :value)
            in _byApp(slots[(clockSlot(now) - back) % clockSlotCount]).entries)
          ((clockSlot(now) - back) % clockSlotCount, key, value),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final (slot, app, events) = rows[i];
        final failed =
            events.any((e) => e.eventType == AuditEventType.restartFailed);
        final at = events.last.timestamp;
        final ink = failed ? cs.error : cs.onSurface;
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTapDown: (_) => onScrub(slot),
            onTapCancel: () => onScrub(null),
            onTap: () {
              onScrub(null);
              onOpen(app);
            },
            child: Ink(
              decoration: BoxDecoration(
                color:
                    slot == scrub ? cs.primary.withValues(alpha: 0.12) : null,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Text(
                    clockTime(at),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      appName(app),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                    ),
                  ),
                  if (failed || events.length > 1)
                    Text(
                      failed ? context.l10n.restartFailed : '×${events.length}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: failed ? cs.error : cs.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Map<String, List<AuditEvent>> _byApp(List<AuditEvent> events) {
    final apps = <String, List<AuditEvent>>{};
    for (final e in events) {
      (apps[e.packageName] ??= []).add(e);
    }
    return apps;
  }
}
