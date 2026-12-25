import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/l10n.dart';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return WashPage(
      child: Scaffold(
        appBar: AppBar(title: Text(context.l10n.about)),
        body: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          children: [
            Center(
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF1E9880), Color(0xFF0D6658)],
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                padding: const EdgeInsets.all(16),
                child: Image.asset('lib/assets/logo-white-no-bg.png'),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                context.l10n.appName,
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                _info != null
                    ? context.l10n.versionBuild((_info!.version).toString(),
                        (_info!.buildNumber).toString())
                    : '…',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                context.l10n.aboutDescription,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 32),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.code),
              title: Text(context.l10n.sourceCode),
              subtitle: const Text('github.com/sklndev/Service-Keeper'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => launchUrl(
                Uri.parse('https://github.com/sklndev/Service-Keeper'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: Text(context.l10n.reportABug),
              subtitle: Text(context.l10n.openAnIssueOnGitHub),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => launchUrl(
                Uri.parse(
                    'https://github.com/sklndev/Service-Keeper/issues/new'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.article_outlined),
              title: Text(context.l10n.openSourceLicences),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: context.l10n.appName,
                applicationVersion: _info?.version,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
