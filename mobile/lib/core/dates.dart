/// Dates are 'YYYY-MM-DD' strings for the user's local calendar day, as in the web app.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseIso(String s) => DateTime.utc(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));

String todayIso() => isoDate(DateTime.now());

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
