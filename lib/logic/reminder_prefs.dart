// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

/// How and when Hisaab reminds you. Saved as one setting; the defaults match how reminders
/// worked before there were settings (3 days before a bill, on the due day, 7 days before a plan ends).
///
/// Every reminder is a single one-shot alarm. Nothing repeats by itself: the app rebuilds the
/// whole list when your data or these settings change.
class ReminderPrefs {
  const ReminderPrefs({
    this.on = true,
    this.billDays = 3,
    this.dueDay = true,
    this.endDays = 7,
    this.minutes = defaultMinutes,
    this.daily = false,
    this.dailyMinutes = defaultDailyMinutes,
  });

  /// All reminders, including the ones you set on an entry.
  final bool on;

  /// Days before a bill is due.
  final int billDays;

  /// Also on the due day itself.
  final bool dueDay;

  /// Days before a plan that won't renew ends.
  final int endDays;

  /// Time of day for bill reminders, in minutes after midnight.
  final int minutes;

  /// "Log today's spends" nudge.
  final bool daily;
  final int dailyMinutes;

  static const defaultMinutes = 10 * 60; // 10:00 AM
  static const defaultDailyMinutes = 21 * 60; // 9:00 PM

  /// Choices offered for "days before".
  static const dayChoices = [1, 2, 3, 5, 7];

  /// How many days of the daily nudge are booked ahead (one alarm each, so a few days without
  /// opening Hisaab still get their nudge).
  static const dailyAhead = 7;

  /// Per-bill setting meaning "no reminders for this bill".
  static const billOff = -1;

  ReminderPrefs copyWith({
    bool? on,
    int? billDays,
    bool? dueDay,
    int? endDays,
    int? minutes,
    bool? daily,
    int? dailyMinutes,
  }) => ReminderPrefs(
    on: on ?? this.on,
    billDays: billDays ?? this.billDays,
    dueDay: dueDay ?? this.dueDay,
    endDays: endDays ?? this.endDays,
    minutes: minutes ?? this.minutes,
    daily: daily ?? this.daily,
    dailyMinutes: dailyMinutes ?? this.dailyMinutes,
  );

  String encode() => jsonEncode({
    'on': on,
    'bill': billDays,
    'due': dueDay,
    'end': endDays,
    'min': minutes,
    'daily': daily,
    'dmin': dailyMinutes,
  });

  /// Missing or broken settings fall back to the defaults.
  static ReminderPrefs decode(String? raw) {
    if (raw == null || raw.isEmpty) return const ReminderPrefs();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return ReminderPrefs(
        on: j['on'] as bool? ?? true,
        billDays: j['bill'] as int? ?? 3,
        dueDay: j['due'] as bool? ?? true,
        endDays: j['end'] as int? ?? 7,
        minutes: j['min'] as int? ?? defaultMinutes,
        daily: j['daily'] as bool? ?? false,
        dailyMinutes: j['dmin'] as int? ?? defaultDailyMinutes,
      );
    } catch (_) {
      return const ReminderPrefs();
    }
  }
}

/// [day] at [minutes] after midnight.
DateTime atMinutes(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
