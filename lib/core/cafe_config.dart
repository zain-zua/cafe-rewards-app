import 'package:flutter/painting.dart' show Color;

/// A deployment's branding identity — display name, palette, logo asset.
///
/// Every café-specific value the app renders lives on an instance of this
/// class rather than being hardcoded into `theme.dart` or a screen.
/// Onboarding a new white-label client means constructing a new
/// `CafeConfig`, not editing app code — see `architecture_conventions.md`
/// ("Config-driven branding").
///
/// This does NOT decide which Firebase project the app talks to — that's
/// the dev/prod flavor axis, wired up per-entrypoint in `main_dev.dart` /
/// `main_prod.dart`. A single `CafeConfig` (e.g. [demoCafeConfig]) is
/// used across both flavors, since it's the same café's branding either way.
class CafeConfig {
  const CafeConfig({
    required this.cafeId,
    required this.displayName,
    required this.colors,
    required this.logoAssetPath,
    this.fonts = const CafeFonts(),
    this.currencySymbol = '£',
    this.loyalty = const LoyaltyRules(),
    required this.legal,
  });

  /// Stable identifier for this deployment. Used for asset paths under
  /// `assets/<cafeId>/`. Each café is its own deployment (own Firebase
  /// project), so this is not needed in Firestore today — but keeping it
  /// leaves the door open to a shared multi-tenant backend later.
  final String cafeId;

  /// Name shown to users — NOT the project/package name, which stays
  /// generic (`cafe_loyalty_app`) regardless of which café this is.
  final String displayName;

  final CafePalette colors;

  final String logoAssetPath;

  /// Font families (bundled in pubspec.yaml) for headings and body text.
  final CafeFonts fonts;

  /// Shown before menu prices.
  final String currencySymbol;

  /// Stamp-card rules shown to customers and staff. The security rules
  /// (firestore.rules) enforce the same numbers on the server.
  final LoyaltyRules loyalty;

  /// Who is responsible for customers' data (the café is the data
  /// controller under UK GDPR), for the privacy policy.
  final CafeLegal legal;
}

/// The café's legal details, shown in the privacy policy.
class CafeLegal {
  const CafeLegal({
    required this.businessName,
    required this.address,
    required this.privacyEmail,
  });

  /// Registered name of the business, e.g. "Demo Café Ltd".
  final String businessName;

  /// Postal address for privacy requests.
  final String address;

  /// Where customers send privacy questions and requests.
  final String privacyEmail;
}

/// A café's typefaces. Each family must be bundled under `fonts:` in
/// pubspec.yaml, so the app looks right offline.
class CafeFonts {
  const CafeFonts({this.heading = 'Fraunces', this.body = 'DM Sans'});

  /// Display font for titles and big numbers.
  final String heading;

  /// Everything else: body text, buttons, labels.
  final String body;
}

/// How the stamp card works for one café.
class LoyaltyRules {
  const LoyaltyRules({
    this.stampsPerReward = 8,
    this.maxStampsPerScan = 5,
    this.dailyStampCap,
  });

  /// Stamps needed for one free drink. Leftover stamps carry over.
  final int stampsPerReward;

  /// Most drinks staff can stamp in one scan.
  final int maxStampsPerScan;

  /// Most stamps one customer can get per day (UK). Null = no daily
  /// limit: as many as the drinks they buy.
  final int? dailyStampCap;

  /// Stamps still allowed today after [stampsToday], or null when there
  /// is no daily limit.
  int? stampsLeftToday(int stampsToday) {
    final cap = dailyStampCap;
    return cap == null ? null : (cap - stampsToday).clamp(0, cap);
  }

  /// Most drinks one scan may stamp right now: the per-scan limit, or
  /// what's left of a daily limit if that's lower. 0 = none today.
  int maxForScan(int stampsToday) {
    final left = stampsLeftToday(stampsToday);
    return left == null || left > maxStampsPerScan ? maxStampsPerScan : left;
  }

  /// Free drinks a customer can claim with [stampCount] stamps.
  int rewardsAvailable(int stampCount) => stampCount ~/ stampsPerReward;

  /// Progress towards the next free drink, e.g. 11 stamps → 3 (of 8).
  int stampsTowardsNext(int stampCount) => stampCount % stampsPerReward;
}

/// A deployment's color palette, kept separate from [CafeConfig] so
/// `theme.dart` only ever needs to depend on this, not the full config.
class CafePalette {
  const CafePalette({
    required this.cream,
    required this.creamLight,
    required this.ink,
    required this.accent,
    required this.warmGrey,
    required this.inkMuted,
  });

  /// Page background.
  final Color cream;

  /// Bright panels that must stand out, e.g. behind the QR code.
  final Color creamLight;
  final Color ink;

  /// Primary brand accent (e.g. the demo café's olive green). Named
  /// generically, not "olive", so each deployment's palette reads
  /// naturally through this same field.
  final Color accent;

  /// Cards and chips on the cream background.
  final Color warmGrey;

  /// Secondary text (dates, hints). Must keep 4.5:1 contrast on cream.
  final Color inkMuted;
}

/// Neutral demo café used for development, testing and pitches.
///
/// A real client gets its own config like this one (and its own flavor);
/// see the "Theme" section of `project_decisions.md` for the palette.
const demoCafeConfig = CafeConfig(
  cafeId: 'demo_cafe',
  displayName: 'Demo Café',
  colors: CafePalette(
    cream: Color(0xFFFBFAF6),
    creamLight: Color(0xFFFFFFFF),
    ink: Color(0xFF1F2419),
    accent: Color(0xFF5A6B2F),
    warmGrey: Color(0xFFEEF0E4),
    inkMuted: Color(0xFF5E6352),
  ),
  logoAssetPath: 'assets/demo_cafe/logo.png',
  // Placeholders: a real café fills in its own before launch.
  legal: CafeLegal(
    businessName: 'Demo Café Ltd',
    address: '[Café address]',
    privacyEmail: 'privacy@example.com',
  ),
);
