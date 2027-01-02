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

  /// Newer release from GitHub, when one exists.
  AppUpdate? _update;
  bool _updating = false;
  int _updateReceived = 0;
  int _updateTotal = 0;

  late final StreamSubscription<ReelCountEvent> _events;

  /// Discards results from loads a newer load has already overtaken.
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _checkForUpdate();
    _events = widget.gateway.events.listen(
      _onEvent,
      // A platform stream error keeps the last shown state; the gateway
      // resets its cached stream so the next listener can resubscribe.
      onError: (Object error, StackTrace stackTrace) {},
    );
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
    final gen = ++_loadGen;
    try {
      final settings = await widget.gateway.getSettings();
      if (!mounted || gen != _loadGen) return;
      setState(() {
        _limit = settings.limit;
        _blockEnabled = settings.blockEnabled;
        _limitHit = settings.blockEnabled && _total >= settings.limit;
      });
    } on Object {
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
    if (event is UpdateProgressEvent) {
      if (_updating) {
        setState(() {
          _updateReceived = event.received;
          _updateTotal = event.total;
        });
      }
      return;
    }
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
      case BlockStateEvent(:final blocked):
        // The five-minute dismissal (or a lock ending) emits this; without
        // it the Today card kept claiming the limit was being enforced.
        setState(() => _limitHit = blocked && _blockEnabled);
      case UpdateProgressEvent():
        break;
    }
  }

  /// Silent check: offline or rate-limited phones just show no banner.
  Future<void> _checkForUpdate() async {
    try {
      final update = await widget.gateway.checkForUpdate();
      if (!mounted) return;
      setState(() => _update = update);
    } on Object {
      // Keep any banner already shown; the next refresh tries again.
    }
  }

  /// Downloads the APK in the app and then opens Android's installer.
  Future<void> _startUpdate() async {
    final update = _update;
    if (update == null || _updating) return;
    setState(() {
      _updating = true;
      _updateReceived = 0;
      _updateTotal = update.sizeBytes;
    });
    try {
      await widget.gateway.downloadUpdate(update);
    } on Object {
      // Includes Error subtypes (for example a TypeError from the channel),
      // which `on Exception` would miss and leave the button stuck forever.
      if (!mounted) return;
      setState(() => _updating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not download the update. Check your connection and try '
            'again.',
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    try {
      final started = await widget.gateway.installUpdate();
      if (!mounted) return;
      setState(() => _updating = false);
      if (!started) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Allow "Install unknown apps" for ReelCount, then tap Update '
              'again.',
            ),
            backgroundColor: AppColors.card,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on Object {
      if (!mounted) return;
      setState(() => _updating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open the installer for the downloaded update.',
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _load() async {
    final gen = ++_loadGen;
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

      if (!mounted || gen != _loadGen) return;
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
    } on ParallelWaitError<Object?, Object?> catch (error) {
      // A record wait wraps any one failure in this Error type; unwrap it so
      // the native message reaches the banner instead of a generic one.
      if (!mounted || gen != _loadGen) return;
      // ParallelWaitError's errors are typed per wait arity; read loosely.
      Object? rawErrors;
      try {
        rawErrors = (error as dynamic).errors;
      } on Object {
        rawErrors = null;
      }
      final causes = rawErrors is Iterable
          ? rawErrors.whereType<PlatformException>().toList()
          : const <PlatformException>[];
      setState(
        () => _error = causes.isEmpty
            ? 'Could not read the counter.'
            : (causes.first.message ?? 'Could not read the counter.'),
      );
    } on Object {
      if (!mounted || gen != _loadGen) return;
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
    } on Object {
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
      onRefresh: () async {
        await _load();
        await _checkForUpdate();
      },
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
          if (_update != null) ...[
            _UpdateCard(
              update: _update!,
              updating: _updating,
              received: _updateReceived,
              total: _updateTotal,
              onUpdate: _startUpdate,
            ),
            const SizedBox(height: Spacing.md),
          ],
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

/// Shown on Today when the repository has a newer release.
class _UpdateCard extends StatelessWidget {
  const _UpdateCard({
    required this.update,
    required this.updating,
    required this.received,
    required this.total,
    required this.onUpdate,
  });

  final AppUpdate update;
  final bool updating;
  final int received;
  final int total;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final known = total > 0;
    final percent = known ? ((received * 100) ~/ total).clamp(0, 100) : 0;
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.successBackground,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Update available · v${update.version}',
            style: const TextStyle(
              color: AppColors.successText,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          Text(
            updating
                ? (known
                      ? 'Downloading update… $percent%'
                      : 'Downloading update…')
                : 'New version from GitHub. Downloads in the app, then Android '
                      'asks to install.',
            style: const TextStyle(
              color: AppColors.successText,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (updating) ...[
            const SizedBox(height: Spacing.sm),
            LinearProgressIndicator(
              value: known && received > 0 ? received / total : null,
              color: AppColors.accent,
              backgroundColor: AppColors.successSoft,
              semanticsLabel: 'Update download progress',
            ),
          ] else ...[
            const SizedBox(height: Spacing.sm),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onUpdate,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Radii.button),
                  ),
                ),
                child: Text(
                  'Update to v${update.version}',
                  style: const TextStyle(
                    color: AppColors.onAccent,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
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
