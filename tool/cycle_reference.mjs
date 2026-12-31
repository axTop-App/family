// Writes test/health/cycle_reference.json: what the web app's own cycle
// forecast (public/shared/health-cycle/*.ts) gives for a set of histories, so
// that the Dart port can be checked against it. Runs in the web app's folder,
// because its test loader resolves the paths of the modules:
//
//   cd <Yuvomi> && node --loader ./test/test-browser-loader.mjs \
//     <app>/tool/cycle_reference.mjs public/shared/health-cycle \
//     <app>/test/health/cycle_reference.json
//
// Only reads the web app's files. Every case passes its own "today", so the
// result does not depend on the day the script runs.
import { readdirSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const [source, target] = process.argv.slice(2);
if (!source || !target) {
  console.error(
    'usage: node tool/cycle_reference.mjs <health-cycle folder> <target.json>',
  );
  process.exit(2);
}
const cycle = {};
for (const file of readdirSync(source).filter((f) => f.endsWith('.ts'))) {
  Object.assign(cycle, await import(pathToFileURL(resolve(source, file)).href));
}

const day = (key, n) => {
  const d = new Date(`${key}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

/** Periods every [gaps] days from [first], each [length] days long. */
const series = (first, gaps, length = 5, { openLast = false } = {}) => {
  const out = [];
  let start = first;
  for (let i = 0; i <= gaps.length; i += 1) {
    const last = i === gaps.length;
    out.push({
      id: i + 1,
      start_date: start,
      end_date: last && openLast ? null : day(start, length - 1),
    });
    if (!last) start = day(start, gaps[i]);
  }
  return out;
};

/** Basal temperatures from [from], one a day. */
const temps = (from, values, unit = 'c') =>
  values.map((value, i) => ({
    id: 100 + i,
    log_date: day(from, i),
    basal_temp: value,
    basal_temp_unit: unit,
  }));

const defaults = {
  cycle_length_avg: null,
  period_length_avg: null,
  luteal_length: 14,
  track_fertility: 1,
  pregnancy_mode: 0,
  pregnancy_due_date: null,
  perimenopause_mode: 0,
  contraception: null,
};

const histories = {
  none: { periods: [] },
  one: { periods: series('2026-11-20', []) },
  oneOpen: { periods: series('2026-12-10', [], 5, { openLast: true }) },
  two: { periods: series('2026-10-20', [29]) },
  regular: { periods: series('2026-08-01', [28, 28, 29, 27]) },
  regularOpen: {
    periods: series('2026-08-01', [28, 28, 29, 27], 5, { openLast: true }),
  },
  irregular: { periods: series('2026-03-01', [24, 35, 26, 41, 30, 22, 33]) },
  outlier: { periods: series('2025-10-01', [28, 200, 28, 29]) },
  short: { periods: series('2026-09-01', [6, 28, 27, 28]) },
  long: { periods: series('2025-09-01', [96, 99, 95, 97]) },
  longOne: { periods: series('2026-03-01', [28, 120, 28]) },
  lengths: {
    periods: [
      { id: 1, start_date: '2026-08-02', end_date: '2026-08-04' },
      { id: 2, start_date: '2026-08-30', end_date: '2026-09-05' },
      { id: 3, start_date: '2026-09-27', end_date: '2026-10-02' },
      { id: 4, start_date: '2026-10-25', end_date: '2026-10-28' },
      { id: 5, start_date: '2026-11-22', end_date: '2026-12-15' },
    ],
  },
  future: {
    periods: [
      ...series('2026-09-01', [28, 28]),
      { id: 9, start_date: '2026-12-20', end_date: null },
    ],
  },
  onlyFuture: { periods: [{ id: 1, start_date: '2027-01-05', end_date: null }] },
  bbt: {
    periods: series('2026-10-01', [28, 28]),
    logs: temps('2026-11-26', [
      36.3, 36.25, 36.35, 36.3, 36.2, 36.3, 36.3, 36.4, 36.3, 36.35, 36.3,
      36.3, 36.6, 36.65, 36.7, 36.6, 36.62,
    ]),
  },
  bbtNoise: {
    periods: series('2026-10-01', [28, 28]),
    logs: temps('2026-11-26', [
      36.3, 36.3, 36.3, 36.3, 36.3, 36.3, 36.6, 36.4, 36.6, 36.3, 36.6, 36.6,
      36.6,
    ]),
  },
  // Rises of 0.22, exactly 0.2 and 0.19 degrees: only the first two count.
  bbtEdge: {
    periods: series('2026-10-01', [28, 28]),
    logs: temps('2026-11-26', [
      36.3, 36.3, 36.3, 36.3, 36.3, 36.3, 36.52, 36.52, 36.52, 36.3,
    ]),
  },
  bbtExact: {
    periods: series('2026-10-01', [28, 28]),
    logs: temps('2026-11-26', [
      36.3, 36.3, 36.3, 36.3, 36.3, 36.3, 36.5, 36.5, 36.5,
    ]),
  },
  bbtBelow: {
    periods: series('2026-10-01', [28, 28]),
    logs: temps('2026-11-26', [
      36.3, 36.3, 36.3, 36.3, 36.3, 36.3, 36.49, 36.49, 36.49,
    ]),
  },
  bbtF: {
    periods: series('2026-10-01', [28, 28]),
    logs: temps('2026-11-26', [
      97.3, 97.3, 97.4, 97.3, 97.2, 97.3, 97.3, 97.4, 97.9, 98.0, 97.95,
    ], 'f'),
  },
};

/** Day logs: [from] plus each offset in [days] with the fields given. */
const logsAt = (from, entries) =>
  entries.map(([offset, fields], i) => ({
    id: 500 + i,
    log_date: day(from, offset),
    symptoms: [],
    feelings: [],
    ...fields,
  }));

// Logs of a period's first three days, a symptom on day 20 and one two
// days before the next period, temperatures in the last cycle.
const seeded = (() => {
  const starts = ['2026-08-04', '2026-09-01', '2026-09-29', '2026-10-27',
    '2026-11-24'];
  const byDate = new Map();
  const at = (date) => {
    if (!byDate.has(date)) {
      byDate.set(date, { id: 700 + byDate.size, log_date: date, symptoms: [],
        feelings: [] });
    }
    return byDate.get(date);
  };
  starts.forEach((start) => {
    [['heavy', 3], ['medium', 2], ['light', null]].forEach(([flow, n], i) => {
      const log = at(day(start, i));
      log.flow = flow;
      if (n) log.symptoms.push({ key: 'cramps', intensity: n });
    });
    const tired = day(start, 19);
    if (tired <= '2026-12-12') {
      at(tired).symptoms.push({ key: 'fatigue', intensity: 1 });
      at(tired).feelings.push('good');
    }
  });
  starts.slice(1).forEach((next) => {
    const log = at(day(next, -2));
    log.symptoms.push({ key: 'headache', intensity: 2 });
    log.feelings.push('irritable');
  });
  [36.3, 36.25, 36.35, 36.3, 36.2, 36.3, 36.3, 36.4, 36.6, 36.65, 36.7, 36.6]
    .forEach((t, i) => {
      const log = at(day('2026-12-01', i));
      log.basal_temp = t;
      log.basal_temp_unit = 'c';
    });
  return { periods: series('2026-08-04', [28, 28, 28, 28]),
    logs: [...byDate.values()] };
})();

histories.seeded = seeded;
histories.mixed = {
  periods: [
    { id: 1, start_date: '2026-06-01', end_date: '2026-06-09' },
    { id: 2, start_date: '2026-06-27', end_date: '2026-07-01' },
    { id: 3, start_date: '2026-07-30', end_date: '2026-08-03' },
    { id: 4, start_date: '2026-08-25', end_date: '2026-08-28' },
    { id: 5, start_date: '2026-09-27', end_date: '2026-10-01' },
    { id: 6, start_date: '2026-10-24', end_date: null },
  ],
  logs: logsAt('2026-05-20', [
    [0, { symptoms: [{ key: 'cramps', intensity: 2 }] }],
    [12, { flow: 'heavy', symptoms: [{ key: 'cramps', intensity: 3 }, { key: 'my_own', intensity: null }] }],
    [13, { flow: 'heavy', symptoms: [{ key: 'backache', intensity: 2 }] }],
    [20, { flow: 'spotting', feelings: ['sad', 'sad', 'unknown'] }],
    [35, { symptoms: [{ key: 'bloating', intensity: null }, { key: 'acne', intensity: 1 }], feelings: ['anxious'] }],
    [38, { flow: 'heavy', symptoms: [{ key: 'cramps', intensity: 3 }, { key: 'headache', intensity: 3 }] }],
    [39, { flow: 'medium', symptoms: [{ key: 'joint_pain', intensity: 1 }] }],
    [63, { symptoms: [{ key: 'bloating', intensity: 2 }], feelings: ['sensitive', 'sad'] }],
    [67, { flow: 'heavy', symptoms: [{ key: 'cramps', intensity: 2 }, { key: 'headache', intensity: 3 }] }],
    [68, { symptoms: [{ key: 'headache', intensity: 2 }] }],
    [90, { symptoms: [{ key: 'bloating', intensity: 3 }] }],
    [97, { flow: 'light', symptoms: [{ key: 'headache', intensity: 2 }] }],
    [100, { basal_temp: 36.4, basal_temp_unit: 'c' }],
    [101, { basal_temp: 97.7, basal_temp_unit: 'f' }],
    [110, { basal_temp: 36.5, basal_temp_unit: 'c' }],
    [124, { symptoms: [{ key: 'bloating', intensity: 1 }, { key: 'cramps', intensity: 1 }] }],
    [127, { flow: 'medium', symptoms: [{ key: 'cramps', intensity: 3 }] }],
    [150, { symptoms: [{ key: 'bloating', intensity: 2 }], feelings: ['great'] }],
    [156, { flow: 'heavy', symptoms: [{ key: 'headache', intensity: null }] }],
    [158, { symptoms: [{ key: 'cramps', intensity: 2 }] }],
    [200, { symptoms: [{ key: 'headache', intensity: 1 }] }],
  ]),
};
histories.twoPain = {
  periods: series('2026-10-10', [30]),
  logs: logsAt('2026-10-10', [
    [-5, { symptoms: [{ key: 'cramps', intensity: 3 }] }],
    [0, { flow: 'heavy', symptoms: [{ key: 'cramps', intensity: 3 }] }],
    [1, { flow: 'heavy', symptoms: [{ key: 'backache', intensity: null }] }],
    [30, { flow: 'heavy', symptoms: [{ key: 'cramps', intensity: 2 }] }],
    [33, { symptoms: [{ key: 'headache', intensity: 1 }] }],
  ]),
};

const settings = {
  plain: {},
  noPms: { show_pms: 0 },
  fixed: { cycle_length_avg: 32, period_length_avg: 6, luteal_length: 12 },
  clamped: { cycle_length_avg: 70, period_length_avg: 0, luteal_length: 25 },
  noFertility: { track_fertility: 0 },
  pill: { contraception: 'pill' },
  condom: { contraception: 'condom' },
  peri: { perimenopause_mode: 1 },
  pregnant: { pregnancy_mode: 1, pregnancy_due_date: '2027-05-01' },
  pregnantLate: { pregnancy_mode: 1, pregnancy_due_date: '2026-12-01' },
  pregnantNoDate: { pregnancy_mode: 1 },
  dueOnly: { pregnancy_due_date: '2027-05-01' },
};

const cases = [];
const add = (history, setting, today, calendars = []) => {
  const h = histories[history];
  const s = { ...defaults, ...settings[setting] };
  const logs = h.logs ?? [];
  const prediction = cycle.predictCycle(h.periods, s, today, logs);
  const stats = cycle.cycleStats(h.periods, s, today);
  const pregnancy = cycle.pregnancyInfo(s, today);
  // The forecast carries both again; they are checked on their own.
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  if (!same(prediction.stats, stats) || !same(prediction.pregnancy, pregnancy)) {
    throw new Error(`${history}/${setting}/${today}: stats differ`);
  }
  const { stats: _s, pregnancy: _p, ...forecast } = prediction;
  cases.push({
    history,
    setting,
    today,
    stats,
    pregnancy,
    prediction: forecast,
    ring: cycle.cycleRing(prediction),
    projected: cycle.projectFutureCycles(h.periods, s, today),
    calendars: calendars.map((anchor) => {
      const built = cycle.buildCycleCalendar(anchor, {
        periods: h.periods,
        logs,
        settings: s,
        todayKey: today,
      });
      return {
        anchor,
        month: built.month,
        cells: built.weeks.flat().map((c) =>
          [c.dateKey, c.phase, c.predicted, c.confirmed, c.hasLog, c.flow]),
      };
    }),
  });
};

// The web app's patterns ask the clock for "today"; each case sets it.
const RealDate = Date;
let frozen = null;
globalThis.Date = class extends RealDate {
  constructor(...args) {
    if (args.length === 0 && frozen) super(`${frozen}T12:00:00Z`);
    else super(...args);
  }
  static now() {
    return frozen ? new RealDate(`${frozen}T12:00:00Z`).getTime() : RealDate.now();
  }
};

// The symptoms a history has, and one it has not.
const symptomKeys = (logs) => [...new Set([
  ...logs.flatMap((l) => (l.symptoms ?? []).map((e) => e.key)), 'nausea'])];
const trends = [];
const addTrends = (history, setting, today) => {
  frozen = today;
  const h = histories[history];
  const s = { ...defaults, ...settings[setting] };
  const logs = h.logs ?? [];
  const { avgPeriod } = cycle.cycleStats(h.periods, s, today);
  trends.push({
    history,
    setting,
    today,
    lengthTrend: cycle.cycleLengthTrend(h.periods),
    symptoms: cycle.symptomFrequencyByPhase(logs, h.periods, s),
    feelings: cycle.feelingFrequencyByPhase(logs, h.periods, s),
    bbt: cycle.bbtSeries(logs),
    flow: cycle.sortPeriodsAsc(h.periods).map((p) => ({
      id: p.id,
      load: cycle.periodFlowLoad(p, logs, avgPeriod),
      summary: cycle.periodFlowSummary(p, logs, avgPeriod),
    })),
    heavy: cycle.heavyBleedingSignal(h.periods, logs),
    pain: cycle.painSummary(logs, h.periods, s, today),
    peakPain: cycle.peakPainDay(logs, h.periods, s),
    pms: cycle.pmsWindow(logs, h.periods, s, today),
    perSymptom: Object.fromEntries(symptomKeys(logs).map((key) => [key, {
      intensity: cycle.symptomIntensityTrend(logs, key),
      pattern: cycle.symptomCyclePattern(logs, h.periods, s, key),
      likelihood: cycle.predictSymptomLikelihood(logs, h.periods, s, key, today),
    }])),
  });
  frozen = null;
};
for (const history of ['seeded', 'mixed', 'twoPain', 'none', 'one', 'regular',
  'regularOpen', 'irregular', 'future', 'bbt']) {
  for (const setting of ['plain', 'noPms', 'fixed']) {
    for (const today of ['2026-10-12', '2026-12-13', '2026-12-20',
      '2027-01-10']) {
      addTrends(history, setting, today);
    }
  }
}
for (const today of ['2026-11-30', '2026-12-13', '2026-12-23']) {
  addTrends('seeded', 'pregnant', today);
  addTrends('seeded', 'plain', today === '2026-12-13' ? '2026-12-18' : today);
}

const todays = ['2026-12-01', '2026-12-09', '2026-12-13', '2026-12-21',
  '2027-01-03', '2027-02-20'];
const forecastHistories = Object.keys(histories)
  .filter((name) => !['seeded', 'mixed', 'twoPain'].includes(name));
for (const history of forecastHistories) {
  for (const setting of ['plain', 'noFertility', 'pill', 'peri', 'fixed']) {
    for (const today of todays) {
      const month = today === '2026-12-13' ? ['2026-12-13', '2027-01-01'] : [];
      add(history, setting, today, month);
    }
  }
}
for (const setting of ['clamped', 'condom', 'pregnant', 'pregnantLate',
  'pregnantNoDate', 'dueOnly']) {
  for (const history of ['none', 'regular', 'bbt']) {
    add(history, setting, '2026-12-13', ['2026-12-13']);
  }
}
for (let i = 0; i < 40; i += 1) {
  add('bbt', 'plain', day('2026-11-26', i), i % 10 === 0 ? [day('2026-11-26', i)] : []);
}

const used = Object.fromEntries(
  Object.entries(histories).map(([name, h]) => [
    name,
    { periods: h.periods, logs: h.logs ?? [] },
  ]),
);
const usedSettings = Object.fromEntries(
  Object.entries(settings).map(([name, s]) => [name, { ...defaults, ...s }]),
);
writeFileSync(
  target,
  `${JSON.stringify({
    source: 'public/shared/health-cycle',
    histories: used,
    settings: usedSettings,
    cases,
    trends,
  })}\n`,
);
console.log(`${cases.length} cases, ${trends.length} trend cases`);
