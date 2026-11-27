# Architecture & Conventions

Calibrated for: one developer, might hand over or resell later, needs to still be
maintainable in three years. Not calibrated for a fifteen-person team — avoid over-engineering.

## Non-negotiable from day one (expensive to retrofit later)

1. **Two Firebase projects/flavors from the start** (dev + prod, extendable to demo/white-label
   flavors later). Adding flavors after 8 screens exist means touching every config file and
   both native folders — an hour now vs. days later.
2. **Repository interfaces, not direct Firebase calls in UI.** Every feature gets an abstract
   repository + a Firebase implementation (see `AuthRepository` / `FirebaseAuthRepository`
   pattern from Phase 1). This is what makes the codebase testable and swappable later
   (e.g. migrating from per-café Firebase projects to a shared multi-tenant backend).
3. **Roles live on the user doc and the rules lock them.** Security rules read
   `users/{uid}.role` with `get()`. That is safe because no app write may change `role`
   (only the Firebase console can). There are no Cloud Functions (free Spark plan), so
   custom claims are not used.

## Rule of three
Don't abstract shared widgets on the first occurrence — abstract on the third. Premature
`common/` folders are how solo projects end up with code nobody wants to touch. Do build,
once, from day one: the `AsyncView` loading/error/data wrapper, a single `MoneyFormat`
extension, and the Firestore typed-collection converter — these are known-repeated patterns,
not premature abstractions.

## Where NOT to share code
Customer and staff/owner shells look superficially similar (lists, cards, nav) but should
**not** be unified behind `if (isStaff)` branching. Share primitives (buttons, spacing, cards);
keep the compositions (screens) separate. Branching inside shared widgets is how both surfaces
become unmaintainable together.

## Config-driven branding (for white-label reuse)
All café-specific values — display name, accent color, logo asset, Firebase project ID — live
in a single `CafeConfig` object, never hardcoded into theme/screens. See `app_structure.md` for
the exact file layout. This is what lets the same codebase serve multiple cafés with a config
swap instead of a rebuild.

## Reads over writes — Firestore cost/perf discipline
- Cache the menu client-side; only re-fetch when a `menuVersion` field changes.
- Denormalize computed values (e.g. `stampCount`) onto the user doc — don't recompute from
  the ledger for display.
- Always `.limit()` queries, especially any staff-facing "today's orders" style query.
- Use `ref.watch(provider.select(...))` rather than watching whole models, to avoid
  unnecessary rebuilds.

## Firestore top-level collections
```
users/{uid}            role, email, marketingOptIn, stampCount, createdAt
menuItems/{itemId}      category, name, price, ingredients, allergens
promos/{promoId}        title, description, startDate, endDate, active, pushOnCreate
stampLedger/{entryId}   uid, timestamp, delta, source
staffDevice/{deviceId}  pinHash, lastActiveAt   (shared device, not a user account)
```

## Package discipline
Be sceptical of every dependency — each is size, a transitive tree, and a future migration
risk. Skip `google_fonts` (runtime download delays first paint); bundle the 1–2 font weights
actually used as assets instead. Keep `firebase_analytics` and `firebase_crashlytics` — worth
their size for a real business.
