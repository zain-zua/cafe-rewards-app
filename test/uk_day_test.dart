import 'package:cafe_loyalty_app/core/uk_day.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Expected values come from the real Europe/London time zone (checked
  // with Node's Intl), around both 2026 clock changes.
  final cases = {
    '2026-03-28T23:30:00Z': '2026-03-28', // winter: UK = UTC
    '2026-03-29T00:59:00Z': '2026-03-29', // just before clocks go forward
    '2026-03-29T23:30:00Z': '2026-03-30', // summer: 00:30 next day in UK
    '2026-06-30T23:30:00Z': '2026-07-01',
    '2026-10-24T23:30:00Z': '2026-10-25', // still summer time
    '2026-10-25T00:59:00Z': '2026-10-25', // just before clocks go back
    '2026-10-25T23:30:00Z': '2026-10-25', // winter again
    '2026-12-31T23:30:00Z': '2026-12-31',
  };

  cases.forEach((utc, expected) {
    test('$utc is $expected in the UK', () {
      expect(ukDay(DateTime.parse(utc)), expected);
    });
  });

  test('uses UK time whatever the device time zone', () {
    // Same instant, written with a +09:00 offset (e.g. a tablet set to Tokyo).
    expect(ukDay(DateTime.parse('2026-07-01T08:30:00+09:00')), '2026-07-01');
  });
}
