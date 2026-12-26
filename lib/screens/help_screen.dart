import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../widgets/card_run.dart';
import '../widgets/setting_row.dart';
import '../widgets/settings_section.dart';
import '../widgets/wash_page.dart';
import '../widgets/whats_new.dart';

/// What everything does, by topic.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _open = <String>{'start'};

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final topics = [
      (
        'start',
        Icons.flag_outlined,
        l10n.helpTopicStart,
        [
          (Icons.bolt, l10n.helpShizukuTitle, l10n.helpShizukuText),
          (
            Icons.battery_saver_outlined,
            l10n.helpBatteryTitle,
            l10n.helpBatteryText
          ),
          (Icons.add, l10n.helpAddTitle, l10n.helpAddText),
        ]
      ),
      (
        'screen',
        Icons.dashboard_outlined,
        l10n.helpTopicScreen,
        [
          (Icons.watch_later_outlined, l10n.helpDialTitle, l10n.helpDialText),
          (Icons.linear_scale, l10n.helpLineTitle, l10n.helpLineText),
          (Icons.view_agenda_outlined, l10n.helpCardsTitle, l10n.helpCardsText),
          (Icons.space_bar, l10n.helpBarTitle, l10n.helpBarText),
        ]
      ),
      (
        'working',
        Icons.touch_app_outlined,
        l10n.helpTopicWorking,
        [
          (Icons.campaign_outlined, l10n.helpModeTitle, l10n.helpModeText),
          (Icons.more_horiz, l10n.helpMoreTitle, l10n.helpMoreText),
          (Icons.swipe_outlined, l10n.helpSwipeTitle, l10n.helpSwipeText),
          (Icons.checklist, l10n.helpSelectTitle, l10n.helpSelectText),
        ]
      ),
      (
        'access',
        Icons.accessibility_new,
        l10n.helpTopicAccess,
        [
          (Icons.visibility_outlined, l10n.helpWatchTitle, l10n.helpWatchText),
          (Icons.pause_circle_outline, l10n.helpPauseTitle, l10n.helpPauseText),
          (
            Icons.person_add_alt_outlined,
            l10n.helpFreshTitle,
            l10n.helpFreshText
          ),
        ]
      ),
      (
        'restarts',
        Icons.restart_alt,
        l10n.helpTopicRestarts,
        [
          (Icons.sensors, l10n.helpLiveTitle, l10n.helpLiveText),
          (Icons.schedule, l10n.helpIntervalTitle, l10n.helpIntervalText),
          (Icons.open_in_new, l10n.helpRelaunchTitle, l10n.helpRelaunchText),
          (
            Icons.block_outlined,
            l10n.helpUnstartableTitle,
            l10n.helpUnstartableText
          ),
        ]
      ),
      (
        'history',
        Icons.history,
        l10n.helpTopicHistory,
        [
          (Icons.today_outlined, l10n.helpDayTitle, l10n.helpDayText),
          (Icons.calendar_view_week, l10n.helpWeekTitle, l10n.helpWeekText),
        ]
      ),
      (
        'widget',
        Icons.widgets_outlined,
        l10n.helpTopicWidget,
        [
          (Icons.add_to_home_screen, l10n.helpPutTitle, l10n.helpPutText),
          (Icons.aspect_ratio, l10n.helpSizeTitle, l10n.helpSizeText),
        ]
      ),
      (
        'looks',
        Icons.palette_outlined,
        l10n.helpTopicLooks,
        [
          (Icons.style_outlined, l10n.helpStyleTitle, l10n.helpStyleText),
          (Icons.blur_on, l10n.helpGlassTitle, l10n.helpGlassText),
        ]
      ),
      (
        'keep',
        Icons.settings_backup_restore,
        l10n.helpTopicKeep,
        [
          (Icons.save_outlined, l10n.helpBackupTitle, l10n.helpBackupText),
          (Icons.system_update, l10n.helpUpdatesTitle, l10n.helpUpdatesText),
        ]
      ),
    ];
    return WashPage(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.help)),
        body: ListView(
          padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 8),
              child: Semantics(
                header: true,
                child: Text(l10n.helpDial, style: theme.textTheme.titleSmall),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: CardRun(children: [
                for (final (mark, text) in [
                  (_Mark.restart, l10n.helpRestart),
                  (_Mark.failed, l10n.helpFailed),
                  (_Mark.down, l10n.helpDown),
                  (_Mark.now, l10n.helpNow),
                ])
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(children: [
                      ExcludeSemantics(
                        child: CustomPaint(
                          size: const Size(32, 32),
                          painter: _MarkPainter(mark, theme.colorScheme),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                          child: Text(text, style: theme.textTheme.bodyMedium)),
                    ]),
                  ),
              ]),
            ),
            for (final (key, icon, title, rows) in topics)
              SettingsSection(
                icon: icon,
                title: title,
                open: _open.contains(key),
                onToggle: () => setState(() {
                  if (!_open.remove(key)) _open.add(key);
                }),
                children: [
                  for (final (icon, title, text) in rows)
                    SettingRow(icon: icon, title: title, note: text),
                ],
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: CardRun(children: [
                SettingRow(
                  icon: Icons.new_releases_outlined,
                  title: l10n.whatsNew,
                  onTap: () => showWhatsNew(context),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Mark { restart, failed, down, now }

/// A mark as the dial draws it.
class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.mark, this.colors);

  final _Mark mark;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final foot = size.height - 6;
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final tick = line(colors.onSurfaceVariant.withValues(alpha: 0.5), 1.5);
    for (var i = 0; i < 5; i++) {
      final x = 4.0 + i * 6;
      canvas.drawLine(Offset(x, foot), Offset(x, foot - 6), tick);
    }
    const middle = 16.0;
    switch (mark) {
      case _Mark.restart:
        canvas.drawLine(Offset(middle, foot), const Offset(middle, 5),
            line(colors.primary, 3));
      case _Mark.failed:
        canvas
          ..drawLine(Offset(middle, foot), const Offset(middle, 10),
              line(colors.error, 3))
          ..drawCircle(
              const Offset(middle, 4), 2, Paint()..color = colors.error);
      case _Mark.down:
        canvas.drawArc(
            Rect.fromCircle(center: Offset(middle, foot + 8), radius: 22),
            math.pi * 1.35,
            math.pi * 0.3,
            false,
            line(colors.error, 3));
      case _Mark.now:
        canvas
          ..drawLine(Offset(middle, foot - 2), const Offset(middle, 10),
              line(colors.onSurface, 2))
          ..drawCircle(
              const Offset(middle, 10), 3, Paint()..color = colors.onSurface);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.mark != mark || old.colors != colors;
}
