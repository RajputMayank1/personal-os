import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Dates are 'YYYY-MM-DD' strings for the user's local calendar day, as in the web app.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseIso(String s) => DateTime.utc(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));

/// The time zone from the profile (Settings > Time zone), as the website uses
/// it: "today", greetings and the day a session counts towards all follow it,
/// so a phone set to another zone still agrees with the website.
class AppClock {
  AppClock._();
  static tz.Location? _zone;
  static bool _loaded = false;

  static String? get zone => _zone?.name;

  static void setZone(String? name) {
    if (!_loaded) {
      tzdata.initializeTimeZones();
      _loaded = true;
    }
    try {
      _zone = name == null || name.isEmpty ? null : tz.getLocation(name);
    } catch (_) {
      _zone = null;
    }
  }

  /// Wall-clock time in the profile's zone (the phone's own zone until set).
  static DateTime now() => wall(DateTime.now());

  /// The instant (UTC) of a wall-clock time in the profile's zone.
  static DateTime instant(DateTime wall) {
    final z = _zone;
    if (z == null) return DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute, wall.second).toUtc();
    return tz.TZDateTime(z, wall.year, wall.month, wall.day, wall.hour, wall.minute, wall.second).toUtc();
  }

  /// The wall-clock reading of [instant] in the profile's zone.
  static DateTime wall(DateTime instant) {
    final z = _zone;
    if (z == null) return instant.toLocal();
    final t = tz.TZDateTime.from(instant.toUtc(), z);
    return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second, t.millisecond);
  }
}

String todayIso() => isoDate(AppClock.now());

String addDays(String date, int days) => isoDate(parseIso(date).add(Duration(days: days)));

String monthStart(String date) => '${date.substring(0, 7)}-01';

String nextMonthStart(String date) {
  final d = parseIso(date);
  return isoDate(DateTime.utc(d.year, d.month + 1, 1));
}

/// 0 = Sunday … 6 = Saturday, the bit order of habits.days.
int weekdayBit(String date) => parseIso(date).weekday % 7;

const weekdayShort = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

String longDate(String date) {
  final d = parseIso(date);
  const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  return '${days[d.weekday - 1]}, ${d.day} ${monthNames[d.month - 1]}';
}

String monthLabel(String date) {
  final d = parseIso(date);
  return '${monthNames[d.month - 1]} ${d.year}';
}

/// "Tue, 12 Mar".
String shortDate(String date) {
  final d = parseIso(date);
  return '${weekdayShort[d.weekday % 7]}, ${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
}

/// "5 Jan", with the year when it isn't this one: "2 Apr 2029".
String dueDate(String date, String today) {
  final d = parseIso(date);
  final day = '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
  return d.year == parseIso(today).year ? day : '$day ${d.year}';
}

/// How far off a date is, in words: "Tomorrow", "In 12 days", "In 5 months", "In 2 years", "3 days overdue".
String dueIn(int days) => switch (days) {
      < -1 => '${-days} days overdue',
      -1 => '1 day overdue',
      0 => 'Due today',
      1 => 'Tomorrow',
      < 60 => 'In $days days',
      < 700 => 'In ${(days / 30.44).round()} months',
      _ => 'In ${(days / 365.25).round()} years',
    };

/// "every month", "every 6 months", "every year", "every 10 years".
String everyMonths(int n) => n == 1
    ? 'every month'
    : n == 12
        ? 'every year'
        : n % 12 == 0
            ? 'every ${n ~/ 12} years'
            : 'every $n months';
