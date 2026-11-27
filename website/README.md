# Café website

A small static website for each café: its menu and offers, where it is,
opening times, how the stamp card works, and buttons to sign up or sign in.
It's the part of the project that search engines find; the Flutter web app
itself is noindex.

Plain HTML and CSS built by one Node script, with no packages, no cookies and
no trackers (fonts are served from the site, and "Get directions" opens Google
Maps instead of embedding it), so no cookie banner is needed.

## Files

| File | What it is |
|------|------------|
| `cafes/<cafeId>.json` | Everything café-specific: name, address, hours, colours, links, its Firebase project, sample menu and offers |
| `build.mjs` | Turns a café's settings, menu and offers into the finished site |
| `firestore.mjs` | Reads the café's Firestore, signed out, through its REST API |
| `menu.mjs` / `offers.mjs` | The owner's menu and offers, shaped for the page |
| `styles.css` | Shared layout and styles (colours come from the settings) |
| `*.test.mjs` | Tests, run in CI |

The icon comes from `branding/<cafeId>/icon.png` and the fonts from `assets/fonts/`,
the same ones the app uses.

## Menu and offers come from the owner

The menu and offers on the site are the ones the owner edits in the app. The
build reads them from the café's Firestore (`firebaseProjectId` in the
settings) and writes them into the page: the menu with prices and allergens,
and the offers that are switched on, with their last day. Hidden items and
offers are left out (`firestore.rules` only let a signed-out reader see what's
on sale and switched on). Visitors' browsers never call Firestore, so a busy
website doesn't use up the café's free daily reads (a build costs about one
read per menu item and offer).

Offers past their last day are left out of the build, and the page also hides
them in the visitor's browser (a few lines of script, no cookies), in case the
site hasn't been rebuilt since.

**Rebuild after the owner changes the menu or offers.** Until the site is
hosted, that's by hand; once it's live we'll add a free nightly job that
rebuilds and publishes it.

If Firestore can't be read, the build stops instead of publishing a site with
a missing menu. `--sample` uses the `sampleMenu` and `sampleOffers` in the
settings file instead (CI does this, so it doesn't depend on what's in Firestore).

## Sign up and sign in

Signing up, the stamp card, the QR code and the rest happen in the café's web
app (the Flutter app in a browser), so there's one copy of that code. The site's
**Sign up free** and **Sign in** buttons open the web app's `/#/sign-up` and
`/#/sign-in` pages; the same account then works in the phone apps too.

The web app's address is `links.webApp` in the settings. Until it's set (the web
app isn't hosted yet), the site shows the store buttons only.

## Owner insights (demo only)

The demo café's site also gets `insights.html`, linked from its footer as
"Owner insights (demo)": a Power BI-style report of what an owner could learn
from the app's data (visits, busy hours, who comes back, free drinks), plus how
the real report would be built in Power BI (pipeline, star schema, DAX measures).

- **Simulated data only.** `insights/simulate.mjs` generates about four months of
  a café from a fixed seed, shaped like the app's stampLedger, with anonymous
  ids. `insights/metrics.mjs` works out the totals; nothing on the page
  identifies a customer.
- **Never for a real café.** It's only built when the settings say
  `"showcase": { "insights": true }`. Leave that out of real cafés' settings:
  their numbers must not be public. The page is also `noindex`.
- Charts are plain SVG/HTML, each with a hover/focus tooltip and a
  "Show as table" view. Colours were checked with a palette validator.

## Build and preview

```sh
node website/build.mjs demo_cafe                    # café's own project → website/dist/demo_cafe/
node website/build.mjs demo_cafe --project dev      # preview with the dev project's menu and offers
node website/build.mjs demo_cafe --sample           # samples, no network
node --test website/build.test.mjs website/menu.test.mjs website/offers.test.mjs website/insights/insights.test.mjs
```

Open `website/dist/demo_cafe/index.html` in a browser to preview it.

To try the Sign up button with the real app on your computer:

```sh
flutter run -d chrome --web-port 5050 -t lib/main_prod.dart     # the web app
node website/build.mjs demo_cafe --web-app http://localhost:5050
```

## A new café

1. Copy `cafes/demo_cafe.json` to `cafes/<cafeId>.json` and fill it in.
   **Delete `showcase`**: the insights demo is for the demo café only.
2. Set `firebaseProjectId` to the café's Firebase project, and deploy
   `firestore.rules` there (they let the website read the menu and offers, signed out).
3. Set `siteUrl` to the café's real web address (no trailing `/`).
4. Set `links.webApp` once the web app is hosted, and the store links once the
   phone apps are live (until then those buttons say "coming soon"). `privacy`
   should point to the café's privacy policy page.
5. Build and check the preview on a phone and a laptop.

## Going live (not set up yet)

The site is ready to host anywhere that serves static files. The free option
that fits the project is **Firebase Hosting** in the café's own Firebase project
(it's included in the Spark plan, with a free SSL certificate and the café's own
domain). The web app can be hosted there too, as a second site (for example
`app.` in front of the café's domain). Setting it up adds a `hosting` section to
`firebase.json`; we'll do that when the first café is ready to go live.

After it's live, the biggest boost for local search is a **Google Business
Profile** for the café that links to this site.
