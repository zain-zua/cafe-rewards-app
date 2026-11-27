// The loyalty numbers live in two places: CafeConfig (what the app shows)
// and firestore.rules (what the server enforces). This test fails if they
// drift apart, e.g. someone changes the daily cap in only one of them.

import 'dart:io';

import 'package:cafe_loyalty_app/core/cafe_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reads `function name() { return N; }` from firestore.rules.
int ruleConstant(String rules, String name) {
  final match = RegExp(
    'function $name\\(\\)\\s*\\{\\s*return\\s+(\\d+);',
  ).firstMatch(rules);
  if (match == null) fail('firestore.rules has no function $name()');
  return int.parse(match.group(1)!);
}

void main() {
  final rules = File('firestore.rules').readAsStringSync();
  final app = demoCafeConfig.loyalty;

  test('stamps per reward match', () {
    expect(ruleConstant(rules, 'stampsPerReward'), app.stampsPerReward);
  });

  test('max stamps per scan match', () {
    expect(ruleConstant(rules, 'maxStampsPerScan'), app.maxStampsPerScan);
  });

  test('daily stamp cap matches (rules: 0 = app: null = no limit)', () {
    expect(ruleConstant(rules, 'dailyStampCap'), app.dailyStampCap ?? 0);
  });
}
