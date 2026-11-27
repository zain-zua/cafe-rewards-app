/// What the till sees after scanning a code: who the customer is and
/// their stamps. A small view of the profile — the till never needs the
/// customer's email or marketing choices.
class CustomerCard {
  const CustomerCard({
    required this.uid,
    required this.name,
    required this.stampCount,
    required this.stampsToday,
  });

  final String uid;

  /// May be empty (Google gave no name, or none was entered).
  final String name;

  final int stampCount;

  /// Stamps already given today (UK), for the daily cap.
  final int stampsToday;

  /// This card after a change at the till.
  CustomerCard copyWith({int? stampCount, int? stampsToday}) => CustomerCard(
    uid: uid,
    name: name,
    stampCount: stampCount ?? this.stampCount,
    stampsToday: stampsToday ?? this.stampsToday,
  );
}
