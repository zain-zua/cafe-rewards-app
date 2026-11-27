/// Central place for Firestore collection names and route paths — avoids magic strings scattered across `services/` and
/// `router.dart`. See `app_structure.md` for the full collection/route map;
/// this file only defines what code actually references yet, and grows
/// with each phase.
library;

/// Firestore collection names.
abstract final class FirestoreCollections {
  static const users = 'users';
  static const customerCodes = 'customerCodes';

  /// Subcollection users/{uid}/days/{YYYY-MM-DD}: stamps given that day.
  static const days = 'days';
  static const menuCategories = 'menuCategories';
  static const menuItems = 'menuItems';
  static const promos = 'promos';
  static const stampLedger = 'stampLedger';
  static const staffDevice = 'staffDevice';
}

/// go_router route paths.
///
/// Customer and owner each get real top-level paths (not nested under a
/// shared "/home") so they're independently linkable on web — see the
/// "Needs proper URL routing" note in `project_decisions.md`. Owner routes
/// live under `/admin` so the web entry point reads as its own area.
abstract final class Routes {
  /// Loading screen while auth state is unknown (app start).
  static const splash = '/';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';

  /// Open to everyone, signed in or not.
  static const privacy = '/privacy';
  static const forgotPassword = '/forgot-password';

  /// "Check your email" — signed in, but email not verified yet.
  static const verifyEmail = '/verify-email';
  // Customer tabs, plus the full-screen QR code.
  static const customerHome = '/home';
  static const customerMenu = '/menu';
  static const customerRewards = '/rewards';
  static const customerProfile = '/profile';
  static const customerCode = '/code';

  // Owner tabs (all under /admin).
  static const ownerHome = '/admin';
  static const ownerMenu = '/admin/menu';
  static const ownerMenuNewItem = '/admin/menu/new';

  /// Followed by `/{itemId}`.
  static const ownerMenuItem = '/admin/menu/item';
  static const ownerOffers = '/admin/offers';
  static const ownerOfferNew = '/admin/offers/new';

  /// Followed by `/{offerId}`.
  static const ownerOfferItem = '/admin/offers/item';
  static const ownerTill = '/admin/till';
  static const ownerProfile = '/admin/profile';

  static const staffHome = '/scanner';
}
