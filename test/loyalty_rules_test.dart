import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('no daily limit (the default)', () {
    const rules = LoyaltyRules();

    test('nothing left to count', () {
      expect(rules.stampsLeftToday(40), isNull);
    });

    test('each scan still allows up to the per-scan maximum', () {
      expect(rules.maxForScan(0), 5);
      expect(rules.maxForScan(40), 5);
    });
  });

  group('with a daily limit of 5', () {
    const rules = LoyaltyRules(dailyStampCap: 5);

    test('counts down what is left', () {
      expect(rules.stampsLeftToday(0), 5);
      expect(rules.stampsLeftToday(4), 1);
      expect(rules.stampsLeftToday(9), 0);
    });

    test('a scan can only use what is left', () {
      expect(rules.maxForScan(0), 5);
      expect(rules.maxForScan(3), 2);
      expect(rules.maxForScan(5), 0);
    });
  });

  test('free drinks and carry-over', () {
    const rules = LoyaltyRules();
    expect(rules.rewardsAvailable(11), 1);
    expect(rules.stampsTowardsNext(11), 3);
  });
}
