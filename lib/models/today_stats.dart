import 'ledger_entry.dart';

/// The owner's dashboard for one UK day, worked out from that day's
/// ledger entries.
class TodayStats {
  const TodayStats({
    required this.day,
    required this.stampsGiven,
    required this.freeDrinksRedeemed,
    required this.customersServed,
    required this.latest,
  });

  const TodayStats.empty(this.day)
    : stampsGiven = 0,
      freeDrinksRedeemed = 0,
      customersServed = 0,
      latest = const [];

  /// 'YYYY-MM-DD' (UK).
  final String day;
  final int stampsGiven;
  final int freeDrinksRedeemed;

  /// Different customers who got stamps or a free drink today.
  final int customersServed;

  /// Most recent entries first.
  final List<LedgerEntry> latest;
}
