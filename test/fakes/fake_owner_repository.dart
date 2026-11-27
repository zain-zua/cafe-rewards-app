import 'dart:async';

import 'package:cafe_loyalty_app/core/result.dart';
import 'package:cafe_loyalty_app/models/today_stats.dart';
import 'package:cafe_loyalty_app/services/owner_repository.dart';

/// An [OwnerRepository] for tests: the test sets today's numbers.
class FakeOwnerRepository implements OwnerRepository {
  FakeOwnerRepository({TodayStats? today, this.customers = 0})
    : _today = today ?? const TodayStats.empty('2026-11-25');

  TodayStats _today;
  final int customers;
  final _changes = StreamController<TodayStats>.broadcast();

  /// Pretend the till just did something.
  void emit(TodayStats stats) {
    _today = stats;
    _changes.add(stats);
  }

  @override
  Stream<TodayStats> watchToday() async* {
    yield _today;
    yield* _changes.stream;
  }

  @override
  Future<Result<int>> countCustomers() async => Success(customers);
}
