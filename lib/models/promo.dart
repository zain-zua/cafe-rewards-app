/// An offer the owner shows on customers' Home, e.g. "2-for-1 lattes
/// before 10am".
class Promo {
  const Promo({
    required this.id,
    required this.title,
    this.description = '',
    this.active = true,
    this.endsOn,
  });

  /// Empty for an offer not saved yet.
  final String id;
  final String title;
  final String description;

  /// False = switched off by the owner.
  final bool active;

  /// Last UK day it shows, 'YYYY-MM-DD'; null = until switched off.
  final String? endsOn;

  /// Shown to customers on [today] ('YYYY-MM-DD', UK)? 'YYYY-MM-DD'
  /// strings compare in date order, so a plain comparison works.
  bool isLiveOn(String today) =>
      active && (endsOn == null || endsOn!.compareTo(today) >= 0);

  /// Past its end date (it may still be switched on).
  bool hasEndedBy(String today) =>
      endsOn != null && endsOn!.compareTo(today) < 0;

  Promo copyWith({
    String? title,
    String? description,
    bool? active,
    String? endsOn,
    bool clearEndsOn = false,
  }) => Promo(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    active: active ?? this.active,
    endsOn: clearEndsOn ? null : (endsOn ?? this.endsOn),
  );
}
