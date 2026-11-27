// Pure-Dart tests for the AppUser model and UserRole parsing.
// Router tests: router_test.dart. Repository tests: auth_repository_test.dart.

import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserRole.fromString', () {
    test('parses "owner"', () {
      expect(UserRole.fromString('owner'), UserRole.owner);
    });

    test('parses "staff"', () {
      expect(UserRole.fromString('staff'), UserRole.staff);
    });

    test('defaults anything else to customer', () {
      expect(UserRole.fromString('customer'), UserRole.customer);
      expect(UserRole.fromString(null), UserRole.customer);
      expect(UserRole.fromString('typo'), UserRole.customer);
    });
  });

  group('AppUser.fromMap / toMap', () {
    test('round-trips a Firestore-shaped map', () {
      final map = {
        'email': 'customer@example.com',
        'role': 'owner',
        'stampCount': 7,
        'marketingOptIn': true,
        'name': 'Alice',
      };

      final user = AppUser.fromMap('uid-123', map);

      expect(user.uid, 'uid-123');
      expect(user.name, 'Alice');
      expect(user.email, 'customer@example.com');
      expect(user.role, UserRole.owner);
      expect(user.stampCount, 7);
      expect(user.marketingOptIn, isTrue);
      expect(user.toMap(), map);
    });

    test('fills in defaults for missing fields', () {
      final user = AppUser.fromMap('uid-456', const {});

      expect(user.email, '');
      expect(user.name, '');
      expect(user.role, UserRole.customer);
      expect(user.stampCount, 0);
      expect(user.marketingOptIn, isFalse);
    });
  });
}
