# New café checklist

Everything needed to turn the demo into one café's own app. Each café is a
separate deployment: its own flavor, `CafeConfig`, Firebase project and store
listing (no shared backend). `<cafe>` below is a short id for the café, e.g.
`hill_street` (lowercase, underscores).

**Before the café signs up**, keep its details (name, menu, notes) in the
git-ignored `clients/<cafe>/` folder only. Client names go into tracked files
only once the café has agreed.

## 1. Collect from the café

- [ ] Café name as customers know it, and the legal business name
- [ ] Address and a contact email (used for privacy requests and email replies)
- [ ] Logo and colours (or approve a palette we suggest)
- [ ] Menu: categories, items, prices, allergens (the owner can also type it in the app)
- [ ] Rewards: stamps per free drink (demo: 8), most drinks per scan (demo: 5), daily cap (demo: none)
- [ ] Who gets the owner account, and an email for the till's staff account
- [ ] The café's Google account to own the Firebase project and Play listing

## 2. Firebase project (owned by the café, free Spark plan)

- [ ] Café creates the project in its own Google account and adds us as an Owner (no card, no Blaze)
- [ ] Firestore: create the database in **europe-west2 (London)**, production mode
- [ ] Authentication: turn on **Email/Password** and **Google**
- [ ] Project settings → General → **Public-facing name** = café name
- [ ] Email templates: follow [email_templates.md](email_templates.md)
- [ ] Add a project alias: `firebase use --add` (alias `<cafe>`)
- [ ] Deploy the rules: `firebase deploy --only firestore:rules --project <cafe>`
- [ ] If the café's reward numbers differ from the demo's, `firestore.rules` needs a
      per-café copy with its numbers (not built yet; ask before launch)

## 3. App code for the café

- [ ] `CafeConfig` for the café (copy `demoCafeConfig`): `cafeId`, `displayName`, palette,
      `loyalty` rules, `legal` (business name, address, privacy email)
- [ ] Add it to the rules sync test, so app and server numbers can't drift apart
- [ ] `flutterfire configure --project=<project-id> --out=lib/firebase_options_<cafe>.dart`
- [ ] `lib/main_<cafe>.dart` (copy `main_prod.dart`, pass the café's options and config)
- [ ] Android flavor in `android/app/build.gradle.kts`: `create("<cafe>")` with its own
      `applicationId` (e.g. `uk.co.cafename.app`; it can never change once published)
- [ ] `android/app/src/<cafe>/google-services.json` from the café's Firebase project
- [ ] `android/app/src/<cafe>/res/values/strings.xml` with `app_name` = café name
- [ ] Google sign-in on Android: add the debug and release **SHA-1/SHA-256** to the
      Firebase Android app (`cd android && ./gradlew signingReport`)

## 4. Icon and branding

- [ ] Artwork in `branding/<cafe>/`: `icon.png` (1024 px, full square),
      `icon_foreground.png` (1024 px, transparent, artwork inside the middle ~60%)
- [ ] `flutter_launcher_icons-<cafe>.yaml` (copy the prod one, change paths and colour)
- [ ] `dart run flutter_launcher_icons`
- [ ] Web app: title, description and name in `web/index.html` and `web/manifest.json`
      (the web build has no flavors, so build the café's web app from its own branch or copy)

## 5. Accounts and first data

- [ ] Run the café's flavor, sign up the owner and the staff account in the app
- [ ] In the Firestore console set `role` to `owner` / `staff` (see the README tip about Enter)
- [ ] Owner signs in and adds the menu and any offers
- [ ] Staff account signs in on the till tablet; it opens straight to the scanner
- [ ] Test: sign up a customer, scan, add stamps, redeem a free drink, try it offline

## 6. Privacy (UK GDPR, the café is the data controller)

- [ ] Check the in-app privacy policy shows the café's legal name, address and email
- [ ] The café confirms who handles data requests (export and delete also work in the app)

## 7. Google Play

- [ ] Play developer account in the café's name; add us as a user with release rights
- [ ] Release signing: create an upload key and set `signingConfig` for release builds
      (still using debug keys today: must be done before the first upload)
- [ ] Store listing: name, short and full description, screenshots, icon, privacy policy URL
- [ ] Build: `flutter build appbundle --flavor <cafe> -t lib/main_<cafe>.dart`
- [ ] Closed test before production: personal developer accounts need 12+ testers for
      14 days, so start recruiting testers early

## 8. Later

- [ ] iPhone (App Store) once the iOS build is set up (needs a Mac and the café's Apple account)
- [ ] The café's website: `website/cafes/<cafe>.json` (without `showcase`: the insights demo is demo-only), see `website/README.md`
