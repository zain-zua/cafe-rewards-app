// Builds one café's marketing website from website/cafes/<cafeId>.json.
//
//   node website/build.mjs demo_cafe      ->  website/dist/demo_cafe/
//
// The menu and offers come from the café's Firestore (what the owner edits
// in the app), read at build time; rebuild after the owner changes them.
//   --project dev        read them from another project, e.g. to preview dev
//   --sample             use the samples in the settings file (no network)
//   --web-app <url>      where "Sign up" / "Sign in" go (default: links.webApp)
//
// Signing up, the stamp card and the rest happen in the café's web app (the
// Flutter app in a browser); this site links to it.
//
// The site is plain HTML and CSS (no framework, no cookies, no trackers),
// so it loads fast and search engines read it easily. The Flutter web app
// stays noindex; this site is what people find on Google.
import { copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

import { esc } from './html.mjs';
import { allergenLabels, countItems, fetchMenu, formatPrice, sampleMenu } from './menu.mjs';
import { allMetrics } from './insights/metrics.mjs';
import { renderInsights } from './insights/page.mjs';
import { simulateCafe } from './insights/simulate.mjs';
import { fetchOffers, sampleOffers, untilLabel } from './offers.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, '..');

export { esc } from './html.mjs';

export function loadConfig(cafeId) {
  return JSON.parse(readFileSync(join(here, 'cafes', `${cafeId}.json`), 'utf8'));
}

// ---------- small pieces ----------

const icons = {
  cup: '<path d="M4 8h13v6a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5V8z"/><path d="M17 10h2a2 2 0 0 1 0 4h-2"/>',
  phone: '<rect x="6" y="2" width="12" height="20" rx="3"/><path d="M11 18h2"/>',
  pin: '<path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>',
  tag: '<path d="M20.6 13.4l-7.2 7.2a2 2 0 0 1-2.8 0L3 13V3h10l7.6 7.6a2 2 0 0 1 0 2.8z"/><circle cx="7.5" cy="7.5" r="1.5"/>',
};

/**
 * The web app's sign-up and sign-in pages (the app uses # addresses), or
 * null when the café has no web app address yet.
 */
export function webAppLinks(c) {
  const base = c.links?.webApp;
  if (!base) return null;
  const root = base.replace(/\/+$/, '');
  return { signUp: `${root}/#/sign-up`, signIn: `${root}/#/sign-in` };
}

function icon(name, size = 20) {
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[name]}</svg>`;
}

/** A store button: a real link when the café has one, otherwise "coming soon". */
function appButton(label, url, style) {
  if (url) {
    return `<a class="btn ${style}" href="${esc(url)}">${icon('phone')}${esc(label)}</a>`;
  }
  return `<span class="btn ${style} soon" aria-disabled="true">${icon('phone')}${esc(label)} <small>coming soon</small></span>`;
}

function addressLines(a) {
  return [a.street, `${a.town}, ${a.postcode}`];
}

function mapsUrl(c) {
  const query = [c.address.street, c.address.town, c.address.postcode].join(', ');
  return `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(query)}`;
}

/** schema.org data, so Google can show the café's address, hours and menu. */
function structuredData(c, menu) {
  const data = {
    '@context': 'https://schema.org',
    '@type': 'CafeOrCoffeeShop',
    name: c.name,
    url: c.siteUrl,
    image: `${c.siteUrl}/icon.png`,
    servesCuisine: 'Coffee',
    address: {
      '@type': 'PostalAddress',
      streetAddress: c.address.street,
      addressLocality: c.address.town,
      postalCode: c.address.postcode,
      addressCountry: c.address.country,
    },
    openingHoursSpecification: c.hours.map((h) => ({
      '@type': 'OpeningHoursSpecification',
      dayOfWeek: h.schemaDays,
      opens: h.opens,
      closes: h.closes,
    })),
  };
  if (c.email) data.email = c.email;
  if (c.phone) data.telephone = c.phone;
  const sameAs = [c.links?.instagram, c.links?.facebook].filter(Boolean);
  if (sameAs.length) data.sameAs = sameAs;
  if (countItems(menu) > 0) {
    data.hasMenu = {
      '@type': 'Menu',
      hasMenuSection: menu.map((group) => ({
        '@type': 'MenuSection',
        name: group.name,
        hasMenuItem: group.items.map((item) => ({
          '@type': 'MenuItem',
          name: item.name,
          ...(item.description ? { description: item.description } : {}),
          offers: { '@type': 'Offer', price: (item.pricePence / 100).toFixed(2), priceCurrency: c.currencyCode },
        })),
      })),
    };
  }
  // "<" escaped so the JSON can't close the <script> tag early.
  return JSON.stringify(data, null, 2).replaceAll('<', '\\u003c');
}

// ---------- the page ----------

/** The menu section: every category with its items, prices and allergens. */
function renderMenu(c, menu) {
  if (countItems(menu) === 0) {
    return '<p class="menu-empty">Our menu is in the app.</p>';
  }
  const groups = menu
    .map((group) => {
      const items = group.items
        .map((item) => {
          const allergens = (item.allergens ?? []).map((id) => allergenLabels[id]).filter(Boolean);
          return `
            <li class="menu-item">
              <div class="menu-item-text">
                <span class="menu-item-name">${esc(item.name)}</span>
                ${item.description ? `<span class="menu-item-desc">${esc(item.description)}</span>` : ''}
                ${allergens.length ? `<span class="menu-item-allergens">Contains: ${esc(allergens.join(', '))}</span>` : ''}
              </div>
              <span class="price">${esc(formatPrice(item.pricePence, c.currencySymbol))}</span>
            </li>`;
        })
        .join('');
      return `
        <div class="menu-group">
          <h3>${esc(group.name)}</h3>
          <ul>${items}
          </ul>
        </div>`;
    })
    .join('');
  return `<div class="menu-groups">${groups}
      </div>
      <p class="menu-note">Allergen information comes from the café. If you have an allergy, please tell the team when you order.</p>`;
}

/** The offers section, or nothing when there are no current offers. */
function renderOffers(offers) {
  if (offers.length === 0) return '';
  const cards = offers
    .map(
      (o) => `
        <li class="offer"${o.endsOn ? ` data-ends="${esc(o.endsOn)}"` : ''}>
          <span class="offer-tag">${icon('tag', 18)}</span>
          <h3>${esc(o.title)}</h3>
          ${o.description ? `<p>${esc(o.description)}</p>` : ''}
          ${o.endsOn ? `<span class="offer-until">${esc(untilLabel(o.endsOn))}</span>` : ''}
        </li>`,
    )
    .join('');
  return `
    <section id="offers" class="wrap section offers">
      <h2>Offers</h2>
      <ul class="offer-list">${cards}
      </ul>
    </section>`;
}

// Hides offers whose last day has passed, in case the site hasn't been
// rebuilt since (the build already leaves those out). No cookies, no calls.
const hideEndedOffers = `
  <script>
    (function () {
      var today = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/London', year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());
      document.querySelectorAll('[data-ends]').forEach(function (offer) {
        if (offer.getAttribute('data-ends') < today) offer.remove();
      });
      var list = document.querySelector('.offer-list');
      if (list && list.children.length === 0) {
        document.getElementById('offers').remove();
        var link = document.querySelector('a[href="#offers"]');
        if (link) link.remove();
      }
    })();
  </script>`;

export function renderIndex(c, menu = sampleMenu(c), offers = []) {
  const app = webAppLinks(c);
  const year = new Date().getFullYear();
  const links = c.links ?? {};
  const [line1, line2] = addressLines(c.address);

  const steps = c.rewards.steps
    .map(
      (s, i) => `
        <li class="step">
          <span class="step-num">${i + 1}</span>
          <h3>${esc(s.title)}</h3>
          <p>${esc(s.body)}</p>
        </li>`,
    )
    .join('');

  const hours = c.hours
    .map((h) => `<dt>${esc(h.days)}</dt><dd>${esc(h.opens)} – ${esc(h.closes)}</dd>`)
    .join('');

  const stamps = Array.from({ length: c.rewards.stampsPerReward }, (_, i) =>
    i < c.rewards.stampsPerReward - 3 ? '<span class="stamp full"></span>' : '<span class="stamp"></span>',
  ).join('');

  const footerLinks = [
    showsInsightsDemo(c) && '<a href="insights.html">Owner insights (demo)</a>',
    links.privacy && `<a href="${esc(links.privacy)}">Privacy policy</a>`,
    links.instagram && `<a href="${esc(links.instagram)}">Instagram</a>`,
    links.facebook && `<a href="${esc(links.facebook)}">Facebook</a>`,
    c.email && `<a href="mailto:${esc(c.email)}">Contact</a>`,
  ]
    .filter(Boolean)
    .join('');

  return `<!doctype html>
<html lang="en-GB">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${esc(c.name)} · ${esc(c.address.town)}</title>
  <meta name="description" content="${esc(c.description)}">
  <link rel="canonical" href="${esc(c.siteUrl)}/">
  <meta property="og:type" content="website">
  <meta property="og:title" content="${esc(c.name)}">
  <meta property="og:description" content="${esc(c.description)}">
  <meta property="og:url" content="${esc(c.siteUrl)}/">
  <meta property="og:image" content="${esc(c.siteUrl)}/icon.png">
  <meta name="theme-color" content="${esc(c.colors.accent)}">
  <link rel="icon" type="image/png" href="icon.png">
  <link rel="apple-touch-icon" href="icon.png">
  <link rel="stylesheet" href="styles.css">
  <style>:root{--bg:${esc(c.colors.background)};--surface:${esc(c.colors.surface)};--ink:${esc(c.colors.ink)};--muted:${esc(c.colors.inkMuted)};--accent:${esc(c.colors.accent)}}</style>
  <script type="application/ld+json">
${structuredData(c, menu)}
  </script>
</head>
<body>
  <header class="site-header">
    <div class="wrap header-row">
      <a class="brand" href="#top"><span class="brand-mark">${icon('cup')}</span>${esc(c.name)}</a>
      <nav aria-label="Site">
        <a href="#menu">Menu</a>
        ${offers.length ? '<a href="#offers">Offers</a>' : ''}
        <a href="#rewards">Rewards</a>
        <a href="#visit">Visit us</a>
        ${
          app
            ? `<a href="${esc(app.signIn)}">Sign in</a>
        <a class="btn dark small" href="${esc(app.signUp)}">Sign up</a>`
            : '<a class="btn dark small" href="#app">Get the app</a>'
        }
      </nav>
    </div>
  </header>

  <main id="top">
    <section id="app" class="hero wrap">
      <div class="hero-text">
        <p class="eyebrow">${esc(c.tagline)}</p>
        <h1>${esc(c.headline)}</h1>
        <p class="lead">${esc(c.intro)}</p>
        ${
          app
            ? `<div class="buttons">
          <a class="btn accent" href="${esc(app.signUp)}">Sign up free</a>
          <a class="btn outline" href="${esc(app.signIn)}">Sign in</a>
        </div>
        <p class="also">Works in your browser. Also on your phone:</p>
        <div class="buttons stores">
          ${appButton('iPhone', links.appStore, 'outline small')}
          ${appButton('Android', links.googlePlay, 'outline small')}
        </div>`
            : `<div class="buttons">
          ${appButton('Get it for iPhone', links.appStore, 'accent')}
          ${appButton('Get it for Android', links.googlePlay, 'accent')}
        </div>`
        }
      </div>
      <div class="phone" aria-hidden="true">
        <div class="phone-screen">
          <span class="phone-hi">Hi, Sam</span>
          <div class="phone-card">
            <span class="small-label">Your stamp card</span>
            <span class="phone-count">${c.rewards.stampsPerReward - 3} / ${c.rewards.stampsPerReward}</span>
            <div class="stamps">${stamps}</div>
            <span class="small-label">3 more for a free drink</span>
          </div>
          <span class="phone-btn">Show my code</span>
        </div>
      </div>
    </section>

${renderOffers(offers)}

    <section id="rewards" class="band">
      <div class="wrap">
        <h2>How the stamp card works</h2>
        <ol class="steps">${steps}
        </ol>
      </div>
    </section>

    <section id="menu" class="wrap section">
      <div class="section-head">
        <h2>Our menu</h2>
      </div>
      ${renderMenu(c, menu)}
    </section>

    <section id="visit" class="wrap section visit">
      <div class="visit-card">
        <h2>Visit us</h2>
        <address>
          <strong>${esc(line1)}</strong><br>${esc(line2)}
        </address>
        <dl class="hours">${hours}</dl>
        <a class="btn light" href="${esc(mapsUrl(c))}" rel="noopener">${icon('pin')}Get directions</a>
      </div>
      <div class="map-art" aria-hidden="true">
        <svg viewBox="0 0 560 360" preserveAspectRatio="xMidYMid slice">
          <path d="M-20 250 C 120 210, 220 280, 360 200 S 520 150, 600 170" stroke="var(--bg)" stroke-width="22" fill="none"/>
          <path d="M180 -20 L 240 400" stroke="var(--bg)" stroke-width="16" fill="none"/>
          <path d="M-20 90 L 600 120" stroke="var(--bg)" stroke-width="12" fill="none"/>
        </svg>
        <span class="pin"></span>
      </div>
    </section>
  </main>

  <footer class="site-footer">
    <div class="wrap footer-row">
      <span>© ${year} ${esc(c.legalName ?? c.name)}</span>
      <span class="footer-links">${footerLinks}</span>
    </div>
  </footer>${offers.some((o) => o.endsOn) ? hideEndedOffers : ''}
</body>
</html>
`;
}

export function renderRobots(c) {
  return `User-agent: *\nAllow: /\n\nSitemap: ${c.siteUrl}/sitemap.xml\n`;
}

export function renderSitemap(c) {
  return `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url><loc>${esc(c.siteUrl)}/</loc></url>
</urlset>
`;
}

// ---------- write the files ----------

/** Writes the site for café settings [c] to website/dist/<cafeId>/. */
export function build(c, menu, offers) {
  const out = join(here, 'dist', c.cafeId);
  rmSync(out, { recursive: true, force: true });
  mkdirSync(join(out, 'fonts'), { recursive: true });

  writeFileSync(join(out, 'index.html'), renderIndex(c, menu, offers));
  writeFileSync(join(out, 'robots.txt'), renderRobots(c));
  writeFileSync(join(out, 'sitemap.xml'), renderSitemap(c));
  copyFileSync(join(here, 'styles.css'), join(out, 'styles.css'));

  // The same fonts and icon (branding/<cafeId>/) as the app, served from the site itself
  // (no Google Fonts request, so no visitor data goes to a third party).
  for (const f of ['Fraunces-SemiBold.ttf', 'Fraunces-Bold.ttf', 'DMSans-Regular.ttf', 'DMSans-Medium.ttf', 'DMSans-Bold.ttf']) {
    copyFileSync(join(repo, 'assets', 'fonts', f), join(out, 'fonts', f));
  }
  copyFileSync(join(repo, 'branding', c.cafeId, 'icon.png'), join(out, 'icon.png'));

  // The demo café only: a Power BI-style owner insights report on simulated
  // data. A real café's numbers are never put on its public website.
  if (showsInsightsDemo(c)) {
    writeFileSync(join(out, 'insights.html'), renderInsights(c, allMetrics(simulateCafe())));
    copyFileSync(join(here, 'insights.css'), join(out, 'insights.css'));
  }
  return out;
}

/** Whether this café's site gets the demo insights page (settings: showcase.insights). */
export const showsInsightsDemo = (c) => c.showcase?.insights === true;

/**
 * Which Firebase project to read the menu and offers from: the café's own
 * (firebaseProjectId), or the one asked for with --project, which can be an
 * alias from .firebaserc (dev, prod) or a full project id.
 */
export function chooseProject(config, requested, aliases) {
  if (!requested) return config.firebaseProjectId;
  return aliases[requested] ?? requested;
}

function firebaseAliases() {
  try {
    return JSON.parse(readFileSync(join(repo, '.firebaserc'), 'utf8')).projects ?? {};
  } catch {
    return {};
  }
}

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;

const usage = `Usage: node website/build.mjs <cafeId> [--project <dev|prod|project-id>] [--sample] [--web-app <url>]
  <cafeId>          a file in website/cafes/
  --project dev     read the menu and offers from another Firebase project (default: the café's own)
  --sample          use the sample menu and offers in the settings file (no network)
  --web-app <url>   where "Sign up" / "Sign in" go, e.g. http://localhost:5050 (default: links.webApp)`;

/** Command line: reads the menu and offers (or the samples), then builds. Returns the exit code. */
async function main(args) {
  let options;
  try {
    options = parseArgs({
      args,
      allowPositionals: true,
      options: {
        project: { type: 'string' },
        sample: { type: 'boolean' },
        'web-app': { type: 'string' },
      },
    });
  } catch (error) {
    console.error(`${error.message}\n${usage}`);
    return 1;
  }
  const [cafeId] = options.positionals;
  if (!cafeId) {
    console.error(usage);
    return 1;
  }
  const c = loadConfig(cafeId);
  if (options.values['web-app']) {
    c.links = { ...c.links, webApp: options.values['web-app'] };
  }

  let menu;
  let offers;
  if (options.values.sample) {
    menu = sampleMenu(c);
    offers = sampleOffers(c);
    console.log('Menu and offers: the samples from the settings file');
  } else {
    const projectId = chooseProject(c, options.values.project, firebaseAliases());
    if (!projectId) {
      console.error(`No firebaseProjectId in website/cafes/${cafeId}.json (or use --project or --sample)`);
      return 1;
    }
    try {
      menu = await fetchMenu(projectId);
      offers = await fetchOffers(projectId);
    } catch (error) {
      // Don't publish a site with a missing or out-of-date menu.
      console.error(`Couldn't read the menu and offers from Firestore (${projectId}): ${error.message}`);
      return 1;
    }
    console.log(
      `From Firestore (${projectId}): ${plural(countItems(menu), 'item', 'items')} in ` +
        `${plural(menu.length, 'category', 'categories')}, ${plural(offers.length, 'offer', 'offers')}`,
    );
  }
  const app = webAppLinks(c);
  console.log(app ? `Sign up / Sign in go to ${c.links.webApp}` : 'No web app address yet: no Sign up / Sign in buttons');
  console.log(`Built ${build(c, menu, offers)}`);
  return 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  // exitCode, not process.exit(): exiting mid-request crashes Node on Windows.
  process.exitCode = await main(process.argv.slice(2));
}
