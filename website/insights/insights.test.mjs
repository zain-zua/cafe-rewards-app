// Tests for the simulated café and the insights measures.
// Run: node --test website/insights/insights.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { allMetrics, busyHours, change, cohortRetention, kpis, segments } from './metrics.mjs';
import { openHours, seededRandom, simulateCafe, weekday } from './simulate.mjs';

const sim = simulateCafe();

test('the same seed always gives the same café', () => {
  const again = simulateCafe();
  assert.equal(again.ledger.length, sim.ledger.length);
  assert.deepEqual(again.ledger.slice(0, 20), sim.ledger.slice(0, 20));
  assert.notDeepEqual(simulateCafe({ seed: 7 }).ledger.slice(0, 20), sim.ledger.slice(0, 20));
  const r = seededRandom(1);
  assert.ok([r(), r(), r()].every((x) => x >= 0 && x < 1));
});

test('the ledger looks like the app records it', () => {
  for (const e of sim.ledger) {
    assert.ok(e.day >= sim.startDay && e.day <= sim.endDay);
    if (e.type === 'stamp') assert.ok(e.quantity >= 1 && e.quantity <= 5, '1-5 per scan');
    else assert.equal(e.quantity, -sim.stampsPerReward, 'a free drink takes 8 stamps');
    const [first, last] = openHours[weekday(e.day)];
    assert.ok(e.hour >= first && e.hour <= last, 'only while open');
  }
  for (const n of sim.stampCounts.values()) assert.ok(n >= 0, 'never negative');
});

test('stamps add up: given minus redeemed equals what customers hold', () => {
  const total = sim.ledger.reduce((sum, e) => sum + e.quantity, 0);
  const held = [...sim.stampCounts.values()].reduce((sum, n) => sum + n, 0);
  assert.equal(total, held);
});

test('headline numbers are consistent', () => {
  const k = kpis(sim);
  assert.ok(k.last30.visits > 0 && k.last30.stamps >= k.last30.visits);
  assert.ok(k.last30.activeCustomers <= k.totalCustomers);
  assert.ok(k.last30.returningRate >= 0 && k.last30.returningRate <= 100);
  assert.ok(k.freeDrinksOwed >= 0);
  assert.equal(change(110, 100), 10);
  assert.equal(change(5, 0), null);
});

test('busy hours: closed hours are empty, not zero', () => {
  const { hours, rows } = busyHours(sim);
  assert.equal(rows.length, 7);
  rows.forEach((row, wd) => {
    const [first, last] = openHours[wd];
    row.forEach((value, i) => {
      const open = hours[i] >= first && hours[i] <= last;
      assert.equal(value === null, !open);
    });
  });
});

test('cohort retention is a share between 0 and 100, filled only for ended weeks', () => {
  const { rows } = cohortRetention(sim);
  for (const row of rows) {
    for (const cell of row.cells) if (cell !== null) assert.ok(cell >= 0 && cell <= 100);
  }
  // The newest cohort has no complete week after it yet.
  assert.ok(rows.at(-1).cells.every((c) => c === null));
  assert.ok(rows[0].cells.every((c) => c !== null));
});

test('segments cover everyone who has visited, once', () => {
  const visited = new Set(sim.ledger.filter((e) => e.type === 'stamp').map((e) => e.customerId));
  const total = segments(sim).reduce((sum, s) => sum + s.count, 0);
  assert.equal(total, visited.size);
});

test('nothing identifies a customer: the page data is totals only', () => {
  const json = JSON.stringify(allMetrics(sim));
  assert.doesNotMatch(json, /C\d{4}/, 'no customer ids');
});

test('the page: simulated, read-only, kept out of search, with table views', async () => {
  const { loadConfig } = await import('../build.mjs');
  const { renderInsights } = await import('./page.mjs');
  const html = renderInsights(loadConfig('demo_cafe'), allMetrics(sim));
  assert.match(html, /Simulated data/);
  assert.match(html, /No real customers’ data/);
  assert.match(html, /<meta name="robots" content="noindex">/);
  assert.equal((html.match(/Show as table/g) ?? []).length, 4, 'every chart has a table twin');
  assert.match(html, /DAX measures/);
  assert.doesNotMatch(html, /C\d{4}/, 'no customer ids');
});

test('only a café with showcase.insights gets the demo page and link', async () => {
  const { loadConfig, renderIndex, showsInsightsDemo } = await import('../build.mjs');
  const demo = loadConfig('demo_cafe');
  assert.equal(showsInsightsDemo(demo), true);
  assert.match(renderIndex(demo), /href="insights.html">Owner insights \(demo\)/);

  const realCafe = { ...demo, showcase: undefined };
  assert.equal(showsInsightsDemo(realCafe), false);
  assert.doesNotMatch(renderIndex(realCafe), /insights\.html/);
});
