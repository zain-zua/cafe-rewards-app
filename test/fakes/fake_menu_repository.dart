import 'dart:async';

import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/menu.dart';
import 'package:cafe_loyalty_app/services/menu_repository.dart';

/// An in-memory [MenuRepository] for tests: edits update [menu] and the
/// live stream at once, like Firestore does on the device.
class FakeMenuRepository implements MenuRepository {
  FakeMenuRepository([Menu? menu]) : _menu = menu ?? Menu.empty;

  Menu _menu;
  final _changes = StreamController<Menu>.broadcast();
  var _nextId = 1;

  Menu get menu => _menu;

  void _set({List<MenuCategory>? categories, List<MenuItem>? items}) {
    _menu = Menu(
      categories: [...(categories ?? _menu.categories)]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      items: [...(items ?? _menu.items)]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
    );
    _changes.add(_menu);
  }

  @override
  Stream<Menu> watchMenu() async* {
    yield _menu;
    yield* _changes.stream;
  }

  @override
  Future<Result<void>> saveCategory(MenuCategory category) async {
    final saved = category.id.isEmpty
        ? MenuCategory(
            id: 'cat${_nextId++}',
            name: category.name,
            sortOrder: category.sortOrder,
          )
        : category;
    _set(
      categories: [
        for (final c in _menu.categories)
          if (c.id != saved.id) c,
        saved,
      ],
    );
    return const Success(null);
  }

  @override
  Future<Result<void>> deleteCategory(String categoryId, Menu menu) async {
    if (menu.itemsIn(categoryId, all: true).isNotEmpty) {
      return const Failure(
        AppException('Move or delete the items in this category first.'),
      );
    }
    _set(
      categories: [
        for (final c in _menu.categories)
          if (c.id != categoryId) c,
      ],
    );
    return const Success(null);
  }

  @override
  Future<Result<void>> swapCategories(MenuCategory a, MenuCategory b) async {
    _set(
      categories: [
        for (final c in _menu.categories)
          if (c.id == a.id)
            c.copyWith(sortOrder: b.sortOrder)
          else if (c.id == b.id)
            c.copyWith(sortOrder: a.sortOrder)
          else
            c,
      ],
    );
    return const Success(null);
  }

  @override
  Future<Result<void>> saveItem(MenuItem item) async {
    final saved = item.id.isEmpty
        ? MenuItem(
            id: 'item${_nextId++}',
            name: item.name.trim(),
            description: item.description.trim(),
            pricePence: item.pricePence,
            categoryId: item.categoryId,
            available: item.available,
            sortOrder: item.sortOrder,
            allergens: item.allergens,
          )
        : item;
    _set(
      items: [
        for (final i in _menu.items)
          if (i.id != saved.id) i,
        saved,
      ],
    );
    return const Success(null);
  }

  @override
  Future<Result<void>> deleteItem(String itemId) async {
    _set(
      items: [
        for (final i in _menu.items)
          if (i.id != itemId) i,
      ],
    );
    return const Success(null);
  }
}
