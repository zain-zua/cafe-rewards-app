# Café Loyalty App — v1 Feature Spec

White-label café loyalty/menu/ordering app, deployed separately for each café.

## Roles

- **customer** — Firebase email/password auth. Views menu, holds loyalty QR card, sees offers.
- **owner** — Firebase email/password auth. Manages menu, promos, stats.
- **staff** — one shared account (`role: staff`) signed in on a PIN-locked tablet at the till, scan-only. No per-person staff logins.

## Phase 1 — Foundation
Auth (email/password), Firestore `users/{uid}` doc with role, go_router role-based redirect,
Riverpod auth state. Definition of done: sign up → land on customer shell; change role in
console → restart → land on staff/owner shell.

## Phase 2 — Loyalty
QR-based stamp card. Each customer has a permanent random code (not their uid), cached on the
phone so it works offline; the owner can regenerate it if it leaks. Fraud is limited on the
server instead: max 5 drinks per scan, duplicate checks, and an optional daily cap.
No Cloud Functions (free Spark plan). The staff tablet looks up the code and writes one batch:
a `stampLedger` entry (id = scan id, so no duplicates), the new `stampCount` and the day counter.
Firestore rules validate the batch: staff role, 1-5 per scan, counts add up (optional daily cap per café; none by default).
Redemption is the same kind of batch: stampCount minus 8 (leftovers carry over), logged.
Firestore offline persistence queues writes; rules check them on sync. Manual code entry is
the fallback.

## Phase 3 — Menu
Menu loaded from Firestore `menuItems` collection (see the client's real menu, structured
separately). Owner can add/edit/remove items and prices without touching code. Customer-facing
menu includes allergen filter chips.

## Phase 4 — Promos (owner interface)
Owner creates/edits promos: title, description, start/end date, active toggle, and a
`pushOnCreate` toggle (owner decides per-promo whether it also fires a push notification).
Customer-facing offers feed shows active promos.

## Phase 5 — Notifications
FCM wiring, both platforms. Push tied to promo publish (see Phase 4). This is the feature that
solves the core business problem: reaching the café's existing social following directly,
off-platform.

## Phase 6 — Polish & store prep
App icons, splash screen, size optimization (App Bundle not APK, image compression, no
google_fonts runtime download), privacy policy + terms of service links, Play/App Store listing
prep. Google Play requires a 14-day closed test with 12+ testers before production release
(personal developer accounts) — start recruiting testers during Phase 5, not after Phase 6.

## Explicitly out of scope for v1
- Payments/checkout (PCI compliance, Stripe onboarding — add later if ordering phase is built)
- Individual staff accounts (deliberate: shared till-side device instead)
- Till/POS integration (stamp issuance is fully decoupled from payment — no wire between systems)
- iOS-specific work until Android demo proves out (build via Codemagic cloud CI when needed —
  no Mac required for a light release cadence)

## Legal/compliance minimums before real launch
- Privacy policy (required by app stores + UK GDPR, since the app collects email, name,
  marketing consent)
- Terms of service for the loyalty scheme (stamp expiry, no cash value, etc.)
- Account deletion path (GDPR right to be forgotten — manual via email is fine for v1)
