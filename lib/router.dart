import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/constants.dart';
import 'features/auth/forgot_password_screen.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/auth/sign_up_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/auth/verify_email_screen.dart';
import 'features/customer/customer_code_screen.dart';
import 'features/customer/customer_home_screen.dart';
import 'features/customer/customer_menu_screen.dart';
import 'features/customer/customer_profile_screen.dart';
import 'features/customer/customer_rewards_screen.dart';
import 'features/customer/customer_shell.dart';
import 'features/legal/privacy_policy_screen.dart';
import 'features/owner/menu_item_editor_screen.dart';
import 'features/owner/owner_menu_screen.dart';
import 'features/owner/owner_offers_screen.dart';
import 'features/owner/promo_editor_screen.dart';
import 'features/owner/owner_dashboard_screen.dart';
import 'features/owner/owner_profile_screen.dart';
import 'features/owner/owner_shell.dart';
import 'features/staff/staff_home_screen.dart';
import 'models/app_user.dart';
import 'providers/auth_providers.dart';

/// Notifies go_router's `refreshListenable` whenever [authStateProvider]
/// changes, so `redirect` re-runs on sign-in/out or a role change without
/// recreating the `GoRouter` itself (which would drop navigation state).
///
/// Deliberately listens to the *provider* rather than opening a second
/// subscription on `AuthRepository.authStateChanges()` — that stream
/// already carries a live Firestore listen on the user doc, and a second
/// independent subscription would double that read for no benefit (see
/// "Reads over writes" in architecture_conventions.md).
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(authStateProvider, (_, _) => notifyListeners());
  }
}

/// The app's router: a single `GoRouter` instance for the app's lifetime.
/// `redirect` is the only place role-based access is decided — screens
/// never need to check "am I allowed here", they just exist behind the
/// right redirect.
final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) => _redirect(ref, state),
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: Routes.signIn,
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: Routes.signUp,
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: Routes.forgotPassword,
        // The sign-in screen passes the typed email as `extra`.
        builder: (context, state) =>
            ForgotPasswordScreen(initialEmail: state.extra as String?),
      ),
      GoRoute(
        path: Routes.privacy,
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: Routes.verifyEmail,
        builder: (context, state) => const VerifyEmailScreen(),
      ),

      // Customer: four tabs behind the floating bottom nav. Each tab
      // ("branch") keeps its own place when you switch away and back.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            CustomerShell(navigationShell: navigationShell),
        branches: [
          for (final (path, screen) in [
            (Routes.customerHome, const CustomerHomeScreen()),
            (Routes.customerMenu, const CustomerMenuScreen()),
            (Routes.customerRewards, const CustomerRewardsScreen()),
            (Routes.customerProfile, const CustomerProfileScreen()),
          ])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => screen)],
            ),
        ],
      ),
      // Full screen, above the tabs.
      GoRoute(
        path: Routes.customerCode,
        builder: (context, state) => const CustomerCodeScreen(),
      ),

      // Owner: Today, Menu, Offers, Till, Profile behind the glass nav.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            OwnerShell(navigationShell: navigationShell),
        branches: [
          for (final (path, screen) in [
            (Routes.ownerHome, const OwnerDashboardScreen()),
            (Routes.ownerMenu, const OwnerMenuScreen()),
            (Routes.ownerOffers, const OwnerOffersScreen()),
            (Routes.ownerTill, const StaffHomeScreen(embedded: true)),
            (Routes.ownerProfile, const OwnerProfileScreen()),
          ])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => screen)],
            ),
        ],
      ),
      // Owner's item editor, full screen above the tabs.
      GoRoute(
        path: Routes.ownerMenuNewItem,
        builder: (context, state) => MenuItemEditorScreen(
          categoryId: state.uri.queryParameters['category'],
        ),
      ),
      GoRoute(
        path: '${Routes.ownerMenuItem}/:itemId',
        builder: (context, state) =>
            MenuItemEditorScreen(itemId: state.pathParameters['itemId']),
      ),
      // Owner's offer editor, full screen above the tabs.
      GoRoute(
        path: Routes.ownerOfferNew,
        builder: (context, state) => const PromoEditorScreen(),
      ),
      GoRoute(
        path: '${Routes.ownerOfferItem}/:promoId',
        builder: (context, state) =>
            PromoEditorScreen(promoId: state.pathParameters['promoId']),
      ),
      GoRoute(
        path: Routes.staffHome,
        builder: (context, state) => const StaffHomeScreen(),
      ),
    ],
  );
});

/// Pages each role may open; the first is where they land.
const _pagesForRole = {
  UserRole.customer: [
    Routes.customerHome,
    Routes.customerMenu,
    Routes.customerRewards,
    Routes.customerProfile,
    Routes.customerCode,
  ],
  UserRole.owner: [
    Routes.ownerHome,
    Routes.ownerMenu,
    Routes.ownerOffers,
    Routes.ownerTill,
    Routes.ownerProfile,
  ],
  UserRole.staff: [Routes.staffHome],
};

String? _redirect(Ref ref, GoRouterState state) {
  final authState = ref.read(authStateProvider);
  final location = state.matchedLocation;

  // Auth state hasn't resolved yet (app start: Firebase is restoring the
  // session and loading the profile) — show the splash screen instead of
  // flashing sign-in. The page asked for goes along as ?from=, so the app
  // can still open it afterwards (e.g. the café website's "Sign up" link
  // opens /sign-up).
  if (!authState.hasValue && !authState.hasError) {
    if (location == Routes.splash) return null;
    return Uri(
      path: Routes.splash,
      queryParameters: {'from': state.uri.toString()},
    ).toString();
  }

  // Where the user wants to be: the page they opened, or after the
  // splash, the one they opened before it. Only a path inside the app.
  final from = location == Routes.splash
      ? state.uri.queryParameters['from']
      : null;
  final wanted =
      (from != null && from.startsWith('/') && !from.startsWith('//'))
      ? Uri.parse(from)
      : state.uri;
  final wantedPath = wanted.path;
  // Stay put if that's where we are; otherwise go there.
  String? goTo(Uri target) => target.path == location ? null : '$target';

  // Anyone may read the privacy policy, signed in or not.
  if (wantedPath == Routes.privacy) return goTo(wanted);

  final user = authState.value;
  // Screens for signed-out users only.
  const authRoutes = {Routes.signIn, Routes.signUp, Routes.forgotPassword};

  if (user == null) {
    return authRoutes.contains(wantedPath) ? goTo(wanted) : Routes.signIn;
  }

  // Signed in but the email link isn't clicked yet: only the
  // "Check your email" screen is allowed.
  if (!user.emailVerified) {
    return location == Routes.verifyEmail ? null : Routes.verifyEmail;
  }

  final allowed = _pagesForRole[user.role]!;
  // A page, or anything under it (e.g. /admin/menu/new under /admin/menu).
  bool isAllowed(String page) =>
      wantedPath == page || wantedPath.startsWith('$page/');
  return allowed.any(isAllowed) ? goTo(wanted) : allowed.first;
}
