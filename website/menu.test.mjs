// Tests for reading and showing the owner's menu. Run: node --test website/menu.test.mjs
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { loadConfig, renderIndex } from './build.mjs';
import { countItems, formatPrice, fromRestDocument, groupMenu, sampleMenu } from './menu.mjs';

const category = (id, name, sortOrder) => ({ id, name, sortOrder });
const item = (name, extra = {}) => ({
  name,
  pricePence: 300,
  categoryId: 'hot',
  available: true,
  sortOrder: 0,
  ...extra,
});

test('prices are shown in pounds and pence', () => {
  assert.equal(formatPrice(320, '£'), '£3.20');
  assert.equal(formatPrice(5, '£'), '£0.05');
  assert.equal(formatPrice(1000, '£'), '£10.00');
});

test('a Firestore document becomes a plain object', () => {
  const doc = fromRestDocument({
    name: 'projects/p/databases/(default)/documents/menuItems/latte',
    fields: {
      name: { stringValue: 'Latte' },
      pricePence: { integerValue: '320' },
      available: { booleanValue: true },
      allergens: { arrayValue: { values: [{ stringValue: 'milk' }] } },
      tags: { arrayValue: {} },
    },
  });
  assert.deepEqual(doc, {
    id: 'latte',
    name: 'Latte',
    pricePence: 320,
    available: true,
    allergens: ['milk'],
    tags: [],
  });
});

test("categories and items follow the owner's order", () => {
  const menu = groupMenu(
    [category('food', 'Food', 2), category('hot', 'Hot drinks', 1)],
    [
      item('Mocha', { sortOrder: 2 }),
      item('Latte', { sortOrder: 1 }),
      item('Toastie', { categoryId: 'food' }),
    ],
  );
  assert.deepEqual(
    menu.map((g) => [g.name, g.items.map((i) => i.name)]),
    [
      ['Hot drinks', ['Latte', 'Mocha']],
      ['Food', ['Toastie']],
    ],
  );
});

test('hidden items and empty categories are left out', () => {
  const menu = groupMenu(
    [category('hot', 'Hot drinks', 1), category('cold', 'Cold drinks', 2)],
    [item('Latte'), item('Pumpkin latte', { available: false })],
  );
  assert.deepEqual(menu.map((g) => g.name), ['Hot drinks']);
  assert.deepEqual(menu[0].items.map((i) => i.name), ['Latte']);
});

test('items whose category was deleted go under "More"', () => {
  const menu = groupMenu([category('hot', 'Hot drinks', 1)], [item('Latte'), item('Scone', { categoryId: 'gone' })]);
  assert.deepEqual(menu.map((g) => g.name), ['Hot drinks', 'More']);
});

test('the page lists every item with its price and allergens', () => {
  const c = loadConfig('demo_cafe');
  const menu = groupMenu(
    [category('hot', 'Hot drinks', 1)],
    [item('Latte', { pricePence: 320, description: 'Double shot', allergens: ['milk', 'nuts'] })],
  );
  const html = renderIndex(c, menu);
  assert.match(html, /<h3>Hot drinks<\/h3>/);
  assert.match(html, /Latte/);
  assert.match(html, /Double shot/);
  assert.match(html, /£3\.20/);
  assert.match(html, /Contains: Milk, Tree nuts/);
});

test('Google gets the menu too (schema.org)', () => {
  const c = loadConfig('demo_cafe');
  const menu = groupMenu([category('hot', 'Hot drinks', 1)], [item('Latte', { pricePence: 320 })]);
  const json = JSON.parse(renderIndex(c, menu).match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1]);
  const section = json.hasMenu.hasMenuSection[0];
  assert.equal(section.name, 'Hot drinks');
  assert.equal(section.hasMenuItem[0].name, 'Latte');
  assert.deepEqual(section.hasMenuItem[0].offers, { '@type': 'Offer', price: '3.20', priceCurrency: 'GBP' });
});

test('an empty menu still makes a sensible page', () => {
  const html = renderIndex(loadConfig('demo_cafe'), []);
  assert.match(html, /Our menu is in the app/);
  assert.doesNotMatch(html, /hasMenu/);
});

test('menu text is escaped', () => {
  const menu = groupMenu([category('hot', '<i>Hot</i>', 1)], [item('Tea & <b>cake</b>')]);
  const html = renderIndex(loadConfig('demo_cafe'), menu);
  assert.match(html, /Tea &amp; &lt;b&gt;cake&lt;\/b&gt;/);
  assert.doesNotMatch(html, /<b>cake<\/b>|<i>Hot<\/i>/);
});

test("the demo café's sample menu is usable", () => {
  const menu = sampleMenu(loadConfig('demo_cafe'));
  assert.ok(countItems(menu) > 0);
  for (const group of menu) {
    for (const i of group.items) assert.ok(Number.isInteger(i.pricePence));
  }
});
