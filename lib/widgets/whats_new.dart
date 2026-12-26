import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import 'action_sheet.dart';

/// Raise it, and rewrite the list below, in a release with something to tell.
const _edition = '1';
const _seenKey = 'whats_new_seen';

/// Whether this update has something not yet shown. New installs call
/// [markWhatsNewSeen] first, as everything is new to them.
Future<bool> whatsNewDue() async =>
    (await SharedPreferences.getInstance()).getString(_seenKey) != _edition;

Future<void> markWhatsNewSeen() async =>
    (await SharedPreferences.getInstance()).setString(_seenKey, _edition);

/// What the last update brought. True if asked how it all works.
Future<bool> showWhatsNew(BuildContext context) async {
  final more = await showKeeperSheet<bool>(context, (context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.whatsNew, style: theme.textTheme.headlineSmall),
            ),
            const SizedBox(height: 8),
            for (final (icon, title, text) in [
              (Icons.watch_later_outlined, l10n.news1Title, l10n.news1Text),
              (Icons.timelapse, l10n.news2Title, l10n.news2Text),
              (Icons.calendar_view_week, l10n.news3Title, l10n.news3Text),
              (Icons.add, l10n.news4Title, l10n.news4Text),
              (Icons.widgets_outlined, l10n.news5Title, l10n.news5Text),
              (Icons.palette_outlined, l10n.news6Title, l10n.news6Text),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: cs.primary),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontSize: 15)),
                          Text(text,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.whatsNewOk),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.whatsNewMore),
            ),
          ],
        ),
      ),
    );
  });
  return more ?? false;
}
