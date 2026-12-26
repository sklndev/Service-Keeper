import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../services/update_service.dart';
import 'action_sheet.dart';
import 'expressive_loader.dart';

/// Checks for an update, or shows the one [found], and installs it.
Future<void> showUpdateSheet(BuildContext context, {UpdateInfo? found}) =>
    showKeeperSheet<void>(context, (_) => _UpdateSheet(found));

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet(this.found);

  final UpdateInfo? found;

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  late UpdateInfo? _info = widget.found;
  late bool _checking = widget.found == null;
  bool _failed = false, _canInstall = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final can = await UpdateService.canInstall();
      if (mounted) setState(() => _canInstall = can);
      if (!_checking) return;
      final info = await UpdateService.check();
      if (mounted) setState(() => _info = info);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _install(UpdateInfo info) async {
    if (!_canInstall) {
      await launchUrl(Uri.parse(UpdateService.releasesPage),
          mode: LaunchMode.externalApplication);
      return;
    }
    setState(() => _progress = 0);
    try {
      await UpdateService.downloadAndInstall(info, (p) {
        if (mounted) setState(() => _progress = p);
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.updateDownloadFailed)));
      }
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  /// The release notes' markdown, as far as they use it.
  Widget _notes(String text) {
    final theme = Theme.of(context);
    String plain(String s) => s
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'\*\*|`'), '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in text.split(RegExp(r'\r?\n')))
          if (line.trim().isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: line.startsWith('#') ? 14 : 6),
              child: line.startsWith('#')
                  ? Text(plain(line.replaceFirst(RegExp('^#+ *'), '')),
                      style: theme.textTheme.titleSmall)
                  : Text(plain(line.replaceFirst(RegExp(r'^\s*[-*] +'), '•  ')),
                      style: theme.textTheme.bodyMedium),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final info = _info;
    final progress = _progress;

    Widget message(IconData icon, Color color, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          ]),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_checking)
              const SizedBox(
                  height: 170, child: Center(child: ExpressiveLoader(size: 48)))
            else if (_failed)
              message(Icons.cloud_off_outlined, cs.error, l10n.updateFailed)
            else if (info == null)
              message(Icons.check_circle_outline, cs.primary, l10n.updateNone)
            else ...[
              Text(l10n.updateAvailable(info.version),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              if (progress != null) ...[
                LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4)),
                const SizedBox(height: 8),
                Text('${(progress * 100).round()}%',
                    textAlign: TextAlign.center),
              ] else ...[
                FilledButton(
                    onPressed: () => _install(info),
                    child: Text(_canInstall
                        ? l10n.updateInstall(info.version)
                        : l10n.updateOpenPage)),
                TextButton(
                    onPressed: () {
                      UpdateService.skip(info.version);
                      Navigator.pop(context);
                    },
                    child: Text(l10n.updateSkip)),
              ],
              _notes(info.notes),
            ],
          ],
        ),
      ),
    );
  }
}
