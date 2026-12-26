import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme.dart';
import 'action_sheet.dart';
import 'choice_menu.dart';
import 'arrive.dart';
import 'connected_choice.dart';
import 'restart_border.dart';
import '../look.dart';
import 'surfaces.dart';
import 'smooth_size.dart';

/// One app as a card that opens to show its parts. It has no margin or corners
/// of its own: a parent shapes a run of them.
/// The caller owns [expanded], so it survives scrolling.
class AppGroupCard extends StatelessWidget {
  const AppGroupCard({
    super.key,
    required this.expanded,
    required this.onToggleExpanded,
    required this.packageName,
    required this.appName,
    required this.subtitle,
    this.iconBytes,
    this.appColor,
    this.statusColor,
    this.groupState,
    this.onGroupStateChanged,
    this.dimToggle = false,
    this.hasIssue = false,
    this.highlighted = false,
    this.trailing,
    this.actions = const [],
    this.onAction,
    this.children = const [],
    this.onSelect,
    this.isInSelectionMode = false,
    this.isSelected = false,
    this.isPartiallySelected = false,
    this.isRestoredMissing = false,
    this.progress,
    this.first = true,
    this.last = true,
  });

  /// How far a restart of this app has got, or null when none is running.
  final double? progress;

  /// Whether its top and bottom end a run, which makes them rounder.
  final bool first, last;

  final bool expanded;
  final VoidCallback onToggleExpanded;
  final String packageName;
  final String appName;
  final String subtitle;
  final Uint8List? iconBytes;
  final Color? appColor;

  /// Stripe down the left edge: running, stopped or off at a glance.
  final Color? statusColor;

  /// 0 = off, 1 = monitor silently, 2 = notify. Null hides the choice.
  final int? groupState;
  final void Function(int)? onGroupStateChanged;

  /// Nothing is being watched, so the choice steps back.
  final bool dimToggle;
  final bool hasIssue;

  /// Picked out, for instance by a finger on the dial.
  final bool highlighted;

  /// Sits before the chevron.
  final Widget? trailing;
  final List<SheetAction> actions;
  final void Function(String)? onAction;
  final List<Widget> children;

  /// Long press normally, tap while selecting.
  final VoidCallback? onSelect;
  final bool isInSelectionMode;
  final bool isSelected;
  final bool isPartiallySelected;
  final bool isRestoredMissing;

  /// The rows in an open card, closer to the page's colour. The card stays one
  /// colour from top to bottom, so the rows are what stands out.
  static Color rowColor(ThemeData theme, Color? appColor) {
    final surface = theme.colorScheme.surface;
    if (Surfaces.ofTheme(theme).style.isOld && appColor == null) {
      return Colors.transparent;
    }
    if (Surfaces.ofTheme(theme).cards != Finish.solid) {
      return surface.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.4 : 0.55);
    }
    return Color.alphaBlend(surface.withValues(alpha: 0.85),
        appColor ?? theme.colorScheme.surfaceContainerHigh);
  }

  /// What reads on the app's colour, as it looks over the page.
  Color _onApp(ThemeData theme) => _inkOn(Color.alphaBlend(
      Surfaces.ofTheme(theme).cardFill(theme.colorScheme, appColor),
      theme.scaffoldBackgroundColor));

  static Color _inkOn(Color fill) =>
      ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
          ? Colors.white
          : Colors.black87;

  /// A deep or pale version of the app's colour, whichever stands out on its
  /// card, and what reads on it. Black or white would belong to no app.
  static (Color, Color) accentOn(Color app, Color ink) {
    final grey = HSLColor.fromColor(app).saturation < 0.12;
    final tones = seedScheme(app, Brightness.light,
        grey ? DynamicSchemeVariant.neutral : DynamicSchemeVariant.tonalSpot);
    final deep = seedScheme(
            app,
            Brightness.dark,
            grey
                ? DynamicSchemeVariant.neutral
                : DynamicSchemeVariant.tonalSpot)
        .primaryContainer;
    return ink == Colors.white
        ? (tones.primaryContainer, deep)
        : (deep, tones.primaryContainer);
  }

  bool _fades(Surfaces surfaces) =>
      surfaces.fade && expanded && appColor != null;

  /// Where a fading card ends up, over what lies under it.
  Color _bottom(ThemeData theme) {
    final fill = Surfaces.ofTheme(theme).cardFill(theme.colorScheme, appColor);
    return fill.withValues(alpha: fill.a * 0.35);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final surfaces = Surfaces.of(context);
    final fg = appColor == null ? cs.onSurface : _onApp(theme);

    // Glass is the parent's, so only an app's own colour goes on top of it.
    var fill = surfaces.cards == Finish.solid
        ? surfaces.cardFill(cs, appColor)
        : appColor == null
            ? Colors.transparent
            : surfaces.cardFill(cs, appColor);
    // Nothing else would hold an open one together.
    if (expanded && surfaces.style.isOld && appColor == null) {
      fill = cs.onSurface.withValues(alpha: 0.055);
    }
    if (isSelected || isPartiallySelected) {
      fill = Color.alphaBlend(cs.primary.withValues(alpha: 0.18), fill);
    } else if (highlighted) {
      fill = Color.alphaBlend(cs.primary.withValues(alpha: 0.12), fill);
    }

    // The header grows with the text size instead of clipping it.
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final height = 72 + math.max(0.0, textScale - 1) * 80;

    final status = isRestoredMissing ? context.l10n.appNotInstalled : subtitle;
    final bad = isRestoredMissing || hasIssue;

    final avatar = iconBytes != null
        ? CircleAvatar(
            radius: 20,
            backgroundImage: MemoryImage(iconBytes!),
            backgroundColor: Colors.transparent,
          )
        : CircleAvatar(
            radius: 20,
            backgroundColor: appColor ?? cs.primaryContainer,
            child: Text(
              appName.isNotEmpty ? appName.characters.first.toUpperCase() : '?',
              style: TextStyle(
                  color: appColor == null ? cs.onPrimaryContainer : fg),
            ),
          );

    // While selecting, the icon turns into the tick.
    final picked = isSelected || isPartiallySelected;
    final leading = SizedBox.square(
      dimension: 40,
      child: AnimatedSwitcher(
        duration: still ? Duration.zero : const Duration(milliseconds: 300),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, t) => ScaleTransition(
          scale: Tween(begin: 0.4, end: 1.0).animate(t),
          child: RotationTransition(
            turns: Tween(begin: -0.12, end: 0.0).animate(t),
            child: FadeTransition(opacity: t, child: child),
          ),
        ),
        child: picked
            ? DecoratedBox(
                key: ValueKey('picked-$isSelected'),
                decoration: ShapeDecoration(
                  color: cs.primary,
                  shape: cookieShape,
                ),
                child: Center(
                  child: Icon(isSelected ? Icons.check : Icons.remove,
                      size: 22, color: cs.onPrimary),
                ),
              )
            : ValueListenableBuilder(
                key: const ValueKey('icon'),
                valueListenable: iconsInFlight,
                child: avatar,
                builder: (context, flying, child) => Visibility.maintain(
                    visible: !flying.contains(packageName), child: child!),
              ),
      ),
    );

    // The gradient lies under the whole card instead.
    final fades = _fades(surfaces);
    final top = fill;
    if (fades) fill = Colors.transparent;
    final accent = appColor == null ? null : accentOn(appColor!, fg);

    final header = Material(
      color: fill,
      child: Semantics(
        selected: picked,
        expanded: expanded,
        child: InkWell(
          onTap: isInSelectionMode && onSelect != null
              ? onSelect
              : onToggleExpanded,
          onLongPress: !isInSelectionMode ? onSelect : null,
          child: AnimatedContainer(
            duration: still ? Duration.zero : const Duration(milliseconds: 300),
            height: height,
            child: Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: surfaces.style.isOld ? 16 : 15,
                            height: 1.25,
                            fontWeight: surfaces.titleWeight,
                            color: fg,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          status,
                          maxLines: height > 80 ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: bad ? FontWeight.w600 : null,
                            // Coloured cards keep their own contrast.
                            color: appColor != null
                                ? fg.withValues(alpha: bad ? 1 : 0.75)
                                : (bad ? cs.error : cs.onSurfaceVariant),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (trailing != null) trailing!,
                  SizedBox(
                    width: 40,
                    child: AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: still
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeInOutCubic,
                      child: Icon(Icons.expand_more,
                          size: 22, color: fg.withValues(alpha: 0.7)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final mode = groupState == null || onGroupStateChanged == null
        ? null
        : ColoredBox(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Opacity(
                opacity: dimToggle ? 0.45 : 1,
                child: ConnectedChoice(
                  value: groupState!,
                  onChanged: onGroupStateChanged!,
                  options: [
                    (Icons.block_outlined, context.l10n.off),
                    (Icons.visibility, context.l10n.monitor),
                    (Icons.campaign_outlined, context.l10n.notify),
                  ],
                  selectedColor: accent?.$1,
                  onSelectedColor: accent?.$2,
                  color: appColor == null ? null : fg.withValues(alpha: 0.14),
                  onColor: appColor == null ? null : fg,
                ),
              ),
            ),
          );

    final stripe = surfaces.stripe ? statusColor : null;
    final line = surfaces.divider(cs, last: last);
    var content = _content(context, fill, header, mode, still);
    if (fades) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // The name keeps the full colour.
            stops: const [0.2, 1],
            colors: [top, _bottom(theme)],
          ),
        ),
        child: content,
      );
    }
    final corners = BorderRadius.vertical(
        top: Radius.circular(first ? surfaces.outer : surfaces.inner),
        bottom: Radius.circular(last ? surfaces.outer : surfaces.inner));
    final edge = surfaces.appBorder ? surfaces.edge(cs, appColor) : null;
    return RestartBorder(
      progress: progress,
      corners: corners,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: corners,
          border: edge == null ? null : Border.fromBorderSide(edge),
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          // The whole card, open or not, because the state is the app's.
          decoration: BoxDecoration(
            border: stripe == null
                ? null
                : BorderDirectional(start: BorderSide(color: stripe, width: 5)),
          ),
          child: line == null
              ? content
              : Stack(children: [
                  content,
                  PositionedDirectional(
                    // Lines up with the words, after the icon.
                    start: surfaces.style == AppStyle.ios ? 70 : 0,
                    end: 0,
                    bottom: 0,
                    height: 1,
                    child: ColoredBox(color: line),
                  ),
                ]),
        ),
      ),
    );
  }

  /// What the buttons at an open card's foot, or head, are painted with.
  (Color, Color) _actionColours(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // On a coloured card, whatever reads on that colour.
    final ink = appColor == null
        ? cs.onSecondaryContainer
        : _fades(Surfaces.of(context))
            ? _inkOn(Color.alphaBlend(_bottom(theme), cs.surfaceContainerHigh))
            : _onApp(theme);
    return (
      appColor == null ? cs.secondaryContainer : ink.withValues(alpha: 0.14),
      ink,
    );
  }

  /// The first two actions by name, the rest behind "More".
  Widget _footer(BuildContext context) {
    final (fill, ink) = _actionColours(context);
    final shown = actions.take(2).toList();
    Future<void> more() async {
      final choice = await showActionSheet(
        context,
        header: Text(appName, style: Theme.of(context).textTheme.titleLarge),
        actions: actions.skip(2).toList(),
      );
      if (choice != null) onAction?.call(choice);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: ConnectedActions(
        fill: fill,
        ink: ink,
        actions: [
          for (final a in shown)
            ConnectedAction(a.icon, a.label, (_) => onAction?.call(a.value)),
          if (actions.length > 2)
            ConnectedAction(
                Icons.more_horiz, context.l10n.cardMore, (_) => more()),
        ],
      ),
    );
  }

  /// One row at the top instead: the mode as a menu, the first action, and the
  /// rest behind "More".
  Widget _compactRow(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final (fill, ink) = _actionColours(context);
    final accent = appColor == null
        ? null
        : accentOn(appColor!, _onApp(Theme.of(context)));
    final modes = [
      (Icons.block_outlined, l10n.off),
      (Icons.visibility, l10n.monitor),
      (Icons.campaign_outlined, l10n.notify),
    ];
    final state = onGroupStateChanged == null ? null : groupState;

    Future<void> pickMode(BuildContext button) async {
      final picked = await showChoiceMenu<int>(button, value: state, options: [
        for (var i = 0; i < modes.length; i++) MenuOption(i, modes[i].$2),
      ]);
      if (picked == null || picked == state) return;
      Haptics.tick();
      onGroupStateChanged!(picked);
    }

    Future<void> more(BuildContext button) async {
      final picked = await showChoiceMenu<String>(button, options: [
        for (final a in actions.skip(1))
          MenuOption(a.value, a.label,
              icon: a.icon, danger: a.danger, gap: a.danger),
      ]);
      if (picked != null) onAction?.call(picked);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: ConnectedActions(
        fill: fill,
        ink: ink,
        actions: [
          if (state != null)
            ConnectedAction(modes[state].$1, modes[state].$2, pickMode,
                arrow: true,
                dim: dimToggle,
                // Watching is a state worth seeing at a glance.
                fill: state == 0
                    ? null
                    : Surfaces.of(context).chosenFill(accent?.$1 ?? cs.primary),
                ink: state == 0 ? null : accent?.$2 ?? cs.onPrimary),
          if (actions.firstOrNull case final a?)
            ConnectedAction(a.icon, a.label, (_) => onAction?.call(a.value)),
          if (actions.length > 1)
            ConnectedAction(Icons.more_horiz, l10n.cardMore, more, arrow: true),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Color fill, Widget header, Widget? mode,
      bool still) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        SmoothSize(
          duration: const Duration(milliseconds: 280),
          reverseDuration: const Duration(milliseconds: 220),
          child: !expanded
              ? const SizedBox(width: double.infinity)
              : ColoredBox(
                  color: fill,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (Surfaces.of(context).compact) ...[
                        _compactRow(context),
                        ...children,
                        const SizedBox(height: 8),
                      ] else ...[
                        if (mode != null) mode,
                        ...children,
                        if (actions.isNotEmpty) _footer(context),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
