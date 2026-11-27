// The demo "Owner insights" page: a Power BI-style report over a simulated
// café, with how the real report would be built (pipeline, data model,
// DAX). Built only for cafés whose settings say showcase.insights: true
// (the demo café), never for a real café's public website.

import { esc } from '../html.mjs';
import { cohortTable, heatmap, lineChart, segmentBars, shortDate, weeklyBars } from './charts.mjs';
import { change } from './metrics.mjs';

const fmt = (n) => Math.round(n).toLocaleString('en-GB');

function delta(now, before, { lowerIsBetter = false } = {}) {
  const c = change(now, before);
  if (c === null) return '<span class="delta">new</span>';
  const up = c >= 0;
  const good = lowerIsBetter ? !up : up;
  return `<span class="delta ${good ? 'good' : ''}"><span aria-hidden="true">${up ? '▲' : '▼'}</span> ${Math.abs(Math.round(c))}% <span class="delta-note">vs previous 30 days</span></span>`;
}

function kpiTile(label, value, extra = '') {
  return `
        <div class="kpi">
          <span class="kpi-label">${esc(label)}</span>
          <span class="kpi-value">${value}</span>
          ${extra}
        </div>`;
}

function card(title, subtitle, body, wide = false) {
  return `
      <article class="visual${wide ? ' wide' : ''}">
        <h3>${esc(title)}</h3>
        <p class="visual-sub">${esc(subtitle)}</p>
        ${body}
      </article>`;
}

// ---------- the Power BI build ----------

const pipeline = [
  ['Firestore', 'stampLedger and users, from the café’s own project'],
  ['Nightly export', 'Anonymised rows to CSV: no names or emails, hashed customer keys'],
  ['Power Query', 'Types, date and hour keys, sign-up cohort week'],
  ['Star schema', 'One fact table, three dimensions'],
  ['Report', 'Overview, Customers and Rewards pages, refreshed daily'],
];

function dataModel() {
  const box = (x, y, w, title, fields, fact = false) => {
    const h = 30 + fields.length * 20;
    const rows = fields
      .map((f, i) => `<text x="${x + 12}" y="${y + 46 + i * 20}" class="field">${esc(f)}</text>`)
      .join('');
    return `<g class="table-box${fact ? ' fact' : ''}"><rect x="${x}" y="${y}" width="${w}" height="${h + 8}" rx="8"/><rect x="${x}" y="${y}" width="${w}" height="28" rx="8" class="table-head"/><rect x="${x}" y="${y + 20}" width="${w}" height="8" class="table-head"/><text x="${x + 12}" y="${y + 19}" class="table-title">${esc(title)}</text>${rows}</g>`;
  };
  const link = (x1, y1, x2, y2) =>
    `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" class="rel"/><text x="${x1 + (x1 < x2 ? 8 : -14)}" y="${y1 - 6}" class="card">1</text><text x="${x2 + (x1 < x2 ? -14 : 8)}" y="${y2 - 6}" class="card">*</text>`;
  return `
      <svg class="model" style="max-width:760px" viewBox="0 0 760 290" role="img" aria-label="Star schema: FactLedger in the middle, linked one-to-many from DimDate, DimHour and DimCustomer">
        ${link(190, 75, 290, 110)}${link(190, 215, 290, 180)}${link(570, 110, 470, 130)}
        ${box(20, 20, 170, 'DimDate', ['Date', 'Week starting', 'Month', 'Weekday'])}
        ${box(20, 170, 170, 'DimHour', ['Hour', 'Hour label', 'Part of day'])}
        ${box(290, 70, 180, 'FactLedger', ['CustomerKey', 'Date', 'Hour', 'Type (stamp / redeem)', 'Quantity', 'Weeks since sign-up'], true)}
        ${box(570, 70, 170, 'DimCustomer', ['CustomerKey (hashed)', 'Sign-up date', 'Cohort week', 'Stamp balance'])}
      </svg>`;
}

const dax = `Visits =
CALCULATE ( COUNTROWS ( FactLedger ), FactLedger[Type] = "stamp" )

Stamps Given =
CALCULATE ( SUM ( FactLedger[Quantity] ), FactLedger[Type] = "stamp" )

Free Drinks Redeemed =
CALCULATE ( COUNTROWS ( FactLedger ), FactLedger[Type] = "redeem" )

Active Customers =
CALCULATE ( DISTINCTCOUNT ( FactLedger[CustomerKey] ), FactLedger[Type] = "stamp" )

Visits Previous Period =
CALCULATE ( [Visits], DATEADD ( DimDate[Date], -30, DAY ) )

Visits Change % =
DIVIDE ( [Visits] - [Visits Previous Period], [Visits Previous Period] )

Returning Rate =
VAR Visitors =
    CALCULATETABLE ( VALUES ( FactLedger[CustomerKey] ), FactLedger[Type] = "stamp" )
RETURN
    DIVIDE ( COUNTROWS ( FILTER ( Visitors, [Visits] >= 2 ) ), COUNTROWS ( Visitors ) )

Free Drinks Owed =
SUMX ( DimCustomer, INT ( DimCustomer[Stamp Balance] / 8 ) )

Retention % =
VAR CohortSize =
    CALCULATE ( COUNTROWS ( DimCustomer ), REMOVEFILTERS ( FactLedger ) )
RETURN
    DIVIDE ( [Active Customers], CohortSize )`;

// ---------- the page ----------

export function renderInsights(c, metrics) {
  const k = metrics.kpis;
  const now = k.last30;
  const before = k.previous30;
  const pricePerDrink = 3;
  const owedValue = k.freeDrinksOwed * pricePerDrink;
  const lastDay = metrics.dailyVisits.at(-1).day;
  const firstDay = metrics.dailyVisits[0].day;

  const tabs = [
    ['overview', 'Overview'],
    ['customers', 'Customers'],
    ['rewards', 'Rewards'],
    ['power-bi', 'Power BI model'],
  ]
    .map(([id, label]) => `<a href="#${id}">${label}</a>`)
    .join('');

  return `<!doctype html>
<html lang="en-GB">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Owner insights (demo) · ${esc(c.name)}</title>
  <meta name="description" content="A demo of the owner insights report for ${esc(c.name)}, built on simulated data.">
  <!-- A demo of owner-only numbers: keep it out of search results. -->
  <meta name="robots" content="noindex">
  <link rel="icon" type="image/png" href="icon.png">
  <link rel="stylesheet" href="insights.css">
</head>
<body>
  <header class="pbi-bar">
    <a class="pbi-back" href="index.html">← ${esc(c.name)}</a>
    <span class="pbi-title">Owner insights</span>
    <span class="pbi-badge">Simulated data · demo</span>
  </header>

  <div class="pbi-filters" aria-label="Report filters">
    <span class="chip"><span>Date</span> Last 90 days (${esc(shortDate(firstDay))} – ${esc(shortDate(lastDay))} ${esc(lastDay.slice(0, 4))})</span>
    <span class="chip"><span>Compared with</span> Previous 30 days</span>
    <span class="chip"><span>Café</span> ${esc(c.name)}</span>
  </div>

  <main class="pbi-canvas">
    <p class="intro">This is what a café owner would see: <strong>totals only, never a list of customers</strong>. Every number comes from about four months of <strong>simulated</strong> visits to a demo café, shaped like the data the app really records.</p>

    <section id="overview" class="report-page">
      <h2>Overview <span>last 30 days</span></h2>
      <div class="kpis">
        ${kpiTile('Visits', fmt(now.visits), delta(now.visits, before.visits))}
        ${kpiTile('Stamps given', fmt(now.stamps), delta(now.stamps, before.stamps))}
        ${kpiTile('Active customers', fmt(now.activeCustomers), delta(now.activeCustomers, before.activeCustomers))}
        ${kpiTile('Came back 2+ times', `${Math.round(now.returningRate)}%`, '<span class="delta-note">of this month’s customers</span>')}
        ${kpiTile('New sign-ups', fmt(now.signUps), delta(now.signUps, before.signUps))}
      </div>
      ${card('Visits per day', 'Every scan at the till counts as one visit. Weekends stand out.', lineChart(metrics.dailyVisits), true)}
      ${card('When it’s busy', 'Average visits per hour, by weekday, over the last 90 days. Useful for planning the rota.', heatmap(metrics.busyHours), true)}
    </section>

    <section id="customers" class="report-page">
      <h2>Customers <span>who comes back</span></h2>
      <div class="visual-row">
        ${card('Do new customers come back?', 'Of each week’s new sign-ups, the share who visited again in each week after joining.', cohortTable(metrics.cohorts))}
        ${card('Customers by how often they come', 'Based on visits in the last 30 days.', segmentBars(metrics.segments))}
      </div>
    </section>

    <section id="rewards" class="report-page">
      <h2>Rewards <span>what the stamp card costs</span></h2>
      <div class="visual-row">
        ${card('Free drinks redeemed', 'Per week, last 12 weeks.', weeklyBars(metrics.weeklyFreeDrinks))}
        <article class="visual">
          <h3>Free drinks owed</h3>
          <p class="visual-sub">Free drinks customers hold right now and can claim at any time.</p>
          <div class="hero-number">${fmt(k.freeDrinksOwed)}</div>
          <p class="hero-note">Worth about <strong>£${fmt(owedValue)}</strong> at £${pricePerDrink} a drink: a cost the café has already earned.</p>
          <div class="kpis compact">
            ${kpiTile('Redeemed (30 days)', fmt(now.freeDrinks), delta(now.freeDrinks, before.freeDrinks))}
            ${kpiTile('Customers so far', fmt(k.totalCustomers))}
          </div>
        </article>
      </div>
    </section>

    <section id="power-bi" class="report-page">
      <h2>How it’s built in Power BI</h2>
      <ol class="pipeline">${pipeline
        .map(([title, text]) => `<li><strong>${esc(title)}</strong><span>${esc(text)}</span></li>`)
        .join('')}</ol>
      ${card('Data model', 'A star schema: one row per scan in FactLedger, described by date, hour and an anonymous customer.', dataModel(), true)}
        <article class="visual wide">
          <h3>DAX measures</h3>
          <p class="visual-sub">The numbers above, as Power BI measures.</p>
          <pre class="dax"><code>${esc(dax)}</code></pre>
        </article>
      <p class="privacy-note"><strong>Privacy by design:</strong> the export carries no names or emails, customer keys are hashed, and the report shows totals only. The owner can't look anyone up, the same rule as in the app.</p>
    </section>
  </main>

  <nav class="pbi-tabs" aria-label="Report pages">${tabs}</nav>

  <footer class="pbi-footer">All figures are simulated for a demo café. No real customers’ data.</footer>

  <div class="tooltip" role="status" aria-live="polite" hidden><strong></strong><span></span></div>
  <script>
    // Hover and keyboard-focus tooltips. Text goes in with textContent.
    (function () {
      var tip = document.querySelector('.tooltip');
      var strong = tip.querySelector('strong');
      var label = tip.querySelector('span');
      function show(target, x, y) {
        strong.textContent = target.getAttribute('data-value');
        label.textContent = target.getAttribute('data-label');
        tip.hidden = false;
        var pad = 14;
        var left = Math.min(x + pad, window.innerWidth - tip.offsetWidth - 8);
        tip.style.left = left + 'px';
        tip.style.top = Math.max(8, y - tip.offsetHeight - pad) + 'px';
        var svg = target.closest('svg');
        if (svg && target.hasAttribute('data-x')) {
          var cross = svg.querySelector('.crosshair');
          var dot = svg.querySelector('.hover-dot');
          cross.setAttribute('x1', target.getAttribute('data-x'));
          cross.setAttribute('x2', target.getAttribute('data-x'));
          cross.style.opacity = 1;
          dot.setAttribute('cx', target.getAttribute('data-x'));
          dot.setAttribute('cy', target.getAttribute('data-y'));
          dot.style.opacity = 1;
        }
      }
      function hide(target) {
        tip.hidden = true;
        var svg = target && target.closest && target.closest('svg');
        if (svg && svg.querySelector('.crosshair')) {
          svg.querySelector('.crosshair').style.opacity = 0;
          svg.querySelector('.hover-dot').style.opacity = 0;
        }
      }
      document.addEventListener('pointermove', function (e) {
        var t = e.target.closest && e.target.closest('[data-value]');
        if (t) show(t, e.clientX, e.clientY); else if (!tip.hidden) hide(document.querySelector('.crosshair'));
      });
      document.addEventListener('focusin', function (e) {
        var t = e.target.closest && e.target.closest('[data-value]');
        if (!t) return;
        var r = t.getBoundingClientRect();
        show(t, r.left + r.width / 2, r.top);
      });
      document.addEventListener('focusout', function (e) { hide(e.target); });
    })();
  </script>
</body>
</html>
`;
}
