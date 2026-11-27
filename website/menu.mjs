// The café's menu for the website: read from the café's Firestore (the
// same menu the owner edits in the app) when the site is built, then
// written into the page. Visitors' browsers never call Firestore, so the
// site costs a few reads per build, not per visitor.
//
// Firestore's rules let anyone read the categories and the items on sale
// (available == true), so no login or key is needed here.

import { listAll, whereTrue } from './firestore.mjs';

export { fromRestDocument } from './firestore.mjs';

// The UK's 14 allergens: same ids as lib/core/allergens.dart.
export const allergenLabels = {
  celery: 'Celery',
  gluten: 'Cereals containing gluten',
  crustaceans: 'Crustaceans',
  eggs: 'Eggs',
  fish: 'Fish',
  lupin: 'Lupin',
  milk: 'Milk',
  molluscs: 'Molluscs',
  mustard: 'Mustard',
  nuts: 'Tree nuts',
  peanuts: 'Peanuts',
  sesame: 'Sesame',
  soya: 'Soya',
  sulphites: 'Sulphur dioxide and sulphites',
};

/** 320 -> "£3.20". */
export function formatPrice(pence, symbol) {
  return `${symbol}${(pence / 100).toFixed(2)}`;
}

// ---------- reading Firestore ----------

/** Reads the categories and the items on sale from the café's Firestore. */
export async function fetchMenu(projectId) {
  const categories = await listAll(projectId, 'menuCategories');
  // Signed out, the rules only allow a query that asks for items on sale.
  const items = await whereTrue(projectId, 'menuItems', 'available');
  return groupMenu(categories, items);
}

// ---------- shaping it for the page ----------

const bySortOrder = (a, b) => (a.sortOrder ?? 0) - (b.sortOrder ?? 0) || a.name.localeCompare(b.name);

/**
 * Categories in the owner's order, each with its items in order. Hidden
 * items and empty categories are left out; items whose category was
 * deleted go under "More" at the end.
 */
export function groupMenu(categories, items) {
  const onSale = items.filter((item) => item.available !== false);
  const groups = [...categories].sort(bySortOrder).map((category) => ({
    name: category.name,
    items: onSale.filter((item) => item.categoryId === category.id).sort(bySortOrder),
  }));
  const known = new Set(categories.map((category) => category.id));
  const orphans = onSale.filter((item) => !known.has(item.categoryId)).sort(bySortOrder);
  if (orphans.length) groups.push({ name: 'More', items: orphans });
  return groups.filter((group) => group.items.length > 0);
}

/** The sample menu in a café's settings, for building without Firestore. */
export function sampleMenu(config) {
  return (config.sampleMenu ?? []).map((group) => ({
    name: group.name,
    items: group.items.map((item, i) => ({ sortOrder: i, available: true, ...item })),
  }));
}

export function countItems(menu) {
  return menu.reduce((total, group) => total + group.items.length, 0);
}
