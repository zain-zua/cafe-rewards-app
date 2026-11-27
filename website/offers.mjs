// The café's offers for the website: the ones the owner has switched on
// in the app, read from Firestore when the site is built (like the menu).
// Offers past their last day are left out; the page also hides them in
// the browser, in case the site hasn't been rebuilt since.

import { whereTrue } from './firestore.mjs';

/** Today's date in the UK as 'YYYY-MM-DD' (an offer's last day is a UK day). */
export function ukToday(now = new Date()) {
  // en-CA writes dates as YYYY-MM-DD.
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Europe/London',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

/** Offers switched on and not past their last day, soonest-ending first. */
export function currentOffers(promos, today) {
  const lastDay = (p) => p.endsOn ?? '9999-12-31';
  return promos
    .filter((p) => p.active === true && lastDay(p) >= today)
    .sort((a, b) => lastDay(a).localeCompare(lastDay(b)) || a.title.localeCompare(b.title));
}

/** Reads the offers that are switched on from the café's Firestore. */
export async function fetchOffers(projectId, today = ukToday()) {
  // Signed out, the rules only allow a query that asks for active offers.
  return currentOffers(await whereTrue(projectId, 'promos', 'active'), today);
}

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** '2026-12-24' -> 'Until 24 Dec 2026' (as the app shows it). */
export function untilLabel(endsOn) {
  const [year, month, day] = endsOn.split('-').map(Number);
  return `Until ${day} ${months[month - 1]} ${year}`;
}

/** The sample offers in a café's settings, for building without Firestore. */
export function sampleOffers(config, today = ukToday()) {
  return currentOffers((config.sampleOffers ?? []).map((o) => ({ active: true, ...o })), today);
}
