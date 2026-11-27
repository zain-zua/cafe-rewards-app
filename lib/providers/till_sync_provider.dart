import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the till shows about saving while offline.
class TillSyncState {
  const TillSyncState({this.waiting = 0, this.problems = const []});

  /// Stamps/redeems saved on this tablet, not yet confirmed by the server
  /// (this session only: Firestore still sends ones from before a restart,
  /// they just aren't counted here).
  final int waiting;

  /// Queued writes the server refused when they synced, for staff to
  /// check.
  final List<String> problems;

  TillSyncState copyWith({int? waiting, List<String>? problems}) =>
      TillSyncState(
        waiting: waiting ?? this.waiting,
        problems: problems ?? this.problems,
      );
}

/// Kept for the app's lifetime (not autoDispose), so a write that syncs
/// after staff leave the scanner is still counted correctly.
final tillSyncProvider = NotifierProvider<TillSync, TillSyncState>(
  TillSync.new,
);

class TillSync extends Notifier<TillSyncState> {
  @override
  TillSyncState build() => const TillSyncState();

  void queued() => state = state.copyWith(waiting: state.waiting + 1);

  void synced() => state = state.copyWith(waiting: _oneLess());

  void refused(String message) => state = state.copyWith(
    waiting: _oneLess(),
    problems: [...state.problems, message],
  );

  /// Staff have read the problems.
  void dismissProblems() => state = state.copyWith(problems: const []);

  int _oneLess() => state.waiting > 0 ? state.waiting - 1 : 0;
}
