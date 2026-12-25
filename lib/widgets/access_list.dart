import 'dart:math' as math;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'action_sheet.dart';
import 'app_group_card.dart';
import 'expressive_loader.dart';
import 'm3e_dismissable/m3e_dismissible.dart';
import 'section_label.dart';
import 'swipe_style.dart';
import 'surfaces.dart';

/// An app with parts that need a permission Android can take back.
class AccessApp {
  const AccessApp({
    required this.packageName,
    required this.appName,
    required this.services,
    required this.watched,
    required this.granted,
    required this.anyGranted,
    required this.silent,
    required this.rows,
    this.icon,
    this.color,
  });

  final String packageName;
  final String appName;
  final int services;

  /// How many are watched, and how many of those still have their permission.
  final int watched, granted;
  final bool anyGranted;

  /// Every watched part has alerts off.
  final bool silent;
  final List<Widget> rows;
  final Uint8List? icon;
  final Color? color;

  int get mode => watched == 0 ? 0 : (silent ? 1 : 2);
  bool get revoked => watched > 0 && granted < watched;
}

/// The Accessibility and Notifications tabs: the verdict, then the apps grouped
/// by whether their access is revoked, watched or left alone.
class AccessList extends StatefulWidget {
  const AccessList({
    super.key,
    required this.apps,
    required this.loading,
    required this.emptyIcon,
    required this.emptyText,
    required this.notices,
    required this.overflow,
    required this.onRefresh,
    required this.onOpenSettings,
    required this.onMode,
    required this.onManage,
    required this.actions,
    required this.onAction,
  });

  final List<AccessApp> apps;
  final bool loading;
  final IconData emptyIcon;
  final String emptyText;
  final List<Widget> notices;
  final Widget overflow;
  final Future<void> Function() onRefresh;

  /// Android's own screen for this permission.
  final VoidCallback onOpenSettings;
  final void Function(String packageName, int mode) onMode;

  /// Android's screen for one app's permission.
  final void Function(String packageName) onManage;
  final List<SheetAction> actions;
  final void Function(String packageName, String action) onAction;

  @override
  State<AccessList> createState() => _AccessListState();
}

class _AccessListState extends State<AccessList> {
  final _open = <String>{};
  final _folded = <String>{};

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final apps = widget.apps;
    final watched = apps.where((a) => a.watched > 0).length;
    final revoked = apps.where((a) => a.revoked).length;
    final title = widget.loading && apps.isEmpty
        ? ''
        : revoked > 0
            ? l10n.accessRevokedCount(revoked)
            : watched > 0
                ? l10n.accessAllOn
                : l10n.accessNothing;

    final header = Padding(
      padding:
          EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 4, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 11, 8, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: 22,
                        height: 1.15,
                        letterSpacing: -0.4,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [
                          FontVariation('opsz', 32),
                          FontVariation('wght', 640),
                        ],
                        color: revoked > 0 ? cs.error : cs.onSurface,
                      ),
                    ),
                  ),
                  if (apps.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        l10n.accessWatched(watched, apps.length),
                        style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton.filledTonal(
            style:
                Surfaces.of(context).iconButton(Theme.of(context).colorScheme),
            tooltip: l10n.refresh,
            onPressed: widget.loading ? null : widget.onRefresh,
            icon: widget.loading
                ? const ExpressiveLoader(size: 18)
                : const Icon(Icons.refresh),
          ),
          widget.overflow,
        ],
      ),
    );

    final parts = [
      ('revoked', l10n.sectionRevoked, apps.where((a) => a.revoked), cs.error),
      (
        'watched',
        l10n.sectionWatched,
        apps.where((a) => a.watched > 0 && !a.revoked),
        cs.primary
      ),
      (
        'left',
        l10n.sectionNotWatched,
        apps.where((a) => a.watched == 0),
        cs.onSurfaceVariant
      ),
    ].where((p) => p.$3.isNotEmpty).toList();
    final labelled = parts.length > 1;

    return RefreshIndicator.noSpinner(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: header),
          for (final notice in widget.notices)
            SliverToBoxAdapter(child: notice),
          if (apps.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: widget.loading
                  ? const Center(child: ExpressiveLoader(size: 48))
                  : _empty(context),
            )
          else
            for (final (key, label, group, color) in parts)
              ...foldingSection(
                context,
                id: key,
                label: label,
                count: group.length,
                color: color,
                labelled: labelled,
                folded: _folded.contains(key),
                onToggle: () => setState(() {
                  if (!_folded.remove(key)) _folded.add(key);
                }),
                builder: (context) =>
                    _run(context, group.toList(), watched: key != 'left'),
              ),
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          32, 24, 32, MediaQuery.paddingOf(context).bottom + 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: ShapeDecoration(
              color: cs.primaryContainer,
              shape: cookieShape,
            ),
            child:
                Icon(widget.emptyIcon, size: 40, color: cs.onPrimaryContainer),
          ),
          const SizedBox(height: 20),
          Text(widget.emptyText,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 20),
          FilledButton(
              onPressed: widget.onOpenSettings,
              child: Text(context.l10n.openSettings)),
        ],
      ),
    );
  }

  Widget _run(BuildContext context, List<AccessApp> apps,
      {required bool watched}) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    bool open(int i) =>
        i >= 0 && i < apps.length && _open.contains(apps[i].packageName);
    return M3EDismissibleCardColumn(
      itemCount: apps.length,
      itemBuilder: (context, i) => _card(context, apps[i],
          first: i == 0 || open(i) || open(i - 1),
          last: i == apps.length - 1 || open(i) || open(i + 1)),
      canSwipe: (i) => !_open.contains(apps[i].packageName),
      isOpen: open,
      style: swipeStyle(
        context,
        color: Surfaces.of(context).cardFill(cs),
        right: (Icons.settings_outlined, l10n.swipeManage),
        left: watched ? (Icons.visibility_off_outlined, l10n.swipeStop) : null,
        leftFill: cs.tertiaryContainer,
        leftInk: cs.onTertiaryContainer,
      ),
      onDismiss: (i, direction) async {
        final app = apps[i];
        if (direction == DismissDirection.startToEnd) {
          widget.onManage(app.packageName);
        } else {
          widget.onMode(app.packageName, 0);
        }
        return false;
      },
    );
  }

  Widget _card(BuildContext context, AccessApp app,
      {required bool first, required bool last}) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final pkg = app.packageName;
    final subtitle = app.revoked
        ? (app.services == 1
            ? l10n.accessRevoked
            : l10n.accessRevokedCount(app.watched - app.granted))
        : app.watched > 0
            ? l10n.accessOn
            : app.anyGranted
                ? l10n.cardNotWatched
                : l10n.accessOff;
    final appColor = Surfaces.of(context).appColor(theme, app.color);
    final rowFill = AppGroupCard.rowColor(theme, appColor);

    return AppGroupCard(
      key: ValueKey(pkg),
      expanded: _open.contains(pkg),
      onToggleExpanded: () => setState(() {
        if (!_open.remove(pkg)) _open.add(pkg);
      }),
      packageName: pkg,
      appName: app.appName,
      iconBytes: app.icon,
      appColor: appColor,
      subtitle: subtitle,
      hasIssue: app.revoked,
      first: first,
      last: last,
      statusColor: app.revoked
          ? cs.error
          : app.watched > 0
              ? cs.primary
              : cs.outlineVariant,
      groupState: app.mode,
      onGroupStateChanged: (mode) => widget.onMode(pkg, mode),
      trailing: app.revoked
          ? FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  backgroundColor: cs.error,
                  foregroundColor: cs.onError),
              onPressed: () => widget.onManage(pkg),
              child: Text(l10n.accessFix),
            )
          : null,
      actions: widget.actions,
      onAction: (action) => widget.onAction(pkg, action),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Column(
            children: [
              for (var i = 0; i < app.rows.length; i++) ...[
                if (i > 0)
                  SizedBox(height: Surfaces.of(context).rowGap),
                Material(
                  color: rowFill,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(
                        math.min(i == 0 ? 16 : 4, Surfaces.of(context).outer)),
                    bottom: Radius.circular(math.min(
                        i == app.rows.length - 1 ? 16 : 4,
                        Surfaces.of(context).outer)),
                  ),
                  child: app.rows[i],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
