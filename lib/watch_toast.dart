import 'package:flutter/material.dart';

import 'l10n/l10n.dart';

enum WatchKind { service, accessibility, listener }

/// What a new mode means for [name], in words. 0 is off, 1 is monitor, 2 is
/// notify.
String watchToast(AppLocalizations l10n,
        {required String name, required WatchKind kind, required int mode}) =>
    switch ((kind, mode)) {
      (WatchKind.service, 0) => l10n.toastServiceOff(name),
      (WatchKind.service, 1) => l10n.toastServiceMonitor(name),
      (WatchKind.service, _) => l10n.toastServiceNotify(name),
      (WatchKind.accessibility, 0) => l10n.toastA11yOff(name),
      (WatchKind.accessibility, 1) => l10n.toastA11yMonitor(name),
      (WatchKind.accessibility, _) => l10n.toastA11yNotify(name),
      (WatchKind.listener, 0) => l10n.toastListenerOff(name),
      (WatchKind.listener, 1) => l10n.toastListenerMonitor(name),
      (WatchKind.listener, _) => l10n.toastListenerNotify(name),
    };

void showWatchToast(BuildContext context,
        {required String name, required WatchKind kind, required int mode}) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content:
            Text(watchToast(context.l10n, name: name, kind: kind, mode: mode)),
        duration: const Duration(seconds: 3),
      ));
