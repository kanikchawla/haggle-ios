// Talks to ParityBridge over two named pipes, one JSON line at a time, waiting for each answer. While
// Swift works it may ask back for the test's own database or its own fetch.
import { execFileSync, spawn } from 'node:child_process';
import { mkdtempSync, openSync, readSync, rmSync, writeSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const dir = mkdtempSync(join(tmpdir(), 'haggle-parity-'));
const [to, from] = ['to', 'from'].map((name) => join(dir, name));
execFileSync('mkfifo', [to, from]);
const child = spawn(process.env.HAGGLE_BRIDGE, [to, from], { stdio: ['ignore', 'ignore', 'inherit'] });
child.unref();
const [out, input] = [openSync(to, 'w'), openSync(from, 'r')];
process.on('exit', () => {
  child.kill();
  rmSync(dir, { recursive: true, force: true });
});

let buffer = Buffer.alloc(0);
const chunk = Buffer.alloc(65536);
function read() {
  for (;;) {
    const end = buffer.indexOf(10);
    if (end >= 0) {
      const line = buffer.subarray(0, end).toString();
      buffer = buffer.subarray(end + 1);
      return JSON.parse(line);
    }
    const n = readSync(input, chunk);
    if (!n) throw new Error('The Swift side stopped');
    buffer = Buffer.concat([buffer, chunk.subarray(0, n)]);
  }
}
function write(message) {
  const bytes = Buffer.from(JSON.stringify(message) + '\n');
  for (let at = 0; at < bytes.length; ) at += writeSync(out, bytes, at);
}

const dbs = [];
const attempt = (work) => {
  try {
    write({ value: work() ?? null });
  } catch (error) {
    write({ error: String(error.message ?? error) });
  }
};
/** Answers Swift's questions until its result comes. */
function settle() {
  for (;;) {
    const m = read();
    if (m.ask === undefined) {
      if (m.error !== undefined) throw new Error(m.error);
      return m.value;
    }
    const db = dbs[m.db];
    if (m.ask === 'exec') attempt(() => db.execSync(m.sql));
    else if (m.ask === 'run') attempt(() => db.runSync(m.sql, m.params).lastInsertRowId);
    else if (m.ask === 'rows') attempt(() => db.getAllSync(m.sql, m.params));
    else if (m.ask === 'transaction') attempt(() => db.withTransactionSync(() => (write({ value: null }), settle())));
    else throw new Error(`Unknown question ${m.ask}`);
  }
}
function call(fn, ...args) {
  write({ fn, args, tz: process.env.TZ ?? null });
  return settle();
}
const fns = (names) => Object.fromEntries(names.map((name) => [name, (...args) => call(name, ...args)]));

const OFFLINE = { minutes: 5, price: 5 };
const wrap = (offer) => (offer === OFFLINE ? 'fixed' : (offer ?? null));

const deals = {
  ...fns([
    'addDays', 'afterDeals', 'blockerPlan', 'changeStartsOn', 'chargeFor', 'cutFocus', 'dayOf',
    'focusedMinutes', 'focusWindows', 'limitDay', 'limitOn', 'openState', 'priceFor', 'saleTerms',
    'sellableMinutes', 'skipBreak', 'urgentEnd', 'waitLeft', 'windowsOn', 'wordsFor', 'checkOffer',
  ]),
  OFFLINE,
};
// An Int is never NaN
const { checkOffer } = deals;
deals.checkOffer = (raw, asked, ...rest) => (Number.isInteger(asked) ? checkOffer(raw, asked, ...rest) : null);

const STORE = [
  'settings', 'saveSettings', 'setGoal', 'addApp', 'setLimit', 'removeApp', 'setWarn', 'apps', 'hours',
  'saveHours', 'quote', 'acceptDeal', 'quoteSale', 'acceptSale', 'undoSale', 'finishEarly', 'recordLeft',
  'recordNotNow', 'openUrgent', 'history', 'kept', 'saveUsage', 'week', 'notes', 'addNote', 'removeNote',
  'forgetNotes', 'focus', 'startFocus', 'skipBreak', 'endFocus', 'saveFocusNote', 'blockerPlan',
  'exportData', 'deleteAll',
];
function createStore(db) {
  const id = dbs.push(db) - 1;
  call('store.new', id);
  return Object.fromEntries(
    STORE.map((name) => [
      name,
      (...args) => {
        if (name === 'quote' || name === 'acceptDeal') args[1] = wrap(args[1]);
        if ((name === 'saveHours' || name === 'saveUsage') && args.length < (name === 'saveHours' ? 2 : 3)) {
          args.push(Date.now());
        }
        let out;
        try {
          out = call(`store.${name}`, id, ...args);
        } catch (error) {
          // Swift has one kind of error, and its types refuse halves before the store sees them
          throw name === 'saveHours' ? new RangeError(error.message) : error;
        }
        return out === null && VOID.has(name) ? undefined : out;
      },
    ])
  );
}
const VOID = new Set(['saveSettings', 'setGoal', 'addApp', 'setLimit', 'removeApp', 'setWarn', 'saveHours', 'deleteAll']);

async function askSol(request, id) {
  const real = typeof __DEV__ === 'undefined' || __DEV__;
  write({ fn: 'askSol', args: [request, id, process.env.EXPO_PUBLIC_SOL_URL ?? null, real], tz: process.env.TZ ?? null });
  for (;;) {
    const m = read();
    if (m.ask === 'fetch') {
      const response = await fetch(m.url, { method: 'POST', body: m.body });
      write({ value: { status: response.status, body: await response.text() } });
    } else if (m.error !== undefined) throw new Error(m.error);
    else return m.value;
  }
}

export const modules = {
  deals,
  'db-store': { createStore },
  avatar: fns(['beam']),
  danger: fns(['isDanger', 'needs', 'unmatchable', 'warmUp']),
  duration: fns(['duration']),
  focus: fns(['countdown', 'focusState']),
  scale: { fit: (...args) => call('fitScale', ...args) },
  sol: { ...fns(['fit', 'localHelp', 'minutesIn', 'parseReply', 'sameTerms']), askSol },
  time: { ...fns(['parseTime', 'todayHours']), clock: (n) => call('clockText', n) },
};
