import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/database_service.dart';
import '../services/diagnostics_service.dart';
import '../services/shizuku_service.dart';
import 'keeper_dialog.dart';

/// Gathers a report behind a loading dialog, then opens it as a GitHub issue.
Future<void> reportIssue(
  BuildContext context, {
  required String loading,
  required String title,
  required Future<String> Function(DiagnosticsService diag) body,
}) async {
  var loadingOpen = true;
  showKeeperDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: Row(children: [
        const CircularProgressIndicator(),
        const SizedBox(width: 16),
        Text(loading),
      ]),
    ),
  );
  try {
    final report =
        await body(DiagnosticsService(ShizukuService(), DatabaseService()));
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    loadingOpen = false;
    await DiagnosticsService.openGitHubIssue(context,
        title: title, body: report);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.l10n.failedToGenerateDiagnostics('$e'))));
    }
  } finally {
    if (context.mounted && loadingOpen) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }
}
