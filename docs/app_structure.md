# Café Loyalty App — Structure Reference

Config-driven, multi-tenant-ready, three roles (customer / shared-device staff / owner).
Built as a white-label product: each café gets its own branded deployment.

---

## Folder structure

```
lib/
  main.dart                          // Firebase init, runApp
  app.dart                           // MaterialApp.router, theme wiring
  router.dart                        // go_router, role-based redirect

  core/
    cafe_config.dart                 // per-deployment branding/identity (name, colors, logo, Firebase project)
    theme.dart                       // AppColors, AppTextStyles, appTheme — reads from CafeConfig
    result.dart                      // Result<T>, Success, Failure, AppException
    constants.dart                   // Firestore collection names, route paths
    extensions/
      money_format.dart              // int (pence) -> "£3.50"
      async_value_view.dart          // shared loading/error/data wrapper widget

  models/                            // pure data, no Firebase imports
    app_user.dart                    // uid, email, role, stampCount, marketingOptIn
    menu_item.dart                   // name, price, ingredients, allergens, category
    menu_category.dart
    promo.dart                       // title, description, startDate, endDate, active, pushOnCreate
    stamp_ledger_entry.dart          // uid, timestamp, staffDeviceId, delta

  services/                          // Firebase-facing, one interface + one impl per domain
    auth_repository.dart             // owner/customer email+password auth
    menu_repository.dart             // read/write menu items & categories
    loyalty_repository.dart          // issue/redeem as validated batch writes, read stamp count
    promo_repository.dart            // CRUD promos, trigger push on publish
    staff_device_repository.dart     // PIN-gate check for shared scanner device

  providers/                         // Riverpod wiring only — no business logic here
    auth_providers.dart
    menu_providers.dart
    loyalty_providers.dart
    promo_providers.dart

  features/
    auth/
      sign_in_screen.dart            // owner + customer sign-in
      sign_up_screen.dart            // customer sign-up (name, email, password, marketing opt-in)

    customer/
      customer_home_screen.dart      // bottom nav shell
      menu_screen.dart               // categories, items, allergen filter chips
      loyalty_card_screen.dart       // permanent customer QR (cached offline), stamp progress
      offers_screen.dart             // active promos feed

    staff/                           // shared till-side tablet, one shared staff account
      staff_pin_lock_screen.dart     // 4-digit PIN gate before scanner opens
      scanner_screen.dart            // scan customer QR -> loyalty_repository.issueStamps
      redemptions_today_screen.dart  // simple counter/list, no per-staff attribution

    owner/
      owner_home_screen.dart         // shell/nav for owner-only tools
      menu_editor_screen.dart        // add/edit/remove items & prices, no code needed
      promo_editor_screen.dart       // create/edit promo, toggle active, toggle "send push"
      stats_screen.dart              // active members, stamps this week, redemptions
      account_settings_screen.dart   // (later) export data, delete account paths

  widgets/                           // shared, dumb, reusable — only after 3rd repeated use
    app_button.dart
    section_divider.dart
    allergen_chip.dart

assets/
  <cafe_id>/
    logo.png
    fonts/                          // bundled wordmark + body fonts per deployment (no google_fonts at runtime)

firestore.rules                      // deny by default; role checks; validates every stamp/reward batch
```

---

## Firestore collections (per café / per Firebase project under Approach A)

```
users/{uid}                 role: customer | owner | staff (one shared staff account)
menuItems/{itemId}          category, name, price, ingredients, allergens
promos/{promoId}            title, description, startDate, endDate, active, pushOnCreate
stampLedger/{entryId}       uid, timestamp, delta, source
staffDevice/{deviceId}      pinHash, lastActiveAt   // shared device, not a user account
```

---

## Roles → access summary

| Role | Auth type | Can do |
|---|---|---|
| **customer** | Firebase email/password | View menu, hold QR loyalty card, view offers |
| **staff (shared device)** | One shared email/password account + device PIN | Scan QR, issue/redeem stamps, view today's count |
| **owner** | Firebase email/password | All of staff, plus menu editor, promo editor, stats |

---

## Multi-tenant path (later, Approach B)

When moving beyond Approach A (one Firebase project per café):
- Add `cafeId` to every document above
- Firestore rules scope every read/write by `request.auth.token.cafeId == resource.data.cafeId`
- `CafeConfig` stops being a build-time constant and becomes a Firestore-fetched document keyed by `cafeId`
- No screen-level code changes needed — only `services/` implementations change, because they sit behind repository interfaces

---

## Build phases mapped to this structure

| Phase | Folders touched |
|---|---|
| 1 — Foundation | `core/`, `auth/`, `router.dart` |
| 2 — Loyalty | `loyalty_repository.dart`, `firestore.rules`, `customer/loyalty_card_screen.dart`, `staff/` |
| 3 — Menu | `menu_repository.dart`, `customer/menu_screen.dart`, `owner/menu_editor_screen.dart` |
| 4 — Promos | `promo_repository.dart`, `owner/promo_editor_screen.dart`, `customer/offers_screen.dart` |
| 5 — Notifications | In-app offers only; push to all customers needs a server (Blaze) — revisit per café |
| 6 — Polish/store prep | `assets/`, app icons, privacy policy link, size optimization |
