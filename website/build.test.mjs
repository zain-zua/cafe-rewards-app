// Tests for the café website builder. Run: node --test website/
import assert from 'node:assert/strict';
import { existsSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { chooseProject, esc, loadConfig, renderIndex, renderRobots, renderSitemap, webAppLinks } from './build.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const cafeIds = readdirSync(join(here, 'cafes'))
  .filter((f) => f.endsWith('.json'))
  .map((f) => f.replace(/\.json$/, ''));

function structuredData(html) {
  const json = html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1];
  return JSON.parse(json);
}

test('there is at least one café', () => {
  assert.ok(cafeIds.includes('demo_cafe'));
});

for (const cafeId of cafeIds) {
  test(`${cafeId}: settings are complete`, () => {
    const c = loadConfig(cafeId);
    assert.equal(c.cafeId, cafeId, 'cafeId must match the file name');
    for (const key of ['name', 'siteUrl', 'tagline', 'headline', 'intro', 'description', 'firebaseProjectId', 'currencySymbol', 'currencyCode']) {
      assert.ok(typeof c[key] === 'string' && c[key].length > 0, `missing ${key}`);
    }
    assert.ok(!c.siteUrl.endsWith('/'), 'siteUrl has no trailing slash');
    for (const key of ['background', 'surface', 'ink', 'inkMuted', 'accent']) {
      assert.match(c.colors[key], /^#[0-9A-Fa-f]{6}$/, `colour ${key}`);
    }
    assert.ok(c.hours.length > 0);
    for (const h of c.hours) {
      assert.match(h.opens, /^\d{2}:\d{2}$/);
      assert.match(h.closes, /^\d{2}:\d{2}$/);
      assert.ok(h.schemaDays.length > 0);
    }
    assert.ok(existsSync(join(here, '..', 'branding', cafeId, 'icon.png')), 'branding icon exists');
  });

  test(`${cafeId}: page has no gaps from missing settings`, () => {
    const html = renderIndex(loadConfig(cafeId));
    assert.doesNotMatch(html, /undefined|\bnull\b|\[object Object\]/);
  });

  test(`${cafeId}: Google can read the address and hours`, () => {
    const c = loadConfig(cafeId);
    const data = structuredData(renderIndex(c));
    assert.equal(data['@type'], 'CafeOrCoffeeShop');
    assert.equal(data.name, c.name);
    assert.equal(data.address.postalCode, c.address.postcode);
    assert.equal(data.openingHoursSpecification.length, c.hours.length);
  });
}

test('robots.txt and sitemap point at the site', () => {
  const c = loadConfig('demo_cafe');
  assert.match(renderRobots(c), new RegExp(`Sitemap: ${c.siteUrl}/sitemap.xml`));
  assert.match(renderSitemap(c), new RegExp(`<loc>${c.siteUrl}/</loc>`));
});

test('store buttons: a link when there is one, "coming soon" when not', () => {
  const c = loadConfig('demo_cafe');
  const without = renderIndex({ ...c, links: {} });
  assert.match(without, /Get it for Android <small>coming soon<\/small>/);

  const play = 'https://play.google.com/store/apps/details?id=uk.example.app';
  const withPlay = renderIndex({ ...c, links: { googlePlay: play } });
  assert.match(withPlay, new RegExp(`href="${esc(play).replaceAll('?', '\\?')}"`));
});

test('Sign up and Sign in open the web app, when the café has one', () => {
  const c = loadConfig('demo_cafe');
  assert.equal(webAppLinks({ ...c, links: {} }), null);
  assert.deepEqual(webAppLinks({ ...c, links: { webApp: 'https://app.example/' } }), {
    signUp: 'https://app.example/#/sign-up',
    signIn: 'https://app.example/#/sign-in',
  });

  const without = renderIndex({ ...c, links: {} });
  assert.doesNotMatch(without, /#\/sign-up|#\/sign-in|>Sign up free<|>Sign in</);

  const withApp = renderIndex({ ...c, links: { webApp: 'https://app.example' } });
  assert.match(withApp, /href="https:\/\/app\.example\/#\/sign-up">Sign up free</);
  assert.match(withApp, /href="https:\/\/app\.example\/#\/sign-in">Sign in</);
  assert.match(withApp, /iPhone <small>coming soon<\/small>/);
});

test('text from settings is escaped, so it cannot break the page', () => {
  const c = loadConfig('demo_cafe');
  const html = renderIndex({ ...c, name: 'Tea & <b>Toast</b>' });
  assert.match(html, /Tea &amp; &lt;b&gt;Toast&lt;\/b&gt;/);
  assert.doesNotMatch(html, /<b>Toast<\/b>/);
  // Even inside the structured data script.
  assert.doesNotMatch(structuredData(html).name, /&amp;/);
  assert.doesNotMatch(html.match(/<script type="application\/ld\+json">[\s\S]*?<\/script>/)[0], /<b>/);
});

test('--project picks where the menu comes from', () => {
  const c = loadConfig('demo_cafe');
  const aliases = { dev: 'cafe-dev-123', prod: 'cafe-prod-456' };
  assert.equal(chooseProject(c, undefined, aliases), c.firebaseProjectId, "default: the café's own project");
  assert.equal(chooseProject(c, 'dev', aliases), 'cafe-dev-123', 'an alias from .firebaserc');
  assert.equal(chooseProject(c, 'some-other-project', aliases), 'some-other-project', 'a full project id');
});
