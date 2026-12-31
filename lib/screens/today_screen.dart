import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/theme/app_theme.dart';
import 'package:reelcount/utils/streak.dart';
import 'package:reelcount/widgets/app_icon.dart';
import 'package:reelcount/widgets/counter_card.dart';
import 'package:reelcount/widgets/limit_sheet.dart';

/// Today tab: count, limit, brain state, streak and per-app counts.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.gateway, this.isActive = true});

  final ReelCountGateway gateway;

  /// True while this tab is the visible one.
  final bool isActive;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int _total = 0;
  Map<String, int> _perApp = const {};
  List<TrackedAppInfo>? _apps;
  int _limit = ReelCountSettings.defaults.limit;
  bool _blockEnabled = false;
  bool _accessibilityOn = true;
  bool _limitHit = false;
  int _streak = 0;
  String? _error;
  bool _pendingRefresh = false;

  late final StreamSubscription<ReelCountEvent> _events;

  @override
  void initState() {
    super.initState();
    _load();
    _events = widget.gateway.events.listen(_onEvent);
  }

  @override
  void didUpdateWidget(TodayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      if (_pendingRefresh) {
        _pendingRefresh = false;
        _load();
      } else {
        _reloadSettings();
      }
    }
  }

  /// Refreshes the limit and block switch after a change made in Settings.
  Future<void> _reloadSettings() async {
    try {
      final settings = await widget.gateway.getSettings();
      if (!mounted) return;
      setState(() {
        _limit = settings.limit;
        _blockEnabled = settings.blockEnabled;
        _limitHit = settings.blockEnabled && _total >= settings.limit;
      });
    } on Exception {
      // Keep the current values if the reload fails.
    }
  }

  @override
  void dispose() {
    _events.cancel();
    super.dispose();
  }

  void _onEvent(ReelCountEvent event) {
    if (!mounted) return;
    // Hidden tabs do not rebuild; they catch up when they become visible.
    if (!widget.isActive) {
      _pendingRefresh = true;
      return;
    }
    switch (event) {
      case ReelCountedEvent(:final total, :final perApp):
        setState(() {
          _total = total;
          _perApp = perApp;
          _limitHit = _blockEnabled && total >= _limit;
        });
      case LimitReachedEvent():
        setState(() => _limitHit = true);
      case BlockStateEvent():
        break;
    }
  }

  Future<void> _load() async {
    try {
      final gateway = widget.gateway;
      final (total, counts, settings, enabled, apps, days) = await (
        gateway.getTodayCount(),
        gateway.getPerAppCounts(),
        gateway.getSettings(),
        gateway.isAccessibilityServiceEnabled(),
        gateway.getTrackedApps(refresh: true),
        gateway.getDailyTotals(8),
      ).wait;

      if (!mounted) return;
      setState(() {
        _total = total;
        _perApp = counts;
        _apps = apps;
        _limit = settings.limit;
        _blockEnabled = settings.blockEnabled;
        _accessibilityOn = enabled;
        _limitHit = settings.blockEnabled && total >= settings.limit;
        // Yesterday backwards: today is not over yet.
        _streak = hasCounts(days) ? goodDayStreak(days, settings.limit) : 0;
        _error = null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message ?? 'Could not read the counter.');
    } on ParallelWaitError<Object?, Object?> {
      // A record wait wraps any one failure in this async Error type.
      if (!mounted) return;
      setState(() => _error = 'Could not read the counter.');
    } on Exception {
      if (!mounted) return;
      setState(() => _error = 'Could not read the counter.');
    }
  }

  /// Opens a sheet so the limit can be changed from this screen.
  Future<void> _editLimit() async {
    final limit = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.card,
      builder: (context) => LimitSheet(initialLimit: _limit),
    );
    if (limit == null || !mounted || limit == _limit) return;

    try {
      await widget.gateway.setLimit(limit);
      if (!mounted) return;
      setState(() {
        _limit = limit;
        _limitHit = _blockEnabled && _total >= limit;
      });
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save the limit.'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = brainState(_total);
    // Only apps that are installed: a row for an app the user does not have is
    // noise, and the counts for it are always zero.
    final rows = [
      for (final app in _apps ?? const <TrackedAppInfo>[])
        (name: app.name, icon: app.icon, count: _perApp[app.pkg] ?? 0),
    ]..sort((a, b) => b.count.compareTo(a.count));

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
          if (_error != null)
            WarningBanner(_error!, onRetry: _load)
          else if (!_accessibilityOn)
            const WarningBanner(
              'Accessibility Service is off, so nothing is being counted right '
              'now. Open Settings, then Permissions, to turn it back on.',
            ),
          CounterCard(
            total: _total,
            limit: _limit,
            limitHit: _limitHit,
            streak: _streak,
            state: state,
            onEditLimit: _editLimit,
          ),
          const SizedBox(height: Spacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Per app'),
                const SizedBox(height: Spacing.sm),
                if (_apps != null && rows.isEmpty)
                  const Text(
                    'No supported app found on this phone.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                for (final row in rows)
                  _AppCountRow(
                    key: ValueKey<String>(row.name),
                    name: row.name,
                    icon: row.icon,
                    count: row.count,
                  ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          const Text(
            'Counted on this device only. Pull down to refresh.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _AppCountRow extends StatelessWidget {
  const _AppCountRow({
    super.key,
    required this.name,
    required this.icon,
    required this.count,
  });

  final String name;
  final Uint8List? icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Spacing.sm + 2),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          AppIcon(name: name, icon: icon, size: 24),
          const SizedBox(width: Spacing.sm + 2),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(color: AppColors.text, fontSize: 15),
            ),
          ),
          Text(
            '$count',
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
