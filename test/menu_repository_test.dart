// Tests for the menu data: prices, and FirebaseMenuRepository against an
// in-memory fake Firestore.

import 'dart:io';

import 'package:cafe_loyalty_app/core/allergens.dart';
import 'package:cafe_loyalty_app/core/formatting.dart';
import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/menu.dart';
import 'package:cafe_loyalty_app/services/menu_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('prices', () {
    test('formatPrice shows pounds and pence', () {
      expect(formatPrice(280), '£2.80');
      expect(formatPrice(5), '£0.05');
      expect(formatPrice(1250, symbol: '€'), '€12.50');
    });

    test('parsePrice accepts what an owner might type', () {
      expect(parsePrice('2.80'), 280);
      expect(parsePrice('2.8'), 280);
      expect(parsePrice('£3'), 300);
      expect(parsePrice(' 12.05 '), 1205);
    });

    test('parsePrice rejects nonsense', () {
      for (final bad in ['', 'abc', '2.805', '-1', '2,80', '12345']) {
        expect(parsePrice(bad), isNull, reason: bad);
      }
    });
  });

  test('the allergen list matches firestore.rules', () {
    final rules = File('firestore.rules').readAsStringSync();
    final match = RegExp(
      r"allergens\.hasOnly\(\[([^\]]*)\]\)",
    ).firstMatch(rules);
    expect(match, isNotNull);
    final inRules = RegExp(
      r"'([a-z]+)'",
    ).allMatches(match!.group(1)!).map((m) => m.group(1)).toSet();
    expect(inRules, Allergen.values.map((a) => a.id).toSet());
  });

  group('FirebaseMenuRepository', () {
    late FakeFirebaseFirestore firestore;
    late FirebaseMenuRepository repo;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      repo = FirebaseMenuRepository(firestore: firestore);
    });

    test('saves categories and items; the menu comes back sorted', () async {
      await repo.saveCategory(
        const MenuCategory(id: '', name: 'Food', sortOrder: 2),
      );
      await repo.saveCategory(
        const MenuCategory(id: '', name: ' Hot drinks ', sortOrder: 1),
      );
      var menu = await repo.watchMenu().first;
      final hot = menu.categories.first;
      expect(menu.categories.map((c) => c.name), ['Hot drinks', 'Food']);

      await repo.saveItem(
        MenuItem(
          id: '',
          name: 'Latte',
          pricePence: 320,
          categoryId: hot.id,
          sortOrder: 2,
          allergens: {Allergen.milk},
        ),
      );
      await repo.saveItem(
        MenuItem(id: '', name: 'Espresso', pricePence: 220, categoryId: hot.id),
      );
      menu = await repo.watchMenu().first;

      final items = menu.itemsIn(hot.id);
      expect(items.map((i) => i.name), ['Espresso', 'Latte']);
      expect(items.last.allergens, {Allergen.milk});
      expect(items.last.pricePence, 320);
    });

    test('hidden items are left out unless asked for', () async {
      await repo.saveItem(
        const MenuItem(
          id: 'x',
          name: 'Pumpkin latte',
          pricePence: 380,
          categoryId: 'hot',
          available: false,
        ),
      );
      final menu = await repo.watchMenu().first;
      expect(menu.itemsIn('hot'), isEmpty);
      expect(menu.itemsIn('hot', all: true), hasLength(1));
    });

    test('editing keeps the same item', () async {
      const item = MenuItem(
        id: 'tea',
        name: 'Tea',
        pricePence: 250,
        categoryId: 'hot',
      );
      await repo.saveItem(item);
      await repo.saveItem(item.copyWith(pricePence: 270));

      final menu = await repo.watchMenu().first;
      expect(menu.items.single.pricePence, 270);
    });

    test('a category with items cannot be deleted', () async {
      await repo.saveCategory(
        const MenuCategory(id: 'hot', name: 'Hot', sortOrder: 1),
      );
      await repo.saveItem(
        const MenuItem(
          id: 't',
          name: 'Tea',
          pricePence: 250,
          categoryId: 'hot',
        ),
      );
      final menu = await repo.watchMenu().first;

      final result = await repo.deleteCategory('hot', menu);

      expect(result, isA<Failure<void>>());
      expect((await repo.watchMenu().first).categories, hasLength(1));
    });

    test('swapCategories swaps their order', () async {
      await repo.saveCategory(
        const MenuCategory(id: 'a', name: 'A', sortOrder: 1),
      );
      await repo.saveCategory(
        const MenuCategory(id: 'b', name: 'B', sortOrder: 2),
      );
      var menu = await repo.watchMenu().first;

      await repo.swapCategories(menu.categories[0], menu.categories[1]);

      menu = await repo.watchMenu().first;
      expect(menu.categories.map((c) => c.name), ['B', 'A']);
    });

    test('deleteItem removes it', () async {
      await repo.saveItem(
        const MenuItem(
          id: 't',
          name: 'Tea',
          pricePence: 250,
          categoryId: 'hot',
        ),
      );
      await repo.deleteItem('t');
      expect((await repo.watchMenu().first).items, isEmpty);
    });
  });
}
