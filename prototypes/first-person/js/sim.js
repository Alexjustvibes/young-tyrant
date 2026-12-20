// The living world: your body, every animal, the fights, the family and the goals. No screen code in here.
// What the player should see or hear goes out through `ui`, which main.js fills in. Units: 1 = 0.25 m.
import { play } from './audio.js';
import { STAGE, GOALS, COND, ATK, BODY, MOVES, WARY, shareOf, rexHp, rexBite, bodyHp, armour } from './rules.js';

const { T, W, H, B, BIOME } = WORLD;
export const DAY = 360;            // seconds in a day
const HUNGER = .2, THIRST = .22;   // per second
const ROAM = 520, ROAM_NIGHT = 110; // how far from the nest your mother lets a baby go
const POP = { edmonto: 11, trike: 9, ankylo: 7, pachy: 8, thesc: 46, didel: 26, raptor: 6, croc: 22, mesodma: 28, gar: 18, trood: 6 };

export let G = null;
export const input = { f: 0, s: 0, run: false };
const nop = () => {};
export const ui = { toast: nop, fx: nop, burst: nop, ripple: nop, hitDir: nop, tell: nop, chapter: nop, end: nop, reveal: nop, drop: nop, scent: nop, vomit: nop, built: nop, newLife: nop, keyName: a => a };
export const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
export const lerp = (a, b, k) => a + (b - a) * k;
const wrap = a => Math.atan2(Math.sin(a), Math.cos(a));
const toast = t => ui.toast(t);
export function log(t, quiet) { if (!G.chron.some(c => c.t === t)) G.chron.push({ day: day(), t }); if (!quiet) toast(t); } // the same thing twice in a day is told once

/* =============== helpers =============== */
export const tIdx = (x, y) => clamp(Math.floor(y / T), 0, H - 1) * W + clamp(Math.floor(x / T), 0, W - 1);
export const biomeAt = (x, y) => BIOME[G.w.t[tIdx(x, y)]];
export function nearWater(x, y, r) {
  const tx = Math.floor(x / T), ty = Math.floor(y / T);
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) { const X = tx + dx, Y = ty + dy; if (X >= 0 && Y >= 0 && X < W && Y < H && BIOME[G.w.t[Y * W + X]].drink) return true; }
  return false;
}
export const inWater = (x, y) => { const k = biomeAt(x, y).k; return k === 'shallow' || k === 'swamp'; };
export const scaleOf = g => .08 + .92 * g / 100;
export const pScale = () => scaleOf(G.p.growth);
export const pSize = () => SPECIES.trex.sz * pScale();
export const stage = () => G.F.stage;
export const day = () => Math.floor(G.time / DAY) + 1;
const frac = () => (G.time % DAY) / DAY;
export const tod = () => { const f = frac(); return f < .22 ? 'night' : f < .3 ? 'dawn' : f < .7 ? 'day' : f < .78 ? 'dusk' : 'night'; };
export const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const angTo = (a, b) => Math.atan2(b.y - a.y, b.x - a.x);
export const nestPos = () => ({ x: G.w.L.nest[0] * T + 8, y: G.w.L.nest[1] * T + 8 });
export const raining = () => G.time < G.rainEnd;
export const has = k => k === 'exhausted' ? G.p.winded : k === 'starving' ? G.p.food <= 8 : k === 'dehydrated' ? G.p.water <= 8 : !!G.p.cond[k];
export const conditions = () => Object.keys(COND).filter(has);
export const sizeOf = o => o === G.p ? pSize() : SPECIES[o.sp].sz * o.scale;
const R = (a, b) => a + G.rng() * (b - a);
const chance = k => G.rng() < k;
export function relAngle(e) { return wrap(angTo(G.p, e) - G.p.yaw); }
export const panFor = e => { const ra = relAngle(e); return [Math.sin(ra), Math.cos(ra) < -.25]; };
const say = (kind, e, vol = 1) => { const d = dist(e, G.p), v = vol * Math.pow(clamp(1 - d / 620, 0, 1), 1.3); if (v > .02) { const [pan, b] = panFor(e); play(kind, pan, v, b); } };
function inView(e, d, half = .62) { return d < 320 * (G.night ? .6 : 1) && Math.abs(relAngle(e)) < half; }
export function findSpot(cx, cy, test, maxR = 70, minR = 1) {
  const X0 = Math.floor(cx / T), Y0 = Math.floor(cy / T);
  for (let r = minR; r <= maxR; r++) for (let k = 0, n = Math.ceil(r * 6.3), o = G.rng() * n | 0; k < n; k++) {
    const a = (k + o) / n * 6.283, X = Math.round(X0 + Math.cos(a) * r), Y = Math.round(Y0 + Math.sin(a) * r);
    if (X < 2 || Y < 2 || X >= W - 2 || Y >= H - 2) continue;
    if (test(X, Y)) return [X * T + 8, Y * T + 8];
  }
  return null;
}
export const landT = (X, Y) => { const i = Y * W + X, b = BIOME[G.w.t[i]]; return b.pass && !b.drink && G.reach[i]; };
const waterT = (X, Y) => { const k = BIOME[G.w.t[Y * W + X]].k; return k === 'shallow'; };
const besideWaterT = (X, Y) => { for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (BIOME[G.w.t[(Y + dy) * W + X + dx]].drink) return true; return false; };
const pick = list => list[G.rng() * list.length | 0];
const weighted = list => { const tot = list.reduce((s, o) => s + o[1], 0); let r = G.rng() * tot; for (const o of list) { r -= o[1]; if (r <= 0) return o[0]; } return list.length ? list[0][0] : null; };

/* =============== entities =============== */
export function ent(sp, x, y, o = {}) {
  const e = Object.assign({ id: G.nextId++, sp, x, y, dir: G.rng() * 6.28, scale: 1, state: 'wander', tx: x, ty: y, wait: 0, calm: 0, fleeT: 0, fuse: 0, mood: 0, nerve: R(.75, 1.3), hungerT: G.time + R(60, 260), moving: false, running: false }, o);
  if (BODY[sp]) { e.maxHp = bodyHp(sp, e.scale); e.hp = e.maxHp; }
  G.ents.push(e); return e;
}
function randomTile(test, avoid, minD, tries = 800) {
  for (let k = 0; k < tries; k++) { const x = (4 + G.rng() * (W - 8)) * T, y = (4 + G.rng() * (H - 8)) * T; if (test(biomeAt(x, y).k, x, y) && (!avoid || Math.hypot(x - avoid.x, y - avoid.y) > minD)) return [x, y]; }
  return null;
}
export function spawnGroup(sp, avoid, minD, at, n0) {
  const S = SPECIES[sp], pos = at || randomTile((k, x, y) => S.biomes.includes(k) && (sp !== 'croc' || G.w.depth[tIdx(x, y)] > .45), avoid, minD);
  if (!pos) return [];
  const n = n0 || S.group[0] + Math.floor(G.rng() * (S.group[1] - S.group[0] + 1)), g = G.nextId, out = [];
  for (let i = 0; i < n; i++) {
    const a = G.rng() * 6.28, r = i ? 8 + G.rng() * (S.sz < 6 ? 8 : 20) : 0, young = (sp === 'edmonto' || sp === 'trike') && i > 1 && chance(.45), scale = young ? R(.35, .5) : R(.85, 1.1);
    const x = pos[0] + Math.cos(a) * r, y = pos[1] + Math.sin(a) * r, e = ent(sp, x, y, { g, leader: i === 0, scale, calf: young });
    if (!canWalk(e, x, y)) { e.x = pos[0]; e.y = pos[1]; }
    out.push(e);
  }
  oldTracks(out, pos); return out;
}
export const swims = e => e.sp === 'croc' || e.sp === 'gar' || e.sp === 'bowfin';
export function canWalk(e, x, y) { const b = biomeAt(x, y); return swims(e) ? b.k === 'shallow' || b.k === 'deep' || b.k === 'swamp' : !!b.pass; }
export const groupOf = e => e.g ? G.ents.filter(o => o.g === e.g && !o.dead) : [e];
export const findTag = t => G.ents.find(e => e.tag === t && !e.dead);
export const allTag = t => G.ents.filter(e => e.tag === t && !e.dead);
const FAMILY = ['mother', 'sibling', 'mate', 'chick'];
export const kin = e => FAMILY.includes(e.tag);
const bigRex = e => e.sp === 'trex' && !kin(e);

const MALE = ['#463a30', '#55402e', '#3e3a34', '#6a4c38'], FEM = ['#6b5640', '#5e5038', '#70604a'];
function spawnMale(at, o = {}) { const p = at || randomTile(k => k === 'fern' || k === 'forest' || k === 'flats', G.p, 420); return p && ent('trex', p[0], p[1], { tag: 'male', scale: R(.82, 1.02), col: pick(MALE), ...o }); }
function spawnFemale(at, o = {}) { const p = at || randomTile((k, x, y) => (k === 'fern' || k === 'forest' || k === 'flats') && G.reach[tIdx(x, y)], G.p, 420); const e = p && ent('trex', p[0], p[1], { tag: 'female', scale: R(.86, .98), col: pick(FEM), interest: 0, rival: 0, ...o }); if (e) oldTracks([e], [e.x, e.y]); return e; }
export function populate() {
  const p = G.p, F = G.F, n = nestPos();
  for (const [sp, k] of Object.entries(POP)) for (let i = 0; i < k; i++) spawnGroup(sp, p, sp === 'raptor' || sp === 'trike' ? 300 : sp === 'croc' ? 260 : sp === 'mesodma' || sp === 'gar' ? 60 : 140);
  const den = G.w.L.den; spawnGroup('raptor', null, 0, [den[0] * T, den[1] * T]).forEach(e => e.home = [den[0] * T, den[1] * T]);
  const r = G.w.L.range; spawnMale([r[0] * T, r[1] * T], { scale: 1.1, milky: 1, home: [r[0] * T, r[1] * T] });
  spawnMale(); spawnMale(); spawnFemale(); spawnFemale(); spawnFemale();
  if (F.stage === 0 && !F.motherDead) { const m = ent('trex', n.x + 24, n.y - 12, { tag: 'mother', col: '#4e4032', job: 'idle', fedT: G.time + 25, food: R(62, 100) }); m.dir = angTo(m, p); }
  if (F.stage < 2) for (let i = 0; i < F.sibs; i++) addSib(i);
  if (F.home) { if (F.hasMate) ent('trex', F.home.x + 30, F.home.y, { tag: 'mate', scale: .94, col: FEM[0], food: 70 }); for (let i = 0; i < (F.chicks || 0); i++) addChick(); }
}
function addSib(i) { const n = nestPos(); return ent('trex', n.x - 6 + i * 5, n.y + 5, { tag: 'sibling', scale: pScale() * [.95, .85, 1.04][i % 3], col: ['#7a6448', '#86704e', '#6e5c46'][i % 3], slot: i, food: R(40, 80), job: 'idle' }); }
function addChick() { const h = G.F.home, a = G.rng() * 6.28; return ent('trex', h.x + Math.cos(a) * 8, h.y + Math.sin(a) * 8, { tag: 'chick', scale: R(.1, .12), col: pick(['#86704e', '#7a6448', '#947c58']), food: R(25, 45), job: 'idle' }); }

/* =============== new life =============== */
export function newLife(seed) {
  seed >>>= 0; const w = WORLD.make(seed);
  G = { seed, w, ents: [], nextId: 1, F: {}, time: DAY * .3, chron: [], mode: 'play', seen: {}, lastDay: 1, ending: null, stateT: 0, wind: WORLD.mulberry(seed ^ 0x51ed)() * 6.28, rainEnd: 0,
    trail: [], trailT: 0, chapQ: [], timeScale: 1, carry: null, shake: 0, roll: 0, punch: 0, flash: 0, sniffT: -99, noiseT: -99, lastMealT: -99, scents: [], scentT: {}, quiet: 0, heat: 0, heatT: 0, combatT: -99, foe: null, later: [], play: null, raid: null, spots: [], marks: [], hp0: 0, fishT: 0 };
  G.rng = WORLD.mulberry(seed ^ 0x9e3779b9); G.calmFor = 32; G.nextRain = R(90, 260);
  const n = nestPos(); G.reach = WORLD.reachable(w, w.L.nest);
  G.p = { x: n.x + 2, y: n.y + 1, yaw: G.rng() * 6.28, pitch: -.12, hp: 100, food: 72, water: 84, sta: 100, growth: 2, growTo: 2, cond: {}, winded: false, crouch: false, hidden: false, resting: false, sprint: false, asleep: false, cause: null, eating: null, drinking: false, moving: false, bob: 0, atkT: 0, lunge: 0, sniffing: 0, dodgeT: -9, busy: null, meat: 0 };
  G.F = { stage: 0, chapter: 0, sibs: 1 + (G.rng() * 3 | 0), eggs: chance(.5) ? 1 : 0, bond: 0, goals: {}, claw: 0 };
  G.waterSpot = findSpot(n.x, n.y, (X, Y) => landT(X, Y) && besideWaterT(X, Y), 40);
  populate(); placeSpots();
  log(G.F.sibs === 1 ? 'Hatched at the nest, with one sibling.' : `Hatched at the nest, one of ${G.F.sibs + 1}.`, true);
  chapter(); G.seen.nest = 1; ui.newLife(); ui.reveal(G.p.x, G.p.y, 9);
}
function chapter() { const F = G.F; F.chapter++; G.chron.push({ day: day(), ch: F.chapter }); G.chapQ.push(F.chapter); }

// things worth a closer look, scattered round the nest for a baby to find
const SPOTS = [['bones', 'Old bones, bigger than you are. Something was eaten here.'], ['ammonite', 'A stone coil, smooth and cold. It smells of nothing.'], ['skull', 'A skull with three horns. It does not move.'], ['beetle', 'Beetles under rotting wood. They crunch.'], ['shoot', 'New green shoots, pushing up through ash.'], ['feather', 'A long feather. It smells of the things that hunt at night.']];
// open ground, with light on it and room to stand
const clearing = (X, Y) => { let ok = landT(X, Y); if (ok) trunks((X + .5) * T, (Y + .5) * T, (x, y, r) => { if (Math.hypot((X + .5) * T - x, (Y + .5) * T - y) < r + 13) ok = false; }); return ok; };
function placeSpots() {
  const n = nestPos(), a0 = G.rng() * 6.28; G.spots = [];
  SPOTS.forEach(([kind, text], i) => { const a = a0 + i / SPOTS.length * 6.28, d = 130 + (i % 3) * 95 + G.rng() * 40, s = findSpot(n.x + Math.cos(a) * d, n.y + Math.sin(a) * d, (X, Y) => clearing(X, Y) && Math.hypot(X * T - n.x, Y * T - n.y) > 90 && Math.hypot(X * T - n.x, Y * T - n.y) < 460, 12); if (s) G.spots.push({ x: s[0], y: s[1], kind, text, done: 0 }); });
}

/* =============== goals: the only way to grow =============== */
export const goalsNow = () => GOALS[stage()].map(g => ({ id: g.id, label: g.label(G.F), n: Math.min(g.need, G.F.goals[g.id] || 0), need: g.need, done: (G.F.goals[g.id] || 0) >= g.need }));
export function goalAdd(id, n = 1) {
  const F = G.F, g = GOALS[stage()].find(q => q.id === id); if (!g) return;
  const was = F.goals[id] || 0; if (was >= g.need) return;
  F.goals[id] = was + n; const label = g.label(F);
  if (F.goals[id] < g.need) { toast(`${label}: ${F.goals[id]} of ${g.need}`); return; }
  G.p.growTo = Math.min(STAGE[stage()].to, G.p.growTo + shareOf(stage())); play('grow', 0, 1); G.p.hp = Math.min(100, G.p.hp + 25);
  toast(`${label}: done. You have grown.`);
}
function goalCheck() {
  if (!goalsNow().every(g => g.done)) return;
  if (G.time - G.combatT < 8 || G.play || G.carry || G.p.growth < STAGE[stage()].to - .3) return;
  if (stage() < 3) return nextStage();
  if (!G.F.full) { G.F.full = 1; log('Raised a family on land of your own.', true); G.mode = 'end'; ui.end('full'); }
}
export function nextStage() {
  const F = G.F, p = G.p; F.stage++; p.growth = p.growTo = Math.max(p.growTo, STAGE[F.stage].from); p.winded = false; chapter();
  log(`Became ${['a baby', 'a juvenile', 'a subadult', 'an adult'][F.stage]} on day ${day()}.`, true);
  const m = findTag('mother'), sibs = allTag('sibling');
  if (F.stage === 1) {
    F.eggs = 0; G.sibRoamT = G.time + 170;
    if (m) { m.state = 'leave'; m.slow = 1; m.job = 'idle'; m.target = null; m.headT = G.time + 4; say('mother', m, 1); G.later.push([6, () => toast('Your mother is walking away. She does not look back.')]); log('Your mother left on day ' + day() + '.', true); }
    G.later.push([22, () => toast(`To hunt, crouch (${ui.keyName('crouch')}) and come from behind. Strike before it sees you.`)]);
    G.later.push([12, () => toast(F.sibs ? 'Only a sibling nearby can answer a call for help now.' : 'Nobody is left to call.')]);
  }
  if (F.stage === 2) {
    for (const s of sibs) { s.state = 'leave'; s.job = 'idle'; s.slow = 1; s.target = null; } F.sibs = 0;
    if (sibs.length) log('Your siblings went their own ways.', true);
    while (allTag('female').length < 3) if (!spawnFemale()) break;
    G.later.push([5, () => toast(`You have learned a tail swipe (${ui.keyName('tail')}), a threat (${ui.keyName('call')}) and a mating call (${ui.keyName('food')}).`)], [12, () => toast(`Sniff (${ui.keyName('sniff')}) to find females. Their scent is pink.`)]);
  }
  if (F.stage === 3) { F.home ||= { x: p.x, y: p.y }; F.hasMate = findTag('mate') ? 1 : 0; F.clutch = 0; F.chicks = 3; for (let i = 0; i < 3; i++) addChick(); placeMarks(); log('Your eggs hatched. Three young.', true); G.later.push([5, () => toast('Your eggs have hatched. Three young, and all of them are hungry.')]); G.raidT = G.time + 70; }
  ui.built();
}
function placeMarks() { const h = G.F.home || G.p; G.marks = []; for (let i = 0; i < 4; i++) { const a = i / 4 * 6.28 + .4, s = findSpot(h.x + Math.cos(a) * 300, h.y + Math.sin(a) * 300, clearing, 24); if (s) G.marks.push({ x: s[0], y: s[1], done: 0 }); } while (G.marks.length < 4) G.marks.push({ x: h.x + 60, y: h.y + 60, done: 0 }); }

/* =============== your body =============== */
export function addCond(k) {
  const C = COND[k], p = G.p; if (!C || !C.secs) return;
  const fresh = !p.cond[k]; p.cond[k] = C.secs; if (fresh) toast(C.name + '. ' + C.tip);
  if (fresh && k === 'broken') { play('snap', 0, 1); log('Broke a bone on day ' + day() + '.', true); }
}
function endCond(k) { const p = G.p; delete p.cond[k]; toast({ bleeding: 'The bleeding has stopped.', broken: 'The bone has healed.', infection: 'The infection has passed.', poison: 'Your stomach has settled.' }[k]); if (k === 'bleeding' && chance(inWater(p.x, p.y) || biomeAt(p.x, p.y).k === 'mud' ? .45 : .14)) addCond('infection'); }
export function hurt(n, cause, from) {
  const p = G.p; p.hp -= n; p.cause = cause; G.lastHurt = G.time;
  if (p.asleep) wake();
  if (n > 1.5) { p.busy = null; p.eating = null; p.drinking = false; G.flash = Math.min(1, .4 + n / 35); G.shake = Math.max(G.shake, Math.min(1, n / 25)); play('hurt', 0, Math.min(1, n / 15)); if (from) ui.hitDir(from); }
}
function wake() { const p = G.p; if (!p.asleep) return; p.asleep = false; G.timeScale = 1; }
// trunks are solid for you. Same numbers as the trees in view.js, so what you see is what you bump into
function trunks(x, y, fn) {
  const X = Math.floor(x / T), Y = Math.floor(y / T), n = G.w.L.nest; for (let ty = Y - 1; ty <= Y + 1; ty++) for (let tx = X - 1; tx <= X + 1; tx++) { if (tx < 0 || ty < 0 || tx >= W || ty >= H || Math.abs(tx - n[0]) <= 1 && Math.abs(ty - n[1]) <= 1) continue;
    const b = G.w.t[ty * W + tx], h = WORLD.hash(tx * 3, ty, G.seed), size = b === B.FOREST && h < .55 ? 14 + h * 26 : b === B.FERN && h < .04 ? 16 : b === B.SWAMP && h < .15 ? 8 + h * 30 : b === B.BURNED && h < .3 ? 6 + h * 20 : 0; if (size) fn((tx + WORLD.hash(tx, ty * 3, 11)) * T, (ty + WORLD.hash(tx * 7, ty, 13)) * T, size * .25 + 1); }
}
function bump() { const p = G.p; trunks(p.x, p.y, (x, y, r) => { const d = Math.hypot(p.x - x, p.y - y) || .01; if (d < r) { const X = x + (p.x - x) / d * r, Y = y + (p.y - y) / d * r; if (biomeAt(X, Y).pass) { p.x = X; p.y = Y; } } }); }
export const speedMul = () => STAGE[stage()].run;
function updatePlayer(dt) {
  const p = G.p, F = G.F, st = stage(), bio = biomeAt(p.x, p.y);
  if (p.growth < p.growTo) p.growth = Math.min(p.growTo, p.growth + dt * 1.6);
  if (G.carry) { const m = G.carry.by; if (m.dead) { G.carry = null; G.timeScale = 1; } else { const off = SPECIES.trex.sz * m.scale * .42; p.x = m.x + Math.cos(m.dir) * off; p.y = m.y + Math.sin(m.dir) * off; p.crouch = false; p.eating = null; p.drinking = false; } }
  let { f, s } = input; if (G.carry || p.busy || p.sniffing > G.time) f = s = 0;
  const len = Math.hypot(f, s); p.moving = len > .1;
  if (p.asleep && (p.moving || !nightish())) { wake(); if (!nightish()) toast('Morning.'); }
  const sprinting = p.moving && input.run && !p.winded && !p.crouch && !has('broken') && !p.meat; p.sprint = sprinting;
  const fx = Math.cos(p.yaw), fy = Math.sin(p.yaw);
  const step = (vx, vy) => { if (biomeAt(p.x + vx, p.y).pass) p.x += vx; if (biomeAt(p.x, p.y + vy).pass) p.y += vy; };
  if (p.moving) {
    p.eating = null; p.drinking = false;
    const base = (1.4 + p.growth * .012) * 4, weak = p.hp < 40 ? .65 + .35 * p.hp / 40 : 1;
    const sp = base * Math.max(.4, bio.speed) * (p.crouch ? .6 : 1) * (sprinting ? speedMul() : 1) * (has('broken') ? .5 : 1) * (p.winded ? .8 : 1) * (p.meat ? .8 : 1) * (st === 3 ? .9 : 1) * weak * Math.min(1, len);
    p.spd = sp / Math.max(.2, len);
    step((fx * f - fy * s) / len * sp * dt, (fy * f + fx * s) / len * sp * dt);
    p.bob += dt * (sprinting ? 11 : 6.5); p.vx = fx * f - fy * s; p.vy = fy * f + fx * s;
    p.stepT = (p.stepT || 0) - dt * (sprinting ? 1.8 : 1); if (p.stepT <= 0) { p.stepT = .42; play(st === 3 ? 'stepMid' : 'stepMe', 0, .5 + st * .25); if (bio.cover >= .5 && !p.crouch) play('rustle', 0, .15); if (bio.k === 'shallow') ui.ripple(p.x, p.y, .6 + pScale() * 2); }
    const ti = tIdx(p.x, p.y); if (ti !== G.lastTile) { G.lastTile = ti; ui.reveal(p.x, p.y, G.night ? 4 : 7); }
  } else p.vx = p.vy = 0;
  if (p.lunge > 0) { const k = Math.min(p.lunge, dt), v = pSize() * 2.2 * k; p.lunge -= dt; step(fx * v, fy * v); }
  if (p.push) { const k = Math.min(p.push.t, dt); p.push.t -= dt; step(p.push.x * k, p.push.y * k); if (p.push.t <= 0) p.push = null; }
  if (!G.carry) bump();
  // breath. Run or fight it down to nothing and you are exhausted until it is half back
  p.sta = clamp(p.sta + (sprinting ? -13 : (p.moving ? 8 : 13) * (p.food < 15 ? .5 : 1) * (has('infection') || has('poison') ? .6 : 1)) * dt, 0, 100);
  if (p.sta <= .5 && !p.winded) { p.winded = true; play('pant', 0, 1); } else if (p.winded && p.sta > 50) p.winded = false;
  const slow = p.asleep ? .35 : 1, S = STAGE[st];
  p.food = clamp(p.food - (HUNGER * S.hunger * (sprinting ? 1.6 : 1) * slow + (has('poison') ? .45 : 0)) * dt, 0, 100);
  p.water = clamp(p.water - THIRST * (st === 3 ? .7 : 1) * (sprinting ? 1.4 : 1) * slow * (raining() ? .4 : 1) * dt, 0, 100);
  if (has('starving')) hurt((p.food <= 0 ? .7 : .25) * dt, 'starved');
  if (has('dehydrated')) hurt((p.water <= 0 ? 1 : .35) * dt, 'died of thirst');
  p.resting = (p.crouch || p.asleep) && !p.moving && !p.eating && !p.drinking && !G.carry;
  for (const k of Object.keys(p.cond)) { p.cond[k] -= dt * (p.resting ? COND[k].rest : 1) * (p.food > 15 && p.water > 15 ? 1 : k === 'infection' ? 0 : .4); if (p.cond[k] <= 0) endCond(k); }
  if (has('bleeding')) { hurt(.32 * dt, 'bled to death'); p.dripT = (p.dripT || 0) - dt; if (p.dripT <= 0) { p.dripT = 1; ui.burst(p.x, p.y, .1, { n: 3, color: '#7a1c14', spread: .4, up: .2, size: .04 }); } }
  if (has('infection')) hurt(.11 * dt, 'died of an infected wound');
  if (has('poison')) { hurt(.09 * dt, 'died of bad meat'); p.sickT = (p.sickT ?? 5) - dt; if (p.sickT <= 0) { p.sickT = R(11, 18); p.food = Math.max(0, p.food - 5); p.sta *= .6; ui.vomit(); } }
  if (p.food > 20 && p.water > 20 && !has('infection') && !has('poison')) p.hp = Math.min(100, p.hp + (p.resting && G.time - G.combatT > 5 ? (has('bleeding') ? .25 : .85) : .04) * dt);
  p.hidden = p.crouch && bio.cover >= .5;
  if (!F.toldRest && p.hp < 65 && G.time - G.combatT > 6) { F.toldRest = 1; toast(`Crouch (${ui.keyName('crouch')}) in deep cover and keep still to heal.`); }
  if (p.eating) eat(p.eating, dt);
  if (p.drinking) { if (!nearWater(p.x, p.y, 1) || p.water >= 99.5) p.drinking = false; else p.water = Math.min(100, p.water + 20 * dt); }
  if (p.busy) { p.busy.t += dt; if (p.busy.tick) p.busy.tick(dt); if (p.busy && p.busy.t >= p.busy.dur) { const b = p.busy; p.busy = null; b.done(); } }
  G.trailT -= dt; if (G.trailT <= 0) { G.trailT = 2; G.trail.push({ x: p.x, y: p.y }); if (G.trail.length > 40) G.trail.shift(); }
}
export const reach = e => 8 + (e.sp === 'carcass' ? 4 + Math.sqrt(e.max) * .35 : SPECIES[e.sp].sz * e.scale * .55) + pSize() * .4;
const rotten = c => G.time - c.born > 210;
function eat(c, dt) {
  const p = G.p, F = G.F;
  if (c.dead || dist(c, p) > reach(c) + 6 || p.food >= 99.5) { p.eating = null; return; }
  const amt = Math.min((8 + 8 * pScale()) * dt, c.meat, 100 - p.food); c.meat -= amt; p.food += amt; G.lastMealT = G.time; if (c.meat <= 0) c.dead = 1;
  p.chewT = (p.chewT || 0) - dt; if (p.chewT <= 0) { p.chewT = .55; play('bite', 0, .3); G.punch = .25; ui.burst(c.x, c.y, .2, { n: 4, color: '#7a1c14', spread: .6, up: .8, size: .04 }); }
  if (rotten(c)) { F.rotEaten = (F.rotEaten || 0) + amt; if (F.rotEaten > 12) { F.rotEaten = 0; if (chance(.7)) { addCond('poison'); p.eating = null; } } }
  // blood on the wind: something else may come for it
  if (!raining() && c.meat > 12 && G.time > (G.thiefT || 0) && !momNear() && chance(dt * .035)) { G.thiefT = G.time + 80; scavenger(c.x, c.y, 'Something has smelled your meal.'); }
}

/* =============== being noticed =============== */
const nightish = () => { const t = tod(); return t === 'night'; };
export function visibility() { const p = G.p, b = biomeAt(p.x, p.y); return (1 - b.cover * (p.crouch ? 1 : .35)) * STAGE[stage()].seen * (p.sprint ? 1.3 : p.moving ? 1 : .8) * (raining() ? .75 : 1) * (G.night ? .75 : 1); }
export const scentMul = () => raining() ? 0 : 1 + (has('bleeding') ? 1.3 : 0) + (G.time - G.lastMealT < 25 ? .5 : 0) + (has('infection') ? .5 : 0);
// can e smell you? Only if you are upwind of it, and never in the rain
export function smells(e, d) {
  const k = scentMul(); if (!k) return false; if (has('bleeding') && d < 100) return true;
  if (d > SPECIES[e.sp].sense * 1.9 * k) return false;
  return ((e.x - G.p.x) * Math.cos(G.wind) + (e.y - G.p.y) * Math.sin(G.wind)) / Math.max(1, d) > .6;
}

/* =============== movement =============== */
function moveTo(e, tx, ty, speed, dt) {
  const dx = tx - e.x, dy = ty - e.y, d = Math.hypot(dx, dy); if (d < Math.max(2, speed * dt)) { e.moving = false; return true; }
  const b = biomeAt(e.x, e.y), big = sizeOf(e) > 28 && b.k === 'forest' ? .68 : 1;   // trees slow the big ones: somewhere to run to
  const hurtK = e.hp / e.maxHp, tired = e.state === 'flee' && !swims(e) ? clamp(1.12 - (e.legs || 0) * .055, .58, 1) : 1; // runners tire, and the wounded limp
  const s = speed * (swims(e) ? 1 : Math.max(.4, b.speed || .5)) * big * (hurtK < .35 ? .55 : hurtK < .75 ? .74 : 1) * tired * dt, nx = e.x + dx / d * s, ny = e.y + dy / d * s; let moved = false;
  if (canWalk(e, nx, e.y)) { e.x = nx; moved = true; } if (canWalk(e, e.x, ny)) { e.y = ny; moved = true; }
  e.moving = moved; e.stuck = moved ? 0 : (e.stuck || 0) + dt; if (!moved) { e.wait = 0; e.tx = e.x + (G.rng() - .5) * 200; e.ty = e.y + (G.rng() - .5) * 200; }
  e.dir += wrap(Math.atan2(dy, dx) - e.dir) * Math.min(1, dt * 4); return false;
}
const face = (e, t, dt, k = 4) => { e.moving = false; e.dir += wrap(angTo(e, t) - e.dir) * Math.min(1, dt * k); };
function pickWander(e, r, home) {
  const S = SPECIES[e.sp]; for (let k = 0; k < 8; k++) { const x = (home ? home[0] : e.x) + (G.rng() - .5) * r * 2, y = (home ? home[1] : e.y) + (G.rng() - .5) * r * 2; if (canWalk(e, x, y) && (!S.biomes || S.biomes.includes(biomeAt(x, y).k) || k > 5)) { e.tx = x; e.ty = y; return; } }
}
export function flee(e, from, secs, alone) {
  for (const o of alone ? [e] : groupOf(e)) { o.state = 'flee'; o.target = null; o.mv = null; o.fuse = 0; o.mood = 0; o.fleeT = G.time + secs; const far = Math.min(420, SPECIES[o.sp].sz * 25 + 60), a = angTo(from, o) + (G.rng() - .5) * .7; o.tx = o.x + Math.cos(a) * far; o.ty = o.y + Math.sin(a) * far; }
}
const soothe = (e, secs) => { for (const o of groupOf(e)) { o.calm = G.time + secs; o.fuse = 0; o.mood = 0; } };

/* =============== fighting: the same rules for you and for everything else =============== */
export const contact = (e, t) => sizeOf(e) * .42 + (t === G.p ? pSize() * .4 : sizeOf(t) * .28) + 2;
const foeOf = e => e.target === 'player' ? G.p : e.target;
export function aggro(e, t, secs = 35) {
  if (e.dead || t === 'player' && (kin(e) || G.F.stage >= 2 && e.tag === 'mate')) return;
  if (e.state !== 'fight') { e.nextMv = G.time + R(.15, .7); e.post = { x: e.x, y: e.y }; e.mv = null; say(sizeOf(e) > 14 ? 'growl' : 'click', e, 1); }
  e.state = 'fight'; e.target = t; e.fightEnd = G.time + secs; e.mood = 2; e.lost = 0; e.stalking = 0;
  if (t === 'player') { G.quiet = 0; if (G.p.asleep) wake(); }
}
const pack = (e, t, secs) => { for (const o of groupOf(e)) aggro(o, t, secs); };
function endFight(e, calm = 30) { e.state = e.after || 'wander'; e.after = null; e.target = null; e.mv = null; e.mood = 0; e.fuse = 0; e.calm = G.time + calm; e.wait = 1; e.tx = e.x; e.ty = e.y; if (e.job === 'defend') e.job = 'idle'; }
function fight(e, dt) {
  const t = foeOf(e), S = SPECIES[e.sp], Bd = BODY[e.sp], mine = t === G.p; e.running = false;
  if (!t || t.dead || t.hidden || t.state === 'leave' && dist(e, t) > 60 || mine && G.carry) return endFight(e, 12);
  if (e.mv) return doMove(e, t, dt);
  const d = dist(e, t), touch = contact(e, t);
  const brave = e.tag === 'mother' || e.tag === 'mate' ? .08 : Bd.brave;
  if (e.hp < e.maxHp * brave) { flee(e, t, 9, true); e.calm = G.time + 80; e.beaten = t === G.p ? 1 : e.beaten; if (e.raid) e.state = 'leave'; if (e.sp === 'raptor' && chance(.5)) { flee(e, t, 9); soothe(e, 70); } return; }
  if (t.state === 'flee' && d > 75 && !mine) return endFight(e, 5);
  const far = e.post && Math.hypot(e.x - e.post.x, e.y - e.post.y), hunter = S.diet === 'meat';
  if (G.time > e.fightEnd || d > (hunter ? 420 : 300) || far > (hunter ? 900 : 360) || e.stuck > 2) return endFight(e, hunter ? 30 : 12);
  if (e.sp === 'croc' && !(mine ? nearWater(t.x, t.y, 1) : true)) return endFight(e, 25);
  // hide from a hunter that cannot smell you and it loses you
  if (mine && G.p.hidden && d > 38 && !smells(e, d)) { e.lost += dt; if (e.lost > 2.2) { for (const o of groupOf(e)) if (o.state === 'fight') { endFight(o, 22); o.state = 'search'; o.searchT = G.time + 13; o.seek = { x: t.x, y: t.y }; } return; } } else if (mine) e.lost = Math.max(0, e.lost - dt);
  const off = wrap(angTo(e, t) - e.dir), busy = G.ents.filter(o => o.mv && o.target === e.target && !o.dead).length, cap = mine ? [1, 2, 2, 3][G.F.stage] : 3;
  if (G.time >= e.nextMv && busy < cap) {
    const gap = d - touch, can = MOVES[e.sp].filter(m => gap <= m.max + 2 && gap >= (m.min || -99) && (m.side === 'any' || (m.side === 'rear') === Math.abs(off) > 1.9)), m = weighted(can.map(q => [q, q.w]));
    if (m) { e.mv = { m, t: 0, ph: 0, x: e.x, y: e.y }; e.moving = false; if (mine) { G.combatT = G.time; if (Math.abs(relAngle(e)) > .7 || d > 60) ui.tell(e); } say(m.k === 'charge' ? 'snort' : sizeOf(e) > 14 ? 'growl' : 'click', e, .9); return; }
  }
  if (S.social === 'pack' && (busy >= cap || G.time < e.nextMv)) { // packs circle just out of reach, looking for an opening
    const r = touch + 16 + (e.id % 3) * 5, a = angTo(t, e) + (e.id % 2 ? .5 : -.5); e.running = d > r + 20; moveTo(e, t.x + Math.cos(a) * r, t.y + Math.sin(a) * r, S.run * (d > r + 20 ? .92 : .5), dt); if (!e.running) e.dir += wrap(angTo(e, t) - e.dir) * Math.min(1, dt * 9); return;
  }
  if (d > touch * .95) { e.running = true; moveTo(e, t.x, t.y, S.run * (e.tag === 'mother' ? .95 : hunter && mine && sizeOf(e) > 30 ? .82 : .9), dt); } else face(e, t, dt, 3.5);
}
function doMove(e, t, dt) {
  const v = e.mv, m = v.m, S = SPECIES[e.sp], mine = t === G.p; const lead = m.k === 'charge' ? .4 : (m.act || .2) * .75; v.t += dt; e.moving = false;
  if (v.ph === 0) { // the warning: you can see it coming, so you can get out of the way
    if (m.k === 'tail' || m.k === 'club') { e.dir += wrap(angTo(t, e) + .5 - e.dir) * Math.min(1, dt * 5); } else face(e, t, dt, m.k === 'charge' ? 6 : 7);
    if (v.t >= m.wind) { v.ph = 1; v.t = 0; v.hit = 0; v.x = e.x; v.y = e.y; const L = mine ? (p0 => ({ x: p0.x + (p0.vx || 0) * (p0.spd || 0) * lead, y: p0.y + (p0.vy || 0) * (p0.spd || 0) * lead }))(G.p) : t; v.a = angTo(e, L); v.d = dist(e, L); if (m.k === 'charge') e.dir = v.a; v.px = t.x; v.py = t.y; say('whoosh', e, .8); if (m.k === 'charge' && sizeOf(e) > 20) say('roar', e, .7); }
    return;
  }
  if (v.ph === 1) {
    const touch = contact(e, t); let over = v.t >= m.act;
    if (m.k === 'charge') {
      e.moving = e.running = true; const a = angTo(e, t), dd = wrap(a - e.dir); if (Math.abs(dd) < 1.2) e.dir += clamp(dd, -.75 * dt, .75 * dt);   // it cannot turn fast: step aside
      const sp = S.run * m.speed, nx = e.x + Math.cos(e.dir) * sp * dt, ny = e.y + Math.sin(e.dir) * sp * dt; if (canWalk(e, nx, ny)) { e.x = nx; e.y = ny; } else over = true;
      if (!v.hit && dist(e, t) < touch * .92) { v.hit = 1; land(e, t, m, 1); } if (v.t > 3.2 || Math.hypot(e.x - v.x, e.y - v.y) > v.d + 45) over = true; else if (v.t < 3) over = over || false;
      if (chance(dt * 12)) ui.burst(e.x, e.y, .1, { n: 4, color: '#8a7a5a', spread: 1.4, up: 1, size: .08 });
      if (!over) return;
    } else {
      const k = v.t / m.act;
      if (m.k === 'leap' || m.lunge) { const go = m.k === 'leap' ? Math.min(v.d - touch * .6, 46) : Math.min(v.d - touch * .6, m.lunge); if (go > 0) { const q = Math.min(1, k), x = v.x + Math.cos(v.a) * go * q, y = v.y + Math.sin(v.a) * go * q; if (canWalk(e, x, y) || m.lunge && nearWater(x, y, 1)) { e.x = x; e.y = y; } if (m.k === 'leap') e.hop = Math.sin(Math.PI * q) * 1.1; } }
      else if (m.k === 'tail' || m.k === 'club') e.dir += dt / m.act * 2.6;
      else { const go = Math.max(0, Math.min(6, v.d - touch * .8)) * dt / m.act; e.x += Math.cos(v.a) * go; e.y += Math.sin(v.a) * go; if (!canWalk(e, e.x, e.y)) { e.x = v.x; e.y = v.y; } }
      if (!v.hit && k >= .7) { v.hit = 1; e.strikeT = G.time; const ok = dist(e, t) < touch * m.r + (m.k === 'leap' ? 2 : 0) && (m.side === 'any' || m.side === 'rear' || Math.abs(wrap(angTo(e, t) - v.a)) < 1); if (ok) land(e, t, m, 1); else if (mine) say('bite', e, .5); }
      if (!over) return; e.hop = 0;
    }
    v.ph = 2; v.t = 0; return;
  }
  if (v.t >= m.rec) { e.mv = null; e.nextMv = G.time + (S.social === 'pack' ? R(.5, 1.7) : R(.1, .75)) * (e.hp < e.maxHp * .5 ? .7 : 1); }   // hurt, it comes faster, not slower
}
function land(e, t, m, k) {
  const raw = m.dmg * Math.pow(e.scale, 1.1) * R(.85, 1.15) * k, big = sizeOf(e) > 14; heat(e.x, e.y);
  if (t !== G.p) { const off = wrap(angTo(t, e) - t.dir); damage(t, raw * armour(t.sp, off), e); if (m.knock && sizeOf(e) > sizeOf(t) * .7) { const a = angTo(e, t), x = t.x + Math.cos(a) * 8, y = t.y + Math.sin(a) * 8; if (canWalk(t, x, y)) { t.x = x; t.y = y; } } return; }
  const p = G.p; if (G.time - p.dodgeT < .34) { say('whoosh', e, 1); G.dodged = (G.dodged || 0) + 1; return; }
  let n = raw / rexHp(pScale()) * 100 * (p.asleep || p.resting ? 1.25 : 1); n = Math.min(n, p.hp > 70 ? 68 : n);   // from full health, nothing kills in one blow
  hurt(n, 'killed by ' + (/^[AEIO]/.test(SPECIES[e.sp].name) ? 'an ' : 'a ') + SPECIES[e.sp].name, e); G.combatT = G.time; G.foe = e; G.quiet = 0; e.fightEnd = Math.max(e.fightEnd, G.time + 14);
  play('hit', panFor(e)[0], 1); play(big ? 'crunch' : 'bite', panFor(e)[0], .9); ui.burst(p.x + Math.cos(angTo(p, e)) * 2, p.y + Math.sin(angTo(p, e)) * 2, .3 + pScale() * 2, { n: 12, color: '#7a1c14', spread: 1, up: 1.2, size: .05 });
  if (m.bleed && chance(m.bleed)) addCond('bleeding'); if (m.bone && n > 12 && chance(m.bone)) addCond('broken'); if (m.rot && chance(m.rot)) addCond('infection');
  if (m.knock) { const a = angTo(e, p), v = 46 * m.knock * clamp(sizeOf(e) / pSize(), .3, 1.6); p.push = { x: Math.cos(a) * v, y: Math.sin(a) * v, t: .35 }; G.roll = .3 * (chance(.5) ? -1 : 1); p.sta = Math.max(1, p.sta - 14); }
  if (p.meat) dropMeat();
}
// anything that takes a wound: animals, and your family
function damage(e, n, by) {
  if (e.dead) return; e.hp -= n; e.hurtT = G.time; e.alertT = G.time + 12;
  ui.burst(e.x, e.y, Math.min(1.6, sizeOf(e) * .06), { n: 9, color: '#7a1c14', spread: 1.2, up: 1.4, size: .05 }); say('hit', e, .8);
  if (e.hp <= 0) return kill(e, by);
  if (by !== 'player' && kin(e) && e.state !== 'fight' && e.tag !== 'chick') return defend(e, by);
  provoke(e, by === 'player' ? 'player' : by);
}
export function kill(e, by) {
  if (!e || e.dead) return null; e.dead = 1; const S = SPECIES[e.sp], F = G.F; say('crunch', e, 1);
  if (e.tag === 'sibling') { F.sibs = Math.max(0, F.sibs - 1); if (dist(e, G.p) < 900) { log('Your sibling was killed on day ' + day() + '.'); } }
  if (e.tag === 'mother') { F.motherDead = 1; log('Your mother died fighting for you, on day ' + day() + '.'); }
  if (e.tag === 'mate') { F.hasMate = 0; if (F.goals.protect < 2) F.goals.protect = 0; log('Your mate was killed on day ' + day() + '.'); }
  if (e.tag === 'chick') { F.chicks = Math.max(0, F.chicks - 1); log('One of your young was killed on day ' + day() + '.'); }
  if (by === 'player') return slain(e);
  if (S.sz * e.scale < 6 && by) return null;   // swallowed whole
  return bodyOf(e);
}
function bodyOf(e) { const S = SPECIES[e.sp], m = S.meat * Math.pow(e.scale, 1.3), c = ent('carcass', e.x, e.y, { meat: m, max: m, born: G.time, label: (e.tag === 'mother' ? 'Your mother' : S.name + ' carcass'), of: { sp: e.sp, scale: e.scale, col: e.col, milky: e.milky } }); c.dir = e.dir; return c; }
export function carcass(x, y, meat, sp) { return ent('carcass', x, y, { meat, max: meat, born: G.time, label: SPECIES[sp].name + ' carcass', of: { sp, scale: clamp(Math.sqrt(meat / SPECIES[sp].meat), .45, 1) } }); }

// How an animal answers being attacked. Herds stand together. Nothing dangerous just takes it.
function provoke(e, by) {
  const S = SPECIES[e.sp], Bd = BODY[e.sp], src = by === 'player' ? G.p : by, sz = sizeOf(src); e.fuse = 9;
  if (kin(e) || e.state === 'leave' && !e.raid) return;
  if (e.sp === 'thesc') { if (e.hp < e.maxHp * .6 && chance(.35) && dist(e, src) < contact(e, src) + 6) aggro(e, by, 3); else if (e.state !== 'fight') flee(e, src, 8); return; }
  if (S.sz < 6) { if (e.sp === 'didel' && sz < 9) aggro(e, by, 12); else flee(e, src, 6); return; }
  if (e.sp === 'croc') { if (inWater(src.x, src.y) || dist(e, src) < 40) aggro(e, by, 14); else flee(e, src, 6); return; }
  if ((e.sp === 'raptor' || e.sp === 'trood') && sz > S.sz * 3.4 && !e.raid) { flee(e, src, 8); soothe(e, 40); return; }
  if (!Bd.group || S.social === 'defend' && groupOf(e).length < 2) { if (e.state === 'fight' && e.target !== by && !chance(.6)) return; aggro(e, by, 45); return; }
  const mates = groupOf(e).filter(o => !o.calf && dist(o, e) < 320).sort((a, b) => dist(a, src) - dist(b, src));
  let n = Bd.group; const grown = by === 'player' && S.diet === 'plants' && e.sp !== 'trike' && sz > S.sz * .62 && G.F.stage === 3; if (e.sp === 'edmonto' && sz > 38) n = 3; if (grown) n = 2; // against an adult, two turn to fight and the rest run
  mates.forEach((o, i) => { if (i < n || o === e && !e.calf) { if (o.state !== 'fight' || o.target === by) aggro(o, by, grown ? 16 : S.diet === 'plants' ? 26 : 45); } });
  for (const o of groupOf(e)) if (o.calf || o.state !== 'fight') { if (o.state !== 'flee') flee(o, src, 7, true); }
  if (by === 'player' && !G.F['herd_' + e.sp] && mates.length > 1 && S.diet === 'plants') { G.F['herd_' + e.sp] = 1; toast('The whole herd turns on you.'); }
}
// noise and blood carry. A long fight brings something hungry.
function heat(x, y) {
  G.heat++; if (G.heat < 7 || G.time < G.heatT || Math.hypot(x - G.p.x, y - G.p.y) > 260 || momNear()) return;
  G.heat = 0; G.heatT = G.time + R(55, 95); scavenger(G.p.x, G.p.y, 'Something has heard the fight.');
}
function scavenger(x, y, note) {
  const near = G.ents.filter(o => !o.dead && (o.sp === 'raptor' && o.leader || o.tag === 'male') && ['wander', 'eat'].includes(o.state) && !o.raid && dist(o, { x, y }) > 170 && dist(o, { x, y }) < 1000).sort((a, b) => dist(a, { x, y }) - dist(b, { x, y }))[0];
  let e = near; if (!e) { const a = raining() ? G.rng() * 6.28 : G.wind + R(-.6, .6), s = findSpot(x + Math.cos(a) * 330, y + Math.sin(a) * 330, landT, 14); if (!s) return; e = G.F.stage >= 1 && chance(.35) ? spawnMale(s) : spawnGroup('raptor', null, 0, s)[0]; }
  if (!e) return; for (const o of groupOf(e)) { o.state = 'scavenge'; o.to = { x, y }; o.calm = 0; o.scavT = G.time + 70; } toast(note); say(e.sp === 'raptor' ? 'click' : 'boom', e, 1); G.quiet = 0;
}

/* =============== your attacks =============== */
export const knows = kind => kind === 'bite' || (kind === 'claw' ? !!G.F.claw : G.F.stage >= 2);
export function attack(kind) {
  if (!G || G.mode !== 'play' || G.carry) return;
  const p = G.p, A = ATK[kind], F = G.F; if (p.asleep) wake(); if (G.time < p.atkT || p.busy) return;
  if (!knows(kind)) { if (G.time > (G.notYet || 0)) { G.notYet = G.time + 6; toast(kind === 'claw' ? F.stage ? 'Play fight with a sibling to learn this.' : 'You are too young to use your claws.' : 'You will learn to use your tail when you are older.'); } return; }
  if (p.sta < 3) return;
  const tired = p.winded ? .6 : 1; p.atkT = G.time + A.cd * (p.winded ? 1.4 : 1); p.sta = Math.max(0, p.sta - A.sta);
  const sneaking = p.crouch; p.crouch = false; p.eating = null; if (p.meat) dropMeat();
  if (kind === 'bite') { p.lunge = .16; G.punch = 1; ui.fx('jaws'); play('bite', 0, .8); }
  if (kind === 'claw') { ui.fx('claws'); play('whoosh', 0, .7); }
  if (kind === 'tail') { G.roll = .16 * (chance(.5) ? -1 : 1); play('whoosh', 0, 1, true); G.shake = Math.max(G.shake, .25); ui.burst(p.x - Math.cos(p.yaw) * pSize() * .5, p.y - Math.sin(p.yaw) * pSize() * .5, .2, { n: 12, color: '#8a7a5a', spread: 2, up: 1, size: .09 }); }
  if (G.play && kind === 'bite') { const s = G.play.s, d = dist(s, p); if (d < contact(s, p) + 16 + pSize() * .3 && Math.abs(relAngle(s)) < 1.1) return void hitEnt(s, kind, sneaking, tired); if (!G.play.told) { G.play.told = 1; toast('Missed. Get close, and nip when it crouches.'); } return; }
  const hits = [];
  for (const e of G.ents) {
    if (e.dead || e.sp === 'carcass' || e.hidden) continue; const d = dist(e, p); if (d > reach(e) * A.reach + (kind === 'bite' ? pSize() * .3 : 0)) continue;
    let ra = Math.abs(relAngle(e)); if (kind === 'tail') ra = Math.PI - ra; if (ra > A.arc + (d < 10 ? .3 : 0)) continue; hits.push([d + ra * 20, e]);
  }
  hits.sort((a, b) => a[0] - b[0]); for (const [, e] of kind === 'tail' ? hits.slice(0, 4) : hits.slice(0, 1)) hitEnt(e, kind, sneaking, tired);
}
function hitEnt(e, kind, sneaking, tired) {
  const p = G.p, A = ATK[kind], F = G.F, S = SPECIES[e.sp]; G.lastHit = G.time;
  if (G.play && G.play.s === e) return playHit();
  if (e.tag === 'sibling' || e.tag === 'chick') { say('chirp', e, 1); e.headT = G.time + 2; return; }
  if (e.tag === 'mother') { e.headT = G.time + 2; say('mother', e, .6); return; }
  const unseen = !e.mood && e.state !== 'fight' && e.state !== 'flee' && e.state !== 'confront' && (e.alertT || 0) < G.time, ambush = sneaking && unseen;
  const off = wrap(angTo(e, p) - e.dir), open = e.mv && e.mv.ph === 2 ? 1.4 : 1;
  const n = rexBite(pScale()) * A.dmg * R(.88, 1.12) * tired * open * (ambush ? 2.6 : unseen ? 1.3 : 1) * armour(e.sp, off);
  F.hits = (F.hits || 0) + 1; G.foe = e; G.foeT = G.time; G.combatT = G.time; G.quiet = 0; G.shake = Math.max(G.shake, .28); play('hit', panFor(e)[0], .9); heat(e.x, e.y); if (armour(e.sp, off) < .6) { play('snap', panFor(e)[0], .5); if (!F['armour_' + e.sp]) { F['armour_' + e.sp] = 1; toast(e.sp === 'ankylo' ? 'Your teeth slide on armour. This will take a long time.' : 'Horn and bone in front. Get round to its side.'); } }
  if (chance(A.bleed)) e.bleedT = G.time + 9; const was = e.state;
  if (kind === 'tail' && sizeOf(e) < pSize() * 1.15) { const a = angTo(p, e), x = e.x + Math.cos(a) * 12, y = e.y + Math.sin(a) * 12; if (canWalk(e, x, y)) { e.x = x; e.y = y; } e.mv = null; e.stun = G.time + .8; }
  if (kind === 'claw' && sizeOf(e) < pSize() * .6) { e.mv = null; e.stun = G.time + .4; }
  if (ambush && S.sz >= 4 && !swims(e)) { if (!F.toldAmbush) { F.toldAmbush = 1; toast('It never saw you. A strike from hiding hurts far more.'); } if (S.diet === 'plants') goalAdd('stalk'); }
  if (kind === 'claw') goalAdd('claw');
  if (e.tag === 'female') { e.interest = Math.max(0, e.interest - 60); toast('She will remember that.'); }
  if (e.tag === 'mate') { toast('She snaps back at you.'); e.interest = 60; return; }
  if (bigRex(e) && stage() === 0) { G.foe = null; if (G.time > (e.swatT || 0)) { e.swatT = G.time + 5; say('growl', e, 1); hurt(Math.min(25, Math.max(0, G.p.hp - 20)), 'a grown tyrannosaur', e); const a = angTo(e, p); G.p.push = { x: Math.cos(a) * 60, y: Math.sin(a) * 60, t: .3 }; toast('He swats you aside like nothing. Leave the grown males alone.'); } e.mood = 0; e.fuse = 0; return; }
  damage(e, n, 'player');
  if (!e.dead && was === 'eat' && e.state !== 'flee') aggro(e, 'player');
}
function slain(e) {
  const S = SPECIES[e.sp], F = G.F, small = S.sz * e.scale < 6; if (swims(e)) { say('splash', e, 1); }
  const c = bodyOf(e); c.known = 1; if (swims(e) && e.sp !== 'croc') { const p = G.p; c.x = p.x + Math.cos(p.yaw) * 4; c.y = p.y + Math.sin(p.yaw) * 4; }
  if (!F['killed_' + e.sp]) { F['killed_' + e.sp] = 1; log((small ? 'Caught your first ' : 'Killed your first ') + S.name + ' on day ' + day() + '.'); } else toast(small || swims(e) ? 'Caught a ' + S.name + '.' : 'The ' + S.name + ' is dead.');
  if (!swims(e)) goalAdd('hunt'); if (stage() === 1 && !F.claw && !F.sibs) learnClaw(); if (e.tag === 'male') { F.malesBeaten = (F.malesBeaten || 0) + 1; }
  if (S.diet === 'plants' && e.sp !== 'trike') for (const o of groupOf(e)) if (!o.dead) { o.mv = null; flee(o, G.p, 9, true); } // one falls, and the herd breaks
  if (e.sp === 'raptor') for (const o of groupOf(e)) if (chance(.45)) { flee(o, G.p, 8, true); o.calm = G.time + 60; }
  return c;
}
export function dodge() {
  const p = G.p; if (G.mode !== 'play' || p.winded || p.sta < 10 || has('broken') || p.busy || G.carry || G.time - p.dodgeT < .55) return false;
  let { f, s } = input; if (Math.hypot(f, s) < .2) { f = -1; s = 0; } const l = Math.hypot(f, s), c = Math.cos(p.yaw), n = Math.sin(p.yaw), v = 46 + pSize() * 1.9;
  p.dodgeT = G.time; p.sta -= 12; p.push = { x: (c * f - n * s) / l * v, y: (n * f + c * s) / l * v, t: .28 }; G.roll = -.12 * Math.sign(s || .01); play('whoosh', 0, .5); play('rustle', 0, .3); return true;
}
export const inFight = () => G.time - G.combatT < 6 || G.ents.some(e => !e.dead && e.target === 'player' && (e.state === 'fight' || e.state === 'confront') && dist(e, G.p) < 260);
function learnClaw() { if (G.F.claw) return; G.F.claw = 1; toast(`You have learned to claw. Press ${ui.keyName('claw')}.`); play('grow', 0, .7); log('Learned to use your claws on day ' + day() + '.', true); }

/* =============== play fights =============== */
function startPlay(s) {
  if (G.play) return; G.play = { s, n: 0, t: 0, got: 0 }; setDo(s, null, 0); s.job = 'play'; s.nip = null; s.nipT = G.time + 1.6; say('chirp', s, 1);
  toast(stage() === 1 && !G.F.claw ? `It hooks at you with its claws. Nip it three times (${ui.keyName('bite')}) to learn how.` : `Play fight: nip it three times (${ui.keyName('bite')}) to win.`);
}
function playHit() {
  const g = G.play, s = g.s; g.n++; say('chirp', s, 1); play('hit', 0, .3); ui.burst(s.x, s.y, .2, { n: 6, color: '#8a7a5a', spread: .8, up: .8, size: .04 }); const a = angTo(G.p, s); if (canWalk(s, s.x + Math.cos(a) * 5, s.y + Math.sin(a) * 5)) { s.x += Math.cos(a) * 5; s.y += Math.sin(a) * 5; } s.nip = null; s.nipT = G.time + R(.8, 1.6); G.shake = Math.max(G.shake, .12);
  if (g.n < 3) return void toast(`Nip ${g.n} of 3`); endPlay(); G.F.bond++; s.tiredT = G.time + 28; s.headT = G.time + 2.5; toast('You won the play fight.'); if (stage() === 0) goalAdd('play'); else if (!G.F.claw) learnClaw();
}
function nuzzle(e) { const p = G.p; setDo(e, null, 0); say('chirp', e, .9); play('croon', 0, .3); e.headT = e.cuddle = G.time + 3; G.punch = .25; rumbleSoft(); if (G.time > (e.nuzT || 0)) { e.nuzT = G.time + 40; p.hp = Math.min(100, p.hp + 5); G.F.bond = (G.F.bond || 0) + 1; } toast(chance(.5) ? 'Your sibling leans its head against yours.' : 'Your sibling presses in close and chirps.'); }
const rumbleSoft = () => ui.rumble && ui.rumble(.15, .3, 120);
function endPlay() { if (!G.play) return; G.play.s.job = 'idle'; G.play.s.nip = null; G.play = null; }
function thinkPlay(e, dt) {
  const g = G.play, p = G.p, d = dist(e, p); if (!g || g.s !== e) { e.job = 'idle'; return; } g.t += dt;
  if (d > 150 || g.t > 70 || G.ents.some(o => threat(o) && dist(o, p) < 130)) { toast('The play stops.'); return endPlay(); }
  const r = contact(e, p), ring = r + 9;
  if (e.nip) { const v = e.nip; v.t += dt; if (v.t < .5) { face(e, p, dt, 10); return; } // crouches and wriggles before it jumps: that is your moment
    const k = (v.t - .5) / .3; if (!v.a && v.a !== 0) v.a = angTo(e, p); const x = e.x + Math.cos(v.a) * 40 * dt, y = e.y + Math.sin(v.a) * 40 * dt; if (canWalk(e, x, y)) { e.x = x; e.y = y; } e.hop = Math.sin(Math.PI * Math.min(1, k)) * .15; e.moving = true;
    if (!v.hit && dist(e, p) < r) { v.hit = 1; if (G.time - p.dodgeT > .34) { G.roll = .12 * (chance(.5) ? -1 : 1); G.shake = Math.max(G.shake, .15); play('chirp', 0, .6); p.sta = Math.max(5, p.sta - 5); } }
    if (k >= 1) { e.nip = null; e.hop = 0; e.nipT = G.time + R(1.4, 2.6); } return; }
  if (G.time > e.nipT && d < ring + 14) { e.nip = { t: 0 }; say('chirp', e, .7); return; }
  const a = angTo(p, e) + (e.slot % 2 ? .7 : -.7); e.running = true; moveTo(e, p.x + Math.cos(a) * ring, p.y + Math.sin(a) * ring, 12 + p.growth * .15 + (d > 40 ? 12 : 0), dt); if (d < ring + 6) e.dir += wrap(angTo(e, p) - e.dir) * Math.min(1, dt * 12);
}

/* =============== animals: what each one does, second by second =============== */
export const threat = o => !o.dead && !o.hidden && o.sp !== 'carcass' && !kin(o) && (o.state === 'fight' && (o.target === 'player' || o.target && kin(o.target)) || o.state === 'confront' || o.state === 'raid' || o.state === 'stalk' && dist(o, G.p) < 130);
function think(e, dt) {
  const S = SPECIES[e.sp], p = G.p, F = G.F;
  if (e.sp === 'carcass') { e.meat -= dt * .035; if (e.meat <= 0) e.dead = 1; return; }
  const d = dist(e, p); e.running = e.creep = false;
  if (e.legs > 0 && e.state !== 'flee') e.legs -= dt * .4;
  if (e.bleedT > G.time) { e.hp -= rexBite(pScale()) * .045 * dt; if (e.hp <= 0) return void kill(e, 'player'); }
  else if (e.state !== 'fight' && e.hp < e.maxHp) e.hp = Math.min(e.maxHp, e.hp + e.maxHp * .006 * dt);
  if (e.stun > G.time) { e.moving = false; return; }
  if (kin(e) && e.state !== 'leave') { e.food = Math.max(0, (e.food ?? 60) - HUNGER * (e.tag === 'chick' ? 1 : .8) * dt); return (e.tag === 'mother' ? thinkMother : e.tag === 'sibling' ? thinkSib : e.tag === 'mate' ? thinkMate : thinkChick)(e, dt, d); }
  if (e.tag === 'female' && e.state !== 'fight' && e.state !== 'flee' && e.state !== 'leave') return thinkFemale(e, dt, d);
  if (swims(e) && e.sp !== 'croc') return thinkFish(e, dt, d);
  e.pt = (e.pt ?? G.rng() * .25) - dt; if (e.pt <= 0) { if (!G.carry) perceive(e, d, .25); e.pt = .25; }
  switch (e.state) {
    case 'fight': return fight(e, dt);
    case 'flee': e.running = true; e.legs = Math.min(10, (e.legs || 0) + dt);
      if (S.sz < 15 && (e.zig = (e.zig || 0) - dt) <= 0) { e.zig = R(.35, .65); const a = Math.atan2(e.ty - e.y, e.tx - e.x) + (G.rng() - .5) * 1.6, r = Math.hypot(e.tx - e.x, e.ty - e.y); e.tx = e.x + Math.cos(a) * r; e.ty = e.y + Math.sin(a) * r; }
      if (moveTo(e, e.tx, e.ty, S.run * .92, dt) || G.time > e.fleeT) { e.state = 'wander'; e.wait = R(1, 4); } return;
    case 'leave': { const a = angTo(p, e); e.running = !e.slow; moveTo(e, e.x + Math.cos(a) * 100, e.y + Math.sin(a) * 100, e.slow ? S.speed * 1.5 * Math.max(.6, e.scale) : S.run * .7, dt); if (d > 620) e.dead = 1; return; }
    case 'confront': return confront(e, dt, d);
    case 'stalk': return stalk(e, dt, d);
    case 'search': { const c = e.seek, a = G.time * .6 + e.id; e.creep = true; moveTo(e, c.x + Math.cos(a) * 55, c.y + Math.sin(a) * 55, S.speed * 1.3, dt); if (chance(dt * .3)) say('sniff', e, .8); if (d < 30 && !p.hidden || d < 16 || smells(e, d) && d < 60) return pack(e, 'player', 35); if (G.time > e.searchT) { soothe(e, 50); for (const o of groupOf(e)) o.state = 'wander'; toast('It has lost you.'); } return; }
    case 'scavenge': { const c = nearCarcass(e, 130), to = c || e.to; e.running = dist(e, to) > 90; if (G.time > e.scavT) { e.state = 'wander'; return; } if (moveTo(e, to.x, to.y, e.running ? S.run * .7 : S.speed * 1.4, dt) || dist(e, to) < 34) { if (c) { for (const o of groupOf(e)) { o.state = 'eat'; o.meal = c; o.eatT = G.time + 45; } } else if (d < 170) startConfront(e); else e.state = 'wander'; } return; }
    case 'eat': { const c = e.meal && !e.meal.dead ? e.meal : nearCarcass(e, 120); if (!c || G.time > e.eatT) { e.state = 'wander'; return; } if (dist(e, c) > 6 + Math.sqrt(c.max) * .3 + sizeOf(e) * .3) moveTo(e, c.x, c.y, S.speed * 1.4, dt); else { face(e, c, dt); c.meat -= dt * (sizeOf(e) > 20 ? 2.2 : .8); } return; }
    case 'raid': return thinkRaid(e, dt, d);
    case 'stampede': { e.running = true; if (d < contact(e, p) * .8 && G.time > (e.trampT || 0)) { e.trampT = G.time + 1.5; land(e, p, { k: 'trample', dmg: 34, bone: .1, knock: 1 }, 1); } if (moveTo(e, e.tx, e.ty, S.run, dt) || G.time > e.fleeT) { e.state = 'wander'; e.wait = 2; } return; }
  }
  if (e.mood > 0 && e.sp !== 'croc') { face(e, p, dt, 3); if (e.mood > 1) { e.noiseT = (e.noiseT || 0) - dt; if (e.noiseT <= 0) { e.noiseT = R(1.1, 2); say(e.sp === 'edmonto' ? 'honk' : e.sp === 'trex' ? 'growl' : 'snort', e, 1); if (sizeOf(e) > 16) { say('stamp', e, .9); ui.burst(e.x, e.y, .1, { n: 5, color: '#8a7a5a', spread: 1.2, up: .8, size: .08 }); } } } return; }
  if (e.court) return thinkSuitor(e, dt, d);
  if ((e.sp === 'raptor' && e.leader || e.tag === 'male' || e.sp === 'trood') && G.time > e.hungerT) { // they hunt each other too
    const c = nearCarcass(e, 300); e.hungerT = G.time + R(50, 140);
    if (c) { for (const o of groupOf(e)) { o.state = 'eat'; o.meal = c; o.eatT = G.time + 30; } return; }
    const ok = e.sp === 'raptor' ? ['thesc', 'mesodma', 'didel'] : e.sp === 'trood' ? ['mesodma'] : ['edmonto', 'pachy', 'thesc']; let best = null, bd = S.sense; for (const o of G.ents) if (!o.dead && ok.includes(o.sp) && o.scale < 1) { const q = dist(o, e); if (q < bd) { bd = q; best = o; } }
    if (best) { for (const o of groupOf(e)) aggro(o, best, 22); flee(best, e, 8); return; }
  }
  if (e.g && !e.leader) {
    const L = groupOf(e).find(o => o.leader); if (!L) { e.leader = true; return; }
    if (!e.off) e.off = [(G.rng() - .5) * 50, (G.rng() - .5) * 50]; const k = S.sz < 6 ? .3 : 1, tx = L.x + e.off[0] * k, ty = L.y + e.off[1] * k; if (Math.hypot(tx - e.x, ty - e.y) > 8) moveTo(e, tx, ty, S.speed * 1.2, dt); else e.moving = false; return;
  }
  e.wait -= dt; if (e.wait > 0) { e.moving = false; return; }
  if (moveTo(e, e.tx, e.ty, S.speed * (S.diet === 'plants' ? .8 : 1), dt)) { const graze = S.diet === 'plants'; e.wait = graze ? R(6, 14) : R(1, 6); pickWander(e, e.home ? 300 : S.sz < 6 ? 60 : graze ? 110 : 170, e.home); }
}
export function nearCarcass(e, r) { let best = null, bd = r; for (const o of G.ents) if (o.sp === 'carcass' && !o.dead && o.meat > 5) { const d = dist(o, e); if (d < bd) { bd = d; best = o; } } return best; }

// What prey can see of you. They see badly behind them, and a low, slow shape hardly at all.
// When one lifts its head, stand still: it settles. Keep walking, and it runs.
function eyes(e, vis) { const p = G.p, off = Math.abs(wrap(angTo(e, p) - e.dir)); return vis * (off > 2 ? .5 : off > 1.2 ? .8 : 1) * (p.crouch ? .62 : 1); }
function spook(e, d, see, near, dt, max) { // returns true when it has had enough
  const p = G.p; if (d < near) return true; if (d > see) { e.mood = 0; e.fuse = Math.max(0, e.fuse - dt * .5); return false; }
  if (!e.mood && p.crouch) { e.headT = G.time + 1; if (!G.F.toldFreeze) { G.F.toldFreeze = 1; toast('It has lifted its head. Keep still until it settles.'); } } e.mood = 1; e.alertT = G.time + .6;
  if (p.moving || !p.crouch) e.fuse += dt * (d < see * .55 ? 2.2 : 1) * (p.sprint ? 2.5 : p.crouch ? .7 : 1.2); else e.fuse -= dt * .9; if (e.fuse <= 0) { e.fuse = 0; e.mood = 0; e.numb = G.time + 5; } return e.fuse > max;
}

// Four times a second: does it see or smell you, and what does it make of you?
function perceive(e, d, dt) {
  const S = SPECIES[e.sp], p = G.p, F = G.F, st = F.stage, ps = pSize(), ratio = ps / sizeOf(e);
  if (['leave', 'fight', 'flee', 'stalk', 'confront', 'raid', 'search', 'stampede'].includes(e.state)) return;
  const calm = e.calm > G.time, vis = visibility();
  if (e.sp === 'croc') { if (!calm && d < 120 && (inWater(p.x, p.y) || p.drinking) && !(momNear() && st === 0 && chance(.7))) { aggro(e, 'player', 11); e.nextMv = G.time + R(1.1, 2.2); G.crocWarn = e; } return; }
  if ((e.numb || 0) > G.time && p.crouch && d > 12) return; // it has just looked you over and decided you are nothing
  if (e.sp === 'mesodma') { if (d < 100 * eyes(e, vis)) { flee(e, p, 4); say('squeak', e, .7); } return; }
  if (e.sp === 'didel') { if (G.night && st === 0 && !calm && d < 70 && !momNear()) return void aggro(e, 'player', 14); if (d < 75 * eyes(e, vis)) flee(e, p, 4); return; }
  if (e.sp === 'thesc') { const v = eyes(e, vis); if (spook(e, d, 150 * v, 30 * v, dt, 1.5)) { say('squeak', e, .8); flee(e, p, R(5, 8)); } return; }
  if (e.sp === 'trood' || e.sp === 'raptor') {
    const sees = d < S.sense * vis * (G.night ? 1.4 : 1), nose = smells(e, d); if (!sees && !nose || calm) return;
    const bold = e.sp === 'trood' ? st === 0 || st === 1 && G.night : ratio < 1.9 || ratio < 3.2 && (p.hp < 50 || has('bleeding'));
    if (!bold || momNear() && chance(.93)) { if (d < 150 * vis && ratio > 1.6) { flee(e, p, 6); soothe(e, 20); } return; }
    if (d > 230) { if (e.leader && chance(.1)) startStalk(e); } else if (chance(.35)) startConfront(e); return;
  }
  const w = WARY[e.sp]; if (!w) return;
  if (bigRex(e) && st === 0) { e.fuse = 0; e.mood = 0; return; } // a hatchling is beneath a grown rex's notice
  if (e.tag === 'male' && st >= 1 && !calm && nearMine(e)) return void startConfront(e);
  const young = groupOf(e).some(o => o.calf) ? 1.45 : 1, see = w.see * vis * 1.25, warn = w.warn * e.nerve * young * Math.min(1.3, .45 + vis * .75) + ps * .35, hit = w.hit * young * Math.min(1.2, .5 + vis * .6) + ps * .3 + sizeOf(e) * .2;
  // big enough to eat them: the herd runs, but the ones you corner fight
  if (e.sp === 'edmonto' && ratio > .62 || e.sp === 'pachy' && ratio > 1.7) { if (d < hit) { if (!e.calf) aggro(e, 'player', 7); for (const o of groupOf(e)) if (o !== e) flee(o, p, 7, true); } else { const v = eyes(e, 1); if (spook(e, d, see * v * (calm ? .5 : 1), see * v * .22, dt, 2.2)) { say('honk', e, 1); flee(e, p, R(6, 9)); } } return; }
  if (e.tag === 'male' && st === 1 && !G.play && d < see * .8 && !calm) { if (chance(.12)) return void startConfront(e); }
  if (calm) { if (d < hit * .7 && p.sprint) e.calm = 0; e.mood = 0; return; }
  if (d < hit) { e.fuse += dt * 2.5; e.mood = 2; } else if (d < warn) { const closing = (p.vx * (e.x - p.x) + p.vy * (e.y - p.y)) / Math.max(1, d); const near = clamp(1 - (d - hit) / Math.max(1, warn - hit), 0, 1); e.fuse += dt * (closing > .3 ? .7 + near * 1.1 : closing < -.3 ? -.8 : .25 + near * .6) * (p.sprint ? 1.7 : 1); if (!F.toldWarn) { F.toldWarn = 1; toast('It is warning you. Back off, or be ready to fight.'); } e.fuse = Math.max(0, e.fuse); e.mood = 2; G.quiet = 0; e.alertT = G.time + 3; }
  else { e.mood = d < see ? 1 : 0; if (e.mood) e.alertT = G.time + 1; e.fuse = Math.max(0, e.fuse - dt); }
  if (e.fuse > w.fuse * e.nerve) { e.fuse = 0; if (e.sp === 'trex') return void aggro(e, 'player', 40); provoke(e, 'player'); if (e.state !== 'fight' && !e.calf) aggro(e, 'player', 22); }
}
const nearMine = e => { const F = G.F; return F.home && Math.hypot(e.x - F.home.x, e.y - F.home.y) < 190; };

// ---- they come out into the open and look you over. Face them and they hesitate. Turn away, and they chase.
export function startConfront(e) {
  const p = G.p; if (G.carry) return; const first = !G.ents.some(o => o.state === 'confront');
  for (const o of groupOf(e)) { if (o.dead || o.state === 'fight') continue; o.state = 'confront'; o.target = 'player'; o.conT = 0; o.away = 0; o.mood = 2; o.conMax = R(5, 10); o.stalking = 0; }
  G.quiet = 0; if (p.asleep) wake(); say(sizeOf(e) > 14 ? 'roar' : 'click', e, 1); if (first) ui.tell(e);
}
function confront(e, dt, d) {
  const p = G.p, S = SPECIES[e.sp], big = sizeOf(e) > 25; if (G.carry || e.calm > G.time) { e.state = 'wander'; e.mood = 0; return; }
  if (momNear() && sizeOf(e) < 30 && chance(dt * .5)) { flee(e, findTag('mother'), 8); soothe(e, 60); return; }
  if (d > 420) { e.state = 'wander'; e.mood = 0; soothe(e, 15); return; }
  const ring = contact(e, p) + (big ? 48 : 30) + (e.id % 3) * 6, a = angTo(p, e) + (big ? 0 : (e.id % 2 ? 1 : -1) * (.25 + (e.id % 3) * .2));
  if (d > ring + 8) { e.running = d > ring + 70; moveTo(e, p.x + Math.cos(a) * ring, p.y + Math.sin(a) * ring, e.running ? S.run * .7 : S.speed * 1.6, dt); } else { if (!big && chance(.02)) e.sway = G.rng() - .5; const q = angTo(p, e) + .25 * (e.id % 2 ? 1 : -1); moveTo(e, p.x + Math.cos(q) * ring, p.y + Math.sin(q) * ring, S.speed * .8, dt); }
  if (d < ring + 80) e.dir += wrap(angTo(e, p) - e.dir) * Math.min(1, dt * 9);
  e.noiseT = (e.noiseT || 0) - dt; if (e.noiseT <= 0) { e.noiseT = R(1.4, 2.8); say(big ? 'growl' : 'click', e, 1); }
  if (d > ring + 60) return;
  e.conT += dt; const leaving = (p.vx * (p.x - e.x) + p.vy * (p.y - e.y)) / Math.max(1, d) > .35, blind = Math.abs(relAngle(e)) > 1.5;
  if (leaving) e.away += dt * (p.sprint ? 3 : 1.6); else if (blind) e.away += dt * .9; else e.away = Math.max(0, e.away - dt);
  if (e.away > 1 || e.conT > e.conMax || p.hp < 25 && e.conT > 2) pack(e, 'player', 50);
}
// ✕ near something hostile: hold your ground and bluff. Size, health and numbers decide it.
export function stareDown(e) {
  const p = G.p, F = G.F, all = groupOf(e).filter(o => dist(o, p) < 200), his = sizeOf(e) * (.4 + .6 * e.hp / e.maxHp) * (1 + .3 * (all.length - 1)) * R(.65, 1.15), fam = G.ents.filter(o => kin(o) && !o.dead && dist(o, p) < 90).reduce((s, o) => s + sizeOf(o) * .7, 0), mine = (pSize() + fam) * (.4 + .6 * p.hp / 100) * R(.75, 1.3);
  G.punch = .6; G.shake = Math.max(G.shake, .2); play(stage() < 2 ? 'hiss' : 'roar', 0, 1); if (G.time < (e.stareT || 0)) return; e.stareT = G.time + 4;
  if (mine > his) { const beaten = e.tag === 'male' && e.court; flee(e, p, 8); soothe(e, 110); if (beaten) { e.state = 'leave'; e.court = null; } toast(all.length > 1 ? 'They lose their nerve.' : 'It loses its nerve.'); }
  else { toast('It is not impressed.'); pack(e, 'player', 45); e.nextMv = G.time + .3; }
}
// ✕ near a calm plant-eater: walk up and let it smell you
function greet(e) {
  const p = G.p, S = SPECIES[e.sp], ok = chance((e.sp === 'edmonto' ? .75 : e.sp === 'ankylo' ? .55 : .35) * (p.crouch ? 1.2 : 1) * (pSize() > 24 ? .4 : 1) * (2 - e.nerve)); e.headT = G.time + 2; say('snort', e, .8);
  if (ok) { soothe(e, 45); G.F.herdT = G.time + 45; G.F.herdId = e.g || e.id; toast(groupOf(e).length > 2 ? 'It breathes you in. The herd lets you stay.' : 'It breathes you in, and goes back to feeding.'); } else { e.fuse = 9; e.calm = 0; provoke(e, 'player'); aggro(e, 'player', 18); }
}

// ---- stalking: follow your trail, creep close, strike from behind
export function startStalk(e) { if (!e) return; const sc = smells(e, dist(e, G.p)) ? 1 : 0; for (const o of groupOf(e)) { if (o.state === 'fight') continue; o.state = 'stalk'; o.stalkEnd = G.time + 130; o.seenT = 0; o.calm = 0; o.scented = sc; o.search = 0; o.mood = 0; } }
function endStalk(e, why) { for (const o of groupOf(e)) { if (o.state === 'stalk') o.state = 'wander'; o.calm = G.time + 45; } if (why) toast(why); }
function stalk(e, dt, d) {
  const S = SPECIES[e.sp], p = G.p; if (G.time > e.stalkEnd || e.calm > G.time || G.carry) return endStalk(e);
  if (e.scented && raining()) { e.scented = 0; if (d > 120) return endStalk(e, 'The rain has hidden your trail from something.'); }
  let tx, ty; if (d < 170) { tx = p.x; ty = p.y; if (d > 45) { const a = p.yaw + Math.PI + (e.id % 3 - 1) * .8; tx += Math.cos(a) * 35; ty += Math.sin(a) * 35; } } else { const c = G.trail[Math.max(0, G.trail.length - 4)] || p; tx = c.x; ty = c.y; if (inWater(tx, ty) && !e.scented) { e.cold = (e.cold || 0) + dt; if (e.cold > 6) return endStalk(e, 'Something has lost your trail at the water.'); } }
  if (e.g && !e.leader && e.off) { tx += e.off[0] * .6; ty += e.off[1] * .6; }
  if (p.hidden && d < 150 && !smells(e, d)) { e.search = (e.search || 0) + dt; tx = p.x + Math.sin(G.time * .5 + e.id) * 80; ty = p.y + Math.cos(G.time * .4 + e.id) * 80; if (e.search > 12) return endStalk(e, 'Something that was hunting you has given up.'); }
  e.creep = d < 320; moveTo(e, tx, ty, d > 320 ? S.run * .55 : d > 150 ? S.speed * 1.4 : S.speed * .9, dt);
  if (momNear() && d < 200 && chance(dt * .25)) return endStalk(e);
  if (inView(e, d) && !(p.hidden && d > 70)) { e.seenT += dt; if (e.seenT > 1.2) { startConfront(e); if (!G.F.toldSpotted) { G.F.toldSpotted = 1; toast('It knows you have seen it.'); } return; } }
  if (d < contact(e, p) + 26 && (!inView(e, d, 1.1) || p.resting)) { pack(e, 'player', 45); e.nextMv = 0; toast('Ambush!'); }
}

/* =============== fish =============== */
function thinkFish(e, dt, d) {
  const S = SPECIES[e.sp], p = G.p; e.running = false;
  if (e.jump) { e.jump.t += dt; const j = e.jump; e.hop = Math.sin(Math.PI * Math.min(1, j.t / .8)) * (e.sp === 'gar' ? .75 : .5); const x = e.x + Math.cos(e.dir) * 7 * dt, y = e.y + Math.sin(e.dir) * 7 * dt; if (canWalk(e, x, y)) { e.x = x; e.y = y; } if (j.t >= .8) { e.jump = null; e.hop = 0; ui.ripple(e.x, e.y, e.sp === 'gar' ? 2.2 : 1.2); if (d < 220) { say('splash', e, .5); ui.burst(e.x, e.y, 0, { n: 8, color: '#cfe4e6', spread: .6, up: 1.6, size: .04 }); } } return; }
  if (d < 260) { if (chance(dt * .035)) { e.jump = { t: 0 }; ui.ripple(e.x, e.y, 1); return; } if (chance(dt * .22)) ui.ripple(e.x, e.y, e.sp === 'gar' ? 1.1 : .6); }
  if (e.state === 'flee') { e.running = true; if (moveTo(e, e.tx, e.ty, S.run, dt) || G.time > e.fleeT) e.state = 'wander'; return; }
  if (d < 34 + pSize() * .4 && (p.moving && !p.crouch) && inWater(p.x, p.y) && chance(dt * 3)) { flee(e, p, 1.6); return; }
  e.wait -= dt; const L = e.leader ? e : groupOf(e).find(o => o.leader) || (e.leader = true, e);
  if (e.wait <= 0) { e.wait = R(1.5, 4); if (e === L) { if (d < 120 && !p.moving && inWater(p.x, p.y)) { e.tx = p.x + (G.rng() - .5) * 50; e.ty = p.y + (G.rng() - .5) * 50; } else pickWander(e, 60); } else { e.tx = L.x + (G.rng() - .5) * 26; e.ty = L.y + (G.rng() - .5) * 26; } }   // stand still and they drift back
  moveTo(e, e.tx, e.ty, S.speed * 1.4, dt);
}
// the water near you is never empty: some close enough to see, more further off
function stockRiver() {
  const p = G.p, heads = G.ents.filter(e => !e.dead && (e.sp === 'bowfin' || e.sp === 'gar') && e.leader), count = r => heads.filter(e => dist(e, p) < r).length;
  for (const e of G.ents) if (e.sp === 'bowfin' && dist(e, p) > 900) e.dead = 1;
  for (const [r0, r1, want] of [[22, 150, 2], [120, 430, 7]]) { if (count(r1) >= want) continue;
    for (let k = 0; k < 16; k++) { const a = G.rng() * 6.28, d = R(r0, r1), x = p.x + Math.cos(a) * d, y = p.y + Math.sin(a) * d, b = biomeAt(x, y).k; if (b === 'shallow' || b === 'swamp') { spawnGroup(chance(.3) ? 'gar' : 'bowfin', null, 0, [x, y]); break; } } }
}

/* =============== family =============== */
const HUNGRY = 60;
export const momNear = () => { const m = findTag('mother'); return !!m && m.state !== 'leave' && m.job !== 'fetch' && m.job !== 'return' && dist(m, G.p) < 150; };
export function defend(e, t) { if (!t || t.dead) return; e.job = 'defend'; aggro(e, t, 30); for (const o of groupOf(t)) if (o.state === 'confront' && chance(.7)) aggro(o, e, 25); if (t.state === 'fight' && t.target === 'player' && chance(.75)) t.target = e; }
const worst = (r, c = G.p) => G.ents.filter(o => threat(o) && dist(o, c) < r).sort((a, b) => dist(a, c) - dist(b, c))[0];
function kinEat(e, dt) {
  const c = e.meal; if (!c || c.dead || c.meat < 2 || e.food >= 94) { e.job = 'idle'; e.meal = null; return; }
  const r = sizeOf(e) * .36 + 4; if (dist(e, c) > r) { e.running = dist(e, c) > 90; moveTo(e, c.x, c.y, e.tag === 'chick' ? 9 : 10 + 14 * e.scale + (e.running ? 8 : 0), dt); return; }
  face(e, c, dt); const bite = Math.min(c.meat, (2.5 + 5 * e.scale) * dt); c.meat -= bite; e.food = Math.min(100, e.food + bite * (1 + 3 * (1 - e.scale))); if (c.meat <= 0) c.dead = 1;
}
function follow(e, dt, d, near, side) { const p = G.p; if (d > near + 8) { e.running = d > near + 45; moveTo(e, p.x - Math.cos(p.yaw) * near * .8 - Math.sin(p.yaw) * near * .6 * side, p.y - Math.sin(p.yaw) * near * .8 + Math.cos(p.yaw) * near * .6 * side, e.running ? 24 + p.growth * .06 : 7 + p.growth * .06, dt); } else e.moving = false; }
/* ---- family life: they have their own things to do ---- */
const near2 = (e, x, y, r) => Math.hypot(x - e.x, y - e.y) < r;
function spotNear(x, y, r0, r1) { for (let k = 0; k < 8; k++) { const a = G.rng() * 6.28, r = R(r0, r1), s = findSpot(x + Math.cos(a) * r, y + Math.sin(a) * r, landT, 4); if (s && !inWater(s[0], s[1])) return s; } return null; }
function setDo(e, k, secs, o = {}) { e.doing = k; e.doT = G.time + secs; e.act = null; e.nip = null; e.dpt = null; Object.assign(e, o); }
function sibLife(e, dt, d) {
  const p = G.p, n = nestPos(), m = findTag('mother'), base = m && dist(m, p) < 260 ? m : p, night = G.night;
  if (d > 170 && e.doing !== 'tag') setDo(e, 'tag', R(12, 20)); // you went off: catch up
  if (!e.doing || G.time > e.doT) {
    const free = allTag('sibling').filter(o => o !== e && !o.dead && o.job === 'idle' && o.doing !== 'tussle' && o.state !== 'fight' && dist(o, e) < 120 && !(G.play && G.play.s === o));
    const prey = !night && G.ents.find(o => !o.dead && !o.hidden && o.sp === 'mesodma' && dist(o, e) < 170);
    const k = weighted([['tag', night ? .4 : 2], ['poke', night ? 0 : 3], ['nap', night ? 5 : 1.2], ['tussle', free.length && !night ? 1.6 : 0], ['chase', prey ? 2.2 : 0], ['drink', G.waterSpot && e.water < 60 && !night ? 2 : 0]]);
    if (k === 'tussle') { const o = pick(free); setDo(e, 'tussle', R(7, 13), { pal: o }); setDo(o, 'tussle', e.doT - G.time, { pal: e }); say('chirp', e, .7); }
    else if (k === 'chase') { setDo(e, 'chase', 10, { prey }); flee(prey, e, 5, true); }
    else setDo(e, k, k === 'nap' ? R(18, 34) : k === 'drink' ? 14 : R(10, 20));
  }
  e.water = Math.max(0, (e.water ?? R(50, 90)) - dt * .12);
  const go = (x, y, v) => { e.act = null; e.running = v > 14; return moveTo(e, x, y, v + p.growth * .06, dt); };
  switch (e.doing) {
    case 'tag': return follow(e, dt, d, 13 + e.slot * 5 + pSize() * .5, e.slot % 2 ? 1 : -1);
    case 'poke': { // nose about near the family: a few steps, then head down to sniff
      if (!e.dpt) { e.dpt = spotNear(base.x, base.y, 10, 60) || [e.x, e.y]; e.dwell = R(2, 5); }
      if (!near2(e, e.dpt[0], e.dpt[1], 5)) return void go(e.dpt[0], e.dpt[1], 7);
      e.moving = false; e.act = 'sniff'; e.dwell -= dt; if (chance(dt * .25)) say('sniff', e, .4); if (e.dwell <= 0) e.dpt = null; return; }
    case 'nap': { const t = m && dist(m, p) < 400 ? m : { x: n.x, y: n.y }, a = e.slot * 2.1; const x = t.x + Math.cos(a) * 12, y = t.y + Math.sin(a) * 12;
      if (!near2(e, x, y, 5)) return void go(x, y, 8); e.moving = false; e.act = 'rest'; return; }
    case 'drink': { const w = G.waterSpot; if (!w) return setDo(e, null, 0); if (!near2(e, w[0], w[1], 8)) return void go(w[0], w[1], 9); e.moving = false; e.act = 'drink'; e.water = Math.min(100, e.water + dt * 10); if (e.water > 97) setDo(e, null, 0); return; }
    case 'chase': { const q = e.prey; if (!q || q.dead) return setDo(e, null, 0); const dq = dist(e, q);
      if (dq > 200) return setDo(e, null, 0); if (dq < contact(e, q) + 1.5) { q.dead = 1; say('squeak', q, .8); say('chirp', e, 1); const c = carcass(q.x, q.y, SPECIES.mesodma.meat || 2, 'mesodma'); e.job = 'eat'; e.meal = c; e.food = Math.max(0, (e.food || 50) - 20); setDo(e, null, 0); if (dist(e, p) < 120 && !G.F.toldSibHunt) { G.F.toldSibHunt = 1; toast('Your sibling has caught something.'); } return; }
      e.act = null; e.running = true; moveTo(e, q.x, q.y, 22 + p.growth * .06, dt); return; }
    case 'tussle': { const o = e.pal; if (!o || o.dead || o.doing !== 'tussle' || o.pal !== e || o.job !== 'idle' || o.headT > G.time) return setDo(e, null, 0); const dd = dist(e, o), ring = contact(e, o) + 5;
      if (e.nip) { e.nip.t += dt; if (e.nip.t > .5 && e.nip.t < .8) { const a = angTo(e, o); if (canWalk(e, e.x + Math.cos(a) * 30 * dt, e.y + Math.sin(a) * 30 * dt)) { e.x += Math.cos(a) * 30 * dt; e.y += Math.sin(a) * 30 * dt; } e.moving = true; } if (e.nip.t > .8) { e.nip = null; if (dist(e, o) < ring) { say('chirp', o, .6); o.hurtT = G.time; const b = angTo(e, o); if (canWalk(o, o.x + Math.cos(b) * 4, o.y + Math.sin(b) * 4)) { o.x += Math.cos(b) * 4; o.y += Math.sin(b) * 4; } } } else face(e, o, dt, 10); return; }
      if (dd > ring + 8) return void go(o.x, o.y, 16); const a = angTo(o, e) + .9 * dt * (e.slot % 2 ? 1 : -1); go(o.x + Math.cos(a) * ring, o.y + Math.sin(a) * ring, 10); e.dir += wrap(angTo(e, o) - e.dir) * Math.min(1, dt * 8);
      if (chance(dt * .7)) e.nip = { t: 0 }; return; }
  }
  follow(e, dt, d, 13 + e.slot * 5 + pSize() * .5, e.slot % 2 ? 1 : -1);
}
function momLife(e, dt, d) {
  const p = G.p, n = nestPos(), S = SPECIES.trex, hx = n.x + 24, hy = n.y - 12, night = G.night;
  if (!e.doing || G.time > e.doT) {
    const k = night ? 'rest' : weighted([['watch', 3], ['patrol', 2.5], ['rest', 1.6], ['tend', 1.4], ['drink', G.waterSpot && Math.hypot(G.waterSpot[0] - n.x, G.waterSpot[1] - n.y) < 330 && (e.water ?? 70) < 55 ? 3 : 0]]);
    setDo(e, k, k === 'patrol' ? R(25, 40) : k === 'rest' ? R(20, 40) : k === 'drink' ? 30 : R(10, 18));
  }
  e.water = Math.max(0, (e.water ?? R(55, 90)) - dt * .1);
  const go = (x, y, v) => { e.act = null; e.running = false; return moveTo(e, x, y, v, dt); };
  switch (e.doing) {
    case 'watch': if (!near2(e, hx, hy, 10)) return void go(hx, hy, S.speed * 1.4); e.moving = false; e.act = 'watch'; return;
    case 'rest': if (!near2(e, hx, hy, 10)) return void go(hx, hy, S.speed * 1.2); e.moving = false; e.act = 'rest'; if (chance(dt * .05)) say('mother', e, .25); return;
    case 'tend': if (!near2(e, n.x + 6, n.y - 6, 12)) return void go(n.x + 6, n.y - 6, S.speed); e.moving = false; e.act = 'dig'; face(e, n, dt, 2);
      e.digT = (e.digT || 0) - dt; if (e.digT <= 0) { e.digT = R(.8, 1.6); ui.burst(n.x, n.y, .1, { n: 5, color: '#5c4630', spread: 1.4, up: 1.2, size: .08 }); if (dist(e, p) < 200) say('rustle', e, .6); } return;
    case 'patrol': { if (!e.dpt) { e.dpt = spotNear(n.x, n.y, 40, 95) || [hx, hy]; e.dwell = R(3, 7); e.pact = chance(.5) ? 'sniff' : 'watch'; }
      if (!near2(e, e.dpt[0], e.dpt[1], 8)) return void go(e.dpt[0], e.dpt[1], S.speed * .9);
      e.moving = false; e.act = e.pact; e.dwell -= dt; if (chance(dt * .15)) say('sniff', e, .5); if (e.dwell <= 0) e.dpt = null; return; }
    case 'drink': { const w = G.waterSpot; if (!w) return setDo(e, null, 0); if (!near2(e, w[0], w[1], 12)) return void go(w[0], w[1], S.speed * 1.5);
      e.moving = false; e.act = 'drink'; e.water = Math.min(100, e.water + dt * 6); if (e.water > 97) setDo(e, 'watch', R(8, 14)); return; }
  }
  if (!near2(e, hx, hy, 10)) go(hx, hy, S.speed * 1.4); else face(e, p, dt, 1.5);
}
function thinkSib(e, dt, d) {
  e.act = null;
  const p = G.p, F = G.F, want = pScale() * [.95, .85, 1.04][e.slot % 3]; if (Math.abs(e.scale - want) > .004) { const k = e.hp / e.maxHp; e.scale = want; e.maxHp = bodyHp('trex', want); e.hp = e.maxHp * k; }
  if (e.state === 'fight') return fight(e, dt); if (e.state === 'flee') { e.running = true; if (moveTo(e, e.tx, e.ty, 26, dt) || G.time > e.fleeT) e.state = 'wander'; return; }
  if (G.carry) { const m = G.carry.by; if (dist(e, m) > 34) { e.running = true; moveTo(e, m.x, m.y, 32, dt); } else e.moving = false; return; }
  if (e.job === 'play') return thinkPlay(e, dt); if (e.job === 'eat') return kinEat(e, dt);
  if (e.job === 'come') { if (d < 16 + pSize()) e.job = 'idle'; else { e.running = true; moveTo(e, p.x, p.y, 26 + p.growth * .12, dt); } return; }
  if (p.eating && e.food < HUNGRY && dist(e, p.eating) < 90) { e.job = 'eat'; e.meal = p.eating; return; }
  if (e.headT > G.time) { if (e.cuddle > G.time && dist(e, p) > contact(e, p) + 3) { e.running = false; moveTo(e, p.x, p.y, 9 + p.growth * .1, dt); } else face(e, p, dt); return; }
  if (p.asleep) { follow(e, dt, d, 9 + e.slot * 3, e.slot % 2 ? 1 : -1); return; }
  // juveniles drift apart: a little further off each day
  if (F.stage === 1 && F.claw && G.time > (G.sibRoamT || 0)) {
    if (!e.roam || G.time > e.roamT) { e.roamT = G.time + R(25, 60); const back = chance(.3), a = G.rng() * 6.28, r = back ? 60 : R(180, 520), s = findSpot(p.x + Math.cos(a) * r, p.y + Math.sin(a) * r, landT, 10); e.roam = s || [e.x, e.y]; }
    if (Math.hypot(e.roam[0] - e.x, e.roam[1] - e.y) > 10) moveTo(e, e.roam[0], e.roam[1], 10, dt); else e.moving = false; return;
  }
  sibLife(e, dt, d);
}
function thinkMother(e, dt, d) {
  e.act = null;
  const S = SPECIES.trex, p = G.p, F = G.F, n = nestPos();
  if (G.carry && G.carry.by === e) { if (moveTo(e, G.carry.to[0], G.carry.to[1], S.speed * 1.9, dt)) dropPlayer(); return; }
  if (e.state === 'fight') return fight(e, dt); if (e.state === 'flee') { e.state = 'wander'; }
  if (e.job === 'defend') e.job = 'idle'; e.hp = Math.min(e.maxHp, e.hp + 2 * dt);
  e.scanT = (e.scanT || 0) - dt; if (e.scanT <= 0) { e.scanT = .5; if (!['fetch', 'return'].includes(e.job) && d < 300) { const t = worst(190); if (t && chance(.8)) { say('roar', e, 1); return defend(e, t); } } }
  switch (e.job) {
    case 'eat': return kinEat(e, dt);
    case 'come': e.running = d > 60; if (d < 42) { e.job = 'idle'; e.homeT = G.time + 6; } else moveTo(e, p.x, p.y, e.running ? S.run * .9 : S.speed, dt); return;
    case 'pickup': e.running = d > 60; if (d < reach(e) * .8 || moveTo(e, p.x, p.y, d > 60 ? S.run * .9 : S.speed * 1.5, dt)) startCarry(e, e.next === 'water' ? G.waterSpot : [n.x + 6, n.y + 4]); return;
    case 'guard': face(e, p, dt); if (p.drinking && p.water < 97) e.jobT = Math.max(e.jobT, G.time + 4); if (G.time > e.jobT || d > 200 || p.water > 97) { e.job = 'pickup'; e.next = 'nest'; if (d > 60 || !nearWater(p.x, p.y, 4)) e.job = 'idle'; } return;
    case 'fetch': if (!e.fpt) e.job = 'idle'; else if (moveTo(e, e.fpt[0], e.fpt[1], S.speed * 2.4, dt)) { if (!e.jobT) e.jobT = G.time + R(6, 14); if (G.time > e.jobT) { e.job = 'return'; e.carrying = 1; e.fpt = null; e.jobT = 0; } } return;
    case 'return': if (moveTo(e, n.x + 12, n.y - 8, S.speed * 2.2, dt) || Math.hypot(e.x - n.x - 12, e.y - n.y + 8) < 22) { e.carrying = 0; e.job = 'idle'; e.food = Math.min(100, (e.food || 0) + 40); carcass(n.x + 9, n.y + 13, 70, 'thesc').known = 1; toast('Your mother has brought food to the nest.'); say('mother', e, 1); } return;
  }
  if ((p.food < 50 || e.begged) && G.time > (e.fedT || 0) && !nearCarcass(n, 120) && !G.night) return startFetch(e);
  if (d > (G.night ? ROAM_NIGHT : ROAM) && G.time > (e.retrT || 0) && d < 1400) { e.job = 'pickup'; e.next = 'nest'; e.retrT = G.time + 40; if (d < 900) toast(G.night ? 'It is dark. Your mother is coming for you.' : 'You have gone too far. Your mother is coming.'); return; }
  if (e.headT > G.time || e.homeT > G.time) { face(e, p, dt); return; }
  momLife(e, dt, d);
}
function startFetch(m) {
  const F = G.F, a0 = G.rng() * 6.28; let pt = null; for (let k = 0; k < 10 && !pt; k++) { const b = a0 + k * .7, x = m.x + Math.cos(b) * 260, y = m.y + Math.sin(b) * 260; if (biomeAt(x, y).pass && !inWater(x, y)) pt = [x, y]; }
  if (!pt) { m.fedT = G.time + 30; return; } m.job = 'fetch'; m.fpt = pt; m.jobT = 0; m.fedT = G.time + 95; m.begged = 0; toast('Your mother goes to hunt. The nest is unguarded.');
  if (chance(.6)) { const n = nestPos(), s = findSpot(n.x + Math.cos(a0 + 3) * 330, n.y + Math.sin(a0 + 3) * 330, landT, 10); if (s) { const t = ent('trood', s[0], s[1]); G.later.push([R(4, 12), () => startStalk(t)]); } }
}
function startCarry(m, to) { if (!to) { m.job = 'idle'; return; } m.job = 'carry'; G.carry = { by: m, to }; G.timeScale = 3; const p = G.p; p.crouch = false; p.eating = null; p.drinking = false; p.busy = null; endPlay(); play('mother', 0, .5); if (!G.F.carried) { G.F.carried = 1; log('Your mother carried you in her jaws.', true); } }
function dropPlayer() { const m = G.carry.by, p = G.p, x = m.x + Math.cos(m.dir) * 16, y = m.y + Math.sin(m.dir) * 16; if (biomeAt(x, y).pass) { p.x = x; p.y = y; } G.carry = null; G.timeScale = 1; m.job = m.next === 'water' ? 'guard' : 'idle'; m.jobT = G.time + 28; m.retrT = G.time + 20; if (m.next === 'water') toast('She stands over you while you drink.'); }

/* ---- females, rivals, a mate ---- */
function thinkFemale(e, dt, d) {
  const p = G.p, S = SPECIES.trex, F = G.F, st = F.stage; e.pt = (e.pt ?? 0) - dt;
  if (st < 2) { if (e.pt <= 0) { e.pt = .25; perceive(e, d, .25); } if (e.state === 'fight') return; if (e.mood > 0) { face(e, p, dt, 3); return; } }
  else {
    if (d < 420 && !e.met) { e.met = 1; toast(`A female. Call to her (${ui.keyName('food')}).`); if (chance(.75)) { const a = G.rng() * 6.28, s = findSpot(e.x + Math.cos(a) * 240, e.y + Math.sin(a) * 240, landT, 12); const m = s && spawnMale(s, { scale: clamp(pScale() * R(.88, 1.1), .6, 1.08) }); if (m) { m.court = e; m.calm = 0; G.later.push([7, () => { if (!m.dead && m.court) { toast('Another male has found her too.'); say('boom', m, 1); } }]); } } }
    if (e.rival >= 100) { const m = allTag('male').find(o => o.court === e); for (const o of [e, m]) if (o) { o.state = 'leave'; o.slow = 1; o.court = null; o.mood = 0; } toast('She has chosen the other male. They walk away together.'); return; }
    e.interest = Math.max(0, e.interest - dt * .25); if (e.headT > G.time) { face(e, p, dt); return; }
    if (e.interest > 25 && d < 300) { if (d > contact(e, p) + 12) moveTo(e, p.x, p.y, S.speed * 1.3, dt); else face(e, p, dt); return; }
  }
  e.wait -= dt; if (e.wait > 0) { e.moving = false; return; } if (moveTo(e, e.tx, e.ty, S.speed * .8, dt)) { e.wait = R(3, 8); pickWander(e, 140); }
}
function thinkSuitor(e, dt, d) { // a rival courting the same female
  const f = e.court, p = G.p; if (!f || f.dead || f.tag !== 'female' || f.state === 'leave') { e.court = null; return; }
  const df = dist(e, f), dp = dist(p, f); if (df > 40) { e.running = df > 120; moveTo(e, f.x, f.y, e.running ? SPECIES.trex.run * .6 : 9, dt); } else face(e, d < 150 ? p : f, dt);
  if (df < 120) { f.rival += dt * 1.1; e.callT = (e.callT || 3) - dt; if (e.callT <= 0) { e.callT = R(5, 9); say('croon', e, 1); e.headT = G.time + 1; } }
  if (dp < 120 && d < 175) { e.fuse += dt; e.mood = 2; if (chance(dt * .5)) say('roar', e, 1); if (e.fuse > 6 * e.nerve) { e.fuse = 0; aggro(e, 'player', 60); } } else { e.fuse = Math.max(0, e.fuse - dt * .5); e.mood = 0; }
}
export function woo(e, n) {
  const F = G.F; if (allTag('male').some(m => m.court === e && m.state !== 'flee' && dist(m, e) < 130)) { n *= .35; if (!F.toldRival) { F.toldRival = 1; toast('She is watching both of you. Drive the other male off.'); } }
  if (nearCarcass(e, 80)) n *= 1.6; e.interest += n; e.headT = G.time + 1.8; G.later.push([.7, () => say('croon', e, 1)]);
  if (e.interest >= 100) { e.tag = 'mate'; e.job = 'idle'; e.state = 'wander'; e.food = 60; F.hasMate = 1; G.raidT = G.time + 80; for (const m of allTag('male')) if (m.court === e) m.court = null; log('Found a mate on day ' + day() + '.', true); goalAdd('mate'); G.later.push([5, () => toast(F.home ? 'She follows you to your nest.' : 'She follows you. Find soft ground away from water and scrape out a nest.')]); }
}
function thinkMate(e, dt, d) {
  const p = G.p, F = G.F, h = F.home, S = SPECIES.trex; if (e.state === 'fight') return fight(e, dt); if (e.state === 'flee') { e.running = true; if (moveTo(e, e.tx, e.ty, S.run * .8, dt) || G.time > e.fleeT) e.state = 'wander'; return; }
  if (e.job === 'eat') return kinEat(e, dt); if (e.job === 'defend') e.job = 'idle';
  e.scanT = (e.scanT || 0) - dt; if (e.scanT <= 0) { e.scanT = .6; const t = worst(150, e); if (t) return defend(e, t); if (e.food < HUNGRY) { const c = nearCarcass(e, 90); if (c) { e.job = 'eat'; e.meal = c; return; } } }
  if (e.headT > G.time) { face(e, p, dt); return; }
  if (e.job === 'come') { if (d < contact(e, p) + 14) e.job = 'idle'; else { e.running = d > 80; moveTo(e, p.x, p.y, e.running ? S.run * .7 : 10, dt); } return; }
  if (h && (F.clutch || F.chicks)) { const a = G.time * .02 + e.id, x = h.x + Math.cos(a) * 34, y = h.y + Math.sin(a) * 34; if (Math.hypot(x - e.x, y - e.y) > 14) moveTo(e, x, y, 8, dt); else e.moving = false; return; }
  follow(e, dt, d, contact(e, p) + 16, 1);
}
function thinkChick(e, dt, d) {
  const p = G.p, h = G.F.home || p; e.scale = Math.min(.24, e.scale + dt * .00012); e.maxHp = bodyHp('trex', e.scale); e.hp = Math.min(e.hp, e.maxHp);
  if (e.state === 'fight') { e.state = 'wander'; e.target = null; } if (e.state === 'flee') { e.running = true; if (moveTo(e, e.tx, e.ty, 15, dt) || G.time > e.fleeT) e.state = 'wander'; return; }
  if (e.food <= 0) { e.hp -= dt * .25; e.hurtT = G.time; if (e.hp <= 0) { kill(e); toast('One of your young has starved.'); return; } }
  if (e.job === 'eat') return kinEat(e, dt); const t = worst(70, e); if (t) { flee(e, t, 2, true); say('chirp', e, 1); return; }
  if (e.food < 88) { const c = nearCarcass(e, 70); if (c) { e.job = 'eat'; e.meal = c; return; } }
  if (e.food < 30 && chance(dt * .12)) say('chirp', e, .8);
  const c = d < 90 && Math.hypot(p.x - h.x, p.y - h.y) < 90 ? p : h; e.wait = (e.wait || 0) - dt; if (e.wait <= 0) { e.wait = R(2, 6); const a = G.rng() * 6.28, r = R(8, 30) + (c === p ? pSize() * .4 : 0); e.tx = c.x + Math.cos(a) * r; e.ty = c.y + Math.sin(a) * r; } moveTo(e, e.tx, e.ty, 5, dt);
}
// ---- something comes for your family. If you are not there, they face it alone.
export function startRaid(kind) {
  const F = G.F, h = F.home || findTag('mate') || G.p; if (G.raid) return; const a = G.rng() * 6.28, s = findSpot(h.x + Math.cos(a) * 290, h.y + Math.sin(a) * 290, landT, 14); if (!s) return;
  kind ||= F.stage === 3 ? weighted([['raptor', 4], ['male', 3], ['trood', 2]]) : weighted([['male', 4], ['raptor', 3]]);
  const g = kind === 'male' ? [spawnMale(s, { scale: clamp(pScale() * R(.9, 1.06), .7, 1.1) })] : spawnGroup(kind, null, 0, s, kind === 'raptor' ? 4 : 2); for (const o of g) { o.raid = 1; o.state = 'raid'; o.calm = 0; }
  G.raid = { g, t: G.time, near: 0 }; const far = Math.hypot(G.p.x - h.x, G.p.y - h.y) > 200; toast(far ? 'Your family is calling. Something is at the nest.' : { male: 'Another male is coming for your family.', raptor: 'Raptors are circling your family.', trood: 'Something small is creeping toward your young.' }[kind]); play('cry', panFor(h)[0], .9); G.quiet = 0;
}
function raidPrey(e) { const L = G.ents.filter(o => !o.dead && (o.tag === 'chick' || o.tag === 'mate')); return L.sort((a, b) => dist(a, e) * (a.tag === 'chick' ? .7 : 1) - dist(b, e) * (b.tag === 'chick' ? .7 : 1))[0]; }
function thinkRaid(e, dt, d) {
  const t = raidPrey(e), S = SPECIES[e.sp]; if (!t) { e.state = 'leave'; return; } e.after = 'raid';
  if (d < 70 && d < dist(e, t) * 1.2 && chance(dt * 1.2)) return aggro(e, 'player', 40); if (dist(e, t) < 60) return aggro(e, t, 40); e.running = true; moveTo(e, t.x, t.y, S.run * .55, dt);
}
function raidTick() {
  const r = G.raid, F = G.F; if (!r) return; const h = F.home || findTag('mate') || G.p; if (Math.hypot(G.p.x - h.x, G.p.y - h.y) < 260) r.near = 1;
  const live = r.g.filter(o => !o.dead && o.state !== 'leave' && o.state !== 'flee' && !(o.calm > G.time)); if (live.length && G.time - r.t < 150) return;
  for (const o of r.g) if (!o.dead) { o.raid = 0; o.state = 'leave'; } G.raid = null; G.raidT = G.time + R(75, 130); const left = findTag('mate') || allTag('chick').length;
  if (!left) return; if (!r.near) { toast('It is over. You were not there.'); return; } toast('They are gone. Your family is safe.'); goalAdd(F.stage === 3 ? 'defend' : 'protect');
}

/* =============== calls =============== */
const callName = () => G.F.stage < 2 ? 'help' : 'threaten';
export function call() {
  if (!G || G.mode !== 'play' || G.carry || G.time < (G.callCd || 0)) return; const p = G.p; if (p.asleep) wake(); G.callCd = G.time + 2.5; G.punch = .5; G.noiseT = G.time + 20;
  return G.F.stage < 2 ? callHelp() : threaten();
}
function callHelp() {
  const p = G.p, F = G.F, st = F.stage; play('cry', 0, 1); setTimeout(() => play('cry', 0, .8), 350); if (chance(G.night ? .3 : .12)) G.quiet += 25;
  const list = G.ents.filter(o => !o.dead && o.state !== 'leave' && o.state !== 'fight' && (o.tag === 'mother' && dist(o, p) < 950 || o.tag === 'sibling' && dist(o, p) < (st ? 240 : 600))).sort((a, b) => dist(a, p) - dist(b, p)), k = list[0];
  if (!k) { if (st || !findTag('mother')) toast('Nobody answers.'); return; }
  if (G.play && G.play.s === k) endPlay(); G.later.push([.6, () => say(k.tag === 'mother' ? 'mother' : 'chirp', k, 1)]); k.meal = null; k.headT = 0; const t = worst(320) || G.ents.filter(o => !o.dead && (o.sp === 'raptor' || o.sp === 'trood' || o.tag === 'male') && dist(o, p) < 170)[0];
  if (t) { k.job = 'defend'; defend(k, t); if (k.tag === 'sibling') for (const s of list) if (s !== k && s.tag === 'sibling' && dist(s, p) < 120) defend(s, t); } else k.job = 'come';
}
// subadults and adults do not ask for help
function threaten() {
  const p = G.p, F = G.F; play('roar', 0, 1); play('boom', 0, 1); G.shake = Math.max(G.shake, .5); p.sta = Math.max(0, p.sta - 12); ui.burst(p.x, p.y, .2, { n: 12, color: '#8a7a5a', spread: 2.4, up: .8, size: .08 }); G.callCd = G.time + 4;
  for (const e of [...G.ents]) {
    if (e.dead || e.sp === 'carcass' || kin(e) || swims(e) || e.state === 'leave') continue; const d = dist(e, p); if (d > 300 || e.g && !e.leader && groupOf(e).some(o => o.leader && dist(o, p) < 300)) continue;
    if (e.tag === 'female') { e.headT = G.time + 2; continue; }
    if (e.tag === 'male') { // a contest: who looks stronger?
      const mine = pScale() * (.35 + .65 * p.hp / 100) * (p.winded ? .7 : 1) * R(.82, 1.22) + (F.malesBeaten || 0) * .02, his = e.scale * (.35 + .65 * e.hp / e.maxHp) * R(.82, 1.22) * (e.hp > e.maxHp * .72 ? 1.5 : 1); e.headT = G.time + 1;
      if (mine > his) { toast('He backs down.'); e.court = null; e.state = 'leave'; e.target = null; e.mv = null; e.mood = 0; F.malesBeaten = (F.malesBeaten || 0) + 1; say('growl', e, .6); } else { if (e.state !== 'fight') toast('He answers the threat.'); say('roar', e, 1); aggro(e, 'player', 60); } continue; }
    const r = pSize() / sizeOf(e); if (e.sp === 'trike' || e.sp === 'ankylo') { if (d < 170) { if (r > 1.25 && e.hp < e.maxHp * .7 && chance(.6)) { flee(e, p, 7); soothe(e, 40); } else aggro(e, 'player', 25); } continue; }
    if (r > 1.1 * (e.sp === 'raptor' ? 1.6 : 1) || chance(.3)) { flee(e, p, 8); if (SPECIES[e.sp].diet === 'meat') soothe(e, 60); }
  }
}
// second call: food when you are a baby, a mate when you are grown. In between there is nobody to feed.
export function call2() {
  if (!G || G.mode !== 'play' || G.carry || G.time < (G.callCd || 0)) return; const p = G.p, st = G.F.stage; if (st === 1) { if (G.time > (G.notYet || 0)) { G.notYet = G.time + 6; toast('There is nobody to share food with any more.'); } return; } if (p.asleep) wake(); G.callCd = G.time + 2.6; G.punch = .4;
  if (st === 0) {
    const c = nearCarcass(p, 120); if (!c) { toast('There is no food here to share.'); return; } for (const t of [0, 260, 520]) setTimeout(() => play('chirp', 0, .8), t);
    const k = G.ents.filter(o => !o.dead && (o.tag === 'mother' || o.tag === 'sibling') && o.state !== 'fight' && o.state !== 'leave' && dist(o, p) < 900).sort((a, b) => dist(a, p) - dist(b, p))[0]; if (!k) { toast('Nobody answers.'); return; }
    if (k.food < HUNGRY) { G.later.push([.6, () => say(k.tag === 'mother' ? 'mother' : 'chirp', k, 1)]); k.job = 'eat'; k.meal = c; } else { k.headT = G.time + 1.6; toast((k.tag === 'mother' ? 'Your mother' : 'Your sibling') + ' is not hungry.'); } return;
  }
  play('croon', 0, 1); const mate = findTag('mate'); if (mate) { if (dist(mate, p) < 900) { G.later.push([.7, () => say('croon', mate, 1)]); if (mate.state !== 'fight') mate.job = 'come'; } for (const c of allTag('chick')) if (dist(c, p) < 200) { c.tx = p.x; c.ty = p.y; c.wait = 6; } return; }
  const f = allTag('female').filter(o => o.state !== 'leave' && dist(o, p) < 320).sort((a, b) => dist(a, p) - dist(b, p))[0];
  if (f) woo(f, 13 + (f.interest > 25 ? 5 : 0)); else { const q = allTag('female').sort((a, b) => dist(a, p) - dist(b, p))[0]; if (q && dist(q, p) < 1000) { G.later.push([1.2, () => say('croon', q, 1)]); q.tx = p.x; q.ty = p.y; q.wait = 0; toast('Far away, something answers.'); } else toast('Nothing answers. Sniff for a female.'); if (chance(.25)) G.quiet += 30; }
}

/* =============== nest, meat, marks: actions that take a moment =============== */
const act = (dur, tick, done) => { const p = G.p; p.busy = { t: 0, dur, tick, done }; p.eating = null; p.drinking = false; p.crouch = false; };
const scratch = () => { let n = 0; return dt => { n -= dt; if (n <= 0) { n = .38; const p = G.p; G.roll = .07 * (chance(.5) ? -1 : 1); G.punch = .3; play('rustle', 0, .7); ui.burst(p.x + Math.cos(p.yaw) * pSize() * .3, p.y + Math.sin(p.yaw) * pSize() * .3, .1, { n: 8, color: '#5c4630', spread: 1.2, up: 1.4, size: .08 }); } }; };
const softGround = () => { const p = G.p, k = biomeAt(p.x, p.y).k; return (k === 'fern' || k === 'forest' || k === 'flats') && !nearWater(p.x, p.y, 3); };
function scrape() { act(2, scratch(), () => { const F = G.F, p = G.p; F.scrape ||= { x: p.x + Math.cos(p.yaw) * pSize() * .35, y: p.y + Math.sin(p.yaw) * pSize() * .35, n: 0 }; F.scrape.n++; goalAdd('nest'); if (F.scrape.n >= 3) { F.home = { x: F.scrape.x, y: F.scrape.y }; F.scrape = null; log('Made a nest on day ' + day() + '.', true); } ui.built(); }); }
function layEggs() { act(4.5, () => {}, () => { const F = G.F; F.clutch = 3; ui.built(); log('Three eggs in your nest, on day ' + day() + '.', true); if (F.stage === 2) goalAdd('young'); toast('She lays three eggs. Things will come for them.'); G.raidT = Math.min(G.raidT, G.time + 45); F.hatchT = G.time + 100; }); }
function takeMeat(c) { const n = Math.min(45, c.meat); c.meat -= n; if (c.meat < 1) c.dead = 1; G.p.meat = n; G.p.meatSp = c.of ? c.of.sp : 'edmonto'; play('bite', 0, .8); toast('You carry the meat in your jaws. Take it to your young.'); }
export function dropMeat() { const p = G.p; if (!p.meat) return; carcass(p.x + Math.cos(p.yaw) * 10, p.y + Math.sin(p.yaw) * 10, p.meat, p.meatSp).known = 1; p.meat = 0; }
export const nestTag = () => { const p = G.p, n = nestPos(); return dist(p, n) < 24; };
function sleep() { const p = G.p; p.asleep = true; G.timeScale = 8; p.crouch = false; G.quiet = Math.min(G.quiet, 10); }

/* =============== what you can do right now: the buttons that show up when you are close enough =============== */
const nameOf = e => e.tag === 'mother' ? 'your mother' : e.tag === 'sibling' ? 'your sibling' : e.tag === 'mate' ? 'your mate' : e.tag === 'chick' ? 'your young' : e.tag === 'male' ? 'the male' : e.tag === 'female' ? 'the female' : 'the ' + SPECIES[e.sp].name;
export function verbs() {
  const p = G.p, F = G.F, out = [], st = F.stage; if (G.carry || p.asleep || p.busy) return out; const press = (label, act, k = 'interact') => out.push({ k, label, act });
  let best = null, bs = 1e9, keep = 1e9; // what you are looking at, with a longer arm for things that are sizing you up
  for (const e of G.ents) { if (e.dead || e.hidden) continue; const hostile = e.state === 'confront' || e.mood > 1 || e.state === 'fight' && e.target === 'player', d = dist(e, p), r = reach(e) * (e.sp !== 'carcass' && sizeOf(e) < 6 ? 1.4 : 1) + (hostile ? 55 : WARY[e.sp] && !kin(e) ? 16 : 0); if (d > r) continue; const a = Math.abs(relAngle(e)); if (a > .8 && d > 8) continue; const s = d + a * 26 - (hostile ? 20 : 0); if (e === G.lookE) keep = s; if (s < bs) { bs = s; best = e; } }
  if (keep < bs + 18) best = G.lookE; G.lookE = best; // stay on the same animal unless another is clearly nearer the middle of your view
  const spot = st === 0 && G.spots.find(s => !s.done && dist(s, p) < 15), mark = st === 3 && G.marks.find(s => !s.done && dist(s, p) < 34), h = F.home, atHome = h && Math.hypot(h.x - p.x, h.y - p.y) < 48;
  const young = p.meat && allTag('chick').find(c => dist(c, p) < 48);
  if (p.meat) { if (atHome || young) press('Feed your young', () => { const m = p.meat, sp = p.meatSp, at = young || h; p.meat = 0; carcass(at.x + 6, at.y + 10, m, sp).known = 1; play('bite', 0, .6); if (F.chicks) goalAdd('feed'); }); else press('Put the meat down', dropMeat); return out; }
  if (best && best.sp === 'carcass') {
    const eater = G.ents.find(o => !o.dead && o.state === 'eat' && o.meal === best && dist(o, best) < 50 && !kin(o)), nm = best.label === 'Your mother' ? 'your mother\'s body' : 'the ' + (rotten(best) ? 'rotten ' : '') + best.label.replace(/ carcass$/, '');
    press(p.eating === best ? 'Stop eating' : (eater ? 'Steal from ' : 'Eat ') + nm, () => { p.eating = p.eating === best ? null : best; if (eater && p.eating) { if (chance(.75)) pack(eater, 'player', 35); } }); if (st === 3 && F.chicks && best.meat > 10) press('Carry meat to your young', () => takeMeat(best), 'carry'); return out;
  }
  if (nearWater(p.x, p.y, 1) && (!best || kin(best) && !G.play && best.sp !== 'carcass')) { press(p.drinking ? 'Stop drinking' : 'Drink', () => { p.drinking = !p.drinking; }); return out; }
  if (spot) { press('Sniff this', () => { spot.done = 1; play('sniff', 0, 1); G.punch = .3; toast(spot.text); goalAdd('explore'); }); return out; }
  if (best) {
    const e = best, hostile = e.state === 'confront' || e.mood > 1 || e.state === 'fight' && e.target === 'player';
    if (e.tag === 'mother') { if (p.water < 55 && G.waterSpot && !nearWater(p.x, p.y, 4)) press('Ask to go to water', () => { e.job = 'pickup'; e.next = 'water'; e.headT = 0; }); else if (p.food < 72 && G.time > (e.fedT || 0) && !nearCarcass(nestPos(), 120)) press('Beg for food', () => { e.begged = 1; play('chirp', 0, 1); startFetch(e); }); else if (!F.sibs && (F.goals.play || 0) < 3 && G.time > (e.tiredT || 0)) press('Play with your mother', () => act(2.5, scratch(), () => { e.tiredT = G.time + 25; goalAdd('play'); })); else press('Nuzzle your mother', () => { e.headT = G.time + 3; say('mother', e, .8); if (G.time > (e.nuzT || 0)) { e.nuzT = G.time + 40; p.hp = Math.min(100, p.hp + 8); } }); }
    else if (e.tag === 'sibling') { if (!G.play && e.state !== 'fight') { if (G.time > (e.tiredT || 0)) press('Play fight', () => startPlay(e)); else press('Nuzzle your sibling', () => nuzzle(e)); } else if (G.play) press('Nip', () => attack('bite'), 'bite'); }
    else if (e.tag === 'chick') press('Nuzzle your young', () => { e.headT = G.time + 2; say('chirp', e, .9); });
    else if (e.tag === 'mate') { if (h && atHome && !F.clutch && !F.chicks && G.time > (F.hatchT || 0)) press('Nest with her', layEggs); else if (!h && softGround()) press('Scrape out a nest here', scrape); else press('Nuzzle your mate', () => { e.headT = G.time + 3; say('croon', e, .8); play('croon', 0, .5); }); }
    else if (e.tag === 'female' && st >= 2 && !hostile) { press('Nuzzle her', () => { if (e.interest > 40) woo(e, 20); else { say('growl', e, .8); e.interest = Math.max(0, e.interest - 4); toast('Too soon. Call to her first.'); e.headT = G.time + 2; } }); }
    else if (hostile && e.state !== 'fight') { press('Stare it down', () => stareDown(e)); press('Attack', () => attack('bite'), 'bite'); }
    else if (hostile) { if ((F.hits || 0) < 8) press('Attack', () => attack('bite'), 'bite'); else return out; }
    else if (WARY[e.sp] && e.sp !== 'trex' && sizeOf(e) > pSize() * .7) { press('Let it smell you', () => greet(e)); press('Attack', () => attack('bite'), 'bite'); }
    else press((swims(e) && e.sp !== 'croc' ? 'Snap at ' : 'Attack ') + nameOf(e), () => attack('bite'), 'bite');
    if (out.length) return out;
  }
  const mate = findTag('mate'); if (st >= 2 && mate && !h && dist(mate, p) < 170) { if (softGround() && (!F.scrape || dist(F.scrape, p) < 45)) { press(F.scrape ? `Scrape deeper (${F.scrape.n} of 3)` : 'Scrape out a nest here', scrape); return out; } }
  if (mark) { press('Mark this ground', () => act(2, scratch(), () => { mark.done = 1; ui.built(); goalAdd('mark'); })); return out; }
  if (atHome && mate && !F.clutch && !F.chicks && dist(mate, p) < 90 && G.time > (F.hatchT || 0)) { press('Nest with her', layEggs); return out; }
  if (nearWater(p.x, p.y, 1)) { press(p.drinking ? 'Stop drinking' : 'Drink', () => { p.drinking = !p.drinking; }); return out; }
  if (G.night && (st === 0 && nestTag() || atHome) && !inFight()) press('Sleep until morning', sleep);
  return out;
}

/* =============== tracks and scent =============== */
const STEPS = 130, strideOf = e => Math.max(3, SPECIES[e.sp].sz * e.scale * .32), tracks = e => e.sp !== 'carcass' && !swims(e);
function stepTrail(e) { if (!tracks(e)) return; const S = e.steps ||= [], l = S[S.length - 1]; if (l && (e.x - l.x) ** 2 + (e.y - l.y) ** 2 < strideOf(e) ** 2) return; S.push({ x: e.x, y: e.y, t: G.time }); if (S.length > STEPS) S.shift(); }
function oldTracks(group, pos) {
  const L = group[0]; if (!L || !tracks(L)) return; const n = SPECIES[L.sp].sz < 4 ? 45 : 105, st = strideOf(L), path = []; let x = pos[0], y = pos[1], a = G.rng() * 6.28;
  for (let i = 0; i < n; i++) { path.push({ x, y, t: G.time - i * st / SPECIES[L.sp].speed * 1.6 }); a += (G.rng() - .5) * .45; for (let k = 0; k < 8; k++) { const nx = x + Math.cos(a) * st, ny = y + Math.sin(a) * st; if (canWalk(L, nx, ny) && !inWater(nx, ny)) { x = nx; y = ny; break; } a += .8; } }
  path.reverse(); for (const e of group) { const ox = e.x - pos[0], oy = e.y - pos[1]; e.steps = path.map(q => ({ x: q.x + ox, y: q.y + oy, t: q.t })).filter(q => canWalk(e, q.x, q.y)); }
}
export function trackAt() {
  if (!(G.sniffT > G.time) || !G.printAt) return null; let best = null, bd = 34 + pSize() * .5;
  for (const q of G.printAt) { const d = dist(q, G.p); if (d > bd || d > 5 && Math.abs(relAngle(q)) > .35 || q.e.dead) continue; bd = d; best = q; }
  if (!best) return null; const e = best.e, n = groupOf(e).length, old = G.time - best.t, nm = nameOf(e).replace(/^the /, ''), s = { mother: 'Your mother', sibling: 'Your sibling', mate: 'Your mate', chick: 'Your young', male: 'Male Tyrannosaurus', female: 'Female Tyrannosaurus' }[e.tag] || nm;
  return s + (n > 2 ? SPECIES[e.sp].social === 'pack' ? ' pack' : ' herd' : '') + (old < 45 ? ', just passed' : old < 160 ? ', a while ago' : ', long ago');
}
export function scentOf(e) {
  if (e.sp === 'carcass') return 'food'; if (kin(e)) return 'kin'; if (e.tag === 'female') return G.F.stage >= 2 ? 'mate' : 'big';
  const S = SPECIES[e.sp], sz = sizeOf(e); if (e.sp === 'trex' || e.sp === 'croc' || S.diet === 'meat' && sz > 6 && pSize() < sz * 3) return 'hunter'; return sz <= pSize() * 3 ? 'food' : 'big';
}
export function waterPath() {
  const t = G.w.t, s = tIdx(G.p.x, G.p.y), from = new Int32Array(W * H).fill(-1), q = [s]; from[s] = s;
  for (let k = 0; k < q.length; k++) { const i = q[k]; if (BIOME[t[i]].drink) { const path = []; let j = i; while (j !== s) { path.push([(j % W + .5) * T, ((j / W | 0) + .5) * T]); j = from[j]; } return path.reverse(); }
    const x = i % W, y = i / W | 0; for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, 1], [1, -1], [-1, -1]]) { const X = x + dx, Y = y + dy; if (X < 1 || Y < 1 || X >= W - 1 || Y >= H - 1) continue; const j = Y * W + X; if (from[j] >= 0) continue; const b = BIOME[t[j]]; if (!b.pass && !b.drink) continue; if (dx && dy && (!BIOME[t[y * W + X]].pass || !BIOME[t[Y * W + x]].pass)) continue; from[j] = i; q.push(j); } }
  return null;
}
export const SCENT_LIFE = 170;
function markScent(kind, key, x, y, r) { const old = G.scents.find(s => s.key === key && Math.hypot(s.x - x, s.y - y) < r * .8); if (old) { old.t = G.time; return; } G.scents = G.scents.filter(s => s.key !== key); const a = G.rng() * 6.28, o = G.rng() * r * .55; G.scents.push({ kind, key, x: x + Math.cos(a) * o, y: y + Math.sin(a) * o, r, t: G.time }); if (G.scents.length > 16) G.scents.shift(); }
export function sniff() {
  if (!G || G.mode !== 'play' || G.carry || G.p.asleep || G.time < (G.sniffCd || 0)) return; const p = G.p, F = G.F; G.sniffCd = G.time + 2.5; G.sniffT = G.time + 12; p.sniffing = G.time + .9; play('sniff', 0, 1);
  const range = 650 * (raining() ? .5 : 1), wx = Math.cos(G.wind), wy = Math.sin(G.wind), way = waterPath(), found = [];
  if (way) { const end = way.length ? way[way.length - 1] : [p.x, p.y]; markScent('water', 'w' + Math.round(end[0] / 160) + '_' + Math.round(end[1] / 160), end[0], end[1], 130 + Math.min(120, way.length * 2)); }
  for (const e of G.ents) { if (e.dead || e.hidden) continue; const d = dist(e, p); if (d < 3) continue; const up = -((e.x - p.x) * wx + (e.y - p.y) * wy) / d, kind = scentOf(e); if (d <= range * (.4 + Math.max(0, up) * 1.1) * (e.sp === 'carcass' ? 1.5 : kind === 'mate' ? 1.8 : 1)) found.push([e, d, kind]); }
  found.sort((a, b) => (b[0].state === 'stalk') - (a[0].state === 'stalk') || (b[2] === 'mate') - (a[2] === 'mate') || a[1] - b[1]);
  const nearest = (kind, r) => { if (found.some(f => f[2] === kind)) return; let best = null, bd = r; for (const e of G.ents) if (!e.dead && scentOf(e) === kind && !swims(e) && e.state !== 'leave') { const d = dist(e, p); if (d < bd) { bd = d; best = e; } } if (best) found.push([best, bd, kind]); };
  nearest('food', 2600); if (F.stage >= 2 && !F.hasMate) nearest('mate', 1e9);   // there is always one faint trail to follow
  const areas = new Set(); for (const [e, d, kind] of found) { if (e.sp === 'carcass') e.known = 1; if (kind !== 'food' && kind !== 'mate') continue; const key = kind[0] + (e.g || e.id); if (!areas.has(key) && (areas.size < 6 || kind === 'mate')) { areas.add(key); markScent(kind, key, e.x, e.y, 70 + Math.min(130, d * .2)); } }
  ui.scent(found, way); const st = found.find(f => f[0].state === 'stalk'); if (st) { const ra = relAngle(st[0]); toast('Something is following you, ' + (Math.abs(ra) < .6 ? 'ahead' : Math.abs(ra) > 2.4 ? 'behind you' : ra > 0 ? 'to your right' : 'to your left') + '.'); }
  if (F.stage >= 2 && !F.toldPink) { F.toldPink = F.toldSniff = 1; toast('Pink leads to a female. Yellow is food, blue is water, red hunts you.'); }
  else if (!F.toldSniff) { F.toldSniff = 1; toast('Yellow leads to food, blue to water. Red hunts you. Green is family.'); }
}

/* =============== the director: it never stays quiet for long =============== */
function director(dt) {
  const p = G.p, F = G.F, st = F.stage; if (G.carry || G.play) return;
  const tense = G.ents.some(e => !e.dead && threat(e) && dist(e, p) < 300); G.quiet = tense ? 0 : G.quiet + dt * (p.asleep ? .16 : 1);
  if (st >= 2 && findTag('mate') || allTag('chick').length) { raidTick(); if (!G.raid && G.time > (G.raidT || 0) && F.home && !tense) return startRaid(); }
  if (G.quiet < G.calmFor) return; G.quiet = 0; G.calmFor = R(26, 50) * (st === 0 ? momNear() ? 1.35 : 1.1 : 1) * (G.night ? .8 : 1); trouble();
}
export function trouble(kind) {
  const p = G.p, F = G.F, st = F.stage, safe = F.herdT > G.time;
  const at = (d, a) => findSpot(p.x + Math.cos(a) * d, p.y + Math.sin(a) * d, landT, 16), up = G.wind + R(-.5, .5), any = G.rng() * 6.28;
  kind ||= weighted([['stalk', safe ? 0 : [3, 4, 2, .4][st]], ['prowler', safe ? 0 : [0, 1.6, 2.4, 2][st]], ['stampede', [.8, 1.6, 1.6, 1.4][st]], ['bull', [.7, 1.3, 1.5, 1.6][st]], ['night', G.night && st === 0 ? 3 : 0], ['rival', st >= 2 && !F.hasMate ? 2 : 0], ['pack', st === 3 && F.home && (allTag('chick').length || F.clutch) && !G.raid ? 1 : 0]].filter(o => o[1] > 0));
  if (kind === 'stalk') { const e = G.ents.filter(o => !o.dead && o.sp === 'raptor' && o.leader && o.state === 'wander' && dist(o, p) > 250 && dist(o, p) < 900)[0]; const s = !e && at(420, up), g = e || s && spawnGroup(st === 0 || st === 1 && chance(.3) ? 'trood' : 'raptor', null, 0, s)[0]; return startStalk(g); }
  if (kind === 'night') { const s = at(120, any); if (s) { const d = ent('didel', s[0], s[1], { scale: R(.9, 1.2) }); aggro(d, 'player', 30); } return; }
  if (kind === 'prowler' || kind === 'rival') { const s = at(330, st < 2 ? up : any), m = s && spawnMale(s, st >= 2 ? { scale: clamp(pScale() * R(.85, 1.12), .6, 1.1) } : {}); if (m) { if (momNear()) { m.calm = G.time + 60; m.tx = p.x; m.ty = p.y; return; } startConfront(m); toast('Heavy footsteps.'); } return; }
  if (kind === 'stampede') { let L = G.ents.find(o => !o.dead && o.sp === 'edmonto' && o.leader && o.state === 'wander' && dist(o, p) > 130 && dist(o, p) < 600); if (!L) { const s = at(380, any); L = s && spawnGroup('edmonto', null, 0, s)[0]; } if (!L) return; const a = angTo(L, p), x = p.x + Math.cos(a) * 320, y = p.y + Math.sin(a) * 320; for (const o of groupOf(L)) { o.state = 'stampede'; o.mood = 0; o.tx = x + R(-40, 40); o.ty = y + R(-40, 40); o.fleeT = G.time + 22; } say('honk', L, 1); toast('The ground is shaking. Get out of the way.'); G.shake = Math.max(G.shake, .4); return; }
  if (kind === 'bull') { const s = at(230, any), sp = weighted([['trike', 3], ['ankylo', 1.5], ['pachy', 2]]), g = s && spawnGroup(sp, null, 0, s); if (g) for (const o of g) { o.tx = p.x; o.ty = p.y; o.wait = 0; o.nerve = R(.7, .95); } return; }
  if (kind === 'pack') return startRaid(); // raptors will not face a grown tyrant, but they will come for its young
  if (false) { const s = at(300, up), g = s && spawnGroup('raptor', null, 0, s, 5); if (g && g[0]) { for (const o of g) o.calm = 0; startStalk(g[0]); } }
}
function respawn() { const n = {}; for (const e of G.ents) if (!e.dead && POP[e.sp] && e.leader) n[e.sp] = (n[e.sp] || 0) + 1; for (const [sp, k] of Object.entries(POP)) if ((n[sp] || 0) < k) spawnGroup(sp, G.p, 600); if (allTag('male').length < 3) spawnMale(); if (allTag('female').length < 3 && !G.F.hasMate) spawnFemale();
  // animals the director brought in and you have long left behind
  for (const [sp, k] of Object.entries(POP)) if ((n[sp] || 0) > k + 4) { const far = G.ents.filter(e => e.sp === sp && e.leader && !e.home && !e.raid && dist(e, G.p) > 1200)[0]; if (far) for (const o of groupOf(far)) o.dead = 1; } const spare = allTag('male').filter(m => !m.home && !m.court && !m.raid && dist(m, G.p) > 900); if (allTag('male').length > 6 && spare[0]) spare[0].dead = 1; }

/* =============== time =============== */
export function tick(dt) {
  G.time += dt; const f = frac(), was = G.night, F = G.F, p = G.p; G.night = f < .22 || f > .78; G.wind += (WORLD.vnoise(G.time / 40, 3.3, G.seed) - .5) * dt * .12;
  if (G.night && !was && F.stage === 0) { G.nightIn = 0; G.nightAll = 0; toast('It is getting dark. Stay in the nest.'); }
  if (G.night && F.stage === 0) { G.nightAll = (G.nightAll || 0) + dt; if (dist(p, nestPos()) < 70) G.nightIn = (G.nightIn || 0) + dt; }
  if (!G.night && was && F.stage === 0 && G.nightAll > 40) { if (G.nightIn > G.nightAll * .6) goalAdd('night'); else toast('You were out of the nest for most of the night.'); }
  // weather: it just rains now and then
  if (!raining() && G.time > G.nextRain) { G.rainEnd = G.time + R(70, 130); G.nextRain = G.rainEnd + R(170, 420); toast('Rain. Nothing can smell you while it lasts.'); }
  for (const l of [...G.later]) { l[0] -= dt; if (l[0] <= 0) { G.later.splice(G.later.indexOf(l), 1); l[1](); } }
  const d = day(); if (d !== G.lastDay) { G.lastDay = d; toast('Day ' + d); }
  updatePlayer(dt);
  for (const e of G.ents) if (!e.dead) {
    stepTrail(e); const dd = dist(e, p), far = dd > 900 && !kin(e) && !e.raid && e.state !== 'stalk';
    if (far) { e.acc = (e.acc || 0) + dt; if (e.acc < .5) continue; think(e, e.acc); e.acc = 0; continue; } think(e, dt); if (e.sp !== 'carcass' && dd < 420 && e.moving) sounds(e, dd, dt);
  }
  director(dt); G.heat = Math.max(0, G.heat - dt * .12);
  if (F.eggs && F.stage === 0 && G.time > DAY * 1.05 && dist(p, nestPos()) < 60) { F.eggs = 0; F.sibs++; const s = addSib(F.sibs - 1), n = nestPos(); s.x = n.x - 1; s.y = n.y + 2; ui.burst(n.x, n.y, .3, { n: 18, color: '#e6dcc4', spread: 1, up: 1.4, size: .05 }); say('snap', s, 1); say('chirp', s, 1); log('The last egg hatched. You have another sibling.'); }
  if (F.stage === 3 && !F.chicks && F.clutch && G.time > F.hatchT) { F.chicks = F.clutch; F.clutch = 0; for (let i = 0; i < F.chicks; i++) addChick(); ui.built(); toast('Your eggs have hatched.'); }
  G.fishT -= dt; if (G.fishT <= 0) { G.fishT = 1.2; stockRiver(); }
  G.stateT -= dt; if (G.stateT <= 0) { G.stateT = 1; for (const e of G.ents) if (e.dead) ui.drop(e); G.ents = G.ents.filter(e => !e.dead); if (chance(.08)) respawn(); for (const e of G.ents) if (e.sp === 'carcass' && !e.known && dist(e, p) < 170) e.known = 1; if (G.foe && (G.foe.dead || G.time - Math.max(G.foeT || 0, G.combatT) > 9 || dist(G.foe, p) > 300)) G.foe = null;
    for (const [k, L] of Object.entries(G.w.L)) if (!G.seen[k] && Math.hypot(p.x - L[0] * T, p.y - L[1] * T) < 120) { G.seen[k] = 1; log('Found ' + WORLD.NAMES[k].replace(/^The/, 'the') + '.'); } goalCheck(); }
  if (p.hp <= 0 && G.mode === 'play') { G.mode = 'end'; ui.end(null); }
}
function sounds(e, d, dt) {
  const S = SPECIES[e.sp]; if (swims(e)) return; const size = sizeOf(e), range = size > 30 ? 420 : size > 8 ? 260 : 110; if (d > range) return;
  e.stepT = (e.stepT || 0) - dt; if (e.stepT > 0) return; e.stepT = (e.running ? .28 : .55) * (size > 30 ? 1.8 : size > 8 ? 1 : .55) * (e.creep ? 1.7 : 1) * (.85 + Math.random() * .3);
  const vol = Math.pow(1 - d / range, 1.5) * (e.creep ? .55 : 1), [pan, b] = panFor(e), bio = biomeAt(e.x, e.y); play(size > 30 ? 'stepBig' : size > 8 ? 'stepMid' : 'stepSmall', pan, vol, b);
  if (bio.cover >= .4 && Math.random() < .65) play('rustle', pan, vol * (size > 8 ? 1 : .4) * (.5 + bio.cover), b); if (bio.k === 'forest' && Math.random() < .05) play('snap', pan, vol, b);
  const hunting = e.state === 'stalk' || e.state === 'fight' && e.target === 'player'; if (hunting && Math.random() < .1) play(size < 14 ? 'click' : 'growl', pan, vol, b); if (size > 30 && d < 170 && e.running) G.shake = Math.max(G.shake, .14 * (1 - d / 170)); if (hunting) ui.cue && ui.cue(e, vol);
}
