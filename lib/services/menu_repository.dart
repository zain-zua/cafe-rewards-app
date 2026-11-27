import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/allergens.dart';
import '../core/constants.dart';
import '../core/offline_write.dart';
import '../core/result.dart';
import '../models/menu.dart';

/// The menu: customers read it, the owner edits it (firestore.rules allow
/// writes from the owner only, and check every field).
abstract interface class MenuRepository {
  /// The whole menu, sorted, live. Works offline from the device's copy.
  Stream<Menu> watchMenu();

  /// Adds [category] (when its id is empty) or saves changes to it.
  Future<Result<void>> saveCategory(MenuCategory category);

  /// Deletes an empty category. Refused while it still has items.
  Future<Result<void>> deleteCategory(String categoryId, Menu menu);

  /// Swaps two categories' places in the menu.
  Future<Result<void>> swapCategories(MenuCategory a, MenuCategory b);

  /// Adds [item] (when its id is empty) or saves changes to it.
  Future<Result<void>> saveItem(MenuItem item);

  Future<Result<void>> deleteItem(String itemId);
}

class FirebaseMenuRepository implements MenuRepository {
  FirebaseMenuRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _categories =>
      _firestore.collection(FirestoreCollections.menuCategories);

  CollectionReference<Map<String, dynamic>> get _items =>
      _firestore.collection(FirestoreCollections.menuItems);

  @override
  Stream<Menu> watchMenu() {
    // Two live queries, combined: emit once both have arrived, then on
    // every change to either.
    late final StreamController<Menu> controller;
    final subscriptions = <StreamSubscription<Object?>>[];
    List<MenuCategory>? categories;
    List<MenuItem>? items;

    void emit() {
      final c = categories, i = items;
      if (c != null && i != null) {
        controller.add(Menu(categories: c, items: i));
      }
    }

    controller = StreamController<Menu>(
      onListen: () {
        subscriptions
          ..add(
            _categories.snapshots().listen((snapshot) {
              categories = [
                for (final doc in snapshot.docs)
                  MenuCategory(
                    id: doc.id,
                    name: doc.data()['name'] as String? ?? '',
                    sortOrder: doc.data()['sortOrder'] as int? ?? 0,
                  ),
              ]..sort(_byOrderThenName((c) => c.sortOrder, (c) => c.name));
              emit();
            }, onError: controller.addError),
          )
          ..add(
            _items.snapshots().listen((snapshot) {
              items = [
                for (final doc in snapshot.docs) _itemFrom(doc.id, doc.data()),
              ]..sort(_byOrderThenName((i) => i.sortOrder, (i) => i.name));
              emit();
            }, onError: controller.addError),
          );
      },
      onCancel: () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      },
    );
    return controller.stream;
  }

  static int Function(T, T) _byOrderThenName<T>(
    int Function(T) order,
    String Function(T) name,
  ) => (a, b) {
    final byOrder = order(a).compareTo(order(b));
    return byOrder != 0 ? byOrder : name(a).compareTo(name(b));
  };

  static MenuItem _itemFrom(String id, Map<String, dynamic> data) => MenuItem(
    id: id,
    name: data['name'] as String? ?? '',
    description: data['description'] as String? ?? '',
    pricePence: data['pricePence'] as int? ?? 0,
    categoryId: data['categoryId'] as String? ?? '',
    available: data['available'] as bool? ?? true,
    sortOrder: data['sortOrder'] as int? ?? 0,
    allergens: {
      for (final id in (data['allergens'] as List<dynamic>? ?? const []))
        ?Allergen.fromId(id as String),
    },
  );

  @override
  Future<Result<void>> saveCategory(MenuCategory category) => _write(() {
    final ref = category.id.isEmpty
        ? _categories.doc()
        : _categories.doc(category.id);
    return ref.set({
      'name': category.name.trim(),
      'sortOrder': category.sortOrder,
    });
  });

  @override
  Future<Result<void>> deleteCategory(String categoryId, Menu menu) async {
    if (menu.itemsIn(categoryId, all: true).isNotEmpty) {
      return const Failure(
        AppException(
          'Move or delete the items in this category first.',
          code: 'not-empty',
        ),
      );
    }
    return _write(() => _categories.doc(categoryId).delete());
  }

  @override
  Future<Result<void>> swapCategories(MenuCategory a, MenuCategory b) =>
      _write(() {
        final batch = _firestore.batch()
          ..update(_categories.doc(a.id), {'sortOrder': b.sortOrder})
          ..update(_categories.doc(b.id), {'sortOrder': a.sortOrder});
        return batch.commit();
      });

  @override
  Future<Result<void>> saveItem(MenuItem item) => _write(() {
    final ref = item.id.isEmpty ? _items.doc() : _items.doc(item.id);
    return ref.set({
      'name': item.name.trim(),
      'description': item.description.trim(),
      'pricePence': item.pricePence,
      'categoryId': item.categoryId,
      'available': item.available,
      'sortOrder': item.sortOrder,
      // Stored in the fixed allergen order, so it's easy to compare.
      'allergens': [
        for (final allergen in Allergen.values)
          if (item.allergens.contains(allergen)) allergen.id,
      ],
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });

  @override
  Future<Result<void>> deleteItem(String itemId) =>
      _write(() => _items.doc(itemId).delete());

  /// Runs a write; offline it's queued on the device (Firestore sends it
  /// later) instead of waiting, so the editor never hangs without wifi.
  Future<Result<void>> _write(Future<void> Function() write) async {
    try {
      await commitOrQueue(write());
      return const Success(null);
    } on FirebaseException catch (e) {
      return Failure(
        AppException(
          e.code == 'permission-denied'
              ? 'Only the owner account can change the menu.'
              : "Couldn't save the menu. Please try again.",
          code: e.code,
        ),
      );
    } catch (_) {
      return const Failure(
        AppException("Couldn't save the menu. Please try again."),
      );
    }
  }
}
