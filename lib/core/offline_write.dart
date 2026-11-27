import 'dart:async';

/// Waits briefly for a Firestore write to reach the server.
///
/// Firestore applies a write on the device straight away (so the app
/// shows it), keeps it in an on-device queue, and sends it when there's a
/// connection. Its `commit()` Future only finishes once the *server*
/// replies, which offline means "not until the wifi is back". The till
/// can't wait that long, so:
///
/// - the server confirms within [wait] → returns true ("saved");
/// - it fails within [wait] → throws, like the original Future;
/// - still waiting after [wait] → returns false ("saved on this device,
///   will sync"). If the server later rejects it, [onLateFailure] gets the
///   error, so staff can be told.
Future<bool> commitOrQueue(
  Future<void> commit, {
  Duration wait = const Duration(seconds: 4),
  void Function(Object error)? onLateFailure,
  void Function()? onLateSuccess,
}) async {
  final settled = Completer<bool>();
  var timedOut = false;

  commit.then(
    (_) {
      if (!timedOut) {
        settled.complete(true);
      } else {
        onLateSuccess?.call();
      }
    },
    onError: (Object error, StackTrace stack) {
      if (!timedOut) {
        settled.completeError(error, stack);
      } else {
        onLateFailure?.call(error);
      }
    },
  );

  final timer = Timer(wait, () {
    if (settled.isCompleted) return;
    timedOut = true;
    settled.complete(false);
  });

  try {
    return await settled.future;
  } finally {
    timer.cancel();
  }
}
