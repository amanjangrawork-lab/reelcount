import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/screens/home_shell.dart';
import 'package:reelcount/theme/app_theme.dart';

import 'support/fake_gateway.dart';

void main() {
  testWidgets('all tabs render on a small screen without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gateway = FakeGateway()
      ..todayCount = 42
      ..accessibilityEnabled = true
      ..overlayGranted = true
      ..notificationsEnabled = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: HomeShell(gateway: gateway),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Stats'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
