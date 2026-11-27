// Tests for the owner's menu editor.

import 'package:cafe_loyalty_app/core/allergens.dart';
import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/features/owner/menu_item_editor_screen.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_menu_repository.dart';
import 'helpers/pump_router.dart';

Menu sampleMenu() => Menu(
  categories: const [
    MenuCategory(id: 'hot', name: 'Hot drinks', sortOrder: 1),
    MenuCategory(id: 'food', name: 'Food', sortOrder: 2),
  ],
  items: [
    MenuItem(
      id: 'latte',
      name: 'Latte',
      pricePence: 320,
      categoryId: 'hot',
      sortOrder: 1,
      allergens: {Allergen.milk},
    ),
    const MenuItem(
      id: 'pumpkin',
      name: 'Pumpkin latte',
      pricePence: 380,
      categoryId: 'hot',
      sortOrder: 2,
      available: false,
    ),
  ],
);

Future<(GoRouter, FakeMenuRepository)> openMenu(
  WidgetTester tester, {
  Menu? menu,
}) async {
  final fake = FakeMenuRepository(menu ?? sampleMenu());
  final router = await pumpRouter(
    tester,
    FakeAuthRepository(signedInAs: testUser(UserRole.owner)),
    menu: fake,
  );
  router.go(Routes.ownerMenu);
  await tester.pumpAndSettle();
  return (router, fake);
}

/// Scrolls [finder] into view, then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  // Close the keyboard first: a focused field keeps scrolling itself back
  // into view, which would undo the scroll below.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists items by category with price, allergens, hidden', (
    tester,
  ) async {
    await openMenu(tester);

    expect(find.text('Hot drinks'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('£3.20 · 1 allergen'), findsOneWidget);
    expect(find.text('£3.80 · Hidden'), findsOneWidget);
    expect(find.text('No items yet.'), findsOneWidget); // Food
  });

  testWidgets('the switch hides an item from customers', (tester) async {
    final (_, fake) = await openMenu(tester);

    await tester.tap(find.byType(Switch).first); // Latte
    await tester.pumpAndSettle();

    expect(fake.menu.items.firstWhere((i) => i.id == 'latte').available, false);
  });

  testWidgets('edit an item: change the price and save', (tester) async {
    final (_, fake) = await openMenu(tester);

    await tester.tap(find.text('Latte'));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemEditorScreen), findsOneWidget);
    expect(find.text('3.20'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Price'), '3.40');
    await tapVisible(tester, find.text('Save'));

    final latte = fake.menu.items.firstWhere((i) => i.id == 'latte');
    expect(latte.pricePence, 340);
    expect(latte.allergens, {Allergen.milk}); // unchanged
    expect(find.byType(MenuItemEditorScreen), findsNothing); // back to list
  });

  testWidgets('add an item: checks name and price, then saves', (tester) async {
    final (_, fake) = await openMenu(tester);

    await tester.tap(find.text('Add item'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Save'));
    expect(find.text('Give it a name'), findsOneWidget);
    expect(find.text('Type a price like 2.80'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Mocha');
    await tester.enterText(find.widgetWithText(TextFormField, 'Price'), '3.6');
    await tapVisible(tester, find.text('Milk'));
    await tapVisible(tester, find.text('Save'));

    final mocha = fake.menu.items.firstWhere((i) => i.name == 'Mocha');
    expect(mocha.pricePence, 360);
    expect(mocha.categoryId, 'hot'); // first category by default
    expect(mocha.sortOrder, 3); // after the two hot drinks
    expect(mocha.allergens, {Allergen.milk});
  });

  testWidgets('"Add" on a category puts the item there', (tester) async {
    final (_, fake) = await openMenu(tester);

    await tester.tap(find.text('Add').last); // Food's
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Toastie',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Price'), '5');
    await tapVisible(tester, find.text('Save'));

    expect(
      fake.menu.items.firstWhere((i) => i.name == 'Toastie').categoryId,
      'food',
    );
  });

  testWidgets('delete an item asks first', (tester) async {
    final (_, fake) = await openMenu(tester);

    await tester.tap(find.text('Latte'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Delete item'));
    expect(find.text('Delete this item?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(fake.menu.items.where((i) => i.id == 'latte'), isEmpty);
  });

  testWidgets('no categories yet: Add item is off until one is added', (
    tester,
  ) async {
    final (_, fake) = await openMenu(tester, menu: Menu.empty);
    final addItem = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add item'),
    );
    expect(addItem.onPressed, isNull);

    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Hot drinks');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(fake.menu.categories.single.name, 'Hot drinks');
  });

  testWidgets('categories: reorder, and a full one cannot be deleted', (
    tester,
  ) async {
    final (_, fake) = await openMenu(tester);
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Move Food up'));
    await tester.pumpAndSettle();
    expect(fake.menu.categories.map((c) => c.name), ['Food', 'Hot drinks']);

    await tester.tap(find.byTooltip('Delete Hot drinks'));
    await tester.pumpAndSettle();
    expect(
      find.text('Move or delete the items in this category first.'),
      findsOneWidget,
    );
    expect(fake.menu.categories, hasLength(2));
  });

  testWidgets('customers cannot open the editor', (tester) async {
    final router = await pumpRouter(
      tester,
      FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
    );
    router.go(Routes.ownerMenuNewItem);
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemEditorScreen), findsNothing);
  });
}
