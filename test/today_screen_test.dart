import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/screens/today_screen.dart';
import 'package:reelcount/theme/app_theme.dart';

import 'support/fake_gateway.dart';

List<DailyTotal> _goodDays() => [
  for (var index = 0; index < 8; index++)
    DailyTotal(label: '$index', total: 40),
];

void main() {
  late FakeGateway gateway;

  setUp(() {
    gateway = FakeGateway()
      ..todayCount = 45
      ..perAppCounts = {
        'com.instagram.android': 45,
        'com.google.android.youtube': 0,
      }
      ..settings = ReelCountSettings.defaults.copyWith(
        limit: 100,
        blockEnabled: true,
      )
      ..accessibilityEnabled = true
      ..days = _goodDays();
  });

  Future<void> pumpToday(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: TodayScreen(gateway: gateway)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the count, limit line, brain state and streak', (
    tester,
  ) async {
    await pumpToday(tester);

    expect(find.text('REELS TODAY'), findsOneWidget);
    expect(find.text('45'), findsWidgets);
    expect(find.text('45 of 100 daily limit · change'), findsOneWidget);
    expect(find.text('Calm'), findsOneWidget);
    expect(find.text('🔥 7 days in a row under your limit'), findsOneWidget);
  });

  testWidgets('lists installed apps with their counts, highest first', (
    tester,
  ) async {
    await pumpToday(tester);

    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);

    final instagramY = tester.getTopLeft(find.text('Instagram')).dy;
    final youtubeY = tester.getTopLeft(find.text('YouTube')).dy;
    expect(instagramY, lessThan(youtubeY));
  });

  testWidgets('hides the streak when there are no counts yet', (tester) async {
    gateway
      ..todayCount = 0
      ..perAppCounts = {}
      ..days = [for (var i = 0; i < 8; i++) DailyTotal(label: '$i', total: 0)];
    await pumpToday(tester);

    expect(find.textContaining('in a row under your limit'), findsNothing);
  });

  testWidgets('limit sheet saves a new limit through the gateway', (
    tester,
  ) async {
    await pumpToday(tester);

    await tester.tap(find.textContaining('daily limit'));
    await tester.pumpAndSettle();
    expect(find.text('Save limit'), findsOneWidget);

    await tester.drag(find.byType(Slider), const Offset(-200, 0));
    await tester.pump();
    await tester.tap(find.text('Save limit'));
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('setLimit'));
    expect(gateway.settings.limit, lessThan(100));
    expect(gateway.settings.limit, greaterThanOrEqualTo(10));
    expect(
      find.textContaining('of ${gateway.settings.limit} daily limit'),
      findsOneWidget,
    );
  });

  testWidgets('shows a snackbar when saving the limit fails', (tester) async {
    await pumpToday(tester);
    gateway.fail = true;

    await tester.tap(find.textContaining('daily limit'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Slider), const Offset(-200, 0));
    await tester.pump();
    await tester.tap(find.text('Save limit'));
    await tester.pumpAndSettle();

    expect(find.text('Could not save the limit.'), findsOneWidget);
  });

  testWidgets('live event updates the total and per-app counts', (
    tester,
  ) async {
    await pumpToday(tester);

    gateway.addEvent(const ReelCountedEvent(46, {'com.instagram.android': 46}));
    await tester.pumpAndSettle();

    expect(find.text('46 of 100 daily limit · change'), findsOneWidget);
  });

  testWidgets('shows the limit reached line when the count hits the limit', (
    tester,
  ) async {
    gateway.todayCount = 100;
    await pumpToday(tester);

    expect(
      find.text('Limit reached — ReelCount is stepping in.'),
      findsOneWidget,
    );
  });

  testWidgets('clears the limit line when the block is dismissed', (
    tester,
  ) async {
    gateway.todayCount = 100;
    await pumpToday(tester);
    expect(
      find.text('Limit reached — ReelCount is stepping in.'),
      findsOneWidget,
    );

    gateway.addEvent(const BlockStateEvent(false));
    await tester.pumpAndSettle();

    expect(
      find.text('Limit reached — ReelCount is stepping in.'),
      findsNothing,
    );
  });

  testWidgets('warns when the accessibility service is off', (tester) async {
    gateway.accessibilityEnabled = false;
    await pumpToday(tester);

    expect(find.textContaining('Accessibility Service is off'), findsOneWidget);
  });

  testWidgets('shows a warning banner when loading fails', (tester) async {
    gateway.fail = true;
    await pumpToday(tester);

    expect(find.text('Could not read the counter.'), findsOneWidget);
  });

  testWidgets('says so when no supported app is installed', (tester) async {
    gateway
      ..trackedAppList = const []
      ..perAppCounts = {};
    await pumpToday(tester);

    expect(find.text('No supported app found on this phone.'), findsOneWidget);
  });

  const update = AppUpdate(
    version: '0.2.4',
    apkUrl:
        'https://github.com/amanjangrawork-lab/reelcount/releases/download/'
        'v0.2.4/app-arm64-v8a-release.apk',
    sizeBytes: 2000,
  );

  testWidgets('shows the update card when a newer release exists', (
    tester,
  ) async {
    gateway.availableUpdate = update;
    await pumpToday(tester);
    expect(find.text('Update available · v0.2.4'), findsOneWidget);
    expect(find.text('Update to v0.2.4'), findsOneWidget);
    expect(gateway.calls, contains('checkForUpdate'));
  });

  testWidgets('shows no update card when the app is current', (tester) async {
    await pumpToday(tester);
    expect(find.textContaining('Update available'), findsNothing);
  });

  testWidgets('update button downloads, shows progress, then installs', (
    tester,
  ) async {
    gateway
      ..availableUpdate = update
      ..downloadGate = Completer<void>();
    await pumpToday(tester);

    await tester.tap(find.text('Update to v0.2.4'));
    await tester.pump();
    expect(gateway.calls, contains('downloadUpdate'));
    expect(find.text('Downloading update… 0%'), findsOneWidget);

    gateway.addEvent(const UpdateProgressEvent(1000, 2000));
    await tester.pump();
    expect(find.text('Downloading update… 50%'), findsOneWidget);

    gateway.downloadGate!.complete();
    await tester.pumpAndSettle();

    expect(gateway.calls, contains('installUpdate'));
    expect(find.text('Update to v0.2.4'), findsOneWidget);
  });

  testWidgets('asks for install permission when Android opens settings', (
    tester,
  ) async {
    gateway
      ..availableUpdate = update
      ..installOpensSettings = true;
    await pumpToday(tester);

    await tester.tap(find.text('Update to v0.2.4'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Allow "Install unknown apps" for ReelCount'),
      findsOneWidget,
    );
  });

  testWidgets('shows an error when the update download fails', (tester) async {
    gateway
      ..availableUpdate = update
      ..failUpdateDownload = true;
    await pumpToday(tester);

    await tester.tap(find.text('Update to v0.2.4'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not download the update'),
      findsOneWidget,
    );
    expect(gateway.calls, isNot(contains('installUpdate')));
  });
}
