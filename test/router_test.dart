// Tests for the role-based redirects in lib/router.dart: each kind of
// user must land on their own screen and be kept out of the others.

import 'package:cafe_loyalty_app/core/constants.dart';
import 'package:cafe_loyalty_app/features/auth/forgot_password_screen.dart';
import 'package:cafe_loyalty_app/features/auth/sign_in_screen.dart';
import 'package:cafe_loyalty_app/features/auth/sign_up_screen.dart';
import 'package:cafe_loyalty_app/features/auth/splash_screen.dart';
import 'package:cafe_loyalty_app/features/auth/verify_email_screen.dart';
import 'package:cafe_loyalty_app/features/customer/customer_home_screen.dart';
import 'package:cafe_loyalty_app/features/owner/owner_dashboard_screen.dart';
import 'package:cafe_loyalty_app/features/staff/staff_home_screen.dart';
import 'package:cafe_loyalty_app/models/app_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_repository.dart';
import 'helpers/pump_router.dart';

void main() {
  group('lands on the right screen', () {
    testWidgets('signed out → sign-in', (tester) async {
      await pumpRouter(tester, FakeAuthRepository());
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('customer → customer home', (tester) async {
      await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
      );
      expect(find.byType(CustomerHomeScreen), findsOneWidget);
    });

    testWidgets('owner → owner home', (tester) async {
      await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.owner)),
      );
      expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    });

    testWidgets('staff → scanner', (tester) async {
      await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.staff)),
      );
      expect(find.byType(StaffHomeScreen), findsOneWidget);
    });
  });

  group('keeps users out of other areas', () {
    testWidgets('signed out cannot open owner area', (tester) async {
      final router = await pumpRouter(tester, FakeAuthRepository());
      router.go(Routes.ownerHome);
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('signed out can open sign-up', (tester) async {
      final router = await pumpRouter(tester, FakeAuthRepository());
      router.go(Routes.signUp);
      await tester.pumpAndSettle();
      expect(find.byType(SignUpScreen), findsOneWidget);
    });

    testWidgets('customer cannot open owner area or scanner', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
      );
      for (final route in [Routes.ownerHome, Routes.staffHome]) {
        router.go(route);
        await tester.pumpAndSettle();
        expect(find.byType(CustomerHomeScreen), findsOneWidget);
      }
    });

    testWidgets('staff cannot open owner area', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.staff)),
      );
      router.go(Routes.ownerHome);
      await tester.pumpAndSettle();
      expect(find.byType(StaffHomeScreen), findsOneWidget);
    });

    testWidgets('signed-in user is sent away from sign-in', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.owner)),
      );
      router.go(Routes.signIn);
      await tester.pumpAndSettle();
      expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    });
  });

  group('password reset', () {
    testWidgets('sign-in → reset → email sent → back to sign-in', (
      tester,
    ) async {
      final fake = FakeAuthRepository();
      await pumpRouter(tester, fake);

      // The email typed on sign-in is carried over to the reset screen.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'alice@example.com',
      );
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(find.text('alice@example.com'), findsOneWidget);

      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(fake.resetEmailsSent, ['alice@example.com']);
      expect(find.textContaining('a reset link is on its way'), findsOneWidget);

      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('signed-in users are sent away from reset', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.customer)),
      );
      router.go(Routes.forgotPassword);
      await tester.pumpAndSettle();
      expect(find.byType(CustomerHomeScreen), findsOneWidget);
    });
  });

  group('Google sign-in', () {
    testWidgets('"Continue with Google" → home', (tester) async {
      final fake = FakeAuthRepository()
        ..googleUser = testUser(UserRole.customer);
      await pumpRouter(tester, fake);

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.byType(CustomerHomeScreen), findsOneWidget);
    });

    testWidgets('closing the Google window stays quietly on sign-in', (
      tester,
    ) async {
      await pumpRouter(tester, FakeAuthRepository()); // googleUser: null

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('also offered on sign-up', (tester) async {
      final router = await pumpRouter(tester, FakeAuthRepository());
      router.go(Routes.signUp);
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
    });
  });

  group('email verification', () {
    final unverified = testUser(UserRole.customer, emailVerified: false);

    testWidgets('unverified → "check your email", not home', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: unverified),
      );
      expect(find.byType(VerifyEmailScreen), findsOneWidget);

      router.go(Routes.customerHome);
      await tester.pumpAndSettle();
      expect(find.byType(VerifyEmailScreen), findsOneWidget);
    });

    testWidgets('checks every few seconds; moves on once verified', (
      tester,
    ) async {
      final fake = FakeAuthRepository(signedInAs: unverified);
      await pumpRouter(tester, fake);

      await tester.pump(VerifyEmailScreen.checkInterval);
      expect(fake.verificationChecks, 1);

      fake.emit(testUser(UserRole.customer)); // link clicked
      await tester.pumpAndSettle();
      expect(find.byType(CustomerHomeScreen), findsOneWidget);
    });

    testWidgets('resend and use a different account', (tester) async {
      final fake = FakeAuthRepository(signedInAs: unverified);
      await pumpRouter(tester, fake);

      await tester.tap(find.text('Resend email'));
      await tester.pumpAndSettle();
      expect(fake.verificationEmailsSent, 1);

      await tester.tap(find.text('Use a different account'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('verified users are sent away from it', (tester) async {
      final router = await pumpRouter(
        tester,
        FakeAuthRepository(signedInAs: testUser(UserRole.owner)),
      );
      router.go(Routes.verifyEmail);
      await tester.pumpAndSettle();
      expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    });
  });

  group('app start', () {
    testWidgets('shows splash, not sign-in, while loading', (tester) async {
      final fake = FakeAuthRepository(stillLoading: true);
      await pumpRouter(tester, fake);
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(SignInScreen), findsNothing);

      fake.emit(testUser(UserRole.owner));
      await tester.pumpAndSettle();
      expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    });

    // The café website's "Sign up free" opens the web app at /sign-up; the
    // app must still be on sign-up after the splash, not on sign-in.
    testWidgets('opened at sign-up → sign-up once loaded', (tester) async {
      final fake = FakeAuthRepository(stillLoading: true);
      final router = await pumpRouter(tester, fake);
      router.go(Routes.signUp);
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);

      fake.emit(null);
      await tester.pumpAndSettle();
      expect(find.byType(SignUpScreen), findsOneWidget);
    });

    testWidgets('opened at a page you may see → that page', (tester) async {
      final fake = FakeAuthRepository(stillLoading: true);
      final router = await pumpRouter(tester, fake);
      router.go(Routes.customerMenu);
      await tester.pump();

      fake.emit(testUser(UserRole.customer));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        Routes.customerMenu,
      );
    });

    testWidgets('opened at a page you may not see → your own', (tester) async {
      final fake = FakeAuthRepository(stillLoading: true);
      final router = await pumpRouter(tester, fake);
      router.go(Routes.ownerHome);
      await tester.pump();

      fake.emit(null);
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('ignores a "from" that leaves the app', (tester) async {
      final fake = FakeAuthRepository(stillLoading: true);
      final router = await pumpRouter(tester, fake);
      router.go('${Routes.splash}?from=https://evil.example/sign-up');
      await tester.pump();

      fake.emit(null);
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });
  });

  group('reacts to auth changes', () {
    testWidgets('role changed in console → new home', (tester) async {
      final fake = FakeAuthRepository(signedInAs: testUser(UserRole.customer));
      await pumpRouter(tester, fake);

      fake.emit(testUser(UserRole.owner));
      await tester.pumpAndSettle();

      expect(find.byType(OwnerDashboardScreen), findsOneWidget);
    });

    testWidgets('sign out → sign-in', (tester) async {
      final fake = FakeAuthRepository(signedInAs: testUser(UserRole.customer));
      final router = await pumpRouter(tester, fake);
      router.go(Routes.customerProfile); // Sign out lives on Profile
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('sign in → home', (tester) async {
      final fake = FakeAuthRepository();
      await pumpRouter(tester, fake);

      fake.emit(testUser(UserRole.staff));
      await tester.pumpAndSettle();

      expect(find.byType(StaffHomeScreen), findsOneWidget);
    });
  });
}
