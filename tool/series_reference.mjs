// Writes test/calendar/series_reference.json: where the web app puts a whole
// series after one of its occurrences was moved (public/utils/recurrence-scope
// .ts), so that the Dart port can be checked against it. Runs in the web app's
// folder, because its test loader resolves the paths of the modules:
//
//   cd <Yuvomi> && node --loader ./test/test-browser-loader.mjs \
//     <app>/tool/series_reference.mjs public <app>/test/calendar/series_reference.json
//
// Only reads the web app's files. The household is in Berlin.
import { writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const [source, target] = process.argv.slice(2);
const load = (file) => import(pathToFileURL(resolve(source, file)).href);
const { shiftSeriesStart, shiftSeriesEnd } = await load('utils/recurrence-scope.ts');
const { setDisplayTimeZone } = await load('shared/timezone.ts');
setDisplayTimeZone('Europe/Berlin');

const series = [
  { start: '2026-12-07T18:00', end: '2026-12-07T19:00', zone: null },
  { start: '2026-07-06T18:00', end: '2026-07-07T02:30', zone: null },
  // Kept as instants: late in the evening the day of the stamp is another.
  { start: '2026-07-05T22:30:00Z', end: '2026-07-05T23:30:00Z', zone: null },
  { start: '2026-12-07T23:15:00Z', end: '2026-12-08T00:45:00Z', zone: 'Europe/Berlin' },
  // Counted in another zone, whose clocks change on other dates.
  { start: '2027-01-04T15:00:00Z', end: '2027-01-04T16:00:00Z', zone: 'America/New_York' },
  { start: '2027-01-04T22:00', end: '2027-01-05T06:00', zone: 'Europe/Berlin' },
  // Begins in the night the clocks go back.
  { start: '2026-10-24T22:00', end: '2026-10-25T06:00', zone: 'Europe/Berlin' },
];
const shown = [
  ['2027-01-11T18:00', '2027-01-11T19:00'],
  ['2027-03-15T15:00', '2027-03-15T16:00'],
  // The nights of the clock changes, an hour shorter and an hour longer.
  ['2027-03-27T22:00', '2027-03-28T07:00'],
  ['2027-10-30T22:00', '2027-10-31T05:00'],
];
const moves = [[0, 0], [60, 60], [-90, -90], [24 * 60, 24 * 60], [0, 45], [0, -30], [7 * 24 * 60 + 30, 7 * 24 * 60]];
const plus = (wall, minutes) => new Date(Date.parse(`${wall}Z`) + minutes * 60000).toISOString().slice(0, 16);

const cases = [];
for (const head of series) {
  for (const [start, end] of shown) {
    for (const [from, to] of moves) {
      const edited = { allDay: false, start: plus(start, from), end: plus(end, to) };
      const master = { start_datetime: head.start, end_datetime: head.end, tzid: head.zone };
      const newStart = shiftSeriesStart(head.start, start, edited.start, false, 'FREQ=WEEKLY', 'FREQ=WEEKLY', head.zone);
      const newEnd = shiftSeriesEnd(newStart, { allDay: false, start, end }, edited, master);
      cases.push({ series: head, shown: [start, end], edited: [edited.start, edited.end], result: [newStart, newEnd] });
    }
  }
}
writeFileSync(target, `${JSON.stringify(cases, null, 1)}\n`);
console.log(`${cases.length} cases`);
