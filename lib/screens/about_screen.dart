import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../widgets/card_run.dart';
import '../widgets/keeper_mark.dart';
import '../widgets/setting_row.dart';
import '../widgets/wash_page.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  PackageInfo? _info;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _info = i);
    });
  }

  void _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final info = _info;
    final away = Icon(Icons.open_in_new, size: 18, color: cs.onSurfaceVariant);

    return WashPage(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.about)),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              12, 36, 12, MediaQuery.paddingOf(context).bottom + 24),
          children: [
            Center(child: KeeperMark(size: 96, color: cs.primary)),
            const SizedBox(height: 20),
            Text(
              l10n.welcomeHeadline,
              textAlign: TextAlign.center,
              style: titleStyle(theme.textTheme, cs.onSurface),
            ),
            const SizedBox(height: 10),
            Text(
              info == null
                  ? ''
                  : l10n.versionBuild(info.version, info.buildNumber),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 36),
            CardRun(children: [
              SettingRow(
                icon: Icons.code,
                title: l10n.sourceCode,
                note: 'github.com/sklndev/Service-Keeper',
                trailing: away,
                onTap: () => _open('https://github.com/sklndev/Service-Keeper'),
              ),
              SettingRow(
                icon: Icons.bug_report_outlined,
                title: l10n.reportABug,
                note: l10n.openAnIssueOnGitHub,
                trailing: away,
                onTap: () => _open(
                    'https://github.com/sklndev/Service-Keeper/issues/new'),
              ),
              SettingRow(
                icon: Icons.article_outlined,
                title: l10n.openSourceLicences,
                trailing: Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l10n.appName,
                  applicationVersion: info?.version,
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
