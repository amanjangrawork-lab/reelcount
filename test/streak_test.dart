import 'package:flutter_test/flutter_test.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/utils/streak.dart';

List<DailyTotal> _days(List<int> totals) => [
      for (var index = 0; index < totals.length; index++)
        DailyTotal(label: '$index', total: totals[index]),
    ];

void main() {
  test('counts the days under the limit, leaving out today', () {
    // Oldest first: 120, 40, 40, 40 (today).
    final days = _days([120, 40, 40, 40]);
    expect(goodDayStreak(days, 100), 2);
  });

  test('a day at the limit ends the streak', () {
    final days = _days([40, 100, 40]);
    expect(goodDayStreak(days, 100), 0);
  });

  test('a day with no reels still counts as under the limit', () {
    final days = _days([40, 0, 40]);
    expect(goodDayStreak(days, 100), 2);
  });

  test('a single day has no streak yet', () {
    expect(goodDayStreak(_days([40]), 100), 0);
    expect(goodDayStreak(const [], 100), 0);
    expect(goodDayStreak(_days([40, 50]), 0), 0);
  });

  test('reports whether any reels were counted', () {
    expect(hasCounts(_days([0, 0])), isFalse);
    expect(hasCounts(_days([0, 3])), isTrue);
  });
}
