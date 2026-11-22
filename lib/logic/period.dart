// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:intl/intl.dart';

/// A money period runs from salary day to the day before the next salary day.
/// Salary day 31 in a 30-day month falls on the last day of that month.
class Period {
  const Period(this.start, this.end);
  final DateTime start; // inclusive, 00:00
  final DateTime end; // exclusive, 00:00 of next period's start

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  static DateTime _onDay(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > last ? last : day);
  }

  static Period containing(DateTime t, int salaryDay) {
    final d = salaryDay.clamp(1, 31);
    var start = _onDay(t.year, t.month, d);
    if (t.isBefore(start)) start = _onDay(t.year, t.month - 1, d);
    final end = _onDay(start.year, start.month + 1, d);
    return Period(start, end);
  }

  Period shift(int by, int salaryDay) {
    var p = this;
    for (var i = 0; i < by.abs(); i++) {
      p = by > 0
          ? Period.containing(p.end, salaryDay)
          : Period.containing(p.start.subtract(const Duration(days: 1)), salaryDay);
    }
    return p;
  }

  DateTime get lastDay => end.subtract(const Duration(days: 1));

  int daysLeft(DateTime now) {
    if (!contains(now)) return 0;
    final today = DateTime(now.year, now.month, now.day);
    return end.difference(today).inDays;
  }

  String get label {
    final f = DateFormat('d MMM');
    return start.day == 1 && lastDay.month == start.month
        ? DateFormat('MMMM y').format(start)
        : '${f.format(start)} – ${f.format(lastDay)}';
  }

  @override
  bool operator ==(Object other) => other is Period && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
