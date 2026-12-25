import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/l10n/generated/app_localizations.dart';
import 'package:service_keeper/look.dart';
import 'package:service_keeper/theme.dart';
import 'package:service_keeper/widgets/keeper_switch.dart';

void main() {
  for (final style in AppStyle.values) {
    testWidgets('the ${style.name} switch works and says its state',
        (tester) async {
      final handle = tester.ensureSemantics();
      var on = false;
      await tester.pumpWidget(StatefulBuilder(
        builder: (context, setState) => MaterialApp(
          theme: buildLightTheme(null, null, const Look().withStyle(style)),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: KeeperSwitch(
                  value: on, onChanged: (v) => setState(() => on = v)),
            ),
          ),
        ),
      ));
      expect(find.semantics.byFlag(SemanticsFlag.isToggled), findsNothing);
      await tester.tap(find.byType(KeeperSwitch));
      await tester.pumpAndSettle();
      expect(on, isTrue);
      expect(find.semantics.byFlag(SemanticsFlag.isToggled), findsOne);
      expect(tester.getSize(find.byType(KeeperSwitch)).height,
          greaterThanOrEqualTo(48));
      handle.dispose();
    });
  }
}
