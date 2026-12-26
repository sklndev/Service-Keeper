import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../look.dart';
import '../services/system_service.dart';
import 'card_run.dart';
import 'setting_choice.dart';
import 'setting_row.dart';
import 'setting_switch.dart';
import 'style_picker.dart';

/// The home screen widget. Android draws it from these, and redraws it when the app is left.
class WidgetSettings extends StatefulWidget {
  const WidgetSettings({super.key, required this.onCannotPin});

  /// The launcher will not place it on request.
  final VoidCallback onCannotPin;

  @override
  State<WidgetSettings> createState() => _WidgetSettingsState();
}

class _WidgetSettingsState extends State<WidgetSettings> {
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _prefs = prefs);
    });
  }

  /// Null is the app's own, which is stored as nothing.
  Future<void> _set(String key, String? value) async {
    final prefs = _prefs!;
    await (value == null ? prefs.remove(key) : prefs.setString(key, value));
    if (mounted) setState(() {});
  }

  /// Hands the details, and a screenshot if one is picked, to the share sheet.
  Future<void> _report() async {
    final l10n = context.l10n;
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final report = await SystemService().widgetReport();
    final file =
        File('${(await getTemporaryDirectory()).path}/widget_report.txt');
    await file.writeAsString(report);
    await Share.shareXFiles([
      XFile(file.path, mimeType: 'text/plain'),
      if (picked?.files.single.path case final path?) XFile(path),
    ], subject: 'Service Keeper widget', text: l10n.widgetReportText);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefs = _prefs;
    if (prefs == null) return const SizedBox.shrink();
    final same = l10n.widgetSameAsApp;
    return CardRun(children: [
      SettingRow(
        icon: Icons.widgets_outlined,
        title: l10n.widgetAdd,
        note: l10n.widgetAddNote,
        onTap: () async {
          if (!await SystemService().pinWidget()) widget.onCannotPin();
        },
      ),
      SettingChoice<String?>(
        icon: Icons.palette_outlined,
        title: l10n.widgetStyle,
        value: prefs.getString('widget_style'),
        options: [
          (null, same, null),
          for (final style in AppStyle.values)
            (style.name, styleName(style, l10n), null),
        ],
        onChanged: (v) => _set('widget_style', v),
      ),
      SettingChoice<String?>(
        icon: Icons.gradient,
        title: l10n.lookBackdrop,
        value: prefs.getString('widget_backdrop'),
        options: [
          (null, same, null),
          (Backdrop.plain.name, l10n.lookBackdropPlain, null),
          (Backdrop.gradient.name, l10n.lookBackdropGradient, null),
          (
            Backdrop.mesh.name,
            l10n.lookBackdropMesh,
            l10n.lookBackdropMeshShort
          ),
        ],
        onChanged: (v) => _set('widget_backdrop', v),
      ),
      SettingChoice<String?>(
        icon: Icons.donut_large,
        title: l10n.widgetShape,
        note: l10n.widgetShapeNote,
        value: prefs.getString('widget_shape'),
        options: [
          (null, l10n.widgetShapeAuto, null),
          ('dial', l10n.widgetShapeDial, null),
          ('timeline', l10n.widgetShapeTimeline, null),
        ],
        onChanged: (v) => _set('widget_shape', v),
      ),
      SettingSwitch(
        icon: Icons.apps,
        title: l10n.widgetIcons,
        value: prefs.getBool('widget_icons') ?? true,
        onChanged: (v) async {
          await prefs.setBool('widget_icons', v);
          if (mounted) setState(() {});
        },
      ),
      SettingRow(
        icon: Icons.bug_report_outlined,
        title: l10n.widgetReport,
        note: l10n.widgetReportNote,
        onTap: _report,
      ),
    ]);
  }
}
