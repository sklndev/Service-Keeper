import 'package:flutter/material.dart';
import '../l10n/l10n.dart';
import '../services/old_app_migration_service.dart';
import '../services/shizuku_service.dart';

/// Guides the user from the old app: bring data over, import it, remove the old app.
class MigrationScreen extends StatefulWidget {
  const MigrationScreen({super.key});

  @override
  State<MigrationScreen> createState() => _MigrationScreenState();
}

class _MigrationScreenState extends State<MigrationScreen>
    with WidgetsBindingObserver {
  final _migration = OldAppMigrationService();
  MigrationState? _state;
  ShizukuStatus _shizuku = ShizukuStatus.notInstalled;
  int _currentServices = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _refresh();
  }

  /// Reloads the state. Errors stay until the step changes or an action starts.
  Future<void> _refresh() async {
    MigrationState state;
    var badBackup = false;
    try {
      state = await _migration.load();
    } on FormatException {
      badBackup = true;
      state = await _migration.load();
    }
    final shizuku = await _migration.shizukuStatus();
    final current = await _migration.currentServiceCount();
    if (!mounted) return;
    setState(() {
      if (badBackup) {
        _error = context.l10n.migrationBadBackup;
      } else if (state.step != _state?.step) {
        _error = null;
      }
      _state = state;
      _shizuku = shizuku;
      _currentServices = current;
    });
  }

  /// Runs [action], which returns false if it failed. Stays busy until the new
  /// state is loaded, so buttons for the previous step cannot be pressed again.
  Future<void> _run(Future<Object?> Function() action, String failure) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await action() == false) _error = failure;
    } catch (_) {
      _error = failure;
    }
    try {
      await _refresh();
    } catch (_) {
      _error = failure;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _skip() async {
    final navigator = Navigator.of(context);
    await _migration.skip();
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final state = _state;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.migrationTitle)),
        body: state == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (state.step != MigrationStep.done)
                    Text(l10n.migrationProgress(state.step.index + 1),
                        style: theme.textTheme.labelLarge
                            ?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ..._content(state),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(_error!,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 24),
                  if (_busy)
                    const Center(child: CircularProgressIndicator())
                  else
                    ..._actions(state),
                ],
              ),
      ),
    );
  }

  bool get _canAskShizuku =>
      _shizuku == ShizukuStatus.ready ||
      _shizuku == ShizukuStatus.permissionDenied;

  List<Widget> _content(MigrationState state) {
    final l10n = context.l10n;
    final incoming = state.incoming;
    final heading = switch (state.step) {
      MigrationStep.bringData => l10n.migrationBringTitle,
      MigrationStep.confirmImport => l10n.migrationImportTitle,
      MigrationStep.removeOldApp => l10n.migrationRemoveTitle,
      MigrationStep.done => l10n.migrationDoneTitle,
    };
    final paragraphs = switch (state.step) {
      MigrationStep.bringData => [
          l10n.migrationBringBody,
          if (_shizuku == ShizukuStatus.permissionDenied)
            l10n.migrationBringPermission,
          if (_canAskShizuku) l10n.migrationBringAuto,
          l10n.migrationBringManual,
        ],
      MigrationStep.confirmImport => [
          if (incoming != null) ...[
            l10n.migrationImportBody(
                incoming.restore.services.length,
                incoming.restore.a11yKeys.length,
                incoming.restore.notifKeys.length),
            if (incoming.restore.missingPackages.isNotEmpty)
              l10n
                  .restoreMissingWarning(
                      incoming.restore.missingPackages.length)
                  .trim(),
            if (incoming.leftOut > 0) l10n.migrationLeftOut(incoming.leftOut),
            if (_currentServices > 0)
              l10n.migrationReplaceWarning(_currentServices),
          ],
        ],
      MigrationStep.removeOldApp => [
          switch (_shizuku) {
            ShizukuStatus.ready => l10n.migrationRemoveBodyReady,
            ShizukuStatus.permissionDenied =>
              l10n.migrationRemoveBodyPermission,
            _ => l10n.migrationRemoveBodyNoShizuku,
          },
          if (state.importedAt case final importedAt?)
            l10n.migrationImportedAt(_formatTime(importedAt)),
        ],
      MigrationStep.done => [l10n.migrationDoneBody],
    };
    return [
      Text(heading, style: Theme.of(context).textTheme.headlineSmall),
      for (final paragraph in paragraphs) ...[
        const SizedBox(height: 16),
        Text(paragraph),
      ],
    ];
  }

  String _formatTime(DateTime when) {
    final material = MaterialLocalizations.of(context);
    return '${material.formatMediumDate(when)} '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(when))}';
  }

  List<Widget> _actions(MigrationState state) {
    final l10n = context.l10n;
    final allowed = _shizuku == ShizukuStatus.ready;
    Widget primary(String label, VoidCallback onPressed) =>
        FilledButton(onPressed: onPressed, child: Text(label));
    Widget secondary(String label, VoidCallback onPressed) =>
        TextButton(onPressed: onPressed, child: Text(label));
    void close() => Navigator.of(context).pop();

    switch (state.step) {
      case MigrationStep.bringData:
        return [
          if (_canAskShizuku)
            primary(allowed ? l10n.migrationMove : l10n.migrationAllowAndMove,
                () => _run(_migration.requestBackup, l10n.migrationMoveFailed)),
          (_canAskShizuku ? secondary : primary)(l10n.migrationOpenOldApp,
              () => _run(_migration.openOldApp, l10n.migrationOpenFailed)),
          secondary(l10n.migrationLater, close),
          secondary(l10n.migrationStartFresh, _skip),
        ];
      case MigrationStep.confirmImport:
        final incoming = state.incoming!;
        return [
          primary(
              l10n.migrationImport,
              () => _run(() => _migration.import(incoming),
                  l10n.migrationImportFailed)),
          secondary(
              l10n.cancel,
              () => _run(() => _migration.discard(incoming.id),
                  l10n.migrationImportFailed)),
        ];
      case MigrationStep.removeOldApp:
        return [
          if (_canAskShizuku)
            primary(
                allowed ? l10n.migrationRemove : l10n.migrationAllowAndRemove,
                () =>
                    _run(_migration.removeOldApp, l10n.migrationRemoveFailed)),
          (_canAskShizuku ? secondary : primary)(
              l10n.migrationRemoveWithAndroid,
              () => _run(
                  _migration.requestSystemRemoval, l10n.migrationRemoveFailed)),
          secondary(l10n.migrationAgain,
              () => _run(_migration.startAgain, l10n.migrationImportFailed)),
          secondary(l10n.migrationLater, close),
        ];
      case MigrationStep.done:
        return [primary(l10n.migrationFinish, close)];
    }
  }
}
