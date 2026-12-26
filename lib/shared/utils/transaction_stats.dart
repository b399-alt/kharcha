import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../models/mock_data.dart';
import '../models/transaction.dart';
import 'date_format.dart';

const _weekdayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

double sumAmounts(List<Transaction> ts) =>
    ts.fold(0.0, (sum, t) => sum + t.amount);

List<Transaction> transactionsOn(List<Transaction> all, DateTime day) =>
    all.where((t) => isSameDay(t.date, day)).toList();

List<Transaction> transactionsInMonth(List<Transaction> all, DateTime month) =>
    all.where((t) => isSameMonth(t.date, month)).toList();

/// The place with the highest total spend in [ts], or a placeholder when
/// there's nothing logged yet.
String topPlace(List<Transaction> ts) {
  if (ts.isEmpty) return 'No spending yet';
  final totals = <String, double>{};
  for (final t in ts) {
    totals[t.placeName] = (totals[t.placeName] ?? 0) + t.amount;
  }
  final sorted = totals.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return sorted.first.key;
}

/// Daily totals for the 7-day window ending `weeksAgo` weeks before today
/// (0 = this week including today, 1 = the same 7 days the week before).
List<WeeklyPoint> weeklyPoints(List<Transaction> all, {int weeksAgo = 0}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final windowEnd = today.subtract(Duration(days: 7 * weeksAgo));

  return List.generate(7, (i) {
    final day = windowEnd.subtract(Duration(days: 6 - i));
    final amount = sumAmounts(transactionsOn(all, day));
    return WeeklyPoint(
      label: _weekdayLabels[day.weekday - 1],
      amount: amount,
      isToday: weeksAgo == 0 && isSameDay(day, today),
    );
  });
}

Map<String, double> categoryTotals(List<Transaction> ts) {
  final totals = <String, double>{};
  for (final t in ts) {
    totals[t.category] = (totals[t.category] ?? 0) + t.amount;
  }
  return totals;
}

/// Consecutive days up to and including today (or yesterday, if nothing's
/// been logged yet today - today isn't "broken" until it actually ends)
/// that have at least one transaction.
int currentStreak(List<Transaction> all) {
  if (all.isEmpty) return 0;
  final days = all.map((t) => _dateOnly(t.date)).toSet();

  var cursor = _dateOnly(DateTime.now());
  if (!days.contains(cursor)) {
    cursor = cursor.subtract(const Duration(days: 1));
  }

  var streak = 0;
  while (days.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

/// The longest run of consecutive logged days anywhere in the history, not
/// just the current one.
int longestStreak(List<Transaction> all) {
  if (all.isEmpty) return 0;
  final days = all.map((t) => _dateOnly(t.date)).toSet().toList()..sort();

  var longest = 1;
  var run = 1;
  for (var i = 1; i < days.length; i++) {
    if (days[i].difference(days[i - 1]).inDays == 1) {
      run++;
      if (run > longest) longest = run;
    } else {
      run = 1;
    }
  }
  return longest;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Real milestone badges derived from actual usage, rather than a fixed
/// mock set - earned status changes as the user actually logs expenses.
List<BadgeInfo> computeBadges(
  List<Transaction> all, {
  required double monthlyBudget,
}) {
  final streak = currentStreak(all);
  final longest = longestStreak(all);
  final thisMonthSpent = sumAmounts(transactionsInMonth(all, DateTime.now()));
  final underBudget =
      monthlyBudget > 0 &&
      thisMonthSpent > 0 &&
      thisMonthSpent <= monthlyBudget;

  return [
    BadgeInfo(
      label: 'First Log',
      icon: FeatherIcons.checkCircle,
      earned: all.isNotEmpty,
    ),
    BadgeInfo(
      label: 'Week Warrior',
      icon: FeatherIcons.award,
      earned: streak >= 7,
    ),
    BadgeInfo(
      label: 'Budget Boss',
      icon: FeatherIcons.shield,
      earned: underBudget,
    ),
    BadgeInfo(
      label: 'Century Club',
      icon: FeatherIcons.star,
      earned: all.length >= 100,
    ),
    BadgeInfo(
      label: 'Month Master',
      icon: FeatherIcons.calendar,
      earned: longest >= 30,
    ),
  ]..sort((a, b) => (b.earned ? 1 : 0) - (a.earned ? 1 : 0));
}
