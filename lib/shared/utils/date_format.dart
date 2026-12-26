const kMonthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

bool isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

String groupLabelForDate(DateTime date) {
  final now = DateTime.now();
  if (isSameDay(date, now)) return 'Today';
  if (isSameDay(date, now.subtract(const Duration(days: 1)))) {
    return 'Yesterday';
  }
  return '${kMonthNames[date.month - 1]} ${date.day}';
}

bool isWithinLastDays(DateTime date, int days) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final startOfDate = DateTime(date.year, date.month, date.day);
  final diff = today.difference(startOfDate).inDays;
  return diff >= 0 && diff < days;
}

bool isSameMonth(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month;
}

String formatTime12h(DateTime time) {
  final hour24 = time.hour;
  final period = hour24 >= 12 ? 'PM' : 'AM';
  var hour12 = hour24 % 12;
  if (hour12 == 0) hour12 = 12;
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour12:$minute $period';
}
