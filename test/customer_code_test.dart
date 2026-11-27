import 'dart:math';

import 'package:cafe_loyalty_app/core/customer_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generates valid 8-character codes', () {
    for (var i = 0; i < 200; i++) {
      final code = CustomerCode.generate();
      expect(CustomerCode.isValid(code), isTrue, reason: code);
    }
  });

  test('codes never contain look-alike characters', () {
    final code = List.generate(
      500,
      (i) => CustomerCode.generate(Random(i)),
    ).join();
    expect(code, isNot(matches(RegExp('[01OI]'))));
  });

  test('format adds a dash in the middle', () {
    expect(CustomerCode.format('K7QM3XRA'), 'K7QM-3XRA');
  });

  test('normalize accepts what staff might type', () {
    expect(CustomerCode.normalize('k7qm-3xra'), 'K7QM3XRA');
    expect(CustomerCode.normalize(' K7QM 3XRA '), 'K7QM3XRA');
  });

  test('normalize rejects wrong length or impossible characters', () {
    expect(CustomerCode.normalize('K7QM3XR'), isNull);
    expect(CustomerCode.normalize('K7QM3XR0'), isNull);
    expect(CustomerCode.normalize('hello'), isNull);
  });

  test('QR data round-trips and ignores other QR codes', () {
    final data = CustomerCode.toQrData('K7QM3XRA');
    expect(CustomerCode.fromQrData(data), 'K7QM3XRA');
    expect(CustomerCode.fromQrData('https://example.com/menu'), isNull);
    expect(CustomerCode.fromQrData('cafeloyalty:nope'), isNull);
  });
}
