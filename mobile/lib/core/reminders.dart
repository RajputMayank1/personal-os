import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/api.dart';
import '../features/memories/memories_data.dart';
import 'config.dart';
import 'dates.dart';

/// Reminders scheduled on the phone itself, so they arrive with no server
/// and no network: an evening check-in, a habits nudge, bills to confirm on
/// the day they're due, and tasks at their due time. Rescheduled each time
/// the app opens and whenever reminder settings change.
class Reminders {
  Reminders._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Phones only: the web build has no scheduled notifications.
  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'Reminders', channelDescription: 'Check-in, habits, bills and tasks', importance: Importance.high, priority: Priority.high),
    iOS: DarwinNotificationDetails(),
  );

  static Future<ReminderSettings> settings() async => ReminderSettings.from(await SharedPreferences.getInstance());

  static Future<void> _init() async {
    if (_ready || !supported) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      // Unknown zone name: fall back to UTC offsets from the device clock.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );
    _ready = true;
  }

  /// Asks for permission to notify. Returns false when the person says no.
  static Future<bool> requestPermission() async {
    if (!supported || Config.demo) return false;
    await _init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Clears and schedules everything again from the current settings and data.
  static Future<void> reschedule() async {
    if (!supported || Config.demo) return;
    try {
      await _init();
      await _plugin.cancelAll();
      final s = await settings();
      if (s.checkin) await _daily(1, s.checkinTime, 'How was today? 🌙', 'Take a minute for your check-in.');
      if (s.habits) await _daily(2, s.habitsTime, 'Your habits for today ✅', 'A small tick keeps the streak going.');
      final now = tz.TZDateTime.now(tz.local);
      final today = todayIso();
      if (s.bills) {
        final rules = await Rows.instance.list('recurring_rules', eq: {'paused': false, 'auto_add': false});
        var id = 100;
        for (final r in rules) {
          final due = r['next_due'] as String?;
          if (due == null || due.compareTo(addDays(today, 14)) > 0 || id >= 200) continue;
          final at = _at(due, '09:00');
          if (at.isAfter(now)) await _once(id++, at, '${r['name']} is due today 🔁', 'Open SelfStacker to mark it paid or skip it.');
        }
      }
      if (s.tasks) {
        final tasks = await Api.instance.openTasks();
        var id = 1000;
        for (final t in tasks) {
          if (t.dueDate == null || t.dueTime == null || t.dueDate!.compareTo(addDays(today, 7)) > 0 || id >= 1060) continue;
          final at = _at(t.dueDate!, t.dueTime!);
          if (at.isAfter(now)) await _once(id++, at, t.title, 'Due now');
        }
      }
    } catch (e) {
      debugPrint('Reminders not scheduled: $e');
    }
    // Vault nudges, selfies, wind-down and letters (cancelAll above cleared them).
    await MemoryReminders.apply();
  }

  /// A reminder every day at [hhmm], for features outside this file.
  static Future<void> dailyAt(int id, String hhmm, String title, String body) async {
    if (!supported || Config.demo) return;
    await _init();
    await _daily(id, hhmm, title, body);
  }

  /// A reminder on [date] at [hhmm], if that's still ahead.
  static Future<void> onceAt(int id, String date, String hhmm, String title, String body) async {
    if (!supported || Config.demo) return;
    await _init();
    final at = _at(date, hhmm);
    if (at.isAfter(tz.TZDateTime.now(tz.local))) await _once(id, at, title, body);
  }

  /// Calls off reminders with ids from [from] up to (not including) [to].
  static Future<void> cancelRange(int from, int to) async {
    if (!supported || Config.demo) return;
    await _init();
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final r in pending) {
        if (r.id >= from && r.id < to) await _plugin.cancel(id: r.id);
      }
    } catch (_) {}
  }

  /// Study session alerts at given moments (break, back to focus, done). Replaces earlier ones.
  static Future<void> studyAlerts(List<(DateTime, String, String)> items) async {
    if (!supported || Config.demo) return;
    try {
      await _init();
      await cancelStudy();
      var id = 2000;
      final now = DateTime.now();
      for (final (at, title, body) in items.take(60)) {
        if (at.isAfter(now)) await _once(id++, tz.TZDateTime.from(at, tz.local), title, body);
      }
    } catch (e) {
      debugPrint('Study alerts not scheduled: $e');
    }
  }

  /// A one-off nudge after [delay], with its own id so it can be called off.
  static Future<void> nudge(Duration delay, String title, String body) async {
    if (!supported || Config.demo) return;
    try {
      await _init();
      await _once(2099, tz.TZDateTime.from(DateTime.now().add(delay), tz.local), title, body);
    } catch (_) {}
  }

  static Future<void> cancelNudge() async {
    if (!supported || !_ready) return;
    try {
      await _plugin.cancel(id: 2099);
    } catch (_) {}
  }

  static Future<void> cancelStudy() async {
    if (!supported || !_ready) return;
    for (var id = 2000; id < 2100; id++) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {}
    }
  }

  static tz.TZDateTime _at(String date, String hhmm) {
    final d = parseIso(date);
    return tz.TZDateTime(tz.local, d.year, d.month, d.day, int.parse(hhmm.substring(0, 2)), int.parse(hhmm.substring(3, 5)));
  }

  static Future<void> _daily(int id, String hhmm, String title, String body) async {
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, int.parse(hhmm.substring(0, 2)), int.parse(hhmm.substring(3, 5)));
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> _once(int id, tz.TZDateTime at, String title, String body) => _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
}

/// What to remind about, kept on this phone.
class ReminderSettings {
  ReminderSettings({this.checkin = false, this.checkinTime = '21:30', this.habits = false, this.habitsTime = '08:00', this.bills = false, this.tasks = false});

  factory ReminderSettings.from(SharedPreferences p) => ReminderSettings(
        checkin: p.getBool('rem_checkin') ?? false,
        checkinTime: p.getString('rem_checkin_time') ?? '21:30',
        habits: p.getBool('rem_habits') ?? false,
        habitsTime: p.getString('rem_habits_time') ?? '08:00',
        bills: p.getBool('rem_bills') ?? false,
        tasks: p.getBool('rem_tasks') ?? false,
      );

  bool checkin, habits, bills, tasks;
  String checkinTime, habitsTime;

  bool get any => checkin || habits || bills || tasks;

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('rem_checkin', checkin);
    await p.setString('rem_checkin_time', checkinTime);
    await p.setBool('rem_habits', habits);
    await p.setString('rem_habits_time', habitsTime);
    await p.setBool('rem_bills', bills);
    await p.setBool('rem_tasks', tasks);
  }
}
