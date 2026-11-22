// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class ReminderSpec {
  const ReminderSpec(this.key, this.at, this.title, this.body);
  final String key; // stable id source
  final DateTime at;
  final String title;
  final String body;
}

/// Schedules phone notifications. The app always passes the full list; old ones are replaced.
abstract class Reminders {
  Future<void> init();
  Future<void> replaceAll(List<ReminderSpec> specs);

  /// Shows one notification right away (Settings > Reminders > Send a test).
  Future<bool> test();
}

/// Used in tests and anywhere notifications aren't available.
class NoReminders implements Reminders {
  List<ReminderSpec> last = const [];
  @override
  Future<void> init() async {}
  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async => last = specs;
  @override
  Future<bool> test() async => false;
}

class PhoneReminders implements Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'hisaab_reminders',
      'Reminders & due payments',
      channelDescription: 'Bills, subscriptions and reminders you set in Hisaab',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_launcher_monochrome',
      color: Color(0xFF3BE3A6),
    ),
  );

  @override
  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(_localZone());
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_launcher_monochrome')),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      _ready = false; // Never let reminders break the app.
    }
  }

  /// Picks a zone with the phone's current UTC offset (India -> Asia/Kolkata).
  tz.Location _localZone() {
    final offset = DateTime.now().timeZoneOffset;
    if (offset == const Duration(hours: 5, minutes: 30)) return tz.getLocation('Asia/Kolkata');
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.timeZone(now).offset == offset) return loc;
    }
    return tz.UTC;
  }

  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      final now = DateTime.now();
      // Android caps pending alarms per app; the nearest 60 are plenty.
      final upcoming = specs.where((s) => s.at.isAfter(now)).toList()..sort((a, b) => a.at.compareTo(b.at));
      for (final s in upcoming.take(60)) {
        await _plugin.zonedSchedule(
          id: s.key.hashCode & 0x7fffffff,
          scheduledDate: tz.TZDateTime.from(s.at, tz.local),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: s.title,
          body: s.body,
        );
      }
    } catch (_) {}
  }

  @override
  Future<bool> test() async {
    if (!_ready) return false;
    try {
      await _plugin.show(
        id: 1,
        title: 'Hisaab reminders work',
        body: 'Bills and your own reminders will show up like this.',
        notificationDetails: _details,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
