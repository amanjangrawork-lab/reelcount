import 'dart:typed_data';

/// Known supported packages with fallback labels.
///
/// The native source of truth for packages, labels and view ids is
/// `android/.../util/TrackedApps.kt`.
class TrackedApp {
  const TrackedApp(this.pkg, this.name);

  final String pkg;
  final String name;
}

const List<TrackedApp> trackedApps = [
  TrackedApp('com.instagram.android', 'Instagram'),
  TrackedApp('com.google.android.youtube', 'YouTube'),
  TrackedApp('com.facebook.katana', 'Facebook'),
  TrackedApp('com.snapchat.android', 'Snapchat'),
];

/// One tracker row: a supported app that is installed on this phone.
class TrackedAppInfo {
  const TrackedAppInfo({required this.pkg, required this.name, this.icon});

  final String pkg;

  /// The label the launcher shows, so it follows the phone language.
  final String name;

  /// PNG bytes of the app icon; null when the icon could not be read.
  final Uint8List? icon;
}

/// One update offered by the repository's latest GitHub release.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.apkUrl,
    required this.sizeBytes,
  });

  final String version;
  final String apkUrl;
  final int sizeBytes;

  factory AppUpdate.fromMap(Map<Object?, Object?> map) {
    return AppUpdate(
      version: (map['version'] ?? '').toString(),
      apkUrl: (map['apkUrl'] ?? '').toString(),
      sizeBytes: _int(map['sizeBytes']),
    );
  }
}

// Platform maps arrive loosely typed, so every field goes through these.
int _int(Object? value) =>
    value is int ? value : (value is num ? value.toInt() : 0);
bool _bool(Object? value) => value == true;

Map<String, int> _counts(Object? raw) {
  if (raw is! Map<Object?, Object?>) return const {};
  return {
    for (final entry in raw.entries)
      if (entry.key is String && (entry.key as String).isNotEmpty)
        entry.key as String: _int(entry.value),
  };
}

/// One day of the chart range: its label and its count.
class DailyTotal {
  const DailyTotal({required this.label, required this.total});

  final String label;
  final int total;

  factory DailyTotal.fromMap(Map<Object?, Object?> map) {
    return DailyTotal(
      label: (map['label'] ?? '').toString(),
      total: _int(map['total']),
    );
  }
}

/// Totals across a range, used by the stats cards.
class RangeSummary {
  const RangeSummary({
    required this.total,
    required this.averagePerDay,
    required this.bestDay,
    required this.perApp,
  });

  final int total;
  final int averagePerDay;
  final int bestDay;
  final Map<String, int> perApp;

  factory RangeSummary.fromMap(Map<Object?, Object?> map) {
    return RangeSummary(
      total: _int(map['total']),
      averagePerDay: _int(map['averagePerDay']),
      bestDay: _int(map['bestDay']),
      perApp: _counts(map['perApp']),
    );
  }
}

/// Settings pushed by the native layer.
class ReelCountSettings {
  const ReelCountSettings({
    required this.limit,
    required this.blockEnabled,
    required this.overlayEnabled,
    required this.allDayLockUntil,
    required this.lockedNow,
    required this.perAppEnabled,
  });

  /// What the app shows when the native layer has no settings yet.
  static const ReelCountSettings defaults = ReelCountSettings(
    limit: 100,
    blockEnabled: false,
    overlayEnabled: true,
    allDayLockUntil: 0,
    lockedNow: false,
    perAppEnabled: {},
  );

  final int limit;
  final bool blockEnabled;
  final bool overlayEnabled;
  final int allDayLockUntil;
  final bool lockedNow;
  final Map<String, bool> perAppEnabled;

  /// Apps are counted unless the user turns them off.
  bool isAppEnabled(String pkg) => perAppEnabled[pkg] ?? true;

  factory ReelCountSettings.fromMap(Map<Object?, Object?> map) {
    final rawToggles = map['perAppEnabled'];
    // A partial map must fall back to defaults field by field: a missing
    // limit used to parse as 0, which made every screen think the daily
    // limit had already been hit.
    final parsedLimit = _int(map['limit']);
    return ReelCountSettings(
      limit: parsedLimit > 0 ? parsedLimit : defaults.limit,
      blockEnabled: _bool(map['blockEnabled']),
      overlayEnabled: map.containsKey('overlayEnabled')
          ? _bool(map['overlayEnabled'])
          : defaults.overlayEnabled,
      allDayLockUntil: _int(map['allDayLockUntil']),
      lockedNow: _bool(map['lockedNow']),
      perAppEnabled: {
        if (rawToggles is Map<Object?, Object?>)
          for (final entry in rawToggles.entries)
            if (entry.key is String && (entry.key as String).isNotEmpty)
              entry.key as String: _bool(entry.value),
      },
    );
  }

  ReelCountSettings copyWith({
    int? limit,
    bool? blockEnabled,
    bool? overlayEnabled,
    int? allDayLockUntil,
    bool? lockedNow,
    Map<String, bool>? perAppEnabled,
  }) {
    return ReelCountSettings(
      limit: limit ?? this.limit,
      blockEnabled: blockEnabled ?? this.blockEnabled,
      overlayEnabled: overlayEnabled ?? this.overlayEnabled,
      allDayLockUntil: allDayLockUntil ?? this.allDayLockUntil,
      lockedNow: lockedNow ?? this.lockedNow,
      perAppEnabled: perAppEnabled ?? this.perAppEnabled,
    );
  }
}

/// Events pushed by the native layer over the event channel.
sealed class ReelCountEvent {
  const ReelCountEvent();
}

final class ReelCountedEvent extends ReelCountEvent {
  const ReelCountedEvent(this.total, this.perApp);

  final int total;
  final Map<String, int> perApp;
}

final class LimitReachedEvent extends ReelCountEvent {
  const LimitReachedEvent(this.total);

  final int total;
}

final class BlockStateEvent extends ReelCountEvent {
  const BlockStateEvent(this.blocked);

  final bool blocked;
}

/// Download progress of an in-app update, in bytes.
final class UpdateProgressEvent extends ReelCountEvent {
  const UpdateProgressEvent(this.received, this.total);

  final int received;
  final int total;
}

/// Maps one platform event map to a typed event; null when unknown.
ReelCountEvent? eventFromPlatform(Object? raw) {
  if (raw is! Map<Object?, Object?>) return null;
  return switch (raw['event']) {
    'reelCounted' => ReelCountedEvent(
      _int(raw['total']),
      _counts(raw['perApp']),
    ),
    'limitReached' => LimitReachedEvent(_int(raw['total'])),
    'blockStateChanged' => BlockStateEvent(_bool(raw['blocked'])),
    'updateProgress' => UpdateProgressEvent(
      _int(raw['received']),
      _int(raw['total']),
    ),
    _ => null,
  };
}
