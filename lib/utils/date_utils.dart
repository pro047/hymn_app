class HymnDateUtils {
  static const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  /// Such as "12월 30일(수)".
  static String dayLabel(DateTime date) =>
      '${date.month}월 ${date.day}일(${_weekdays[date.weekday % 7]})';

  /// [date] without its time.
  static DateTime dayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// The service day to show first: the earliest of [dates] from today on, or
  /// the upcoming Sunday (today included) when that comes sooner.
  static DateTime firstDayToShow(Iterable<DateTime?> dates, DateTime now) {
    final today = dayOf(now);
    final daysUntilSunday = (7 - today.weekday) % 7;
    var first = DateTime(today.year, today.month, today.day + daysUntilSunday);
    for (final date in dates) {
      if (date == null) continue;
      final day = dayOf(date);
      if (!day.isBefore(today) && day.isBefore(first)) first = day;
    }
    return first;
  }

  static int weekCountInMonth(int year, int month) {
    final firstSunday = _firstSundayOfMonth(year, month);
    final lastDay = DateTime(year, month + 1, 0);
    final daysFromFirstSunday = lastDay.difference(firstSunday).inDays;
    return (daysFromFirstSunday ~/ 7) + 1;
  }

  static MonthWeek monthWeek(DateTime date) {
    final year = date.year;
    final month = date.month;
    final firstSunday = _firstSundayOfMonth(year, month);
    if (date.isBefore(firstSunday)) {
      final lastPrevDay = DateTime(year, month, 0);
      final prevMonth = lastPrevDay.month;
      final prevYear = lastPrevDay.year;
      final lastWeek = weekCountInMonth(prevYear, prevMonth);
      return MonthWeek(year: prevYear, month: prevMonth, week: lastWeek);
    }
    final daysFromFirstSunday = date.difference(firstSunday).inDays;
    final week = (daysFromFirstSunday ~/ 7) + 1;
    return MonthWeek(year: year, month: month, week: week);
  }

  static DateTime _firstSundayOfMonth(int year, int month) {
    final firstDay = DateTime(year, month, 1);
    final offset = (7 - (firstDay.weekday % 7)) % 7; // Sun=0
    return firstDay.add(Duration(days: offset));
  }
}

class MonthWeek {
  final int year;
  final int month;
  final int week;

  const MonthWeek({
    required this.year,
    required this.month,
    required this.week,
  });

  @override
  bool operator ==(Object other) {
    return other is MonthWeek &&
        other.year == year &&
        other.month == month &&
        other.week == week;
  }

  @override
  int get hashCode => Object.hash(year, month, week);
}
