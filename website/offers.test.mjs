// Tests for showing the owner's offers. Run: node --test website/offers.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { loadConfig, renderIndex } from './build.mjs';
import { currentOffers, sampleOffers, ukToday, untilLabel } from './offers.mjs';

const offer = (title, extra = {}) => ({ title, active: true, ...extra });

test("today is the UK's date, not the computer's", () => {
  // 23:30 UTC on 30 June is already 1 July in the UK (summer time).
  assert.equal(ukToday(new Date('2026-06-30T23:30:00Z')), '2026-07-01');
  // In winter the UK is on UTC.
  assert.equal(ukToday(new Date('2026-12-31T23:30:00Z')), '2026-12-31');
});

test('only offers switched on and not past their last day', () => {
  const offers = currentOffers(
    [
      offer('Ended yesterday', { endsOn: '2026-11-24' }),
      offer('Last day today', { endsOn: '2026-11-25' }),
      offer('Hidden', { active: false }),
      offer('No end date'),
    ],
    '2026-11-25',
  );
  assert.deepEqual(
    offers.map((o) => o.title),
    ['Last day today', 'No end date'],
  );
});

test('soonest-ending offers come first', () => {
  const offers = currentOffers(
    [offer('Christmas', { endsOn: '2026-12-24' }), offer('Always'), offer('This week', { endsOn: '2026-11-30' })],
    '2026-11-25',
  );
  assert.deepEqual(
    offers.map((o) => o.title),
    ['This week', 'Christmas', 'Always'],
  );
});

test('end dates read like the app', () => {
  assert.equal(untilLabel('2026-12-24'), 'Until 24 Dec 2026');
  assert.equal(untilLabel('2027-01-05'), 'Until 5 Jan 2027');
});

test('the page shows current offers, with their last day', () => {
  const c = loadConfig('demo_cafe');
  const html = renderIndex(c, [], [offer('2-for-1 lattes', { description: 'Before 10am', endsOn: '2026-12-24' })]);
  assert.match(html, /<section id="offers"/);
  assert.match(html, /<a href="#offers">Offers<\/a>/);
  assert.match(html, /data-ends="2026-12-24"/);
  assert.match(html, /2-for-1 lattes/);
  assert.match(html, /Before 10am/);
  assert.match(html, /Until 24 Dec 2026/);
  // The browser hides ended offers if the site hasn't been rebuilt.
  assert.match(html, /querySelectorAll\('\[data-ends\]'\)/);
});

test('no offers: no section, no menu link, no script', () => {
  const html = renderIndex(loadConfig('demo_cafe'), [], []);
  assert.doesNotMatch(html, /id="offers"|href="#offers"|data-ends/);
});

test('offer text is escaped', () => {
  const html = renderIndex(loadConfig('demo_cafe'), [], [offer('Tea & <b>cake</b>')]);
  assert.match(html, /Tea &amp; &lt;b&gt;cake&lt;\/b&gt;/);
  assert.doesNotMatch(html, /<b>cake<\/b>/);
});

test("the demo café's sample offers are usable", () => {
  assert.ok(sampleOffers(loadConfig('demo_cafe')).length > 0);
});
