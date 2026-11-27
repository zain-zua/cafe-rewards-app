// Owner insights: the numbers on the demo dashboard, worked out from a
// ledger like the app's (one entry per scan). The same measures a Power BI
// model would have (see the DAX on the page). Totals only: nothing here
// identifies or lists a customer.

import { addDays, openHours, weekday } from './simulate.mjs';

const visitsOf = (ledger) => ledger.filter((e) => e.type === 'stamp');
const inRange = (from, to) => (e) => e.day >= from && e.day <= to;
const uniqueCustomers = (entries) => new Set(entries.map((e) => e.customerId));
const pct = (part, whole) => (whole === 0 ? 0 : (100 * part) / whole);

/** Change from [before] to [now] in %, or null when there's nothing to compare. */
export const change = (now, before) => (before === 0 ? null : (100 * (now - before)) / before);

/** The headline numbers for the last 30 days, compared with the 30 before. */
export function kpis(sim) {
  const end = sim.endDay;
  const last = inRange(addDays(end, -29), end);
  const prev = inRange(addDays(end, -59), addDays(end, -30));
  const visits = visitsOf(sim.ledger);

  const period = (inPeriod) => {
    const v = visits.filter(inPeriod);
    const perCustomer = new Map();
    for (const e of v) perCustomer.set(e.customerId, (perCustomer.get(e.customerId) ?? 0) + 1);
    const active = perCustomer.size;
    const returning = [...perCustomer.values()].filter((n) => n >= 2).length;
    return {
      visits: v.length,
      stamps: v.reduce((sum, e) => sum + e.quantity, 0),
      activeCustomers: active,
      returningRate: pct(returning, active),
      freeDrinks: sim.ledger.filter((e) => e.type === 'redeem' && inPeriod(e)).length,
      signUps: sim.customers.filter((c) => inPeriod({ day: c.signedUpOn })).length,
    };
  };

  const counts = [...sim.stampCounts.values()];
  return {
    last30: period(last),
    previous30: period(prev),
    freeDrinksOwed: counts.reduce((sum, n) => sum + Math.floor(n / sim.stampsPerReward), 0),
    totalCustomers: sim.customers.length,
  };
}

/** Visits per day for the last [days] days, oldest first. */
export function dailyVisits(sim, days = 90) {
  const from = addDays(sim.endDay, -(days - 1));
  const counts = new Map();
  for (const e of visitsOf(sim.ledger)) {
    if (e.day >= from) counts.set(e.day, (counts.get(e.day) ?? 0) + 1);
  }
  const out = [];
  for (let day = from; day <= sim.endDay; day = addDays(day, 1)) out.push({ day, visits: counts.get(day) ?? 0 });
  return out;
}

/**
 * Average visits for each weekday and hour over the last [days] days: rows
 * Monday..Sunday, one cell per hour from 7 to 16. Hours the café is closed
 * are null (not zero), so the chart can show them as closed.
 */
export function busyHours(sim, days = 90) {
  const from = addDays(sim.endDay, -(days - 1));
  const hours = Array.from({ length: 10 }, (_, i) => 7 + i);
  const totals = Array.from({ length: 7 }, () => new Map());
  const dayCounts = Array(7).fill(0);
  for (let day = from; day <= sim.endDay; day = addDays(day, 1)) dayCounts[weekday(day)]++;
  for (const e of visitsOf(sim.ledger)) {
    if (e.day < from) continue;
    const row = totals[weekday(e.day)];
    row.set(e.hour, (row.get(e.hour) ?? 0) + 1);
  }
  const rows = totals.map((row, wd) =>
    hours.map((h) => {
      const [first, last] = openHours[wd];
      if (h < first || h > last) return null;
      return (row.get(h) ?? 0) / dayCounts[wd];
    }),
  );
  return { hours, rows };
}

/** Monday of the week a day is in. */
const weekStart = (day) => addDays(day, -weekday(day));

/**
 * Weekly retention: customers grouped by the week they signed up; for each
 * later week, the share of them who came in at least once. Only weeks that
 * have fully ended are filled in.
 */
export function cohortRetention(sim, { cohorts = 10, weeksAfter = 8 } = {}) {
  const lastFullWeek = addDays(weekStart(addDays(sim.endDay, 1)), -7); // Monday of the last complete week
  const firstCohort = addDays(lastFullWeek, -7 * (cohorts - 1));
  const visitWeeks = new Map(); // customerId -> Set of week starts with a visit
  for (const e of visitsOf(sim.ledger)) {
    if (!visitWeeks.has(e.customerId)) visitWeeks.set(e.customerId, new Set());
    visitWeeks.get(e.customerId).add(weekStart(e.day));
  }

  const rows = [];
  for (let w = firstCohort; w <= lastFullWeek; w = addDays(w, 7)) {
    const members = sim.customers.filter((c) => weekStart(c.signedUpOn) === w);
    const cells = [];
    for (let k = 1; k <= weeksAfter; k++) {
      const week = addDays(w, 7 * k);
      if (week > lastFullWeek) {
        cells.push(null);
        continue;
      }
      const back = members.filter((c) => visitWeeks.get(c.id)?.has(week)).length;
      cells.push(pct(back, members.length));
    }
    rows.push({ weekOf: w, size: members.length, cells });
  }
  return { weeksAfter, rows };
}

/**
 * Customers by how often they came in during the last 30 days. Lapsed:
 * visited before, but not in the last 30 days.
 */
export function segments(sim) {
  const from = addDays(sim.endDay, -29);
  const recent = new Map();
  const everVisited = new Set();
  for (const e of visitsOf(sim.ledger)) {
    everVisited.add(e.customerId);
    if (e.day >= from) recent.set(e.customerId, (recent.get(e.customerId) ?? 0) + 1);
  }
  const regulars = [...recent.values()].filter((n) => n >= 4).length;
  const occasional = [...recent.values()].filter((n) => n < 4).length;
  const lapsed = [...everVisited].filter((id) => !recent.has(id)).length;
  return [
    { name: 'Regulars', rule: '4+ visits in 30 days', count: regulars },
    { name: 'Occasional', rule: '1–3 visits in 30 days', count: occasional },
    { name: 'Lapsed', rule: 'no visit in 30 days', count: lapsed },
  ];
}

/** Free drinks redeemed per week for the last [weeks] full weeks. */
export function weeklyFreeDrinks(sim, weeks = 12) {
  const lastFullWeek = addDays(weekStart(addDays(sim.endDay, 1)), -7);
  const first = addDays(lastFullWeek, -7 * (weeks - 1));
  const counts = new Map();
  for (const e of sim.ledger) {
    if (e.type !== 'redeem') continue;
    const w = weekStart(e.day);
    counts.set(w, (counts.get(w) ?? 0) + 1);
  }
  const out = [];
  for (let w = first; w <= lastFullWeek; w = addDays(w, 7)) out.push({ weekOf: w, freeDrinks: counts.get(w) ?? 0 });
  return out;
}

/** Everything the insights page needs. */
export function allMetrics(sim) {
  return {
    period: { start: sim.startDay, end: sim.endDay },
    kpis: kpis(sim),
    dailyVisits: dailyVisits(sim),
    busyHours: busyHours(sim),
    cohorts: cohortRetention(sim),
    segments: segments(sim),
    weeklyFreeDrinks: weeklyFreeDrinks(sim),
  };
}
