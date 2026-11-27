// Tests for offers: which are live, the repository, the owner's Offers tab
// and "Offers for you" on customers' Home.

import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/core/formatting.dart';
import 'package:cafe_loyalty_app/core/uk_day.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:cafe_loyalty_app/models/promo.dart';
import 'package:cafe_loyalty_app/services/promo_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_promo_repository.dart';
import 'helpers/pump_router.dart';

/// Today's UK date, shifted by [days] (for end dates relative to now).
String day(int days) => ukDay(DateTime.now().add(Duration(days: days)));

void main() {
  group('Promo.isLiveOn', () {
    const today = '2026-11-25';

    test('on, with no end date or an end date today or later', () {
      expect(const Promo(id: 'a', title: 'A').isLiveOn(today), isTrue);
      expect(
        const Promo(id: 'a', title: 'A', endsOn: today).isLiveOn(today),
        isTrue,
      );
      expect(
        const Promo(id: 'a', title: 'A', endsOn: '2026-12-01').isLiveOn(today),
        isTrue,
      );
    });

    test('switched off, or ended yesterday', () {
      expect(
        const Promo(id: 'a', title: 'A', active: false).isLiveOn(today),
        isFalse,
      );
      const ended = Promo(id: 'a', title: 'A', endsOn: '2026-11-24');
      expect(ended.isLiveOn(today), isFalse);
      expect(ended.hasEndedBy(today), isTrue);
    });
  });

  test('formatDay and dayString', () {
    expect(formatDay('2026-12-24'), '24 Dec 2026');
    expect(dayString(DateTime(2026, 3, 5)), '2026-03-05');
  });

  group('FirebasePromoRepository', () {
    test(
      'saves offers; sorted soonest-ending first, then open-ended',
      () async {
        final firestore = FakeFirebaseFirestore();
        final repo = FirebasePromoRepository(firestore: firestore);

        await repo.savePromo(const Promo(id: '', title: 'Forever'));
        await repo.savePromo(
          const Promo(id: '', title: 'Christmas', endsOn: '2026-12-24'),
        );
        await repo.savePromo(
          const Promo(id: '', title: 'Black Friday', endsOn: '2026-11-28'),
        );

        final promos = await repo.watchPromos().first;
        expect(promos.map((p) => p.title), [
          'Black Friday',
          'Christmas',
          'Forever',
        ]);
        // No end date stored at all for open-ended offers.
        final forever = await firestore
            .collection('promos')
            .where('title', isEqualTo: 'Forever')
            .get();
        expect(forever.docs.single.data().containsKey('endsOn'), isFalse);
      },
    );

    test('delete removes it', () async {
      final repo = FirebasePromoRepository(firestore: FakeFirebaseFirestore());
      await repo.savePromo(const Promo(id: 'x', title: 'X'));
      await repo.deletePromo('x');
      expect(await repo.watchPromos().first, isEmpty);
    });
  });

  group('owner Offers tab', () {
    Future<FakePromoRepository> openOffers(
      WidgetTester tester, [
      List<Promo> promos = const [],
    ]) async {
      final fake = FakePromoRepository(promos);
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.owner)),
        promos: fake,
      );
      router.go(Routes.ownerOffers);
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('add an offer (title required)', (tester) async {
      final fake = await openOffers(tester);
      expect(find.text('No offers yet.'), findsOneWidget);

      await tester.tap(find.text('Add offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Give it a title'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Free cookie with any latte',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(fake.promos.single.title, 'Free cookie with any latte');
      expect(fake.promos.single.active, isTrue);
      expect(find.text('Showing'), findsOneWidget);
    });

    testWidgets('status shows hidden, end dates and ended offers', (
      tester,
    ) async {
      await openOffers(tester, [
        Promo(id: 'a', title: 'Soon', endsOn: day(3)),
        Promo(id: 'b', title: 'Old', endsOn: day(-2)),
        const Promo(id: 'c', title: 'Paused', active: false),
      ]);

      expect(find.text('Showing until ${formatDay(day(3))}'), findsOneWidget);
      expect(find.text('Ended ${formatDay(day(-2))}'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
    });

    testWidgets('the switch pauses an offer', (tester) async {
      final fake = await openOffers(tester, [
        const Promo(id: 'a', title: 'Free cookie'),
      ]);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(fake.promos.single.active, isFalse);
    });

    testWidgets('delete asks first', (tester) async {
      final fake = await openOffers(tester, [
        const Promo(id: 'a', title: 'Free cookie'),
      ]);

      await tester.tap(find.text('Free cookie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(fake.promos, isEmpty);
    });
  });

  group('customer Home', () {
    Future<void> openHome(WidgetTester tester, List<Promo> promos) async {
      await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
        promos: FakePromoRepository(promos),
      );
    }

    testWidgets('shows live offers only', (tester) async {
      await openHome(tester, [
        Promo(
          id: 'a',
          title: '2-for-1 lattes',
          description: 'Before 10am',
          endsOn: day(5),
        ),
        const Promo(id: 'b', title: 'Paused offer', active: false),
        Promo(id: 'c', title: 'Old offer', endsOn: day(-1)),
      ]);
      await tester.scrollUntilVisible(
        find.text('Offers for you'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('2-for-1 lattes'), findsOneWidget);
      expect(find.text('Before 10am'), findsOneWidget);
      expect(find.text('Until ${formatDay(day(5))}'), findsOneWidget);
      expect(find.text('Paused offer'), findsNothing);
      expect(find.text('Old offer'), findsNothing);
    });

    testWidgets('no offers: no "Offers for you" at all', (tester) async {
      await openHome(tester, [
        const Promo(id: 'b', title: 'Paused offer', active: false),
      ]);
      expect(find.text('Offers for you'), findsNothing);
    });
  });
}
