import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/screens/settings_screen.dart';
import 'package:reelcount/theme/app_theme.dart';

import 'support/fake_gateway.dart';

void main() {
  late FakeGateway gateway;

  setUp(() {
    gateway = FakeGateway()
      ..settings = const ReelCountSettings(
        limit: 120,
        blockEnabled: true,
        overlayEnabled: true,
        allDayLockUntil: 0,
        lockedNow: false,
        perAppEnabled: {
          'com.instagram.android': true,
          'com.google.android.youtube': false,
          'com.facebook.katana': true,
          'com.snapchat.android': true,
        },
      )
      ..accessibilityEnabled = true
      ..overlayGranted = true
      ..notificationsEnabled = false;
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: SettingsScreen(gateway: gateway)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, String text) async {
    await tester.dragUntilVisible(
      find.text(text),
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
  }

  Finder rowOf(String label) => find
      .ancestor(of: find.text(label), matching: find.byType(Row))
      .first;

  testWidgets('shows the stored limit and the permission states',
      (tester) async {
    await pumpSettings(tester);

    expect(find.text('120 reels'), findsOneWidget);

    await scrollTo(tester, 'Permissions');

    Finder statusOf(String label, String value) => find.descendant(
          of: rowOf(label),
          matching: find.text(value),
        );

    expect(statusOf('Accessibility Service', 'On'), findsOneWidget);
    expect(statusOf('Draw over other apps', 'On'), findsOneWidget);
    expect(statusOf('Notifications', 'Off'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Allow'), findsOneWidget);
  });

  testWidgets('switching the floating counter off saves the change',
      (tester) async {
    await pumpSettings(tester);

    await tester.tap(
      find.descendant(
        of: rowOf('Floating counter'),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('setOverlayEnabled'));
    expect(gateway.settings.overlayEnabled, isFalse);
  });

  testWidgets('switching block mode off saves the change', (tester) async {
    await pumpSettings(tester);

    await tester.tap(
      find.descendant(
        of: rowOf('Block when limit is reached'),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('setBlockEnabled'));
    expect(gateway.settings.blockEnabled, isFalse);
  });

  testWidgets('moving the slider saves the clamped limit', (tester) async {
    await pumpSettings(tester);

    await tester.drag(find.byType(Slider), const Offset(-400, 0));
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('setLimit'));
    expect(gateway.settings.limit, greaterThanOrEqualTo(10));
    expect(gateway.settings.limit, lessThanOrEqualTo(500));
  });

  testWidgets('lists only the apps that are installed', (tester) async {
    await pumpSettings(tester);

    await scrollTo(tester, 'Apps to count');

    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('Facebook'), findsNothing);
    expect(find.text('Snapchat'), findsNothing);
  });

  testWidgets('a per-app switch saves the new value', (tester) async {
    await pumpSettings(tester);

    await scrollTo(tester, 'Apps to count');
    expect(gateway.settings.isAppEnabled('com.google.android.youtube'), isFalse);

    await tester.tap(
      find.descendant(
        of: rowOf('YouTube'),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('setPerAppEnabled'));
    expect(gateway.settings.isAppEnabled('com.google.android.youtube'), isTrue);
  });

  testWidgets('a lock preset saves the end time and reports success',
      (tester) async {
    await pumpSettings(tester);

    await scrollTo(tester, '30 min');
    await tester.tap(find.text('30 min'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(gateway.calls, contains('setAllDayLockUntil'));
    expect(
      gateway.lastLockUntil,
      greaterThan(DateTime.now().millisecondsSinceEpoch),
    );
    expect(find.text('Could not save the lock.'), findsNothing);
    expect(find.text('All-day lock is on.'), findsOneWidget);

    // Stop the countdown timer before the test ends.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows the lock countdown and can end the lock early',
      (tester) async {
    gateway.settings = gateway.settings.copyWith(
      allDayLockUntil: DateTime.now()
          .add(const Duration(minutes: 30))
          .millisecondsSinceEpoch,
      lockedNow: true,
    );
    await pumpSettings(tester);

    await scrollTo(tester, 'End lock now');
    await tester.pump();

    expect(find.textContaining('Locked for'), findsOneWidget);

    final label = tester.widget<Text>(find.textContaining('Locked for')).data;
    expect(label, matches(RegExp(r'^Locked for \d{2}:\d{2}$')));

    await tester.tap(find.text('End lock now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(gateway.lastLockUntil, 0);
    expect(find.text('Not locked'), findsOneWidget);
    expect(find.text('End lock now'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('allowing notifications turns the row to On', (tester) async {
    await pumpSettings(tester);
    await scrollTo(tester, 'Permissions');

    await tester.tap(
      find.descendant(
        of: rowOf('Notifications'),
        matching: find.widgetWithText(TextButton, 'Allow'),
      ),
    );
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('requestNotificationPermission'));
    expect(
      find.descendant(of: rowOf('Notifications'), matching: find.text('On')),
      findsOneWidget,
    );
  });

  testWidgets('revoking access asks first, then opens Android settings',
      (tester) async {
    await pumpSettings(tester);
    await scrollTo(tester, 'Revoke Accessibility access');

    await tester.tap(find.text('Revoke Accessibility access'));
    await tester.pumpAndSettle();
    expect(find.text('Revoke access'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(gateway.calls, isNot(contains('openAccessibilitySettings')));

    await tester.tap(find.text('Revoke Accessibility access'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('openAccessibilitySettings'));
  });

  testWidgets('a failed save shows a message and reloads the settings',
      (tester) async {
    await pumpSettings(tester);
    gateway.fail = true;

    await tester.tap(
      find.descendant(
        of: rowOf('Floating counter'),
        matching: find.byType(Switch),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Could not save that setting.'), findsOneWidget);
  });

  testWidgets('shows an error when settings cannot be loaded',
      (tester) async {
    gateway.fail = true;
    await pumpSettings(tester);

    expect(find.text('Could not load settings.'), findsOneWidget);
  });
}
