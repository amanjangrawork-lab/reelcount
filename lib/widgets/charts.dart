import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:reelcount/theme/app_theme.dart';

/// Column chart for the seven day view. Bars are widgets, not paint code.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    this.height = 180,
    this.color = AppColors.accent,
  });

  final List<int> values;
  final List<String> labels;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final maxValue = values.isEmpty ? 1 : math.max(1, values.reduce(math.max));
    final summary = [
      for (var index = 0; index < values.length; index++)
        '${index < labels.length ? labels[index] : ''}: ${values[index]}',
    ].join(', ');

    return Semantics(
      container: true,
      label: 'Bar chart. $summary',
      child: Column(
        children: [
          Container(
            height: height,
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm + Spacing.xs,
              vertical: Spacing.sm + Spacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.underlay,
              borderRadius: BorderRadius.circular(Radii.small),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final value in values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.xs,
                      ),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: math.max(0.02, value / maxValue),
                          widthFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: color.withValues(
                                alpha: value == 0 ? 0.25 : 1,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.xs),
          Row(
            children: [
              for (final label in labels)
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Line chart for the thirty day view.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.values,
    this.height = 180,
    this.color = AppColors.chart,
  });

  final List<int> values;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final summary = values.isEmpty
        ? 'No data'
        : '${values.length} days, latest ${values.last}, highest '
              '${values.reduce(math.max)}';
    return Semantics(
      container: true,
      label: 'Line chart. $summary.',
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _LinePainter(values, color)),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);

  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = size.height - 12;
    const top = 12.0;
    final maxValue = values.isEmpty ? 1 : math.max(1, values.reduce(math.max));

    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      Paint()..color = AppColors.underlay,
    );

    final grid = Paint()..color = AppColors.border;
    for (final factor in [0.33, 0.66]) {
      canvas.drawLine(
        Offset(0, size.height * factor),
        Offset(size.width, size.height * factor),
        grid,
      );
    }
    canvas.drawLine(Offset(0, baseline), Offset(size.width, baseline), grid);

    if (values.isEmpty) return;

    double x(int index) => values.length > 1
        ? index * size.width / (values.length - 1)
        : size.width / 2;
    double y(int index) =>
        baseline - (values[index] / maxValue) * (baseline - top);

    final points = [for (var i = 0; i < values.length; i++) Offset(x(i), y(i))];

    final area = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      area.lineTo(point.dx, point.dy);
    }
    area
      ..lineTo(points.last.dx, baseline)
      ..lineTo(points.first.dx, baseline)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.12));

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    canvas.drawCircle(points.last, 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.color != color;
  }
}

class DonutSlice {
  const DonutSlice(this.label, this.value);

  final String label;
  final int value;
}

/// Per-app donut with a legend beside it.
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.slices, this.size = 160});

  final List<DonutSlice> slices;
  final double size;

  @override
  Widget build(BuildContext context) {
    final data = slices.where((slice) => slice.value > 0).toList();
    final total = data.fold<int>(0, (sum, slice) => sum + slice.value);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: size,
            height: size,
            child: Semantics(
              container: true,
              label: data.isEmpty
                  ? 'Donut chart. No reels in this range.'
                  : 'Donut chart. ${data.map((slice) => '${slice.label}: ${slice.value}').join(', ')}.',
              child: CustomPaint(painter: _DonutPainter(data, total)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: Spacing.md),
              child: data.isEmpty
                  ? const Text(
                      'No reels in this range',
                      style: TextStyle(color: AppColors.muted, fontSize: 14),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var index = 0; index < data.length; index++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Spacing.xs),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  margin: const EdgeInsets.only(
                                    right: Spacing.sm,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        chartPalette[index %
                                            chartPalette.length],
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    data[index].label,
                                    style: const TextStyle(
                                      color: AppColors.text,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${data[index].value} · ${total > 0 ? ((data[index].value * 100) ~/ total) : 0}%',
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 14,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.data, this.total);

  final List<DonutSlice> data;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.375;
    final strokeWidth = size.shortestSide * 0.1125;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    var start = -math.pi / 2;
    for (var index = 0; index < data.length; index++) {
      final sweep = (total > 0 ? data[index].value / total : 0.0) * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()
          ..color = chartPalette[index % chartPalette.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
      start += sweep;
    }

    canvas.drawCircle(center, radius * 0.73, Paint()..color = AppColors.card);
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.data != data || oldDelegate.total != total;
  }
}
