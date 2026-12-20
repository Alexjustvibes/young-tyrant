// Plays the simulation without a screen: long random lives (looking for crashes), and set fights (looking at balance).
// Run: node tools/fights.mjs [lives] [seconds]
import { createRequire } from 'node:module';
const req = createRequire(import.meta.url);
globalThis.WORLD = req('../js/world.js'); globalThis.SPECIES = req('../js/species.js').SPECIES;
const made = new Map(), make = WORLD.make; WORLD.make = k => { if (!made.has(k)) made.set(k, make(k)); return made.get(k); };
const S = await import('../js/sim.js'), R = await import('../js/rules.js');
const lives = +(process.argv[2] ?? 6), secs = +(process.argv[3] ?? 900);
const msgs = {}; let quiet = false; S.ui.toast = t => { if (!quiet) msgs[t] = (msgs[t] || 0) + 1; };
const bad = new Set(), note = m => bad.add(m);
function check(where) { const G = S.G; if (!isFinite(G.p.x + G.p.y + G.p.hp + G.p.food + G.p.water + G.p.growth)) note(where + ' player NaN'); for (const e of G.ents) if (!isFinite(e.x + e.y + e.dir + (e.hp ?? 0))) note(where + ' ' + e.sp + ' NaN ' + e.state); }
const DT = 1 / 20; const out = [];
for (let n = 0; n < lives; n++) {
  S.newLife(1000 + n * 77); const start = n % 4; for (let i = 0; i < start; i++) S.nextStage(); if (start >= 2) S.G.F.claw = 1;
  const G = S.G, p = G.p; let turn = 0, ends = 0, peace = 0, tense = 0; const seen = {};
  for (let t = 0; t < secs; t += DT) {
    if (G.mode !== 'play') { ends++; break; }
    if ((turn -= DT) <= 0) { turn = 1 + Math.random() * 6; p.yaw = Math.random() * 6.28; S.input.f = Math.random() < .75 ? 1 : 0; S.input.run = Math.random() < .3; }
    if (Math.random() < .02) { const v = S.verbs(); if (v.length) { seen[v[0].label.replace(/\d/g, '#')] = 1; v[Math.random() * v.length | 0].act(); } }
    if (Math.random() < .01) [S.sniff, S.call, S.call2, S.dodge, () => S.attack('bite'), () => S.attack('claw'), () => S.attack('tail')][Math.random() * 7 | 0]();
    if (S.inFight()) { tense += DT; if (Math.random() < .08) S.attack('bite'); } else peace += DT;
    if (Math.random() < .3) { p.food = Math.max(p.food, 20); p.water = Math.max(p.water, 20); p.hp = Math.min(100, p.hp + .25); }
    for (let i = 0; i < G.timeScale; i++) S.tick(DT); check('stage ' + S.stage());
  }
  out.push(`life ${n}: from ${R.STAGE[start].name}, now ${R.STAGE[S.stage()].name}, ${Math.round(G.time - 108)} s, day ${S.day()}, ${ends ? 'died: ' + p.cause : 'alive'}, in danger ${Math.round(tense / (tense + peace) * 100)}% of the time, animals ${G.ents.length}, goals ${JSON.stringify(G.F.goals)}`);
}
console.log(out.join('\n')); console.log('problems:', bad.size ? [...bad] : 'none');
if (process.env.MSG) console.log(Object.entries(msgs).sort((a, b) => b[1] - a[1]).map(([k, v]) => v + '  ' + k).join('\n'));

// ---- set fights: a player who bites whenever it can reach, and dodges a share of what it sees coming
quiet = true;
let base = 0; S.newLife(4242); base = 1; const home = { x: S.G.p.x, y: S.G.p.y };
function duel(growth, sp, count, skill, scale) {
  const G = S.G, p = G.p; Object.assign(p, { hp: 100, food: 70, water: 80, sta: 100, cond: {}, winded: false, push: null, busy: null, eating: null, asleep: false, atkT: 0, dodgeT: -9, x: home.x, y: home.y }); G.mode = 'play'; G.combatT = -99;  const st = growth < 20 ? 0 : growth < 55 ? 1 : growth < 85 ? 2 : 3; G.F.stage = st; G.F.claw = 1; p.growth = p.growTo = growth; G.calmFor = 1e9; G.heatT = 1e9; G.raidT = 1e9; G.nextRain = 1e9; for (const e of G.ents) e.dead = 1; G.ents = [];
  const foes = []; for (let i = 0; i < count; i++) { const e = S.ent(sp, p.x + 40 + i * 12, p.y + i * 10, { g: 9999, leader: !i, scale: scale || 1, ...(sp === 'trex' ? { tag: 'male' } : {}) }); foes.push(e); } S.aggro(foes[0], 'player'); for (const e of foes) S.aggro(e, 'player');
  let t = 0, hits = 0; for (; t < 240; t += DT) {
    if (p.hp <= 0 || G.mode === 'end') return { win: 0, t, hits, hp: 0 }; const live = foes.filter(e => !e.dead && e.state === 'fight'); if (!live.length) return { win: 1, kill: foes.filter(e => e.dead).length, t, hits, hp: p.hp };
    const e = live.sort((a, b) => S.dist(a, p) - S.dist(b, p))[0], d = S.dist(e, p); p.yaw = Math.atan2(e.y - p.y, e.x - p.x); S.input.run = d > 60; S.input.f = d > S.reach(e) * .8 && p.sta > 15 ? 1 : 0; S.input.s = 0;
    const w = live.find(o => o.mv && o.mv.ph === (o.mv.m.k === 'charge' ? 1 : 0) && (o.mv.m.k === 'charge' ? S.dist(o, p) < S.contact(o, p) + 22 : o.mv.t > o.mv.m.wind - .06)); if (w && !w.rolled) { w.rolled = 1; if (Math.random() < skill) { S.input.s = 1; S.input.f = 0; S.dodge(); } } for (const o of live) if (!o.mv) o.rolled = 0;
    if (d < S.reach(e) && p.sta > 12 && G.time >= p.atkT && Math.random() < .5) { const h = e.hp; S.attack(st >= 1 && Math.random() < .4 ? 'claw' : 'bite'); if (e.hp < h || e.dead) hits++; }
    S.tick(DT);
  } return { win: 0, draw: 1, t, hits, hp: p.hp };
}
const rows = [['Baby', 12], ['Juvenile', 35], ['Subadult', 65], ['Adult', 92]], foes = [['didel', 1], ['thesc', 1], ['trood', 1], ['raptor', 1], ['raptor', 3], ['raptor', 5], ['pachy', 1], ['pachy', 3], ['edmonto', 1], ['edmonto', 3], ['ankylo', 1], ['trike', 1], ['trike', 2], ['trex', 1]];
for (const [name, g] of rows) { console.log('\n' + name + ' (growth ' + g + ')          careless (dodges 15%)                good (dodges 75%)');
  for (const [sp, n] of foes) { const cell = skill => { const r = Array.from({ length: 16 }, () => duel(g, sp, n, skill, sp === 'trex' ? Math.max(.6, (.08 + .92 * g / 100)) : 1)), w = r.filter(o => o.win), avg = (L, k) => L.length ? (L.reduce((s, o) => s + o[k], 0) / L.length).toFixed(0) : '-'; return `wins ${String(Math.round(w.length / 16 * 100)).padStart(3)}%  ${avg(r, 't').padStart(3)} s  ${avg(w, 'hits').padStart(3)} hits  ${avg(w, 'hp').padStart(3)} hp left`; }; console.log(`  ${(n + ' ' + sp).padEnd(10)} ${cell(.15)}   |  ${cell(.75)}`); } }
