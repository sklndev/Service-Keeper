import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_keeper/look.dart';
import 'package:service_keeper/widgets/expressive_nav_bar.dart';
import 'package:service_keeper/widgets/liquid_glass.dart';

void main() {
  testWidgets('the shadow starts right under a glass bar', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: Colors.white,
          child: Center(
            child: ExpressiveNavBar(
              style: NavStyle.frosted,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
              destinations: const [
                ExpressiveNavDestination(icon: Icons.apps, label: 'A'),
                ExpressiveNavDestination(icon: Icons.info, label: 'B'),
              ],
            ),
          ),
        ),
      ),
    ));
    final pill = tester.getRect(find.byType(FrostedGlass));
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data =
          (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final at =
          (pill.bottom.ceil() + 1) * image.width + pill.center.dx.round();
      expect(data.getUint8(at * 4), lessThan(235));
      image.dispose();
    });
  });
}
