import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/theme/app_theme.dart';
import 'package:reelcount/widgets/charts.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  testWidgets('BarChart draws one bar per value and every label', (
    tester,
  ) async {
    await pump(
      tester,
      const SizedBox(
        width: 360,
        child: BarChart(
          values: [10, 40, 20, 0],
          labels: ['Mon', 'Tue', 'Wed', 'Thu'],
        ),
      ),
    );

    expect(find.byType(FractionallySizedBox), findsNWidgets(4));
    for (final label in ['Mon', 'Tue', 'Wed', 'Thu']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('BarChart scales bars to the max and keeps zero bars visible', (
    tester,
  ) async {
    await pump(
      tester,
      const BarChart(values: [10, 40, 0], labels: ['a', 'b', 'c']),
    );

    final factors = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .map((box) => box.heightFactor)
        .toList();
    expect(factors[0], closeTo(0.25, 0.001));
    expect(factors[1], 1.0);
    expect(factors[2], 0.02);
  });

  testWidgets('BarChart handles an empty value list without crashing', (
    tester,
  ) async {
    await pump(tester, const BarChart(values: [], labels: []));

    expect(find.byType(FractionallySizedBox), findsNothing);
  });

  testWidgets('LineChart paints with data, one point and no points', (
    tester,
  ) async {
    await pump(
      tester,
      const SizedBox(width: 360, child: LineChart(values: [10, 40, 20, 35])),
    );
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await pump(
      tester,
      const SizedBox(width: 360, child: LineChart(values: [25])),
    );
    expect(tester.takeException(), isNull);

    await pump(
      tester,
      const SizedBox(width: 360, child: LineChart(values: [])),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('DonutChart shows legend values and drops zero slices', (
    tester,
  ) async {
    await pump(
      tester,
      const SizedBox(
        width: 360,
        child: DonutChart(
          slices: [
            DonutSlice('Instagram', 30),
            DonutSlice('YouTube', 20),
            DonutSlice('Facebook', 0),
          ],
        ),
      ),
    );

    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text('30 · 60%'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('20 · 40%'), findsOneWidget);
    expect(find.text('Facebook'), findsNothing);
    expect(find.text('No reels in this range'), findsNothing);

    final swatches = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(DonutChart),
            matching: find.byType(Container),
          ),
        )
        .map((box) => (box.decoration as BoxDecoration?)?.color)
        .whereType<Color>()
        .toList();
    expect(swatches, [chartPalette[0], chartPalette[1]]);
  });

  testWidgets('DonutChart says so when there is nothing to show', (
    tester,
  ) async {
    await pump(
      tester,
      const SizedBox(
        width: 360,
        child: DonutChart(
          slices: [DonutSlice('Instagram', 0), DonutSlice('YouTube', 0)],
        ),
      ),
    );

    expect(find.text('No reels in this range'), findsOneWidget);
  });
}
