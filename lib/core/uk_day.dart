/// The UK calendar day of [time] as 'YYYY-MM-DD', for the daily stamp
/// cap. "Today" must mean today in the café, whatever time zone the
/// device is set to.
///
/// UK rule: British Summer Time (UTC+1) from 01:00 UTC on the last Sunday
/// of March to 01:00 UTC on the last Sunday of October; UTC otherwise.
String ukDay(DateTime time) {
  final utc = time.toUtc();
  final bstStart = _lastSundayAt1amUtc(utc.year, DateTime.march);
  final bstEnd = _lastSundayAt1amUtc(utc.year, DateTime.october);
  final inSummerTime = !utc.isBefore(bstStart) && utc.isBefore(bstEnd);
  final uk = inSummerTime ? utc.add(const Duration(hours: 1)) : utc;

  String two(int n) => n.toString().padLeft(2, '0');
  return '${uk.year}-${two(uk.month)}-${two(uk.day)}';
}

DateTime _lastSundayAt1amUtc(int year, int month) {
  // Day 0 of next month = last day of this month.
  final lastDay = DateTime.utc(year, month + 1, 0, 1);
  // weekday: Monday = 1 ... Sunday = 7, so `% 7` is days since Sunday.
  return lastDay.subtract(Duration(days: lastDay.weekday % 7));
}
