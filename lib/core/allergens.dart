/// The 14 allergens UK food law requires cafés to declare. The ids are
/// what's stored on menu items; firestore.rules accepts only these
/// (test/menu_rules_sync_test.dart keeps the two lists the same).
enum Allergen {
  celery('celery', 'Celery'),
  gluten('gluten', 'Cereals containing gluten'),
  crustaceans('crustaceans', 'Crustaceans'),
  eggs('eggs', 'Eggs'),
  fish('fish', 'Fish'),
  lupin('lupin', 'Lupin'),
  milk('milk', 'Milk'),
  molluscs('molluscs', 'Molluscs'),
  mustard('mustard', 'Mustard'),
  nuts('nuts', 'Tree nuts'),
  peanuts('peanuts', 'Peanuts'),
  sesame('sesame', 'Sesame'),
  soya('soya', 'Soya'),
  sulphites('sulphites', 'Sulphur dioxide and sulphites');

  const Allergen(this.id, this.label);

  /// Stored in Firestore.
  final String id;

  /// Shown to people.
  final String label;

  /// The allergen with this [id], or null for an unknown one (ignored).
  static Allergen? fromId(String id) {
    for (final allergen in values) {
      if (allergen.id == id) return allergen;
    }
    return null;
  }
}
