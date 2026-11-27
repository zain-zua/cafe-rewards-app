const _months = [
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

/// "24 Nov, 14:05" — or "24 Nov 2025, 14:05" when it's not this year.
/// In the phone's local time.
String formatDateTime(DateTime time, {DateTime? now}) {
  final local = time.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final year = local.year == today.year ? '' : ' ${local.year}';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.day} ${_months[local.month - 1]}$year, '
      '${two(local.hour)}:${two(local.minute)}';
}

/// "14:05", in the phone's local time.
String formatTime(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

/// "£2.80" from 280 pence (with the café's currency symbol).
String formatPrice(int pence, {String symbol = '£'}) {
  final pounds = pence ~/ 100;
  final rest = (pence % 100).toString().padLeft(2, '0');
  return '$symbol$pounds.$rest';
}

/// Pence from what the owner typed, e.g. "2.8", "£2.80" or "3" → 280, 280,
/// 300. Null if it isn't a sensible price.
int? parsePrice(String input) {
  final cleaned = input.trim().replaceAll(RegExp(r'^[£$€]'), '');
  final match = RegExp(r'^(\d{1,4})(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (match == null) return null;
  final pounds = int.parse(match.group(1)!);
  final pence = int.parse((match.group(2) ?? '0').padRight(2, '0'));
  return pounds * 100 + pence;
}

/// "24 Dec 2026" from a stored 'YYYY-MM-DD' day (as is, if malformed).
String formatDay(String day) {
  final parts = day.split('-');
  if (parts.length != 3) return day;
  final month = int.tryParse(parts[1]);
  final date = int.tryParse(parts[2]);
  if (month == null || date == null || month < 1 || month > 12) return day;
  return '$date ${_months[month - 1]} ${parts[0]}';
}

/// 'YYYY-MM-DD' for a calendar date (e.g. one picked in a date picker).
String dayString(DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
