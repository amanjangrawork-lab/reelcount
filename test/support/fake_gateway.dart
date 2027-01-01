import 'dart:async';

import 'package:reelcount/models/models.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/storage/first_run.dart';

/// In-memory gateway for widget tests. Records which methods were called.
class FakeGateway implements ReelCountGateway {
  int todayCount = 0;
  Map<String, int> perAppCounts = <String, int>{};
  List<TrackedAppInfo> trackedAppList = const [
    TrackedAppInfo(pkg: 'com.instagram.android', name: 'Instagram'),
    TrackedAppInfo(pkg: 'com.google.android.youtube', name: 'YouTube'),
  ];
  List<DailyTotal> days = const [];
  RangeSummary summary = const RangeSummary(
    total: 0,
    averagePerDay: 0,
    bestDay: 0,
    perApp: {},
  );
  ReelCountSettings settings = ReelCountSettings.defaults;

  bool accessibilityEnabled = false;
  bool overlayGranted = false;
  bool notificationsEnabled = false;

  /// Release offered by [checkForUpdate]; null means the app is current.
  AppUpdate? availableUpdate;

  /// When true, `installUpdate` reports that Android opened its
  /// "install unknown apps" screen instead of the installer.
  bool installOpensSettings = false;

  /// When true, `downloadUpdate` throws.
  bool failUpdateDownload = false;

  /// When set, `downloadUpdate` waits for it, so tests can observe progress.
  Completer<void>? downloadGate;

  /// When true, every getter throws, to test the error path.
  bool fail = false;

  final List<String> calls = <String>[];

  /// End time saved by the last `setAllDayLockUntil` call.
  int? lastLockUntil;
  final StreamController<ReelCountEvent> _events =
      StreamController<ReelCountEvent>.broadcast();

  void addEvent(ReelCountEvent event) => _events.add(event);

  void _check() {
    if (fail) throw Exception('gateway failure');
  }

  @override
  Stream<ReelCountEvent> get events => _events.stream;

  @override
  Future<int> getTodayCount() async {
    calls.add('getTodayCount');
    _check();
    return todayCount;
  }

  @override
  Future<Map<String, int>> getPerAppCounts() async {
    calls.add('getPerAppCounts');
    _check();
    return perAppCounts;
  }

  @override
  Future<List<TrackedAppInfo>> getTrackedApps({bool refresh = false}) async {
    calls.add('getTrackedApps');
    _check();
    return trackedAppList;
  }

  @override
  Future<List<DailyTotal>> getDailyTotals(int days) async {
    calls.add('getDailyTotals');
    _check();
    return this.days;
  }

  @override
  Future<RangeSummary> getRangeSummary(int days) async {
    calls.add('getRangeSummary');
    _check();
    return summary;
  }

  @override
  Future<void> setLimit(int limit) async {
    calls.add('setLimit');
    _check();
    settings = settings.copyWith(limit: limit);
  }

  @override
  Future<void> setBlockEnabled(bool enabled) async {
    calls.add('setBlockEnabled');
    _check();
    settings = settings.copyWith(blockEnabled: enabled);
  }

  @override
  Future<void> setOverlayEnabled(bool enabled) async {
    calls.add('setOverlayEnabled');
    _check();
    settings = settings.copyWith(overlayEnabled: enabled);
  }

  @override
  Future<void> setPerAppEnabled(String pkg, bool enabled) async {
    calls.add('setPerAppEnabled');
    _check();
    settings = settings.copyWith(
      perAppEnabled: {...settings.perAppEnabled, pkg: enabled},
    );
  }

  @override
  Future<void> setAllDayLockUntil(int epochMillis) async {
    calls.add('setAllDayLockUntil');
    _check();
    lastLockUntil = epochMillis;
    settings = settings.copyWith(
      allDayLockUntil: epochMillis,
      lockedNow: epochMillis > DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<ReelCountSettings> getSettings() async {
    calls.add('getSettings');
    _check();
    return settings;
  }

  @override
  Future<bool> isAccessibilityServiceEnabled() async {
    calls.add('isAccessibilityServiceEnabled');
    _check();
    return accessibilityEnabled;
  }

  @override
  Future<void> openAccessibilitySettings() async {
    calls.add('openAccessibilitySettings');
  }

  @override
  Future<bool> isOverlayPermissionGranted() async {
    calls.add('isOverlayPermissionGranted');
    _check();
    return overlayGranted;
  }

  @override
  Future<void> requestOverlayPermission() async {
    calls.add('requestOverlayPermission');
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    calls.add('areNotificationsEnabled');
    _check();
    return notificationsEnabled;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    calls.add('requestNotificationPermission');
    if (notificationsEnabled) return true;
    notificationsEnabled = true;
    return true;
  }

  @override
  Future<AppUpdate?> checkForUpdate() async {
    calls.add('checkForUpdate');
    _check();
    return availableUpdate;
  }

  @override
  Future<void> downloadUpdate(AppUpdate update) async {
    calls.add('downloadUpdate');
    await downloadGate?.future;
    if (failUpdateDownload) throw Exception('download failure');
  }

  @override
  Future<bool> installUpdate() async {
    calls.add('installUpdate');
    _check();
    return !installOpensSettings;
  }
}

/// In-memory first-run flags for widget tests.
class MemoryFirstRunStore implements FirstRunStore {
  MemoryFirstRunStore({this.consent = false, this.onboarded = false});

  bool consent;
  bool onboarded;

  /// When true, reads throw, to test the failure path.
  bool failReads = false;

  @override
  Future<bool> hasAcceptedConsent() async {
    if (failReads) throw Exception('prefs failure');
    return consent;
  }

  @override
  Future<void> acceptConsent() async {
    consent = true;
  }

  @override
  Future<bool> hasFinishedOnboarding() async {
    if (failReads) throw Exception('prefs failure');
    return onboarded;
  }

  @override
  Future<void> finishOnboarding() async {
    onboarded = true;
  }
}
