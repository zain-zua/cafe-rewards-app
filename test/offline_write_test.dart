import 'dart:async';

import 'package:cafe_loyalty_app/core/offline_write.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('server confirms quickly → true ("saved")', () {
    fakeAsync((async) {
      bool? result;
      final commit = Completer<void>();
      commitOrQueue(commit.future).then((r) => result = r);

      async.elapse(const Duration(seconds: 1));
      commit.complete();
      async.flushMicrotasks();

      expect(result, isTrue);
    });
  });

  test('fails quickly → the error comes straight back', () {
    fakeAsync((async) {
      Object? error;
      final commit = Completer<void>();
      commitOrQueue(commit.future).catchError((Object e) {
        error = e;
        return false;
      });

      commit.completeError(StateError('permission-denied'));
      async.flushMicrotasks();

      expect(error, isA<StateError>());
    });
  });

  test('no reply in time → false ("will sync"), then late result reported', () {
    fakeAsync((async) {
      bool? result;
      Object? lateError;
      final commit = Completer<void>();
      commitOrQueue(
        commit.future,
        onLateFailure: (e) => lateError = e,
      ).then((r) => result = r);

      async.elapse(const Duration(seconds: 5));
      expect(result, isFalse);

      // Hours later the wifi is back and the server refuses it.
      commit.completeError(StateError('permission-denied'));
      async.flushMicrotasks();
      expect(lateError, isA<StateError>());
    });
  });

  test('late success is reported too', () {
    fakeAsync((async) {
      var lateOk = false;
      final commit = Completer<void>();
      commitOrQueue(commit.future, onLateSuccess: () => lateOk = true);

      async.elapse(const Duration(seconds: 5));
      commit.complete();
      async.flushMicrotasks();

      expect(lateOk, isTrue);
    });
  });
}
