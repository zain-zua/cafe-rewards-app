import '../core/allergens.dart';

/// A section of the menu, e.g. "Hot drinks". Shown in [sortOrder].
class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.name,
    required this.sortOrder,
  });

  /// Empty for a category not saved yet.
  final String id;
  final String name;
  final int sortOrder;

  MenuCategory copyWith({String? name, int? sortOrder}) => MenuCategory(
    id: id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
  );
}

/// One thing customers can order.
class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.pricePence,
    required this.categoryId,
    this.description = '',
    this.available = true,
    this.sortOrder = 0,
    this.allergens = const {},
  });

  /// Empty for an item not saved yet.
  final String id;
  final String name;
  final String description;

  /// Price in pence (whole numbers avoid rounding errors: £2.80 = 280).
  final int pricePence;

  final String categoryId;

  /// False = hidden from customers (sold out, seasonal...).
  final bool available;

  /// Position within its category.
  final int sortOrder;

  final Set<Allergen> allergens;

  MenuItem copyWith({
    String? name,
    String? description,
    int? pricePence,
    String? categoryId,
    bool? available,
    int? sortOrder,
    Set<Allergen>? allergens,
  }) => MenuItem(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    pricePence: pricePence ?? this.pricePence,
    categoryId: categoryId ?? this.categoryId,
    available: available ?? this.available,
    sortOrder: sortOrder ?? this.sortOrder,
    allergens: allergens ?? this.allergens,
  );
}

/// The whole menu, sorted, ready to show.
class Menu {
  const Menu({required this.categories, required this.items});

  static const empty = Menu(categories: [], items: []);

  /// In display order.
  final List<MenuCategory> categories;

  /// All items (hidden ones too), each category's in display order.
  final List<MenuItem> items;

  /// [category]'s items in order; only available ones unless [all].
  List<MenuItem> itemsIn(String categoryId, {bool all = false}) => [
    for (final item in items)
      if (item.categoryId == categoryId && (all || item.available)) item,
  ];
}
