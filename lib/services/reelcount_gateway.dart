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

  /// Last-resort list used when the native call fails, so a screen is never
  /// empty. Never cached: the next call retries the native side.
  static final List<TrackedAppInfo> _fallbackApps = [
    for (final app in trackedApps) TrackedAppInfo(pkg: app.pkg, name: app.name),
  ];

  @override
  Stream<ReelCountEvent> get events {
    return _eventStream ??= eventChannel
        .receiveBroadcastStream()
        .map<ReelCountEvent?>(eventFromPlatform)
        .where((ReelCountEvent? event) => event != null)
        .cast<ReelCountEvent>()
        // A terminated platform stream must not poison every later listener.
        .handleError((Object error, StackTrace stackTrace) {
          _eventStream = null;
        });
  }

  @override
  Future<int> getTodayCount() async {
    final value = await methodChannel.invokeMethod<Object?>('getTodayCount');
    return value is num ? value.toInt() : 0;
  }

  @override
  Future<Map<String, int>> getPerAppCounts() async {
    final raw = await methodChannel.invokeMethod<Object?>('getPerAppCounts');
    if (raw is! Map<Object?, Object?>) return <String, int>{};
    return {
      for (final entry in raw.entries)
        if (entry.key is String && (entry.key as String).isNotEmpty)
          entry.key as String: entry.value is num
              ? (entry.value as num).toInt()
              : 0,
    };
  }

  @override
  Future<List<TrackedAppInfo>> getTrackedApps({bool refresh = false}) {
    if (refresh) _trackedApps = null;
    final cached = _trackedApps;
    if (cached != null) return cached;

    late final Future<List<TrackedAppInfo>> self;
    self = _loadTrackedApps().then(
      (apps) {
        if (apps == null) {
          // Fallback result: do not cache it, so the next call retries.
          if (identical(_trackedApps, self)) _trackedApps = null;
          return _fallbackApps;
        }
        return apps;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_trackedApps, self)) _trackedApps = null;
        return _fallbackApps;
      },
    );
    _trackedApps = self;
    return self;
  }

  /// Null when the native call failed or answered with junk.
  Future<List<TrackedAppInfo>?> _loadTrackedApps() async {
    try {
      final raw = await methodChannel.invokeMethod<Object?>('getTrackedApps');
      if (raw is List<Object?>) {
        return [
          for (final entry in raw.whereType<Map<Object?, Object?>>())
            if (entry['pkg'] is String && (entry['pkg'] as String).isNotEmpty)
              TrackedAppInfo(
                pkg: entry['pkg'] as String,
                name:
                    entry['name'] is String &&
                        (entry['name'] as String).isNotEmpty
                    ? entry['name'] as String
                    : entry['pkg'] as String,
                icon: entry['icon'] is Uint8List
                    ? entry['icon'] as Uint8List
                    : null,
              ),
        ];
      }
    } on Object {
      // Fall through: the caller swaps in the fallback list.
    }
    return null;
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

  /// Reads a boolean reply loosely: a wrong-typed native answer is `false`,
  /// not a TypeError that escapes every `on Exception` handler in the UI.
  Future<bool> _invokeBool(String method) async {
    final value = await methodChannel.invokeMethod<Object?>(method);
    return value == true;
  }

  @override
  Future<bool> isAccessibilityServiceEnabled() =>
      _invokeBool('isAccessibilityServiceEnabled');

  @override
  Future<void> openAccessibilitySettings() =>
      methodChannel.invokeMethod<void>('openAccessibilitySettings');

  @override
  Future<bool> isOverlayPermissionGranted() =>
      _invokeBool('isOverlayPermissionGranted');

  @override
  Future<void> requestOverlayPermission() =>
      methodChannel.invokeMethod<void>('requestOverlayPermission');

  @override
  Future<bool> areNotificationsEnabled() =>
      _invokeBool('areNotificationsEnabled');

  @override
  Future<bool> requestNotificationPermission() =>
      _invokeBool('requestNotificationPermission');

  @override
  Future<AppUpdate?> checkForUpdate() async {
    final raw = await methodChannel.invokeMethod<Object?>('checkForUpdate');
    if (raw is Map<Object?, Object?>) {
      final update = AppUpdate.fromMap(raw);
      // A partial map is not an update: never offer a blank version/URL.
      if (update.version.isNotEmpty && update.apkUrl.isNotEmpty) {
        return update;
      }
    }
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
  Future<bool> installUpdate() => _invokeBool('installUpdate');
}
