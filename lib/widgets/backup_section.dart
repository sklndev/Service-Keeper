import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../services/backup_service.dart';
import '../services/database_service.dart';
import '../services/keeper_backup.dart';
import '../services/restore_service.dart';
import '../services/storage_service.dart';
import 'card_run.dart';
import 'info_tip.dart';
import 'setting_choice.dart';
import 'setting_row.dart';
import 'setting_switch.dart';
import 'keeper_dialog.dart';

/// Backup folders, automatic backups, and import, export and restore.
class BackupSection extends StatefulWidget {
  const BackupSection({super.key, required this.onRestored});

  /// Settings may all have changed.
  final VoidCallback onRestored;

  @override
  State<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<BackupSection> {
  Map<String, String> _folders = {};
  String _auto = 'never';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    var folders = <String, String>{};
    try {
      folders = await KeeperBackup.folders();
    } on PlatformException {
      // Shown as not chosen.
    }
    if (!mounted) return;
    setState(() {
      _folders = folders;
      _auto = prefs.getString(KeeperBackup.autoKey) ?? 'never';
    });
  }

  void _say(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(text),
          backgroundColor: bad ? Theme.of(context).colorScheme.error : null));
  }

  Future<void> _pick(String target) async {
    try {
      if (await KeeperBackup.pickFolder(target)) await _load();
    } on PlatformException catch (e) {
      _say(e.message ?? e.code, bad: true);
    }
  }

  Future<void> _clear(String target) async {
    if (!_folders.containsKey(target)) return;
    await KeeperBackup.clearFolder(target);
    await _load();
    if (mounted) _say(context.l10n.backupFolderCleared);
    if (_folders.isEmpty) await _setAuto('never');
  }

  Future<void> _setAuto(String every) async {
    await KeeperBackup.setAuto(every);
    if (mounted) setState(() => _auto = every);
  }

  Future<void> _switchAuto(bool on) async {
    // It needs somewhere to go, so ask for that first.
    if (on && _folders.isEmpty) await _pick('local');
    if (on && _folders.isEmpty) return;
    await _setAuto(on ? 'changes' : 'never');
  }

  Future<void> _export() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      if (_folders.isNotEmpty) {
        final saved = await KeeperBackup.export();
        _say(l10n.backupSaved(saved));
      } else {
        final data = await KeeperBackup.collect();
        final file = File('${(await getTemporaryDirectory()).path}/'
            'service_keeper_backup_${KeeperBackup.stamp(data.exportedAt)}.json');
        await file.writeAsString(BackupService.encode(data));
        await Share.shareXFiles(
            [XFile(file.path, mimeType: 'application/json')],
            subject: l10n.serviceKeeperBackup);
      }
    } on PlatformException catch (e) {
      _say(l10n.backupFailed(e.message ?? e.code), bad: true);
    } catch (e) {
      _say(l10n.backupFailed('$e'), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _read({required bool replace}) async {
    final l10n = context.l10n;
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['json'], withData: true);
      final bytes = picked?.files.single.bytes;
      if (bytes == null || !mounted) return;
      final storage = StorageService();
      final backup = await RestoreService.prepare(utf8.decode(bytes));
      if (!replace) {
        final done = await RestoreService.merge(backup, storage);
        _say(l10n.backupImported(done.added, done.updated));
        return;
      }
      final missing = backup.missingPackages.length;
      final now = await storage.loadServices();
      if (!mounted) return;
      final ok = await showKeeperDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.restoreBackup),
          content: Text(l10n.restoreConfirmation(
              now.length,
              '${backup.services.length}',
              '${backup.a11yKeys.length}',
              '${backup.notifKeys.length}',
              '${backup.events.length}',
              missing > 0 ? l10n.restoreMissingWarning(missing) : '')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.restore)),
          ],
        ),
      );
      if (ok != true) return;
      await RestoreService.apply(backup, storage, DatabaseService());
      widget.onRestored();
      _say(l10n.restoredServicesAndHistoryEvents(
          '${backup.services.length}',
          missing > 0 ? l10n.restoreMissingCount(missing) : '',
          '${backup.events.length}'));
    } catch (e) {
      _say(l10n.restoreFailed('$e'), bad: true);
    }
  }

  Widget _folder(String target, IconData icon, String empty, String note) {
    final name = _folders[target];
    return SettingRow(
      icon: icon,
      title: name ?? empty,
      note: note,
      onTap: () => _pick(target),
      trailing: name == null
          ? const Icon(Icons.chevron_right)
          : IconButton(
              tooltip: context.l10n.backupFolderClear,
              onPressed: () => _clear(target),
              icon: const Icon(Icons.close)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return CardRun(children: [
      _folder('local', Icons.folder_outlined, l10n.backupLocal,
          l10n.backupLocalNote),
      _folder('cloud', Icons.cloud_outlined, l10n.backupCloud,
          l10n.backupCloudNote),
      SettingSwitch(
        icon: Icons.backup_outlined,
        title: l10n.backupAuto,
        note: l10n.backupAutoNote,
        value: _auto != 'never',
        onChanged: _switchAuto,
      ),
      if (_auto != 'never')
        SettingChoice<String>(
          icon: Icons.event_repeat,
          title: l10n.backupEvery,
          tip: l10n.backupEveryTip,
          value: _auto,
          options: [
            ('changes', l10n.backupChanges, l10n.backupChangesShort),
            ('daily', l10n.updateDaily, l10n.updateDailyShort),
            ('weekly', l10n.updateWeekly, l10n.updateWeeklyShort),
          ],
          onChanged: _setAuto,
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: OutlinedButton(
                    onPressed: _busy ? null : () => _read(replace: false),
                    child: Text(l10n.backupImport)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                    onPressed: _busy ? null : _export,
                    child: Text(l10n.backupExport)),
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: cs.error,
                      side:
                          BorderSide(color: cs.error.withValues(alpha: 0.45))),
                  onPressed: _busy ? null : () => _read(replace: true),
                  child: Text(l10n.restoreBackup),
                ),
              ),
              InfoTip(l10n.backupHelp),
            ]),
          ],
        ),
      ),
    ]);
  }
}
