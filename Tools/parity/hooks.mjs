// Gives the tests the Swift versions in place of the modules they import.
import { registerHooks } from 'node:module';

const SWIFT = ['avatar', 'danger', 'db-store', 'deals', 'duration', 'focus', 'scale', 'sol', 'time'];

registerHooks({
  resolve(specifier, context, next) {
    const name = specifier.replace(/^\.\//, '');
    if (specifier.startsWith('./') && SWIFT.includes(name) && context.parentURL?.includes('.test.ts')) {
      return { url: `swift:${name}`, shortCircuit: true };
    }
    return next(specifier, context);
  },
  load(url, context, next) {
    if (!url.startsWith('swift:')) return next(url, context);
    const name = url.slice(6);
    const bridge = JSON.stringify(new URL('./bridge.mjs', import.meta.url).href);
    const source = `import { modules } from ${bridge};
      const m = modules[${JSON.stringify(name)}];
      ${EXPORTS[name].map((key) => `export const ${key} = m.${key};`).join('\n')}`;
    return { format: 'module', source, shortCircuit: true };
  },
});

const EXPORTS = {
  avatar: ['beam'],
  danger: ['isDanger', 'needs', 'unmatchable', 'warmUp'],
  'db-store': ['createStore'],
  deals: [
    'addDays', 'afterDeals', 'blockerPlan', 'changeStartsOn', 'chargeFor', 'checkOffer', 'cutFocus',
    'dayOf', 'focusedMinutes', 'focusWindows', 'limitDay', 'limitOn', 'OFFLINE', 'openState',
    'priceFor', 'saleTerms', 'sellableMinutes', 'skipBreak', 'urgentEnd', 'waitLeft', 'windowsOn',
    'wordsFor',
  ],
  duration: ['duration'],
  focus: ['countdown', 'focusState'],
  scale: ['fit'],
  sol: ['askSol', 'fit', 'localHelp', 'minutesIn', 'parseReply', 'sameTerms'],
  time: ['clock', 'parseTime', 'todayHours'],
};
