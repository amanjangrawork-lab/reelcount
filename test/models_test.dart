import 'package:flutter_test/flutter_test.dart';
import 'package:reelcount/models/models.dart';

void main() {
  group('DailyTotal', () {
    test('reads the native map', () {
      final day = DailyTotal.fromMap({'label': '13', 'total': 42});
      expect(day.label, '13');
      expect(day.total, 42);
    });

    test('falls back to zero for a missing or wrong total', () {
      expect(DailyTotal.fromMap(const <Object?, Object?>{}).total, 0);
      expect(DailyTotal.fromMap({'label': 7, 'total': 'many'}).total, 0);
      expect(DailyTotal.fromMap({'label': 7}).label, '7');
    });
  });

  group('RangeSummary', () {
    test('reads the native map', () {
      final summary = RangeSummary.fromMap({
        'total': 1200,
        'averagePerDay': 40,
        'bestDay': 90,
        'perApp': {
          'com.instagram.android': 900,
          'com.google.android.youtube': 300,
        },
      });

      expect(summary.total, 1200);
      expect(summary.averagePerDay, 40);
      expect(summary.bestDay, 90);
      expect(summary.perApp['com.instagram.android'], 900);
    });

    test('ignores junk fields instead of throwing', () {
      final summary = RangeSummary.fromMap({
        'total': 'x',
        'averagePerDay': null,
        'bestDay': 3.9,
        'perApp': 'not a map',
      });

      expect(summary.total, 0);
      expect(summary.averagePerDay, 0);
      expect(summary.bestDay, 3);
      expect(summary.perApp, isEmpty);
    });
  });

  group('ReelCountSettings', () {
    test('a missing map reads as the defaults', () {
      final settings = ReelCountSettings.fromMap(const <Object?, Object?>{});

      expect(settings.limit, ReelCountSettings.defaults.limit);
      expect(settings.blockEnabled, isFalse);
      expect(settings.overlayEnabled, isTrue);
      expect(settings.isAppEnabled('com.instagram.android'), isTrue);
    });

    test('copyWith changes only the named field', () {
      final settings = ReelCountSettings.fromMap({
        'limit': 100,
        'blockEnabled': true,
        'overlayEnabled': true,
        'allDayLockUntil': 99,
        'lockedNow': true,
        'perAppEnabled': {'com.instagram.android': false},
      });

      final changed = settings.copyWith(limit: 50);

      expect(changed.limit, 50);
      expect(changed.blockEnabled, isTrue);
      expect(changed.allDayLockUntil, 99);
      expect(changed.isAppEnabled('com.instagram.android'), isFalse);
    });
  });

  group('events', () {
    test('maps a limit reached payload', () {
      final event = eventFromPlatform({'event': 'limitReached', 'total': 100});
      expect(event, isA<LimitReachedEvent>());
      expect((event as LimitReachedEvent).total, 100);
    });

    test('maps a block state payload', () {
      final event = eventFromPlatform({
        'event': 'blockStateChanged',
        'blocked': true,
      });
      expect(event, isA<BlockStateEvent>());
      expect((event as BlockStateEvent).blocked, isTrue);
    });

    test('drops counters that are not numbers', () {
      final event = eventFromPlatform({
        'event': 'reelCounted',
        'total': '12',
        'perApp': {
          'com.instagram.android': 12,
          'com.google.android.youtube': 'x',
        },
      }) as ReelCountedEvent;

      expect(event.total, 0);
      expect(event.perApp['com.instagram.android'], 12);
      expect(event.perApp['com.google.android.youtube'], 0);
    });

    test('a map without an event name is ignored', () {
      expect(eventFromPlatform(const <Object?, Object?>{}), isNull);
      expect(eventFromPlatform(null), isNull);
      expect(eventFromPlatform(42), isNull);
    });
  });
}
