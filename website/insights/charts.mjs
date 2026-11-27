// The insights page's charts, drawn as plain SVG/HTML at build time (no
// chart library). Every mark carries data-value / data-label for the hover
// and focus tooltip, and every chart has a "Show as table" twin, so no value
// is only reachable by hovering.
//
// Colours (checked with the dataviz palette validator against white):
// one olive for single-series marks, and a one-hue olive ramp, light to
// dark, for the heatmaps.

import { esc } from '../html.mjs';

export const series = '#5E7424';
// Light ("almost nothing") to dark ("busiest"); lightness steps evenly, one hue.
export const ramp = ['#E9EDD8', '#C9D3A4', '#A7B67A', '#869A55', '#5A6B2F', '#3F4C1F', '#2B3515'];

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/** '2026-11-14' -> '14 Nov'. */
export function shortDate(day) {
  const [, m, d] = day.split('-').map(Number);
  return `${d} ${months[m - 1]}`;
}

/** '2026-11-14' -> 'Sat 14 Nov'. */
export function longDate(day) {
  const wd = (new Date(`${day}T00:00:00Z`).getUTCDay() + 6) % 7;
  return `${days[wd]} ${shortDate(day)}`;
}

/** 7 -> '7am', 12 -> '12pm', 16 -> '4pm'. */
export const hourLabel = (h) => (h === 12 ? '12pm' : h > 12 ? `${h - 12}pm` : `${h}am`);

/** The ramp step for [value] on a 0..[max] scale. */
export function rampStep(value, max) {
  if (max <= 0) return 0;
  return Math.min(ramp.length - 1, Math.floor((value / max) * ramp.length));
}

/** Text on a ramp step: dark ink on the light steps, white on the dark ones. */
const inkOn = (step) => (step >= 4 ? '#FFFFFF' : '#1F2419');

const tip = (value, label) => `data-value="${esc(value)}" data-label="${esc(label)}" tabindex="0"`;

function tableView(caption, head, rows) {
  const th = head.map((h) => `<th scope="col">${esc(h)}</th>`).join('');
  const body = rows
    .map((r) => `<tr>${r.map((c, i) => (i === 0 ? `<th scope="row">${esc(c)}</th>` : `<td>${esc(c)}</td>`)).join('')}</tr>`)
    .join('');
  return `
      <details class="table-view">
        <summary>Show as table</summary>
        <div class="table-scroll"><table><caption>${esc(caption)}</caption><thead><tr>${th}</tr></thead><tbody>${body}</tbody></table></div>
      </details>`;
}

/** Nice round top for an axis: 0..max in [ticks] steps. */
function niceMax(max, ticks = 4) {
  const rough = max / ticks;
  const pow = 10 ** Math.floor(Math.log10(rough || 1));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * pow).find((s) => s >= rough) ?? 10 * pow;
  return { top: step * Math.max(1, Math.ceil(max / step)), step };
}

// ---------- line: visits per day ----------

export function lineChart(points) {
  const W = 1120;
  const H = 280;
  const m = { l: 36, r: 44, t: 12, b: 28 };
  const iw = W - m.l - m.r;
  const ih = H - m.t - m.b;
  const { top, step } = niceMax(Math.max(...points.map((p) => p.visits)));
  const x = (i) => m.l + (i / (points.length - 1)) * iw;
  const y = (v) => m.t + ih - (v / top) * ih;

  const grid = [];
  for (let v = 0; v <= top; v += step) {
    const gy = y(v).toFixed(1);
    grid.push(`<line x1="${m.l}" x2="${W - m.r}" y1="${gy}" y2="${gy}" class="${v === 0 ? 'axis' : 'grid'}"/>`);
    grid.push(`<text x="${m.l - 8}" y="${gy}" class="tick" text-anchor="end" dominant-baseline="middle">${v}</text>`);
  }
  const xTicks = points
    .map((p, i) => (p.day.endsWith('-01') ? `<text x="${x(i).toFixed(1)}" y="${H - 8}" class="tick" text-anchor="middle">${esc(shortDate(p.day))}</text>` : ''))
    .join('');
  const path = points.map((p, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)},${y(p.visits).toFixed(1)}`).join('');
  const last = points.at(-1);
  const lx = x(points.length - 1);
  const ly = y(last.visits);

  // One hit column per day: the crosshair snaps to the day under the pointer.
  const colW = iw / (points.length - 1);
  const hits = points
    .map(
      (p, i) =>
        `<rect class="hit" x="${(x(i) - colW / 2).toFixed(1)}" y="${m.t}" width="${colW.toFixed(1)}" height="${ih}" data-x="${x(i).toFixed(1)}" data-y="${y(p.visits).toFixed(1)}" ${tip(`${p.visits} visits`, longDate(p.day))}/>`,
    )
    .join('');

  return `
      <svg class="chart" style="max-width:${W}px" viewBox="0 0 ${W} ${H}" role="img" aria-label="Visits per day, last ${points.length} days, latest ${last.visits}">
        ${grid.join('')}${xTicks}
        <path d="${path}" class="line"/>
        <line class="crosshair" x1="0" x2="0" y1="${m.t}" y2="${m.t + ih}"/>
        <circle class="hover-dot" r="4" cx="-10" cy="-10"/>
        <circle class="end-dot" cx="${lx.toFixed(1)}" cy="${ly.toFixed(1)}" r="4"/>
        <text x="${(lx + 8).toFixed(1)}" y="${ly.toFixed(1)}" class="end-label" dominant-baseline="middle">${last.visits}</text>
        ${hits}
      </svg>${tableView('Visits per day', ['Day', 'Visits'], points.map((p) => [longDate(p.day), p.visits]))}`;
}

// ---------- heatmap: busy hours ----------

export function heatmap({ hours, rows }) {
  const cellW = 58;
  const cellH = 34;
  const gap = 2;
  const left = 44;
  const topPad = 22;
  const W = left + hours.length * (cellW + gap);
  const H = topPad + rows.length * (cellH + gap);
  const max = Math.max(...rows.flat().filter((v) => v !== null));

  let peak = { v: -1 };
  const cells = [];
  rows.forEach((row, r) => {
    cells.push(`<text x="${left - 8}" y="${topPad + r * (cellH + gap) + cellH / 2}" class="tick" text-anchor="end" dominant-baseline="middle">${days[r]}</text>`);
    row.forEach((v, c) => {
      const cx = left + c * (cellW + gap);
      const cy = topPad + r * (cellH + gap);
      const when = `${days[r]} ${hourLabel(hours[c])}–${hourLabel(hours[c] + 1)}`;
      if (v === null) {
        cells.push(`<rect x="${cx}" y="${cy}" width="${cellW}" height="${cellH}" rx="4" class="closed" ${tip('Closed', when)}/>`);
        return;
      }
      if (v > peak.v) peak = { v, r, c };
      cells.push(`<rect x="${cx}" y="${cy}" width="${cellW}" height="${cellH}" rx="4" fill="${ramp[rampStep(v, max)]}" class="cell" ${tip(`${v.toFixed(1)} visits an hour`, when)}/>`);
    });
  });
  const headers = hours
    .map((h, c) => `<text x="${left + c * (cellW + gap) + cellW / 2}" y="12" class="tick" text-anchor="middle">${hourLabel(h)}</text>`)
    .join('');
  const peakText = `Busiest: ${days[peak.r]} ${hourLabel(hours[peak.c])}–${hourLabel(hours[peak.c] + 1)}, about ${Math.round(peak.v)} visits an hour`;
  const legend = ramp.map((color) => `<span style="background:${color}"></span>`).join('');

  return `
      <p class="callout">${esc(peakText)}</p>
      <svg class="chart" style="max-width:${W}px" viewBox="0 0 ${W} ${H}" role="img" aria-label="Average visits by weekday and hour. ${esc(peakText)}">
        ${headers}${cells.join('')}
      </svg>
      <div class="scale" aria-hidden="true"><span class="scale-label">Quiet</span><span class="scale-ramp">${legend}</span><span class="scale-label">Busy (${max.toFixed(0)}+ an hour)</span><span class="scale-closed"></span><span class="scale-label">Closed</span></div>${tableView(
        'Average visits an hour',
        ['Day', ...hours.map(hourLabel)],
        rows.map((row, r) => [days[r], ...row.map((v) => (v === null ? 'closed' : v.toFixed(1)))]),
      )}`;
}

// ---------- cohort retention table ----------

export function cohortTable({ weeksAfter, rows }) {
  const head = Array.from({ length: weeksAfter }, (_, i) => `<th scope="col">Wk ${i + 1}</th>`).join('');
  // A cohort with no complete week after it yet has nothing to show.
  const body = rows
    .filter((row) => row.cells.some((v) => v !== null))
    .map((row) => {
      const cells = row.cells
        .map((v, k) => {
          if (v === null) return '<td class="empty" aria-label="Not yet"></td>';
          const step = rampStep(v, 70);
          return `<td style="background:${ramp[step]};color:${inkOn(step)}" ${tip(`${Math.round(v)}% came back`, `Joined w/c ${shortDate(row.weekOf)}, week ${k + 1}`)}>${Math.round(v)}%</td>`;
        })
        .join('');
      return `<tr><th scope="row">w/c ${esc(shortDate(row.weekOf))}<span>${row.size} joined</span></th>${cells}</tr>`;
    })
    .join('');
  return `
      <div class="table-scroll"><table class="cohort"><caption class="sr-only">Share of each week's new customers who came back, by week after joining</caption><thead><tr><th scope="col">Joined</th>${head}</tr></thead><tbody>${body}</tbody></table></div>`;
}

// ---------- horizontal bars: segments ----------

export function segmentBars(segments) {
  const total = segments.reduce((sum, s) => sum + s.count, 0);
  const max = Math.max(...segments.map((s) => s.count));
  const rows = segments
    .map((s) => {
      const share = Math.round((100 * s.count) / total);
      return `
        <li class="hbar" ${tip(`${s.count} customers (${share}%)`, `${s.name}: ${s.rule}`)}>
          <span class="hbar-name">${esc(s.name)}<small>${esc(s.rule)}</small></span>
          <span class="hbar-track"><span class="hbar-fill" style="width:${((100 * s.count) / max).toFixed(1)}%"></span></span>
          <span class="hbar-value">${s.count} <small>${share}%</small></span>
        </li>`;
    })
    .join('');
  return `<ul class="hbars">${rows}
      </ul>${tableView('Customers by visits in the last 30 days', ['Group', 'Rule', 'Customers', 'Share'], segments.map((s) => [s.name, s.rule, s.count, `${Math.round((100 * s.count) / total)}%`]))}`;
}

// ---------- vertical bars: free drinks per week ----------

export function weeklyBars(weeks) {
  const W = 560;
  const H = 220;
  const m = { l: 32, r: 8, t: 18, b: 26 };
  const iw = W - m.l - m.r;
  const ih = H - m.t - m.b;
  const { top, step } = niceMax(Math.max(...weeks.map((w) => w.freeDrinks)));
  const slot = iw / weeks.length;
  const bw = slot - 8;
  const y = (v) => m.t + ih - (v / top) * ih;

  const grid = [];
  for (let v = 0; v <= top; v += step) {
    const gy = y(v).toFixed(1);
    grid.push(`<line x1="${m.l}" x2="${W - m.r}" y1="${gy}" y2="${gy}" class="${v === 0 ? 'axis' : 'grid'}"/>`);
    grid.push(`<text x="${m.l - 6}" y="${gy}" class="tick" text-anchor="end" dominant-baseline="middle">${v}</text>`);
  }
  const bars = weeks
    .map((w, i) => {
      const bx = m.l + i * slot + 4;
      const by = y(w.freeDrinks);
      const h = m.t + ih - by;
      const r = Math.min(4, h);
      // Rounded at the data end (top), square on the baseline.
      const d = `M${bx},${m.t + ih}V${by + r}Q${bx},${by} ${bx + r},${by}H${bx + bw - r}Q${bx + bw},${by} ${bx + bw},${by + r}V${m.t + ih}Z`;
      const label = i % 2 === 1 ? `<text x="${bx + bw / 2}" y="${H - 8}" class="tick" text-anchor="middle">${esc(shortDate(w.weekOf))}</text>` : '';
      const end = i === weeks.length - 1 ? `<text x="${bx + bw / 2}" y="${by - 6}" class="end-label" text-anchor="middle">${w.freeDrinks}</text>` : '';
      return `<path d="${d}" class="bar"/><rect class="hit bar-hit" x="${m.l + i * slot}" y="${m.t}" width="${slot}" height="${ih}" ${tip(`${w.freeDrinks} free drinks`, `Week of ${shortDate(w.weekOf)}`)}/>${label}${end}`;
    })
    .join('');
  return `
      <svg class="chart" style="max-width:${W}px" viewBox="0 0 ${W} ${H}" role="img" aria-label="Free drinks redeemed per week, last ${weeks.length} weeks">
        ${grid.join('')}${bars}
      </svg>${tableView('Free drinks redeemed per week', ['Week of', 'Free drinks'], weeks.map((w) => [shortDate(w.weekOf), w.freeDrinks]))}`;
}
