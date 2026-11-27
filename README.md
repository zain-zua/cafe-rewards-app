# Café Rewards App

A white-label app for independent cafés: a digital stamp card for customers,
a fast till scanner for staff, and live totals, menu and offers for the owner,
plus a café website and an owner analytics report.

Flutter (Android, iPhone and web from one codebase) · Firebase (Auth, Cloud
Firestore, security rules) · Riverpod · go_router · 300+ automated tests in CI.

> Screens show demo data. The analytics report uses simulated data, shaped like
> what the app records. No real customers' data.

## The app

![Customer app: stamp card, QR code, menu, rewards](docs/images/app-customers.png)

![Till: scan, choose how many drinks, done](docs/images/app-till.png)

![Owner: live totals, menu editor, offers](docs/images/app-owner.png)

**Customers** sign up with email or Google, collect stamps on their phone and
show a personal QR code at the till (it works offline). They browse the menu
with a UK-allergen filter, see offers, and can download their data or delete
their account in the app.

**Staff** use one shared tablet at the till: scan (or type) the code, choose
how many drinks (1–5), done. Customers with free drinks ready can use one or
more at once. With no wifi, stamps are saved on the tablet and sync later.

**Owners** see today's totals (never a list of customers), edit the menu
(prices, the UK's 14 allergens, hide what's sold out) and post offers.

## The café website

![Café website: sign up, stamp card and offers](docs/images/website.png)

![Café website: the owner's menu with prices and allergens](docs/images/website-menu.png)

A fast, static website for each café, the part people find on Google. Its
menu, prices, allergens and offers come straight from what the owner edits in
the app (read at build time, so visitors never use up the café's database
allowance). **Sign up** and **Sign in** open the app in the browser. No
cookies or trackers, so no cookie banner.

## Owner insights (analytics demo)

![Owner insights overview](docs/images/insights-overview.png)

| Busy hours | Who comes back |
|---|---|
| ![Busy-hours heatmap](docs/images/insights-busy-hours.png) | ![Cohort retention and segments](docs/images/insights-customers.png) |

A Power BI-style report of what an owner could learn from the app's data:
visits and stamps month on month, busy hours by weekday, weekly cohort
retention, visit-frequency segments, free drinks redeemed and still owed.

- `website/insights/simulate.mjs` generates ~4 months of a café from a fixed
  seed, shaped like the app's ledger, with anonymous ids.
- `website/insights/metrics.mjs` computes the measures, totals only.
- The page shows how it would be built in Power BI: an export pipeline, a star
  schema (one fact table of till scans; date, hour and customer dimensions)
  and DAX measures.

![Power BI model and DAX](docs/images/insights-power-bi.png)

## How it's built

**Architecture**
- `lib/core` (config, theme, rules), `lib/models`, `lib/services`
  (repositories), `lib/providers` (Riverpod), `lib/features/<role>/` (screens).
- Repository interfaces: no Firebase calls in screens or providers;
  repositories return `Result<T>` (success or a typed failure).
- Everything café-specific (name, colours, fonts, logo, reward rules, legal
  details) lives in one `CafeConfig`; each café is its own build flavor and
  Firebase project.
- go_router redirects decide what each role may open; the app remembers the
  page a link asked for, even through the loading screen.

**Security and data**
- Free Firebase plan, no server code: `firestore.rules` validate every write.
  A stamp is one batched write (ledger entry, stamp count, daily counter), and
  the rules check the role, 1–5 per scan, an optional daily cap, and that the
  same stamp or free drink can never count twice.
- The public website may read only the menu items on sale and the offers that
  are switched on.
- Offline: Firestore's offline persistence is the till's queue; the rules check
  each write when it syncs.

**Privacy (UK GDPR)**: owners see totals only, the till looks up only the
customer being served, marketing is a separate unticked opt-in, and customers
can export or delete their data in the app.

**Café website** (`website/`): a static site per café, built from one
settings file, with the owner's live menu and offers read at build time,
schema.org café data for search, and no cookies or trackers.

## Tests and CI

GitHub Actions runs on every pull request:

- **176 Flutter tests**: repositories, rules logic, screens and role-based
  navigation, with fake repositories.
- **105 security-rules tests** against the Firestore emulator.
- **37 website tests**: the builder, menu and offers, and the analytics measures.

```sh
dart format lib test && flutter analyze && flutter test
cd firestore_tests && npm ci && npm test        # needs Java 21
node --test website/build.test.mjs website/menu.test.mjs website/offers.test.mjs website/insights/insights.test.mjs
```

App screenshots are rendered from the real screens with demo data:
`flutter test tool/screenshots/app_screenshots_test.dart`.

## Running it with your own Firebase

The Firebase settings in this repo are placeholders.

1. Create two Firebase projects (dev and prod) with Firestore and
   Authentication (Email/Password, Google).
2. `flutterfire configure` for each, writing `lib/firebase_options_dev.dart`
   and `lib/firebase_options_prod.dart`, and put each `google-services.json`
   in `android/app/src/dev/` and `android/app/src/prod/`.
3. Put your project ids in `.firebaserc`, then
   `firebase deploy --only firestore:rules --project dev`.
4. `flutter run -d chrome -t lib/main_dev.dart`

A new café's full set-up is in [docs/new_cafe_checklist.md](docs/new_cafe_checklist.md).

## About

Designed and built by **zain-zua** with AI pair programming (Claude Code):
I led the product, data-model and analytics decisions and tested the app end
to end; Claude Code wrote much of the code with me.

© 2026 zain-zua. All rights reserved. Shared to show my work; please don't
reuse the code without asking.
