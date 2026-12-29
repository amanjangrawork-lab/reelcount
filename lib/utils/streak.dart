import 'package:reelcount/models/models.dart';

/// Consecutive days before today that stayed under [limit].
///
/// The last entry in [days] is today, so it is skipped: the day is not over
/// yet. A day with no reels also counts, because it is under the limit.
int goodDayStreak(List<DailyTotal> days, int limit) {
  if (days.length < 2 || limit <= 0) return 0;

  var streak = 0;
  for (var index = days.length - 2; index >= 0; index--) {
    if (days[index].total >= limit) break;
    streak++;
  }
  return streak;
}

/// True when the list holds at least one counted reel.
///
/// A fresh install has no counts, so a streak claim would be empty talk.
bool hasCounts(List<DailyTotal> days) => days.any((day) => day.total > 0);
