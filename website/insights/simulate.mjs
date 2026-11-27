// A simulated café: ~4 months of sign-ups, visits, stamps and free drinks,
// shaped like the real data the app records (the till's stampLedger), with
// anonymous ids. Used for the demo "Owner insights" page only. Never real
// customers' data.
//
// The same seed always gives the same café, so the page and its tests are
// stable from build to build.

/** A small seeded random number generator (mulberry32): same seed, same numbers. */
export function seededRandom(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const DAY_MS = 24 * 60 * 60 * 1000;

/** 'YYYY-MM-DD' for a UTC date. */
export const isoDay = (date) => date.toISOString().slice(0, 10);

/** Adds whole days to a 'YYYY-MM-DD' day. */
export const addDays = (day, n) => isoDay(new Date(Date.parse(`${day}T00:00:00Z`) + n * DAY_MS));

/** 0 = Monday ... 6 = Sunday. */
export const weekday = (day) => (new Date(`${day}T00:00:00Z`).getUTCDay() + 6) % 7;

// How busy each weekday is, Monday first (Saturday is the big day).
const dayBusyness = [0.85, 0.9, 0.95, 1.0, 1.1, 1.45, 1.15];

// Opening hours (24h), Monday first: [first hour, last hour] a visit can start in.
export const openHours = [
  [7, 16], [7, 16], [7, 16], [7, 16], [7, 16], // Mon–Fri 07:30–17:00
  [8, 16], // Sat 08:30–17:00
  [9, 14], // Sun 09:00–15:00
];

// When people come in, per hour (relative weights). Weekdays: the morning
// commute and lunch. Weekends: a later, longer late-morning peak.
const weekdayHours = { 7: 1.4, 8: 2.6, 9: 1.7, 10: 1.1, 11: 1.0, 12: 1.9, 13: 1.6, 14: 0.8, 15: 0.7, 16: 0.4 };
const weekendHours = { 8: 0.6, 9: 1.2, 10: 2.2, 11: 2.4, 12: 2.0, 13: 1.5, 14: 1.0, 15: 0.7, 16: 0.4 };

// Drinks per scan: mostly one, sometimes a round for friends (max 5).
const quantityWeights = [
  [1, 0.75],
  [2, 0.18],
  [3, 0.05],
  [4, 0.015],
  [5, 0.005],
];

// Kinds of customer: how often they come in, and how likely they are to
// drift away. Only used to generate the data; the page never sees them.
const personas = [
  { share: 0.22, visitChance: 0.42, dropChance: 0.004 }, // regulars
  { share: 0.43, visitChance: 0.09, dropChance: 0.012 }, // now and then
  { share: 0.35, visitChance: 0.03, dropChance: 0.05 }, // tried it once or twice
];

function pickWeighted(random, pairs) {
  const total = pairs.reduce((sum, [, w]) => sum + w, 0);
  let r = random() * total;
  for (const [value, w] of pairs) {
    r -= w;
    if (r <= 0) return value;
  }
  return pairs[pairs.length - 1][0];
}

function pickHour(random, day) {
  const wd = weekday(day);
  const [first, last] = openHours[wd];
  const weights = wd >= 5 ? weekendHours : weekdayHours;
  const pairs = [];
  for (let h = first; h <= last; h++) pairs.push([h, weights[h] ?? 0.3]);
  return pickWeighted(random, pairs);
}

/**
 * Simulates a café from [startDay] to [endDay] (inclusive). Returns the
 * customers (anonymous id + sign-up day) and the ledger: one entry per scan,
 * like the app's stampLedger (type 'stamp' with +quantity, or 'redeem' with
 * -stampsPerReward per free drink).
 */
export function simulateCafe({ seed = 2026, startDay = '2026-07-25', endDay = '2026-11-22', stampsPerReward = 8 } = {}) {
  const random = seededRandom(seed);
  const customers = [];
  const ledger = [];
  const people = []; // simulation state per customer

  let nextId = 1;
  for (let day = startDay, dayIndex = 0; day <= endDay; day = addDays(day, 1), dayIndex++) {
    const wd = weekday(day);

    // New sign-ups: a launch rush in the first fortnight, then steady.
    const signUpRate = (dayIndex < 14 ? 9 : 2.6) * dayBusyness[wd];
    let signUps = Math.floor(signUpRate);
    if (random() < signUpRate - signUps) signUps++;
    for (let i = 0; i < signUps; i++) {
      const persona = pickWeighted(random, personas.map((p) => [p, p.share]));
      const id = `C${String(nextId++).padStart(4, '0')}`;
      customers.push({ id, signedUpOn: day });
      // Most people sign up on their first visit, at the till.
      people.push({ id, persona, stamps: 0, active: true, joined: day, firstVisitDone: false });
    }

    for (const p of people) {
      if (!p.active) continue;
      const firstVisit = !p.firstVisitDone && p.joined === day;
      const visits = firstVisit || random() < p.persona.visitChance * dayBusyness[wd];
      if (!visits) {
        if (random() < p.persona.dropChance) p.active = false;
        continue;
      }
      p.firstVisitDone = true;
      const hour = pickHour(random, day);
      const minute = Math.floor(random() * 60);
      const at = `${day}T${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`;

      // Use a free drink first, if they have one and fancy it (60%).
      if (p.stamps >= stampsPerReward && random() < 0.6) {
        p.stamps -= stampsPerReward;
        ledger.push({ customerId: p.id, type: 'redeem', quantity: -stampsPerReward, day, at, hour });
      }
      const quantity = pickWeighted(random, quantityWeights);
      p.stamps += quantity;
      ledger.push({ customerId: p.id, type: 'stamp', quantity, day, at, hour });
    }
  }

  return {
    startDay,
    endDay,
    stampsPerReward,
    customers,
    ledger,
    // Stamps each customer holds at the end, like users/{uid}.stampCount.
    stampCounts: new Map(people.map((p) => [p.id, p.stamps])),
  };
}
