# Project Decisions Log

Decisions made in planning that aren't captured elsewhere — read this alongside the other docs.

## Naming (locked in, don't change casually)
- **Project/folder name:** `cafe_loyalty_app` — deliberately generic, not café-specific, since
  this is a white-label product, not named after any one café.
- **Package/bundle ID:** `com.<yourname>.cafe_loyalty_app` — permanent once published to
  Play/App Store. Replace `<yourname>` with your actual name or a domain you own.
- **Display name** (what users see): "Demo Café" for now — lives in `CafeConfig`,
  not in the project name, so it's swappable per future client.

## Theme (demo palette — `demoCafeConfig`)
The source of truth is `demoCafeConfig` in `lib/core/cafe_config.dart`; each café
gets its own palette there. The demo is warm white + olive ("cozy"):

| Role (`CafePalette`) | Demo value | Used for |
|---|---|---|
| `cream` | `#FBFAF6` warm white | page background |
| `creamLight` | `#FFFFFF` white | panels that must stand out (QR code) |
| `warmGrey` | `#EEF0E4` olive tint | cards, chips, inputs |
| `accent` | `#5A6B2F` olive | stamp card, selected chips/tabs, highlights |
| `ink` | `#1F2419` | text |
| `inkMuted` | `#5E6352` | secondary text (5.4:1+ on cards) |

All text/background pairs pass WCAG AA (4.5:1); check new palettes the same way.
- Wordmark (café name): italic script/serif, accent colour, logo use only — never for
  body text or buttons.
- Category headers / buttons: bold grotesque sans, no italics, confident and heavy —
  matches the menu's typeset headers.
- Layout: flat, no shadows/gradients, hairline 1px dividers, buttons ~4–6px corners
  (not pill-shaped) — matches the menu's plain-rule, line-art aesthetic.
- These values are the **first** `CafeConfig` instance, not hardcoded into `theme.dart` —
  future white-label clients get their own color/font values through the same config object.

## Platform targets (confirmed)
- **Android + iOS**: full app — customer, staff (shared PIN-locked scanner device), owner.
- **Web**: **customer + owner.** Staff remains mobile-only (shared PIN-locked device) — a
  scanner has no reason to run in a browser and the till is a phone/tablet, not a laptop.
  - **Customer web**: for people who don't want to install the app — sign in, view menu, view
    loyalty card, view offers.
  - **Owner web**: menu editor, promo editor, stats — genuinely a better fit on a laptop than
    a phone screen for anything form/table-heavy. Same functionality as owner's mobile app,
    just a second entry point.
  `flutter create` should include `--platforms=android,ios,web` from project creation.

Implications:
- **No camera/scanner problem on web** — customers only ever *display* their QR (rendered as
  an image); owner never scans anything. The staff-scanner-on-browser risk flagged earlier
  doesn't apply, since staff is mobile-only.
- **SEO caveat (same one raised earlier for a marketing site):** Flutter Web renders to canvas,
  which search engines can't crawl well. Fine if reached only via a known link (Instagram bio,
  QR on the physical menu, a direct link) or the owner typing a URL she already knows — not
  fine if it needs to be discoverable via Google search. Expected to be a non-issue here since
  both customer and owner web access are link-based, not search-based.
- **Needs proper URL routing** via `go_router` — `/menu`, `/loyalty`, `/offers` for customers
  and `/admin/menu`, `/admin/promos`, `/admin/stats` for owner — real addressable URLs.
- **Owner role check must work identically on web and mobile** — same custom-claims check,
  same Firestore rules; only the UI/layout differs by platform, not the authorization logic.
- **Responsive layout** needed for both customer and owner web screens — owner screens in
  particular should be designed web-first/table-friendly rather than "mobile screen stretched
  wide."
- **Auth persistence on web** uses browser session storage — verify "stays signed in"
  behavior specifically on web during Phase 1 testing, don't assume parity with mobile.
- **Firebase web app registration** — one additional entry in `flutterfire configure`, no
  structural change otherwise.

## Open decision — not yet resolved
**PIN-lock on the shared staff scanner device**: proposed as a lightweight protection (4-digit
PIN required to open the scanner each time the tablet is picked up), since there's no per-staff
accountability with a shared device. Never confirmed whether to include it in the Phase 2 demo
or defer it to just before real launch. Default to including it — it's cheap to build and the
demo should already reflect real launch security, but confirm before building Phase 2's staff
scanner screen.

## Confirmed non-goals for v1 (don't get talked into these early)
- No till/POS integration — loyalty stamping is fully decoupled from payment, by design.
- No individual staff logins — one shared staff account on a PIN-locked device.
- No native Starbucks-style feature parity — v1 is a stamp card + menu + promos, not a
  full ordering platform (ordering is Phase 4, optional, later).
