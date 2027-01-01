import 'package:flutter/services.dart';
import 'package:reelcount/models/models.dart';

/// Every native call the UI needs.
///
/// Screens take this interface, so widget tests use a fake instead of the
/// platform channel.
abstract interface class ReelCountGateway {
  /// Broadcast stream of counted reels, limit hits and block state changes.
  Stream<ReelCountEvent> get events;

  Future<int> getTodayCount();

  Future<Map<String, int>> getPerAppCounts();

  /// Supported apps installed on this phone, with icons.
  Future<List<TrackedAppInfo>> getTrackedApps({bool refresh = false});

  Future<List<DailyTotal>> getDailyTotals(int days);

  Future<RangeSummary> getRangeSummary(int days);

  Future<void> setLimit(int limit);

  Future<void> setBlockEnabled(bool enabled);

  Future<void> setOverlayEnabled(bool enabled);

  Future<void> setPerAppEnabled(String pkg, bool enabled);

  Future<void> setAllDayLockUntil(int epochMillis);

  Future<ReelCountSettings> getSettings();

  Future<bool> isAccessibilityServiceEnabled();

  Future<void> openAccessibilitySettings();

  Future<bool> isOverlayPermissionGranted();

  Future<void> requestOverlayPermission();

  Future<bool> areNotificationsEnabled();

  /// Shows the Android 13+ permission dialog and returns the answer.
  Future<bool> requestNotificationPermission();

  /// Newer release in the repository, or null when this build is current.
  Future<AppUpdate?> checkForUpdate();

  /// Downloads the update APK; progress arrives as [UpdateProgressEvent]s.
  Future<void> downloadUpdate(AppUpdate update);

  /// Opens Android's installer. False means Android opened the "install
  /// unknown apps" screen first and the user must allow it, then tap again.
  Future<bool> installUpdate();
}

/// Dart side of `ReelCountBridge.kt`.
///
/// One method channel for the calls the React Native module exposed, and one
/// event channel that replaces the three device events.
class NativeReelCountGateway implements ReelCountGateway {
  NativeReelCountGateway({
    this.methodChannel = _defaultMethods,
    this.eventChannel = _defaultEvents,
  });

  static const MethodChannel _defaultMethods = MethodChannel(
    'com.reelcount/native',
  );
  static const EventChannel _defaultEvents = EventChannel(
    'com.reelcount/events',
  );

  /// Shared instance for the app. Tests build their own fake gateway.
  static final NativeReelCountGateway instance = NativeReelCountGateway();

  final MethodChannel methodChannel;
  final EventChannel eventChannel;

  Stream<ReelCountEvent>? _eventStream;
  Future<List<TrackedAppInfo>>? _trackedApps;

  @override
  Stream<ReelCountEvent> get events {
    return _eventStream ??= eventChannel
        .receiveBroadcastStream()
        .map<ReelCountEvent?>(eventFromPlatform)
        .where((ReelCountEvent? event) => event != null)
        .cast<ReelCountEvent>();
  }

  @override
  Future<int> getTodayCount() async {
    final value = await methodChannel.invokeMethod<int>('getTodayCount');
    return value ?? 0;
  }

  @override
  Future<Map<String, int>> getPerAppCounts() async {
    final raw = await methodChannel.invokeMethod<Object?>('getPerAppCounts');
    if (raw is! Map<Object?, Object?>) return <String, int>{};
    return {
      for (final entry in raw.entries)
        entry.key.toString(): entry.value is num
            ? (entry.value as num).toInt()
            : 0,
    };
  }

  @override
  Future<List<TrackedAppInfo>> getTrackedApps({bool refresh = false}) {
    if (refresh) _trackedApps = null;
    return _trackedApps ??= _loadTrackedApps();
  }

  Future<List<TrackedAppInfo>> _loadTrackedApps() async {
    try {
      final raw = await methodChannel.invokeMethod<Object?>('getTrackedApps');
      if (raw is List<Object?>) {
        return [
          for (final entry in raw.whereType<Map<Object?, Object?>>())
            TrackedAppInfo(
              pkg: entry['pkg'].toString(),
              name: (entry['name'] ?? entry['pkg']).toString(),
              icon: entry['icon'] is Uint8List
                  ? entry['icon'] as Uint8List
                  : null,
            ),
        ];
      }
    } on Exception {
      // Fall through to the known names so the screen is never empty.
    }
    return [
      for (final app in trackedApps)
        TrackedAppInfo(pkg: app.pkg, name: app.name),
    ];
  }

  @override
  Future<List<DailyTotal>> getDailyTotals(int days) async {
    final raw = await methodChannel.invokeMethod<Object?>('getDailyTotals', {
      'days': days,
    });
    if (raw is! List<Object?>) return const <DailyTotal>[];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(DailyTotal.fromMap)
        .toList(growable: false);
  }

  @override
  Future<RangeSummary> getRangeSummary(int days) async {
    final raw = await methodChannel.invokeMethod<Object?>('getRangeSummary', {
      'days': days,
    });
    return RangeSummary.fromMap(raw is Map<Object?, Object?> ? raw : const {});
  }

  @override
  Future<void> setLimit(int limit) =>
      methodChannel.invokeMethod<void>('setLimit', {'limit': limit});

  @override
  Future<void> setBlockEnabled(bool enabled) =>
      methodChannel.invokeMethod<void>('setBlockEnabled', {'enabled': enabled});

  @override
  Future<void> setOverlayEnabled(bool enabled) => methodChannel
      .invokeMethod<void>('setOverlayEnabled', {'enabled': enabled});

  @override
  Future<void> setPerAppEnabled(String pkg, bool enabled) => methodChannel
      .invokeMethod<void>('setPerAppEnabled', {'pkg': pkg, 'enabled': enabled});

  @override
  Future<void> setAllDayLockUntil(int epochMillis) => methodChannel
      .invokeMethod<void>('setAllDayLockUntil', {'epochMillis': epochMillis});

  @override
  Future<ReelCountSettings> getSettings() async {
    final raw = await methodChannel.invokeMethod<Object?>('getSettings');
    if (raw is Map<Object?, Object?>) {
      return ReelCountSettings.fromMap(raw);
    }
    return ReelCountSettings.defaults;
  }

  @override
  Future<bool> isAccessibilityServiceEnabled() async {
    final value = await methodChannel.invokeMethod<bool>(
      'isAccessibilityServiceEnabled',
    );
    return value ?? false;
  }

  @override
  Future<void> openAccessibilitySettings() =>
      methodChannel.invokeMethod<void>('openAccessibilitySettings');

  @override
  Future<bool> isOverlayPermissionGranted() async {
    final value = await methodChannel.invokeMethod<bool>(
      'isOverlayPermissionGranted',
    );
    return value ?? false;
  }

  @override
  Future<void> requestOverlayPermission() =>
      methodChannel.invokeMethod<void>('requestOverlayPermission');

  @override
  Future<bool> areNotificationsEnabled() async {
    final value = await methodChannel.invokeMethod<bool>(
      'areNotificationsEnabled',
    );
    return value ?? false;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    final value = await methodChannel.invokeMethod<bool>(
      'requestNotificationPermission',
    );
    return value ?? false;
  }

  @override
  Future<AppUpdate?> checkForUpdate() async {
    final raw = await methodChannel.invokeMethod<Object?>('checkForUpdate');
    if (raw is Map<Object?, Object?>) return AppUpdate.fromMap(raw);
    return null;
  }

  @override
  Future<void> downloadUpdate(AppUpdate update) =>
      methodChannel.invokeMethod<void>('downloadUpdate', {
        'url': update.apkUrl,
        'version': update.version,
        'sizeBytes': update.sizeBytes,
      });

  @override
  Future<bool> installUpdate() async {
    final value = await methodChannel.invokeMethod<bool>('installUpdate');
    return value ?? false;
  }
}
