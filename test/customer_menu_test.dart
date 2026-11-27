// Tests for the customer's Menu tab: what's shown, category chips, the
// allergen filter and item details.

import 'package:cafe_loyalty_app/core/allergens.dart';
import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/menu.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_menu_repository.dart';
import 'helpers/pump_router.dart';

Menu cafeMenu() => Menu(
  categories: const [
    MenuCategory(id: 'hot', name: 'Hot drinks', sortOrder: 1),
    MenuCategory(id: 'food', name: 'Food', sortOrder: 2),
    MenuCategory(id: 'empty', name: 'Seasonal', sortOrder: 3),
  ],
  items: [
    MenuItem(
      id: 'latte',
      name: 'Latte',
      description: 'Double shot, steamed milk',
      pricePence: 320,
      categoryId: 'hot',
      sortOrder: 1,
      allergens: {Allergen.milk},
    ),
    const MenuItem(
      id: 'espresso',
      name: 'Espresso',
      pricePence: 220,
      categoryId: 'hot',
      sortOrder: 2,
    ),
    MenuItem(
      id: 'toastie',
      name: 'Cheese toastie',
      pricePence: 550,
      categoryId: 'food',
      allergens: {Allergen.milk, Allergen.gluten},
    ),
    const MenuItem(
      id: 'pumpkin',
      name: 'Pumpkin latte',
      pricePence: 380,
      categoryId: 'empty',
      available: false, // hidden by the owner
    ),
  ],
);

Future<void> openMenu(WidgetTester tester, {Menu? menu}) async {
  final router = await pumpRouter(
    tester,
    FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
    menu: FakeMenuRepository(menu ?? cafeMenu()),
  );
  router.go(Routes.customerMenu);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows available items by category with prices', (tester) async {
    await openMenu(tester);

    expect(find.text('Hot drinks'), findsWidgets); // chip + heading
    expect(find.text('Latte'), findsOneWidget);
    expect(find.text('£3.20'), findsOneWidget);
    expect(find.text('Espresso'), findsOneWidget);
    // The page list (the chip row scrolls too, sideways).
    await tester.scrollUntilVisible(
      find.text('Cheese toastie'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('£5.50'), findsOneWidget);
  });

  testWidgets('hidden items and empty categories are left out', (tester) async {
    await openMenu(tester);

    expect(find.text('Pumpkin latte'), findsNothing);
    expect(find.text('Seasonal'), findsNothing);
  });

  testWidgets('a category chip shows just that category', (tester) async {
    await openMenu(tester);

    await tester.tap(find.text('Food').first); // the chip, not the heading
    await tester.pumpAndSettle();

    expect(find.text('Cheese toastie'), findsOneWidget);
    expect(find.text('Latte'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Latte'), findsOneWidget);
  });

  testWidgets('allergen filter hides items containing them', (tester) async {
    await openMenu(tester);

    await tester.tap(find.text('Allergens'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Milk'));
    await tester.pump();
    await tester.tap(find.text('Show menu'));
    await tester.pumpAndSettle();

    expect(find.text('Allergens (1)'), findsOneWidget);
    expect(find.text('Hiding items with: Milk'), findsOneWidget);
    expect(find.text('Latte'), findsNothing);
    expect(find.text('Espresso'), findsOneWidget);
    expect(find.text('Nothing here without those allergens.'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Latte'), findsOneWidget);
  });

  testWidgets('tapping an item shows its description and allergens', (
    tester,
  ) async {
    await openMenu(tester);

    await tester.tap(find.bySemanticsLabel('Latte, £3.20'));
    await tester.pumpAndSettle();

    expect(find.text('Double shot, steamed milk'), findsOneWidget);
    expect(find.text('Contains: Milk'), findsOneWidget);
  });

  testWidgets('an empty menu says it is coming soon', (tester) async {
    await openMenu(tester, menu: Menu.empty);
    expect(find.text('Our menu is coming soon'), findsOneWidget);
  });

  testWidgets('updates live when the owner changes the menu', (tester) async {
    final fake = FakeMenuRepository(cafeMenu());
    final router = await pumpRouter(
      tester,
      FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
      menu: fake,
    );
    router.go(Routes.customerMenu);
    await tester.pumpAndSettle();

    final latte = fake.menu.items.firstWhere((i) => i.id == 'latte');
    await fake.saveItem(latte.copyWith(available: false));
    await tester.pumpAndSettle();

    expect(find.text('Latte'), findsNothing);
  });
}
