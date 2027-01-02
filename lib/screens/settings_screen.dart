import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/theme/app_theme.dart';
import 'package:reelcount/widgets/app_icon.dart';

class _LockPreset {
  const _LockPreset(this.label, this.minutes);

  final String label;
  final int minutes;
}

const List<_LockPreset> _lockPresets = [
  _LockPreset('Off', 0),
  _LockPreset('30 min', 30),
  _LockPreset('1 h', 60),
  _LockPreset('4 h', 240),
  _LockPreset('Rest of day', -1),
];

/// The lock line. It shows the time left to the second, so it moves while the
/// screen is open.
String _lockLabel(ReelCountSettings settings) {
  if (!settings.lockedNow) return 'Not locked';

  final remaining = Duration(
    milliseconds:
        settings.allDayLockUntil - DateTime.now().millisecondsSinceEpoch,
  );
  if (remaining.isNegative) return 'Not locked';

  String two(int value) => value.toString().padLeft(2, '0');
  final hours = remaining.inHours;
  final minutes = remaining.inMinutes % 60;
  final seconds = remaining.inSeconds % 60;
  return hours > 0
      ? 'Locked for $hours:${two(minutes)}:${two(seconds)}'
      : 'Locked for ${two(minutes)}:${two(seconds)}';
}

/// Settings tab: limit, toggles, apps, all-day lock and permissions.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.gateway,
    this.isActive = true,
  });

  final ReelCountGateway gateway;

  /// True while this tab is the visible one.
  final bool isActive;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ReelCountSettings? _settings;
  int _sliderValue = ReelCountSettings.defaults.limit;
  bool? _accessibilityOn;
  bool? _overlayOn;
  bool? _notificationsOn;
  List<TrackedAppInfo>? _apps;

  /// The lock preset that matches the stored lock, if any.
  int? _activeMinutes;

  /// Only set when the screen could not load at all.
  String? _error;

  /// Repaints the lock countdown once a second while the lock is on.
  Timer? _lockTimer;

  /// Discards results from loads a newer load has already overtaken.
  int _loadGen = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Permissions granted in system Settings (and limits changed on Today)
    // must show up when the user comes back to this tab.
    if (!oldWidget.isActive && widget.isActive) {
      _load();
    } else if (oldWidget.isActive && !widget.isActive) {
      _lockTimer?.cancel();
      _lockTimer = null;
    }
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    super.dispose();
  }

  /// Starts the countdown timer when a lock is on, stops it otherwise.
  /// Paused while the tab is hidden so nothing repaints off-screen.
  void _syncLockTimer(ReelCountSettings settings) {
    if (!settings.lockedNow || !widget.isActive) {
      _lockTimer?.cancel();
      _lockTimer = null;
      return;
    }
    _lockTimer ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    final settings = _settings;
    if (settings == null || !settings.lockedNow) {
      _lockTimer?.cancel();
      _lockTimer = null;
      return;
    }
    // The lock ran out: reload so the chips and the label tell the truth.
    // _load is single-flight, so a slow reload cannot be re-fired every
    // second by this timer.
    if (settings.allDayLockUntil <= DateTime.now().millisecondsSinceEpoch) {
      _load();
      return;
    }
    if (mounted) setState(() {});
  }

  /// Returns true when this load's result was applied (not superseded).
  Future<bool> _load() async {
    if (_loading) return false;
    _loading = true;
    final gen = ++_loadGen;
    try {
      final gateway = widget.gateway;
      final (loaded, accessibility, overlay, notifications, apps) = await (
        gateway.getSettings(),
        gateway.isAccessibilityServiceEnabled(),
        gateway.isOverlayPermissionGranted(),
        gateway.areNotificationsEnabled(),
        // Refresh so an app installed since the last visit shows up.
        gateway.getTrackedApps(refresh: true),
      ).wait;

      if (!mounted || gen != _loadGen) return false;
      setState(() {
        _settings = loaded;
        _sliderValue = loaded.limit;
        _accessibilityOn = accessibility;
        _overlayOn = overlay;
        _notificationsOn = notifications;
        _apps = apps;
        _activeMinutes = _activePreset(loaded);
        _error = null;
      });
      _syncLockTimer(loaded);
      return true;
    } on Object {
      // Covers ParallelWaitError and other Error subtypes from `.wait`.
      if (!mounted || gen != _loadGen) return false;
      setState(() => _error = 'Could not load settings.');
      return false;
    } finally {
      _loading = false;
    }
  }

  /// Maps the stored lock end time back to the chip the user pressed, so the
  /// card shows which preset is on after a restart.
  int? _activePreset(ReelCountSettings settings) {
    if (!settings.lockedNow) return 0;

    final now = DateTime.now();
    final endOfDay = DateTime(
      now.year,
      now.month,
      now.day,
      23,
      59,
      59,
      999,
    ).millisecondsSinceEpoch;
    if (settings.allDayLockUntil >= endOfDay - 1000) return -1;

    final minutes =
        ((settings.allDayLockUntil - now.millisecondsSinceEpoch) / 60000)
            .round();
    int? best;
    var bestGap = 6;
    for (final preset in _lockPresets) {
      if (preset.minutes <= 0) continue;
      final gap = (preset.minutes - minutes).abs();
      if (gap < bestGap) {
        bestGap = gap;
        best = preset.minutes;
      }
    }
    return best;
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.danger : AppColors.card,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Shows the new value at once, then saves it. A failed save reloads the
  /// stored settings so the switch cannot lie.
  Future<void> _save(
    ReelCountSettings updated,
    Future<void> Function() call,
  ) async {
    setState(() => _settings = updated);
    try {
      await call();
      if (!mounted) return;
      setState(() => _error = null);
    } on Object {
      if (!mounted) return;
      _showMessage('Could not save that setting.', isError: true);
      await _load();
    }
  }

  Future<void> _applyLock(_LockPreset preset) async {
    final now = DateTime.now();
    final until = switch (preset.minutes) {
      -1 => DateTime(
        now.year,
        now.month,
        now.day,
        23,
        59,
        59,
        999,
      ).millisecondsSinceEpoch,
      0 => 0,
      final minutes => now.millisecondsSinceEpoch + minutes * 60000,
    };

    try {
      await widget.gateway.setAllDayLockUntil(until);
      final applied = await _load();
      if (!mounted) return;
      // Only stamp the tapped preset when this load actually applied; a
      // newer load owns _activeMinutes now.
      if (applied) setState(() => _activeMinutes = preset.minutes);
      _showMessage(
        preset.minutes == 0 ? 'All-day lock is off.' : 'All-day lock is on.',
      );
    } on Object {
      if (!mounted) return;
      _showMessage('Could not save the lock.', isError: true);
    }
  }

  Future<void> _open(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      if (!mounted) return;
      _showMessage('Could not open settings.', isError: true);
    }
  }

  Future<void> _requestNotifications() async {
    try {
      final granted = await widget.gateway.requestNotificationPermission();
      if (!mounted) return;
      setState(() => _notificationsOn = granted);
    } on Object {
      if (!mounted) return;
      _showMessage('Could not ask for notification permission.', isError: true);
    }
  }

  Future<void> _revokeAccess() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revoke access'),
        content: const Text(
          'This opens Android settings where you can switch off the ReelCount '
          'Accessibility Service.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _open(widget.gateway.openAccessibilitySettings);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;

    if (settings == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? 'Loading settings…',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 14),
              ),
              if (_error != null)
                TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.md,
        Spacing.md,
        Spacing.xl,
      ),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Daily limit'),
              Text(
                '$_sliderValue reels',
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Slider(
                min: minLimit.toDouble(),
                max: maxLimit.toDouble(),
                divisions: (maxLimit - minLimit) ~/ limitStep,
                value: _sliderValue.toDouble().clamp(
                  minLimit.toDouble(),
                  maxLimit.toDouble(),
                ),
                activeColor: AppColors.accent,
                inactiveColor: AppColors.border,
                onChanged: (value) =>
                    setState(() => _sliderValue = value.round()),
                onChangeEnd: (value) {
                  final limit = clampLimit(value);
                  setState(() => _sliderValue = limit);
                  _save(
                    settings.copyWith(limit: limit),
                    () => widget.gateway.setLimit(limit),
                  );
                },
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$minLimit',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                  Text(
                    '$maxLimit',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        AppCard(
          child: Column(
            children: [
              _SwitchRow(
                title: 'Block when limit is reached',
                hint:
                    'Steps out of Reels and Shorts with a full-screen '
                    'reminder.',
                value: settings.blockEnabled,
                onChanged: (value) => _save(
                  settings.copyWith(blockEnabled: value),
                  () => widget.gateway.setBlockEnabled(value),
                ),
              ),
              const Divider(height: Spacing.md, color: AppColors.border),
              _SwitchRow(
                title: 'Floating counter',
                hint:
                    "A draggable pill with today's count. Tap it for the "
                    'per-app breakdown.',
                value: settings.overlayEnabled,
                onChanged: (value) => _save(
                  settings.copyWith(overlayEnabled: value),
                  () => widget.gateway.setOverlayEnabled(value),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Apps to count'),
              const SizedBox(height: Spacing.xs),
              const Text(
                'ReelCount counts reels and Shorts in these apps only. The list '
                'shows the apps that are on this phone.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: Spacing.xs),
              if (_apps != null && _apps!.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: Spacing.sm),
                  child: Text(
                    'No supported app found on this phone. Install Instagram, '
                    'YouTube, Facebook or Snapchat to start counting.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              for (final app in _apps ?? const <TrackedAppInfo>[])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                  child: Row(
                    children: [
                      AppIcon(name: app.name, icon: app.icon),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: Text(
                          app.name,
                          style: const TextStyle(
                            color: AppColors.text,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Switch(
                        value: settings.isAppEnabled(app.pkg),
                        activeThumbColor: AppColors.accent,
                        onChanged: (value) => _save(
                          settings.copyWith(
                            perAppEnabled: {
                              ...settings.perAppEnabled,
                              app.pkg: value,
                            },
                          ),
                          () => widget.gateway.setPerAppEnabled(app.pkg, value),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('All-day lock'),
              const SizedBox(height: Spacing.xs),
              Text(
                _lockLabel(settings),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final preset in _lockPresets)
                    _LockChip(
                      label: preset.label,
                      active: _activeMinutes == preset.minutes,
                      onTap: () => _applyLock(preset),
                    ),
                ],
              ),
              if (settings.lockedNow)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _applyLock(_lockPresets.first),
                    child: const Text(
                      'End lock now',
                      style: TextStyle(
                        color: AppColors.danger,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Permissions'),
              const SizedBox(height: Spacing.xs),
              _PermissionRow(
                label: 'Accessibility Service',
                granted: _accessibilityOn,
                actionLabel: 'Open',
                onPressed: () =>
                    _open(widget.gateway.openAccessibilitySettings),
              ),
              const Divider(height: 1, color: AppColors.border),
              _PermissionRow(
                label: 'Draw over other apps',
                granted: _overlayOn,
                actionLabel: 'Allow',
                onPressed: () => _open(widget.gateway.requestOverlayPermission),
              ),
              const Divider(height: 1, color: AppColors.border),
              _PermissionRow(
                label: 'Notifications',
                granted: _notificationsOn,
                actionLabel: 'Allow',
                onPressed: _requestNotifications,
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: _revokeAccess,
          child: const Text(
            'Revoke Accessibility access',
            style: TextStyle(
              color: AppColors.danger,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        const Text(
          'ReelCount $appVersion · GPL-3.0 · updates from GitHub',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 11),
        ),
      ],
    );
  }
}

/// A lock preset. The active one is filled so a tap gives visible feedback.
class _LockChip extends StatelessWidget {
  const _LockChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? AppColors.accent : AppColors.underlay,
        borderRadius: BorderRadius.circular(Radii.small),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.small),
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Text(
              label,
              style: TextStyle(
                color: active ? AppColors.onAccent : AppColors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One permission state with a button that opens the matching Android screen.
class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.label,
    required this.granted,
    required this.actionLabel,
    required this.onPressed,
  });

  final String label;

  /// Null while the state is still loading.
  final bool? granted;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final value = granted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.text, fontSize: 15),
            ),
          ),
          Text(
            value == null ? '…' : (value ? 'On' : 'Off'),
            style: TextStyle(
              color: value == true ? AppColors.successText : AppColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (value == false)
            TextButton(onPressed: onPressed, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: Spacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    hint,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: AppColors.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
