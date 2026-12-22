/// Returns [date] advanced by [months] calendar months.
///
/// If the target month has fewer days than the source date, the day is
/// clamped to the target month's last day (for example, January 31 + 1 month
/// becomes February 28 or 29).
DateTime addCalendarMonths(DateTime date, int months) {
  final targetMonthIndex = date.month - 1 + months;
  final targetYear = date.year + targetMonthIndex ~/ 12;
  final targetMonth = targetMonthIndex % 12 + 1;
  final lastDay = DateTime(targetYear, targetMonth + 1, 0).day;
  final day = date.day > lastDay ? lastDay : date.day;
  return DateTime(
    targetYear,
    targetMonth,
    day,
    date.hour,
    date.minute,
    date.second,
    date.millisecond,
    date.microsecond,
  );
}
