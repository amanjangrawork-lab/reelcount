import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/screens/stats_screen.dart';
import 'package:reelcount/theme/app_theme.dart';
import 'package:reelcount/widgets/charts.dart';

import 'support/fake_gateway.dart';

List<DailyTotal> _days(int count, int total) => [
  for (var index = 0; index < count; index++)
    DailyTotal(label: 'D$index', total: total + index),
];

void main() {
  late FakeGateway gateway;

  setUp(() {
    gateway = FakeGateway()
      ..days = _days(7, 10)
      ..summary = const RangeSummary(
        total: 140,
        averagePerDay: 20,
        bestDay: 35,
        perApp: {
          'com.instagram.android': 90,
          'com.google.android.youtube': 50,
          'com.facebook.katana': 25,
        },
      );
  });

  Future<void> pumpStats(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: StatsScreen(gateway: gateway)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the 7-day bars and the 30-day summary', (tester) async {
    await pumpStats(tester);

    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('D0'), findsOneWidget);
    expect(find.text('D6'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('Last 30 days'),
      find.byType(ListView),
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LineChart), findsOneWidget);
    expect(
      find.text('140 reels · average 20/day · best day 35'),
      findsOneWidget,
    );
  });

  testWidgets('donut shows only installed apps', (tester) async {
    await pumpStats(tester);

    await tester.dragUntilVisible(
      find.text('By app (30 days)'),
      find.byType(ListView),
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DonutChart), findsOneWidget);
    expect(find.text('Instagram'), findsWidgets);
    expect(find.text('90 · 64%'), findsOneWidget);
    expect(find.text('YouTube'), findsWidgets);
    expect(find.text('50 · 35%'), findsOneWidget);
    expect(find.text('Facebook'), findsNothing);
  });

  testWidgets('shows the empty donut message when all counts are zero', (
    tester,
  ) async {
    gateway.summary = const RangeSummary(
      total: 0,
      averagePerDay: 0,
      bestDay: 0,
      perApp: {},
    );
    await pumpStats(tester);

    await tester.dragUntilVisible(
      find.text('By app (30 days)'),
      find.byType(ListView),
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();

    expect(find.text('No reels in this range'), findsOneWidget);
  });

  testWidgets('shows a warning banner when loading fails', (tester) async {
    gateway.fail = true;
    await pumpStats(tester);

    expect(find.text('Could not load stats.'), findsOneWidget);
  });

  testWidgets('pull to refresh loads stats again', (tester) async {
    await pumpStats(tester);
    final before = gateway.calls.where((c) => c == 'getRangeSummary').length;

    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    final after = gateway.calls.where((c) => c == 'getRangeSummary').length;
    expect(after, greaterThan(before));
  });
}
