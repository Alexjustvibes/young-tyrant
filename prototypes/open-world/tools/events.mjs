// Fuzzes every event, choice and timeout against random bodies and worlds. Run: node tools/events.mjs
import { createRequire } from 'node:module';
const req = createRequire(import.meta.url);
const { SPECIES } = req('../js/species.js');
globalThis.SPECIES = SPECIES;
const { EVENTS, ENDINGS } = req('../js/events.js');

let R = 1; const rnd = () => (R = (R * 16807) % 2147483647) / 2147483647;
const ent = (sp, o = {}) => ({ sp, x: 100, y: 100, scale: .9 + rnd() * .3, label: 'Edmontosaurus carcass', meat: 80, max: 120, ...o });
let errors = 0, runs = 0; const fired = new Map(), choiceRuns = new Map(), endings = new Set();

for (let n = 0; n < 4000; n++) {
  const p = { hp: 20 + rnd() * 80, food: rnd() * 100, water: rnd() * 100, sta: rnd() * 100, growth: rnd() < .15 ? 100 : rnd() * 100, wounds: rnd() < .4 ? ['limp', 'flank', 'infection'].slice(rnd() * 2 | 0, 3) : [], bold: rnd() * 6 | 0, wary: rnd() * 6 | 0, hidden: rnd() < .4, x: 0, y: 0 };
  const stage = p.growth < 20 ? 0 : p.growth < 55 ? 1 : p.growth < 100 ? 2 : 3;
  const F = { motherFate: rnd() < .5 ? 'leave' : 'stranger', sibAlive: 1, rival: (rnd() * 3 | 0) - 1, bond: rnd() * 4 | 0, motherGone: rnd() < .5 ? 1 : 0, stormDay: 2, drought: rnd() < .3 ? 1 : 0, strangerDead: rnd() < .2 ? 1 : 0 };
  const tagged = { mother: ent('trex', { tag: 'mother' }), sibling: ent('trex', { tag: 'sibling' }), rival: ent('trex', { tag: 'rival' }), stranger: ent('trex', { tag: 'stranger' }), raptor: ent('raptor') };
  const tods = ['dawn', 'day', 'dusk', 'night'], tod = tods[rnd() * 4 | 0];
  const c = { p, F, stage, day: 1 + (rnd() * 8 | 0), tod, night: tod === 'night', biome: 'fern', biomeName: 'Fern meadow', cover: rnd(), wet: rnd() < .5, limp: p.wounds.includes('limp'), size: 130 * (.28 + .72 * p.growth / 100),
    near: k => rnd() < .7 ? tagged[k] || ent(k) : null, len: o => SPECIES[o.sp].sz * o.scale, sib: rnd() < .5 ? tagged.sibling : null, sibFar: rnd() < .2, mom: rnd() < .5 ? tagged.mother : null, rand: rnd };
  const a = { rand: rnd, roll: q => rnd() < q, hurt: (v, cause, w) => { if (typeof cause !== 'string') throw Error('hurt without cause'); p.hp -= v; }, heal() {}, eat() {}, drink() {}, tire() {}, wound() {}, cure() {}, log: t => { if (typeof t !== 'string' || /undefined|NaN/.test(t)) throw Error('bad log: ' + t); },
    kill() {}, carcass() {}, scare() {}, calm() {}, leave() {}, remove() {}, trait: k => { if (k !== 'bold' && k !== 'wary') throw Error('bad trait ' + k); }, reveal() {}, spawn: () => ent('raptor'), end: k => { if (!ENDINGS[k]) throw Error('no ending ' + k); endings.add(k); }, storm() {}, advance() {} };
  for (const ev of EVENTS) {
    const e = ev.sp ? ent(ev.sp[0]) : ev.tag ? tagged[ev.tag] : null;
    const cc = { ...c, e };
    let ok = false;
    try { ok = !ev.when || ev.when(cc); } catch (err) { errors++; console.error(ev.id, 'when', err.message); continue; }
    if (!ok) continue;
    fired.set(ev.id, (fired.get(ev.id) || 0) + 1);
    try { for (const t of ev.text(cc)) if (typeof t !== 'string' || /undefined|NaN/.test(t)) throw Error('bad text: ' + t); } catch (err) { errors++; console.error(ev.id, 'text', err.message); }
    const opts = ev.choices.map((ch, i) => [ch.t, ch]);
    if (ev.timeout) opts.push(['timeout', { run: ev.timeout }]);
    for (const [label, ch] of opts) {
      if (ch.need && ch.need(cc)) continue;
      try {
        if (ev.setup) ev.setup(cc, a);
        const out = ch.run({ ...cc, p: { ...p, wounds: [...p.wounds] }, F: { ...F } }, a); runs++;
        if (!out || !Array.isArray(out.text)) throw Error('no text array');
        for (const t of out.text) if (typeof t !== 'string' || /undefined|NaN/.test(t)) throw Error('bad outcome text: ' + t);
        choiceRuns.set(ev.id + ' > ' + label, 1);
      } catch (err) { errors++; if (errors < 20) console.error(ev.id, '>', label, err.message); }
    }
  }
}
const never = EVENTS.filter(ev => !fired.has(ev.id)).map(ev => ev.id);
const totalChoices = EVENTS.reduce((s, ev) => s + ev.choices.length + (ev.timeout ? 1 : 0), 0);
console.log({ events: EVENTS.length, choiceRuns: runs, distinctChoicesReached: choiceRuns.size + ' of ' + totalChoices, eventsNeverEligible: never, endingsReached: [...endings], errors });
process.exit(errors ? 1 : 0);
