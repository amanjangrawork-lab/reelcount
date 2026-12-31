import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/screens/home_shell.dart';
import 'package:reelcount/theme/app_theme.dart';

import 'support/fake_gateway.dart';

void main() {
  testWidgets('shell switches between the three tabs', (tester) async {
    final gateway = FakeGateway();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: HomeShell(gateway: gateway),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Today'), findsWidgets);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Stats'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stats'), findsWidgets);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
  });
}
