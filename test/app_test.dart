import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/app.dart';

import 'support/fake_gateway.dart';

void main() {
  late FakeGateway gateway;
  late MemoryFirstRunStore store;

  setUp(() {
    gateway = FakeGateway();
    store = MemoryFirstRunStore();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ReelCountApp(gateway: gateway, firstRunStore: store),
    );
  }

  testWidgets('fresh install: loading -> consent -> onboarding', (
    tester,
  ) async {
    await pumpApp(tester);

    // First frame is the loading stage.
    expect(find.text('Loading ReelCount…'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Before we start'), findsOneWidget);
    expect(
      find.textContaining('No ads, no analytics and no trackers.'),
      findsOneWidget,
    );

    await tester.tap(find.text('I understand, continue'));
    await tester.pumpAndSettle();

    expect(store.consent, isTrue);
    expect(find.text("Let's set up ReelCount"), findsOneWidget);
    expect(gateway.calls, contains('requestNotificationPermission'));
  });

  testWidgets('onboarding Continue stays disabled until accessibility is on', (
    tester,
  ) async {
    store.consent = true;
    await pumpApp(tester);
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.text('Enable Accessibility Service'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enable Accessibility Service'));
    await tester.pumpAndSettle();
    expect(gateway.calls, contains('openAccessibilitySettings'));

    await tester.dragUntilVisible(
      find.text('Continue'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    final continueButton = find.widgetWithText(FilledButton, 'Continue');
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
  });

  testWidgets('onboarding Continue opens the tab shell when access is on', (
    tester,
  ) async {
    store.consent = true;
    gateway.accessibilityEnabled = true;
    await pumpApp(tester);
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.text('Continue'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(store.onboarded, isTrue);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Today'), findsWidgets);
  });

  testWidgets('returning user goes straight to the tab shell', (tester) async {
    store
      ..consent = true
      ..onboarded = true;
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Before we start'), findsNothing);
  });

  testWidgets('a failed flag read leaves the user on the consent screen', (
    tester,
  ) async {
    store.failReads = true;
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.text('Before we start'), findsOneWidget);
  });
}
