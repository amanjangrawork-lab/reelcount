import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/theme/app_theme.dart';
import 'package:reelcount/widgets/charts.dart';

/// Stats tab: 7-day bars, 30-day line and per-app donut.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.gateway, this.isActive = true});

  final ReelCountGateway gateway;

  /// True while this tab is the visible one.
  final bool isActive;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  List<DailyTotal> _week = const [];
  List<DailyTotal> _month = const [];
  List<TrackedAppInfo> _apps = const [];
  RangeSummary? _summary;
  String? _error;
  bool _pendingRefresh = false;

  late final StreamSubscription<ReelCountEvent> _events;

  /// Discards results from loads a newer load has already overtaken.
  int _loadGen = 0;

  /// Coalesces the per-reel event stream: scrolling can count several reels
  /// a second, and each full reload used to fire four native calls.
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _events = widget.gateway.events.listen((event) {
      if (event is! ReelCountedEvent) return;
      if (widget.isActive) {
        _reloadTimer?.cancel();
        _reloadTimer = Timer(const Duration(milliseconds: 600), _load);
      } else {
        _pendingRefresh = true;
      }
    }, onError: (Object error, StackTrace stackTrace) {});
  }

  @override
  void didUpdateWidget(StatsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive && _pendingRefresh) {
      _pendingRefresh = false;
      _load();
    }
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    _events.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final gen = ++_loadGen;
    try {
      final gateway = widget.gateway;
      final (week, month, summary, apps) = await (
        gateway.getDailyTotals(7),
        gateway.getDailyTotals(30),
        gateway.getRangeSummary(30),
        gateway.getTrackedApps(),
      ).wait;

      if (!mounted || gen != _loadGen) return;
      setState(() {
        _week = week;
        _month = month;
        _summary = summary;
        _apps = apps;
        _error = null;
      });
    } on Object {
      // Covers ParallelWaitError and other Error subtypes from `.wait`.
      if (!mounted || gen != _loadGen) return;
      setState(() => _error = 'Could not load stats.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final weekValues = [for (final day in _week) day.total];
    final slices = [
      for (final app in _apps)
        DonutSlice(app.name, summary?.perApp[app.pkg] ?? 0),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.accent,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.md,
          Spacing.md,
          Spacing.xl,
        ),
        children: [
          if (_error != null) WarningBanner(_error!, onRetry: _load),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Last 7 days'),
                const SizedBox(height: Spacing.sm),
                BarChart(
                  values: weekValues.isEmpty ? const [0] : weekValues,
                  labels: _week.isEmpty
                      ? const ['']
                      : [for (final day in _week) day.label],
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Last 30 days'),
                const SizedBox(height: Spacing.sm),
                LineChart(
                  values: _month.isEmpty
                      ? const [0]
                      : [for (final day in _month) day.total],
                ),
                const SizedBox(height: Spacing.sm),
                Text(
                  summary == null
                      ? 'No data yet'
                      : '${summary.total} reels · average '
                            '${summary.averagePerDay}/day · best day '
                            '${summary.bestDay}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('By app (30 days)'),
                DonutChart(slices: slices),
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          const Text(
            'Charts are drawn from the local database only. Pull down to '
            'refresh.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
