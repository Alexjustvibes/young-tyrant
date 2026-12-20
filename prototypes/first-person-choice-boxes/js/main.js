// Young tyrant, first-person prototype. Game state lives in plain objects in game units
// (1 unit = 0.25 m); three.js meshes are a view of it, rebuilt from that state each frame.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { buildAnimal, animate, applyPose, reachPose, REST, buildCarcass, buildNest, buildPrey, buildProp, mat } from './models.js';
import { Stage } from './stage.js';
import { SCENES } from './scenes.js';
import { initAudio, play, ambience, setMuted, audible } from './audio.js';
import { STAT, svgStat, svgCond } from './icons.js';
import { readPad, listPads } from './gamepad.js';

const { T, W, H, B, BIOME } = WORLD;
// ---- tuning: change these, play again ----
const DAY = 360;                  // seconds per in-game day
const HUNGER = .19, THIRST = .22;  // per second
const GROWTH_PER_FOOD = .3;       // growth points per point of food eaten (100 = adult)
const NEST_WARN = 400, NEST_LOST = 560;  // units from the nest (x0.25 m) before a young one is lost
const NEST_ROAM = 170;            // in the nest chapter, stray further than this from your mother and she carries you back
const POP = { edmonto: 10, trike: 7, ankylo: 5, pachy: 6, thesc: 40, didel: 26, raptor: 5, croc: 22, mesodma: 22, gar: 20, trood: 4 };
const FIGHTERS = ['raptor', 'trood', 'didel'];   // animals that fight you in real time
// heal: seconds to heal on its own (0 = never). rest: how much faster it heals while you rest.
const WOUND = {
  bleed:     { name: 'Bleeding', heal: 50, rest: 3, gain: 'You are bleeding. Everything downwind can smell it.', lose: 'The bleeding has stopped.' },
  limp:      { name: 'Sprained leg', heal: 320, rest: 3, gain: 'Your leg will barely take your weight.', lose: 'Your leg is sound again.' },
  fracture:  { name: 'Broken leg', heal: 1500, rest: 2.5, gain: 'Something in your leg has broken. You cannot run.', lose: 'The bone has knitted, crooked.' },
  ribs:      { name: 'Cracked ribs', heal: 800, rest: 2.5, gain: 'Every breath catches on your ribs.', lose: 'Your ribs have healed.' },
  infection: { name: 'Infected wound', heal: 0, gain: 'A wound has gone bad.', lose: 'The infection has broken.' },
  eye:       { name: 'Lost eye', heal: 0, gain: 'You have lost an eye. One side of the world has gone dark.' },
  jaw:       { name: 'Torn jaw', heal: 0, gain: 'Your jaw is torn. Your bite will never be as strong.' },
  tail:      { name: 'Lost tail tip', heal: 0, gain: 'The end of your tail is gone. You tire faster.' },
  flank:     { name: 'Scarred flank', heal: 0, gain: null }
};
const ATK = { bite: { cd: .85, sta: 10, reach: 1, arc: .55, dmg: 1 }, claw: { cd: .55, sta: 6, reach: .8, arc: .9, dmg: .45 }, tail: { cd: 1.3, sta: 14, reach: 1.2, arc: 1.3, dmg: .5 } };
const ROMAN = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];

const $ = id => document.getElementById(id);
const cv = $('cv');
const esc = s => String(s).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const lerp = (a, b, k) => a + (b - a) * k;
const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
const touch = matchMedia('(pointer: coarse)').matches;
let G = null, keys = {}, fps = 60, showNums = false, bigMap = false, soundOff = false;

/* =============== world helpers (game units) =============== */
const tIdx = (x, y) => clamp(Math.floor(y / T), 0, H - 1) * W + clamp(Math.floor(x / T), 0, W - 1);
function bAt(i) { const b = G.w.t[i]; if (G.dry && (b === B.SHALLOW || b === B.SWAMP) && G.w.depth[i] < G.dry) return B.MUD; return b; }
const biomeAt = (x, y) => BIOME[bAt(tIdx(x, y))];
function nearWater(x, y, r) {
  const tx = Math.floor(x / T), ty = Math.floor(y / T);
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) { const X = tx + dx, Y = ty + dy; if (X >= 0 && Y >= 0 && X < W && Y < H && BIOME[bAt(Y * W + X)].drink) return true; }
  return false;
}
const inWater = (x, y) => { const k = biomeAt(x, y).k; return k === 'shallow' || k === 'swamp'; };
const pScale = () => .08 + .92 * G.p.growth / 100;
const pSize = () => SPECIES.trex.sz * pScale();
const stage = () => G.p.growth < 20 ? 0 : G.p.growth < 55 ? 1 : G.p.growth < 100 ? 2 : 3;
const STAGES = ['Hatchling', 'Juvenile', 'Subadult', 'Adult'];
const day = () => Math.floor(G.time / DAY) + 1;
const frac = () => (G.time % DAY) / DAY;
const tod = () => { const f = frac(); return f < .2 ? 'night' : f < .3 ? 'dawn' : f < .7 ? 'day' : f < .8 ? 'dusk' : 'night'; };
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const nestPos = () => ({ x: G.w.L.nest[0] * T + 8, y: G.w.L.nest[1] * T + 8 });
const has = k => G.p.wounds.includes(k);
const weighted = w => { const ks = Object.keys(w).filter(k => w[k] > 0), tot = ks.reduce((s, k) => s + w[k], 0); let r = G.rng() * tot; for (const k of ks) { r -= w[k]; if (r <= 0) return k; } return ks[0]; };
function relAngle(e) { const a = Math.atan2(e.y - G.p.y, e.x - G.p.x) - G.p.yaw; return Math.atan2(Math.sin(a), Math.cos(a)); }
const panFor = e => { const ra = relAngle(e); return [Math.sin(ra), Math.cos(ra) < -.25]; };
// can you see it? Narrow cone, shorter at night, and nothing on the side of a lost eye
function inView(e, d, half = .6) {
  if (d > 320 * (G.night ? .6 : 1)) return false;
  const ra = relAngle(e); if (Math.abs(ra) > half) return false;
  if (G.p.blind === 'left' && ra < -.08) return false; if (G.p.blind === 'right' && ra > .08) return false;
  return true;
}
function findSpot(cx, cy, test, maxR = 70) {
  const X0 = Math.floor(cx / T), Y0 = Math.floor(cy / T);
  for (let r = 1; r <= maxR; r++) for (let k = 0, n = Math.ceil(r * 6.3); k < n; k++) {
    const a = k / n * 6.283, X = Math.round(X0 + Math.cos(a) * r), Y = Math.round(Y0 + Math.sin(a) * r);
    if (X < 2 || Y < 2 || X >= W - 2 || Y >= H - 2) continue;
    if (test(X, Y)) return [X * T + 8, Y * T + 8];
  }
  return null;
}
const landT = (X, Y) => { const b = BIOME[G.w.t[Y * W + X]]; return b.pass && !b.drink; };
const besideWaterT = (X, Y) => { for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (BIOME[G.w.t[(Y + dy) * W + X + dx]].drink) return true; return false; };

/* =============== entities =============== */
function ent(sp, x, y, o = {}) {
  const e = Object.assign({ id: G.nextId++, sp, x, y, dir: G.rng() * 6.28, scale: 1, state: 'wander', tx: x, ty: y, wait: 0, calm: 0, fleeT: 0, hungerT: G.time + 60 + G.rng() * 200, moving: false, running: false }, o);
  const S = SPECIES[sp]; if (S) { e.maxHp = S.sz * e.scale * 2.5; e.hp = e.maxHp; }
  G.ents.push(e); return e;
}
function randomTile(test, avoid, minD, tries = 800) {
  for (let k = 0; k < tries; k++) {
    const x = (4 + G.rng() * (W - 8)) * T, y = (4 + G.rng() * (H - 8)) * T;
    if (test(biomeAt(x, y).k, x, y) && (!avoid || Math.hypot(x - avoid.x, y - avoid.y) > minD)) return [x, y];
  }
  return null;
}
function spawnGroup(sp, avoid, minD, at) {
  const S = SPECIES[sp];
  const pos = at || randomTile((k, x, y) => S.biomes.includes(k) && (sp !== 'croc' || G.w.depth[tIdx(x, y)] > .45), avoid, minD);
  if (!pos) return [];
  const n = S.group[0] + Math.floor(G.rng() * (S.group[1] - S.group[0] + 1)), g = G.nextId, out = [];
  for (let i = 0; i < n; i++) {
    const a = G.rng() * 6.28, r = i ? 8 + G.rng() * (S.sz < 6 ? 8 : 20) : 0;
    const scale = (sp === 'edmonto' || sp === 'trike') && i > 1 && G.rng() < .5 ? .35 + G.rng() * .15 : .82 + G.rng() * .3;
    const x = pos[0] + Math.cos(a) * r, y = pos[1] + Math.sin(a) * r;
    const e = ent(sp, x, y, { g, leader: i === 0, scale, calf: scale < .6 });
    if (!canWalk(e, x, y)) { e.x = pos[0]; e.y = pos[1]; }
    out.push(e);
  }
  oldTracks(out, pos);
  return out;
}
function canWalk(e, x, y) {
  const b = BIOME[bAt(tIdx(x, y))];
  if (e.sp === 'croc') return b.k === 'shallow' || b.k === 'deep' || b.k === 'swamp';
  if (e.sp === 'gar') return b.k === 'shallow' || b.k === 'deep' || b.k === 'swamp';
  return b.pass;
}
const groupOf = e => e.g ? G.ents.filter(o => o.g === e.g && !o.dead) : [e];
const findTag = t => G.ents.find(e => e.tag === t && !e.dead);

function populate() {
  const p = G.p, F = G.F;
  for (const [sp, n] of Object.entries(POP)) for (let i = 0; i < n; i++) spawnGroup(sp, p, sp === 'raptor' || sp === 'croc' || sp === 'trood' ? 300 : sp === 'gar' || sp === 'mesodma' ? 60 : 120);
  const den = G.w.L.den; spawnGroup('raptor', null, 0, [den[0] * T, den[1] * T]).forEach(e => e.home = [den[0] * T, den[1] * T]);
  const r = G.w.L.range;
  ent('trex', r[0] * T, r[1] * T, { tag: 'stranger', scale: 1.08, col: '#3a2e2a', milky: 1, home: [r[0] * T, r[1] * T] });
  const n = nestPos();
  if (!F.motherGone) { const m = ent('trex', n.x + 24, n.y - 12, { tag: 'mother', scale: 1, col: '#4e4032', job: 'idle', fedT: G.time + 40, food: 62 + G.rng() * 38 }); m.dir = Math.atan2(p.y - m.y, p.x - m.x); }
  for (let i = 0; i < (F.sibAlive || 0); i++) ent('trex', p.x - 5 + i * 4, p.y + 4, { tag: 'sibling', scale: pScale() * (i ? .8 : .9), col: i ? '#86704e' : '#7a6448', runt: i ? 1 : 0, food: 45 + G.rng() * 30 });
  if (day() >= 2 && !F.rivalDead) spawnRival();
}
function spawnRival() {
  const pos = randomTile(k => k === 'fern' || k === 'forest', G.p, 500) || [G.p.x + 600, G.p.y];
  ent('trex', pos[0], pos[1], { tag: 'rival', scale: pScale() * 1.05, col: '#6a4c38', notch: 1 });
  G.F.rivalSpawned = 1;
}

/* =============== new life =============== */
function newLife(seed) {
  const w = WORLD.make(seed >>> 0);
  G = { seed: seed >>> 0, w, ents: [], nextId: 1, F: {}, time: DAY * .3, chron: [], mode: 'play', ev: null, seen: {}, evLast: {}, gapUntil: 0, events: 0, dry: 0, stormT: 0, flash: 0, toastQ: [], lastDay: 1, ending: null, stateT: 0, wind: G0rand(seed) * 6.28, scentT: {},
    trail: [], trailT: 0, chapQ: [], timeScale: 1, carry: null, shake: 0, roll: 0, punch: 0, sniffT: -99, noiseT: -99, condFirst: {}, dirT: 45, exposed: 0, lastMealT: -99, sc: null, bolt: 0, camA: null, timeShow: null, scents: [] };
  G.rng = WORLD.mulberry(seed ^ 0x9e3779b9);
  const n = nestPos();
  G.p = { x: n.x + 2, y: n.y + 1, yaw: G.rng() * 6.28, pitch: -.12, hp: 100, food: 70, water: 80, sta: 100, growth: 2, wounds: [], woundT: {}, blind: null, bold: 0, wary: 0, crouch: false, hidden: false, resting: false, sprint: false, cause: null, eating: null, drinking: false, moving: false, bob: 0, atkT: 0, lunge: 0, sniffing: 0 };
  const F = G.F;
  F.sibAlive = G.rng() < .7 ? 1 : 0; F.eggs = G.rng() < .45 ? 2 : 1;
  F.strangerOld = G.rng() < .4 ? 1 : 0;
  F.bond = 0; F.mbond = 0; F.rival = 0; F.momHp = 100; F.nest = 1; F.chapter = 0;
  F.stormDay = G.rng() < .5 ? 2 + Math.floor(G.rng() * 3) : 0;
  lid.k = 0; mapView.z = 2; mapView.c = null;
  initMap();
  G.waterSpot = findSpot(n.x, n.y, (X, Y) => landT(X, Y) && besideWaterT(X, Y), 40);
  populate();
  log(F.sibAlive ? 'Hatched at the nest, with one sibling.' : 'Hatched at the nest, the first of the clutch.');
  chapter('hatch');
  reveal(G.p.x, G.p.y, 8);
  G.seen.nest = 1;
  G.gapUntil = G.time + 1.5;
  buildScene();
  hideOverlays();
}
function G0rand(seed) { return WORLD.mulberry(seed ^ 0x51ed)(); }

/* =============== chapters =============== */
// Big turns in a life open a new chapter: hatching, leaving the nest, losing your mother, growing up.
function chapter(key) {
  const F = G.F; if (F['ch_' + key]) return; F['ch_' + key] = 1;
  F.chapter = (F.chapter || 0) + 1;
  G.chron.push({ day: day(), ch: F.chapter });
  G.chapQ.push(F.chapter);
}
function showChapter(n) {
  G.mode = 'chapter'; G.chapEnd = performance.now() + (reduced ? 2400 : 3600); keys = {};
  $('chapNum').textContent = ROMAN[n - 1] || n; $('chapDay').textContent = 'Day ' + day();
  const el = $('chap'); el.hidden = false; el.classList.remove('show'); void el.offsetWidth; el.classList.add('show');
}

/* =============== player =============== */
function updatePlayer(dt) {
  const p = G.p, F = G.F;
  if (G.carry) {
    const m = G.carry.by;
    if (m.dead) { G.carry = null; G.timeScale = 1; }
    else { const off = SPECIES.trex.sz * m.scale * .42; p.x = m.x + Math.cos(m.dir) * off; p.y = m.y + Math.sin(m.dir) * off; p.crouch = false; p.eating = null; p.drinking = false; }
  }
  let f = (keys.w || keys.arrowup ? 1 : 0) - (keys.s || keys.arrowdown ? 1 : 0), s = (keys.d ? 1 : 0) - (keys.a ? 1 : 0);
  if (keys.arrowleft) p.yaw -= 2 * dt; if (keys.arrowright) p.yaw += 2 * dt;
  if (joy.active) { f = -joy.y; s = joy.x; }
  if (pad.mx || pad.my) { f = -pad.my; s = pad.mx; }
  if (G.carry || p.sniffing > G.time) f = s = 0;
  const len = Math.hypot(f, s);
  p.moving = len > .1;
  const bio = biomeAt(p.x, p.y), st = stage();
  const sprinting = p.moving && f > 0 && (keys.shift || G.runLock || pad.run) && p.sta > 1 && !p.crouch && !has('fracture');
  p.sprint = sprinting;
  const fx = Math.cos(p.yaw), fy = Math.sin(p.yaw), rx = -Math.sin(p.yaw), ry = Math.cos(p.yaw);
  const step = (vx, vy) => { if (BIOME[bAt(tIdx(p.x + vx, p.y))].pass) p.x += vx; if (BIOME[bAt(tIdx(p.x, p.y + vy))].pass) p.y += vy; };
  if (p.moving) {
    p.eating = null; p.drinking = false;
    const base = (1.4 + p.growth * .012) * 4;
    const legs = has('fracture') ? .5 : has('limp') ? .78 : 1, weak = p.hp < 50 ? .6 + .4 * p.hp / 50 : 1;
    const sp = base * Math.max(.35, bio.speed) * (p.crouch ? .5 : 1) * (sprinting ? [2.4, 2.8, 2.5, 2][st] : 1) * legs * weak * Math.min(1, len);
    step((fx * f + rx * s) / len * sp * dt, (fy * f + ry * s) / len * sp * dt); // sp already scales with how far the stick is pushed
    p.bob += dt * (sprinting ? 11 : 6.5);
    p.stepT = (p.stepT || 0) - dt * (sprinting ? 1.8 : 1); if (p.stepT <= 0) { p.stepT = .42; play('stepMe', 0, .5 + st * .3); if (bio.cover >= .5 && !p.crouch) play('rustle', 0, .15); }
    const ti = tIdx(p.x, p.y); if (ti !== G.lastTile) { G.lastTile = ti; reveal(p.x, p.y, G.night ? 4 : 7); }
  }
  if (p.lunge > 0) { const k = Math.min(p.lunge, dt); p.lunge -= dt; const v = pSize() * 2.2 * k; step(fx * v, fy * v); }
  p.sta = clamp(p.sta + (sprinting ? -14 * (has('ribs') ? 1.4 : 1) * (has('tail') ? 1.2 : 1) : 9 * (p.food < 15 ? .5 : 1) * (has('ribs') ? .5 : 1)) * dt, 0, 100);
  p.food = clamp(p.food - HUNGER * dt * (sprinting ? 1.6 : 1), 0, 100);
  p.water = clamp(p.water - THIRST * dt * (F.drought ? 1.25 : 1) * (sprinting ? 1.4 : 1), 0, 100);
  if (p.food <= 0) hurt(.6 * dt, 'starved');
  if (p.water <= 0) hurt(.9 * dt, 'died of thirst');
  // wounds heal with time, faster while you rest, slowly if you are starving
  p.resting = p.crouch && !p.moving && !p.eating && !p.drinking && !G.carry;
  for (const k of [...p.wounds]) {
    const w = WOUND[k]; if (!w || !w.heal) continue;
    p.woundT[k] = (p.woundT[k] ?? w.heal) - dt * (p.resting ? w.rest : 1) * (p.food > 20 && p.water > 20 ? 1 : .25);
    if (p.woundT[k] <= 0) healWound(k);
  }
  if (has('bleed')) { hurt(.1 * dt, 'bled to death'); if ((bio.k === 'swamp' || bio.k === 'mud') && G.rng() < dt * .004) addWound('infection'); }
  if (has('infection')) hurt(.08 * dt, 'killed by an infected wound');
  // health comes back only while you rest, and resting anywhere but deep cover is an invitation
  if (p.food > 25 && p.water > 25 && !has('infection')) p.hp = Math.min(100, p.hp + (p.resting ? (has('bleed') ? .15 : .5) : .03) * dt);
  p.hidden = p.crouch && bio.cover >= .5 || (G.stormT > G.time && F.stormHunt);
  if (p.resting && !p.hidden && !momNear()) { G.exposed += dt; if (!F.toldExposed && G.exposed > 3) { F.toldExposed = 1; toast('Resting out in the open. Anything could find you here.'); } }
  else G.exposed = Math.max(0, G.exposed - dt * 2);
  if (!F.toldRest && p.hp < 70 && G.mode === 'play') { F.toldRest = 1; toast(`Crouch (${keyName('crouch')}) and stay still in deep cover to rest and heal.`); }
  if (p.eating) {
    const c = p.eating;
    if (c.dead || c.claimed || dist(c, p) > reach(c) + 6 || p.food >= 99.5) p.eating = null;
    else { const amt = Math.min(14 * (has('jaw') ? .7 : 1) * dt, c.meat, 100 - p.food); c.meat -= amt; p.food += amt; p.growth = Math.min(100, p.growth + amt * GROWTH_PER_FOOD); G.lastMealT = G.time; if (c.meat <= 0) c.dead = 1; if (dist(p, nestPos()) < 120) F.nestBlood = 1; mealThief(c, dt); }
  }
  if (p.drinking) {
    if (!nearWater(p.x, p.y, 1) || p.water >= 99.5) p.drinking = false;
    else {
      p.water = Math.min(100, p.water + 22 * dt);
      const croc = G.ents.find(e => e.sp === 'croc' && !e.dead && e.calm < G.time && dist(e, p) < 110);
      if (croc && !momNear() && G.rng() < dt * .5) raise('drink', croc);
    }
  }
  // straying from the nest while young
  const nd = dist(p, nestPos());
  if (stage() <= 1 && !F.motherGone && !F.lost && nd > NEST_WARN && !F.warnedNest) { F.warnedNest = 1; toast('The smell of the nest is getting faint.'); }
  if (nd < NEST_WARN * .6) F.warnedNest = 0;
  // your trail: what stalkers follow
  G.trailT -= dt; if (G.trailT <= 0) { G.trailT = 2; G.trail.push({ x: p.x, y: p.y }); if (G.trail.length > 40) G.trail.shift(); }
}
const reach = e => 8 + (e.sp === 'carcass' ? 4 + Math.sqrt(e.max) * .35 : SPECIES[e.sp].sz * e.scale * .55) + pSize() * .4;
function hurt(n, cause, from) {
  const p = G.p; p.hp -= n; p.cause = cause;
  if (G.sc && G.mode === 'event') { G.sc.hurtN += n; if (from) G.sc.hurtFrom = from; return; }
  if (n > 2) { G.flash = Math.min(1, .45 + n / 30); G.shake = Math.max(G.shake, Math.min(.7, n / 30)); play('hurt', 0, Math.min(1, n / 15)); if (from) hitDir(from); }
}
// a hit leaves marks: bad ones bleed, legs break, faces lose eyes
function injure(n, wound) {
  if (wound === 'limp' && n >= 35) wound = 'fracture';
  if (wound === 'flank' && n >= 28 && G.rng() < .4) addWound('ribs');
  if (wound === 'jaw' && n >= 25 && G.rng() < .3) addWound('eye');
  if (wound) addWound(wound);
  if (n >= 10 && G.rng() < Math.min(.9, n / 30)) addWound('bleed');
}
function addWound(k) {
  const p = G.p, w = WOUND[k]; if (!w) return;
  if (k === 'limp' && has('fracture')) return;
  const fresh = !p.wounds.includes(k);
  if (fresh) p.wounds.push(k);
  if (w.heal) p.woundT[k] = w.heal;
  if (k === 'eye' && !p.blind) p.blind = G.rng() < .5 ? 'left' : 'right';
  if (fresh && w.gain) toast(w.gain);
  if (fresh && (k === 'eye' || k === 'fracture' || k === 'tail')) log(w.gain.replace(/\..*$/, '') + ' on day ' + day() + '.');
}
function healWound(k) {
  const p = G.p; p.wounds = p.wounds.filter(x => x !== k); delete p.woundT[k];
  if (WOUND[k].lose) toast(WOUND[k].lose);
  if (k === 'fracture') { addWound('limp'); G.p.woundT.limp = 700; }
}

// Something bigger smells your meal and comes for it.
function mealThief(c, dt) {
  if (G.thiefT > G.time || stage() >= 3 || c.meat < 25 || (G.F.nest && momNear())) return;
  if (G.rng() > dt * .012 * (G.night ? 1.6 : 1)) return;
  G.thiefT = G.time + 150;
  const a = G.rng() * 6.28, x = c.x + Math.cos(a) * 200, y = c.y + Math.sin(a) * 200;
  if (stage() <= 1 && (G.night || G.rng() < .4)) {
    const pack = spawnGroup('raptor', null, 0, [x, y]);
    for (const r of pack) { r.state = 'thief'; r.meal = c; r.mob = 1; }
  } else {
    const t = ent('trex', x, y, { tag: 'thief', scale: .95 + G.rng() * .15, col: ['#463a30', '#55402e', '#3e3a34'][G.rng() * 3 | 0], state: 'thief', meal: c });
    t.calm = 0;
  }
  toast('Something has smelled the blood.');
}

/* =============== animals =============== */
function visibility() {
  const p = G.p, b = biomeAt(p.x, p.y);
  let v = 1 - b.cover * (p.crouch ? 1 : .35);
  if (G.stormT > G.time) v *= .55;
  return v * (.65 + pScale() * .55);
}
// how loud your smell is: blood, a fresh meal and weakness all carry
const scentMul = () => { const p = G.p; return (1 + (p.hp < 60 ? .6 : 0) + (G.time - G.lastMealT < 20 ? .5 : 0) + (has('bleed') ? 1.2 : 0)) * (G.stormT > G.time ? .4 : 1); };
// Is the player upwind of e, close enough for e to smell them?
function smells(e, d) {
  const S = SPECIES[e.sp], p = G.p;
  if (has('bleed') && d < 90) return true;
  if (d > S.sense * 2 * scentMul()) return false;
  const wx = Math.cos(G.wind), wy = Math.sin(G.wind);
  return ((e.x - p.x) * wx + (e.y - p.y) * wy) / Math.max(1, d) > .65;
}
function moveTo(e, tx, ty, speed, dt) {
  const dx = tx - e.x, dy = ty - e.y, d = Math.hypot(dx, dy);
  if (d < Math.max(2, speed * dt)) { e.moving = false; return true; }
  const b = BIOME[bAt(tIdx(e.x, e.y))];
  const s = speed * (e.sp === 'croc' || e.sp === 'gar' ? 1 : Math.max(.4, b.speed || .5)) * (e.hp < e.maxHp * .5 ? .6 : 1) * dt;
  const nx = e.x + dx / d * s, ny = e.y + dy / d * s;
  let moved = false;
  if (canWalk(e, nx, e.y)) { e.x = nx; moved = true; }
  if (canWalk(e, e.x, ny)) { e.y = ny; moved = true; }
  e.moving = moved; e.stuck = moved ? 0 : (e.stuck || 0) + dt;
  if (!moved) { e.wait = 0; e.tx = e.x + (G.rng() - .5) * 200; e.ty = e.y + (G.rng() - .5) * 200; }
  const want = Math.atan2(dy, dx); let da = want - e.dir; da = Math.atan2(Math.sin(da), Math.cos(da)); e.dir += da * Math.min(1, dt * 4);
  return false;
}
function pickWander(e, r, home) {
  const S = SPECIES[e.sp];
  for (let k = 0; k < 8; k++) {
    const cx0 = home ? home[0] : e.x, cy0 = home ? home[1] : e.y;
    const x = cx0 + (G.rng() - .5) * r * 2, y = cy0 + (G.rng() - .5) * r * 2;
    if (canWalk(e, x, y) && (!S.biomes || S.biomes.includes(biomeAt(x, y).k) || k > 5)) { e.tx = x; e.ty = y; return; }
  }
}
function flee(e, from, secs) {
  for (const o of groupOf(e)) { o.state = 'flee'; o.fleeT = G.time + secs; const far = Math.min(400, SPECIES[o.sp].sz * 25 + 60), a = Math.atan2(o.y - from.y, o.x - from.x) + (G.rng() - .5) * .6; o.tx = o.x + Math.cos(a) * far; o.ty = o.y + Math.sin(a) * far; }
}
function huntPlayer(e, secs) { for (const o of groupOf(e)) { o.state = 'hunt'; o.target = 'player'; o.huntGiveUp = G.time + secs; } }
function startAttack(e, secs) { for (const o of groupOf(e)) { o.state = 'attack'; o.atkEnd = G.time + secs; o.atkT = G.time + .5 + G.rng() * .9; o.calm = 0; } }
function prey(e) {
  let best = null, bd = SPECIES[e.sp].sense;
  for (const o of G.ents) {
    if (o.dead || o === e) continue;
    const ok = e.sp === 'raptor' ? (o.sp === 'thesc' || o.sp === 'didel' || o.sp === 'mesodma') : e.sp === 'trood' ? o.sp === 'mesodma' : e.tag === 'stranger' ? (o.sp === 'edmonto' || o.sp === 'pachy') : false;
    if (!ok) continue; const d = dist(o, e); if (d < bd) { bd = d; best = o; }
  }
  return best;
}
function nearestCarcass(e, r) { let best = null, bd = r; for (const o of G.ents) if (o.sp === 'carcass' && !o.dead && o.meat > 5) { const d = dist(o, e); if (d < bd) { bd = d; best = o; } } return best; }

function think(e, dt) {
  const S = SPECIES[e.sp], p = G.p, F = G.F;
  if (e.sp === 'carcass') { e.meat -= dt * .03; if (e.meat <= 0) e.dead = 1; return; }
  const d = dist(e, p);
  e.running = false; e.creep = false;
  if (e.stun > G.time) { e.moving = false; return; }
  // one of your family is coming at it: it stops hunting you and turns to face them
  if (e.foe) {
    if (e.foe.dead || e.foe.job !== 'defend' || G.time > e.foeT || e.state === 'flee' || e.state === 'leave') e.foe = null;
    else if (dist(e, e.foe) < 130) { e.moving = false; const a = Math.atan2(e.foe.y - e.y, e.foe.x - e.x); e.dir += Math.atan2(Math.sin(a - e.dir), Math.cos(a - e.dir)) * Math.min(1, dt * 6); return; }
  }
  e.pt = (e.pt || G.rng() * .25) - dt;
  if (e.pt <= 0 && G.mode === 'play') { e.pt = .25; perceive(e, d); }
  if (e.tag === 'mother' || e.tag === 'sibling') e.food = Math.max(0, (e.food ?? 60) - HUNGER * .8 * dt);
  if (e.tag === 'mother' && e.state !== 'leave') return thinkMother(e, dt, d);
  switch (e.state) {
    case 'flee':
      e.running = true;
      if (S.sz < 15 && (e.zig = (e.zig || 0) - dt) <= 0) { e.zig = .35 + G.rng() * .3; const a = Math.atan2(e.ty - e.y, e.tx - e.x) + (G.rng() - .5) * 1.8, r = Math.hypot(e.tx - e.x, e.ty - e.y); e.tx = e.x + Math.cos(a) * r; e.ty = e.y + Math.sin(a) * r; }
      if (moveTo(e, e.tx, e.ty, S.run * .9, dt) || G.time > e.fleeT) { e.state = 'wander'; e.wait = 1 + (S.sz < 6 ? 3 : 0); }
      return;
    case 'leave': {
      const a = Math.atan2(e.y - p.y, e.x - p.x); moveTo(e, e.x + Math.cos(a) * 100, e.y + Math.sin(a) * 100, S.speed * 1.6, dt);
      if (d > 900) e.dead = 1; return;
    }
    case 'thief': {
      const c = e.meal;
      if (!c || c.dead) { e.state = e.tag === 'thief' ? 'leave' : 'wander'; return; }
      e.running = dist(e, c) > 60;
      if (moveTo(e, c.x, c.y, e.running ? S.run * .6 : S.speed, dt) || dist(e, c) < reach(c) * .8) {
        if (p.eating === c || dist(p, c) < reach(c) + 10) { if (raise('noticed', e)) return; }
        claim(c, e);
      }
      return;
    }
    case 'hunt': {
      const tgt = e.target === 'player' ? p : e.target;
      if (!tgt || tgt.dead || (e.target === 'player' && (e.calm > G.time || G.mode !== 'play' || G.carry))) { e.state = 'wander'; e.target = null; return; }
      e.running = true;
      const td = dist(e, tgt);
      if (e.target === 'player') {
        if (e.sp === 'croc' && !inWater(p.x, p.y) && !nearWater(p.x, p.y, 0)) { e.state = 'wander'; e.target = null; e.calm = G.time + 15; return; }
        if (td < reach(e) * .85) { e.state = 'wander'; e.target = null; if (!raise('noticed', e)) { if (FIGHTERS.includes(e.sp)) startAttack(e, 25); else e.calm = G.time + 40; } return; }
        if (td > S.sense * 2.2 || (p.hidden && !e.scented && td > 40 && G.rng() < dt * .8)) { e.state = 'wander'; e.target = null; e.calm = G.time + 8; return; }
      } else if (td < S.sz * e.scale * .6 + 4) { kill(tgt, 1, true); e.state = 'eat'; e.eatT = G.time + 25; e.hungerT = G.time + 150 + G.rng() * 150; return; }
      if (G.time > (e.huntGiveUp || 1e9) || e.stuck > 1.5) { if (e.target === 'player') e.calm = G.time + 10; e.state = 'wander'; e.target = null; e.stuck = 0; return; }
      moveTo(e, tgt.x, tgt.y, (e.target === 'player' && e.sp !== 'raptor' ? S.run * .8 : S.run), dt);
      return;
    }
    case 'eat': {
      const c = e.meal && !e.meal.dead ? e.meal : nearestCarcass(e, 120);
      if (!c || G.time > e.eatT) { e.state = e.tag === 'thief' ? 'leave' : 'wander'; if (c && c.claimed === e) c.claimed = null; return; }
      if (dist(e, c) > 6 + Math.sqrt(c.max) * .3) moveTo(e, c.x, c.y, S.speed, dt); else { e.moving = false; c.meat -= dt * 1.5; }
      return;
    }
    case 'attack': return thinkAttack(e, dt, d);
    case 'stalk': return thinkStalk(e, dt, d);
    case 'nestraid': return thinkRaid(e, dt, d);
  }
  if (e.tag === 'sibling') {
    e.scale = Math.max(e.scale, pScale() * (e.runt ? .8 : .9));
    if (e.stay) {
      if (dist(e, { x: e.stay[0], y: e.stay[1] }) > 12) moveTo(e, e.stay[0], e.stay[1], S.speed, dt); else e.moving = false;
      if (d > 450) { e.dead = 1; F.sibAlive = Math.max(0, (F.sibAlive || 0) - 1); log('You left your sibling beside your mother\'s body on day ' + day() + '. You never saw it again.'); }
      return;
    }
    if (G.carry) { const m = G.carry.by; if (dist(e, m) > 30) { e.running = true; moveTo(e, m.x, m.y, 30, dt); } else e.moving = false; return; }
    if (sibJob(e, dt, d)) return;
    const side = e.runt ? -1 : 1;
    if (d > 20) { e.running = d > 60; moveTo(e, p.x - Math.cos(p.yaw) * 12 - Math.sin(p.yaw) * 6 * side, p.y - Math.sin(p.yaw) * 12 + Math.cos(p.yaw) * 6 * side, d > 60 ? 22 + p.growth * .1 : 6 + p.growth * .05, dt); } else e.moving = false;
    return;
  }
  if (e.sp === 'gar') { e.wait -= dt; if (e.wait <= 0) { e.wait = 3 + G.rng() * 5; pickWander(e, 70); } moveTo(e, e.tx, e.ty, S.speed, dt); return; }
  if ((e.sp === 'raptor' && e.leader || e.tag === 'stranger' || e.sp === 'trood') && G.time > e.hungerT && (e.tag === 'stranger' || G.night || G.rng() < .3)) {
    const c = nearestCarcass(e, 300);
    if (c && !c.claimed) { for (const o of groupOf(e)) { o.state = 'eat'; o.meal = c; o.eatT = G.time + 30; } e.hungerT = G.time + 120; return; }
    const t = prey(e); if (t) { for (const o of groupOf(e)) { o.state = 'hunt'; o.target = t; o.huntGiveUp = G.time + 25; } }
    else e.hungerT = G.time + 30;
  }
  if (e.tag === 'rival' && G.rng() < dt * .1) { const c = nearestCarcass(e, 400); if (c && !c.claimed) { e.state = 'eat'; e.meal = c; e.eatT = G.time + 40; return; } }
  if (e.g && !e.leader) {
    const L = groupOf(e).find(o => o.leader);
    if (L) { if (!e.off) e.off = [(G.rng() - .5) * 50, (G.rng() - .5) * 50]; const tx = L.x + e.off[0] * (S.sz < 6 ? .3 : 1), ty = L.y + e.off[1] * (S.sz < 6 ? .3 : 1); if (Math.hypot(tx - e.x, ty - e.y) > 8) moveTo(e, tx, ty, S.speed * 1.2, dt); else e.moving = false; return; }
    e.leader = true;
  }
  e.wait -= dt;
  if (e.wait > 0) { e.moving = false; return; }
  const home = e.home || (e.tag === 'rival' || e.tag === 'grudge' ? [p.x, p.y] : null);
  if (!e.tx || moveTo(e, e.tx, e.ty, S.speed, dt)) { e.wait = 2 + G.rng() * 6; pickWander(e, e.tag === 'rival' ? 500 : e.home ? 300 : S.sz < 6 ? 60 : 160, home); }
}

// Real-time fight: close in, strike every second or so, give up when badly hurt.
function thinkAttack(e, dt, d) {
  const S = SPECIES[e.sp], p = G.p;
  if (G.mode !== 'play') { e.moving = false; return; }
  if (e.hp < e.maxHp * .35 || G.time > e.atkEnd || G.carry) { flee(e, p, 8); for (const o of groupOf(e)) o.calm = G.time + 60; return; }
  const r = reach(e) * .8;
  if (d > r) { e.running = true; moveTo(e, p.x, p.y, S.run * .8, dt); return; }
  e.moving = false; e.dir = Math.atan2(p.y - e.y, p.x - e.x);
  if (G.time > e.atkT) { e.atkT = G.time + 1.1 + G.rng() * .9; npcStrike(e); }
}
function npcStrike(e) {
  const S = SPECIES[e.sp], p = G.p, st = stage(), [pan, behind] = panFor(e);
  const chance = .55 + (p.resting ? .25 : 0) - (p.sprint ? .2 : 0) - (G.time - (p.lastAtk || -9) < .5 ? .2 : 0) + (behind ? .1 : 0);
  e.strikeT = G.time; play('whoosh', pan, .6, behind);
  if (G.rng() > chance) return;
  const dmg = (S.bite || 4) * [1, .55, .25, .08][st] * e.scale;
  hurt(dmg, e.sp === 'raptor' ? 'killed by Acheroraptors' : 'killed by a ' + S.name, e);
  play('bite', pan, .7, behind);
  if (G.rng() < .35) addWound('bleed');
  if (st <= 1 && G.rng() < .06) addWound(G.rng() < .5 ? 'flank' : 'limp');
}

// Stalking: follow your trail at a distance, creep in close, strike from behind.
function thinkStalk(e, dt, d) {
  const S = SPECIES[e.sp], p = G.p;
  if (G.mode !== 'play') { e.moving = false; return; }
  if (G.time > e.stalkEnd || e.calm > G.time || G.carry) return endStalk(e, G.carry ? '' : 'lost');
  let tx, ty;
  if (d < 170) {
    tx = p.x; ty = p.y;
    if (p.blind) { const a = p.yaw + (p.blind === 'left' ? -1.9 : 1.9); tx += Math.cos(a) * 40; ty += Math.sin(a) * 40; }   // slide round to your blind side
    else if (d > 45) { const a = p.yaw + Math.PI + (e.id % 3 - 1) * .8; tx += Math.cos(a) * 35; ty += Math.sin(a) * 35; } // circle behind you
  } else {
    const c = G.trail[Math.max(0, G.trail.length - 4)] || p; tx = c.x; ty = c.y;   // where you were a few seconds ago
    if (inWater(tx, ty) && !e.scented) { e.cold = (e.cold || 0) + dt; if (e.cold > 6) return endStalk(e, 'water'); }
  }
  if (e.g && !e.leader && e.off) { tx += e.off[0] * .6; ty += e.off[1] * .6; }
  if (p.hidden && d < 150 && !smells(e, d)) {
    e.search = (e.search || 0) + dt; tx = p.x + Math.sin(G.time * .5 + e.id) * 80; ty = p.y + Math.cos(G.time * .4 + e.id) * 80;
    if (e.search > 14) return endStalk(e, 'hid');
  }
  e.creep = d < 320;
  moveTo(e, tx, ty, d > 320 ? S.speed * 2.2 : d > 150 ? S.speed * 1.2 : S.speed * .75, dt);
  if (inView(e, d) && !(p.hidden && d > 70)) { e.seenT = (e.seenT || 0) + dt; if (e.seenT > 1.3) return spotted(e); }
  if (d < reach(e) + 18 && (!inView(e, d, 1.1) || p.resting) && G.time > (G.ambushT || 0)) {
    G.ambushT = G.time + 25;
    const ra = relAngle(e), blindHit = !!p.blind && (p.blind === 'left' ? ra < 0 : ra > 0);
    for (const o of groupOf(e)) { o.state = 'wander'; o.ambush = 1; o.fromBlind = blindHit; o.wasResting = p.resting; }
    if (!raise('noticed', e)) { if (FIGHTERS.includes(e.sp)) startAttack(e, 30); else { hurt(20, 'killed by a ' + S.name + ' out of nowhere', e); injure(20, 'flank'); e.calm = G.time + 90; } }
  }
}
function spotted(e) {
  const p = G.p, F = G.F;
  if (FIGHTERS.includes(e.sp) && (G.night || stage() === 0 || p.hp < 50 || has('bleed')) && G.rng() < .6 && !momNear()) { toast('It knows you have seen it. It comes anyway.'); startAttack(e, 30); return; }
  if (e.sp === 'trex') { for (const o of groupOf(e)) o.state = 'wander'; e.calm = 0; if (!raise('noticed', e)) e.calm = G.time + 60; return; }
  flee(e, p, 6); for (const o of groupOf(e)) o.calm = G.time + 90;
  toast(F.toldSpotted ? 'It melts back into the undergrowth.' : 'You catch it watching you. It melts back into the undergrowth.'); F.toldSpotted = 1;
}
function endStalk(e, why) {
  for (const o of groupOf(e)) { if (o.state === 'stalk') o.state = 'wander'; o.calm = G.time + 60; o.search = 0; o.cold = 0; }
  if (why === 'water') toast('Something that was following you has lost your trail at the water.');
  if (why === 'hid') toast('Something that was hunting you has given up and gone.');
}
// The director: every few seconds, decide whether something has caught your scent and starts to follow.
function director(dt) {
  const F = G.F, p = G.p, st = stage();
  G.dirT -= dt; if (G.dirT > 0) return; G.dirT = 3;
  if (G.mode !== 'play' || G.carry || G.time < G.gapUntil) return;
  if (G.ents.some(e => !e.dead && (e.state === 'stalk' || e.state === 'attack' || e.state === 'nestraid'))) return;
  const k = .012 * (G.night ? 2.4 : 1) * [1.5, 1.2, .7, .25][st] * scentMul() * (p.hp < 50 ? 1.4 : 1) * (p.resting && !p.hidden ? 3.5 : p.hidden ? .45 : 1) * (G.noiseT > G.time ? 2.5 : 1) * (momNear() ? .15 : 1) * (F.nest ? .5 : 1);
  if (G.rng() < k) startStalk();
}
function startStalk() {
  const p = G.p, st = stage(), F = G.F, opts = [];
  const g = findTag('grudge'); if (g && st < 3) opts.push([g, 3]);
  const s = findTag('stranger'); if (s && st < 2 && dist(s, p) < 2500 && !F.nest) opts.push([s, .5]);
  const r = findTag('rival'); if (r && (F.rival || 0) < 0 && p.hp < 70) opts.push([r, 1.5]);
  for (const e of G.ents) if (!e.dead && e.sp === 'raptor' && e.leader && e.state !== 'flee' && dist(e, p) < 1800 && !(F.denClaimed && st >= 2) && pSize() < SPECIES.raptor.sz * 3) opts.push([e, 2]);
  for (const e of G.ents) if (!e.dead && e.sp === 'trood' && dist(e, p) < 1400 && st <= 1) opts.push([e, 1.2]);
  let pick = null, tot = opts.reduce((a, o) => a + o[1], 0), roll = G.rng() * tot;
  for (const [e, w] of opts) { roll -= w; if (roll <= 0) { pick = e; break; } }
  if (!pick && st <= 2) {   // something new comes up the wind: it smelled you from downwind
    const x = p.x + Math.cos(G.wind) * 700, y = p.y + Math.sin(G.wind) * 700;
    if (BIOME[bAt(tIdx(x, y))].pass) pick = spawnGroup(st <= 1 && G.rng() < .4 ? 'trood' : 'raptor', null, 0, [x, y])[0];
  }
  if (!pick) return;
  const sc = smells(pick, dist(pick, p)) ? 1 : 0;
  for (const o of groupOf(pick)) { o.state = 'stalk'; o.stalkEnd = G.time + 150; o.seenT = 0; o.ambush = 0; o.calm = 0; o.scented = sc; o.search = 0; o.cold = 0; }
}
// An egg thief creeps to the nest. If you are near, it is an encounter; if not, an egg is gone.
function thinkRaid(e, dt, d) {
  const S = SPECIES[e.sp], F = G.F, n = nestPos(), dn = dist(e, n);
  if (!F.nest || !(F.eggs > 0)) { e.state = 'leave'; e.calm = 1e9; return; }
  if (G.mode !== 'play') { e.moving = false; return; }
  e.creep = dn < 250;
  if (dn > 34) { moveTo(e, n.x, n.y, dn > 250 ? S.speed * 1.6 : S.speed * .7, dt); return; }
  if (d < 220 && raise('noticed', e)) return;
  F.eggs--; F.eggStolen = 1; e.state = 'leave'; e.calm = 1e9;
  if (d < 600) toast('Something is running from the nest, with something in its jaws.');
  log('A Pectinodon stole an egg from the nest on day ' + day() + '.');
}

/* =============== family: food and defence =============== */
const HUNGRY = 60;   // below this, family will come to a food call; above it they ignore you
function kinEat(e, dt) {
  const c = e.meal;
  if (!c || c.dead || c.meat < 2 || c.claimed || e.food >= 94) { e.job = 'idle'; e.meal = null; if (e.food > HUNGRY && e.shared) { e.shared = 0; if (e.tag === 'mother') G.F.mbond = (G.F.mbond || 0) + .5; else G.F.bond = (G.F.bond || 0) + .5; } return; }
  const S = SPECIES.trex, r = S.sz * e.scale * .36 + 3;
  if (dist(e, c) > r) { e.running = dist(e, c) > 90; moveTo(e, c.x, c.y, e.tag === 'mother' ? (e.running ? S.run * .6 : S.speed * 1.4) : 10 + G.p.growth * .12, dt); return; }
  e.moving = false; e.dir += Math.atan2(Math.sin(Math.atan2(c.y - e.y, c.x - e.x) - e.dir), Math.cos(Math.atan2(c.y - e.y, c.x - e.x) - e.dir)) * Math.min(1, dt * 4);
  const bite = Math.min(c.meat, (e.tag === 'mother' ? 7 : 3.5) * dt); c.meat -= bite; e.food = Math.min(100, e.food + bite * (e.tag === 'mother' ? .9 : 4)); if (c.meat <= 0) c.dead = 1;
}
// Your sibling: follows you, but answers a call for help or food first. It can be hurt, and it can die.
function sibJob(e, dt, d) {
  const p = G.p, S = SPECIES.trex, hp = S.sz * e.scale * 3; if (e.maxHp !== hp) { e.hp = hp * (e.hp / e.maxHp); e.maxHp = hp; } e.hp = Math.min(hp, e.hp + hp * .01 * dt);
  if (!e.job || e.job === 'idle') { if (p.eating && !p.eating.dead && e.food < HUNGRY && dist(e, p.eating) < 100) { e.job = 'eat'; e.meal = p.eating; } else return false; }
  if (e.job === 'eat') { kinEat(e, dt); return true; }
  if (e.job === 'come') { e.running = true; if (d < 14 + pSize()) e.job = 'idle'; else moveTo(e, p.x, p.y, 24 + p.growth * .12, dt); return true; }
  if (e.job === 'defend') {
    const t = e.target; if (!t || t.dead || (t.state === 'flee' || t.state === 'leave') && dist(e, t) > 45 || dist(t, p) > 420 || G.time > e.jobT) { e.job = 'idle'; return false; }
    const T0 = SPECIES[t.sp], r = S.sz * e.scale * .4 + T0.sz * t.scale * .3 + 3;
    if (dist(e, t) > r) { e.running = true; moveTo(e, t.x, t.y, 30 + p.growth * .12, dt); return true; }
    e.moving = false; e.dir = Math.atan2(t.y - e.y, t.x - e.x);
    if (G.time > (e.atkT || 0)) {
      e.atkT = G.time + 1; e.strikeT = G.time; const [pan, b] = panFor(e); play('bite', pan, .7, b); play('chirp', pan, .5, b);
      const mine = S.sz * e.scale, theirs = T0.sz * t.scale; t.hp -= mine * (.7 + G.rng() * .5); burst(t.x, t.y, .4, { n: 8, color: '#7a1c14', spread: 1, up: 1.2, size: .05 });
      if (t.hp <= 0) kill(t, 1, false); else if (G.rng() < (mine > theirs ? .6 : .28)) { flee(t, e, 8); for (const o of groupOf(t)) o.calm = G.time + 60; }
      else if (G.rng() < .5) { e.hp -= (T0.bite || theirs * .6) * .5; t.strikeT = G.time;
        if (e.hp <= 0) { kill(e); log('Your sibling died defending you on day ' + day() + '.'); }
        else if (e.hp < e.maxHp * .3) { e.job = 'come'; } }
    }
    return true;
  }
  return false;
}

/* =============== your mother =============== */
const momNear = () => { const m = findTag('mother'); return !G.F.motherGone && m && !m.down && m.job !== 'fetch' && m.job !== 'return' && dist(m, G.p) < 170; };
const isThreat = o => o.tag !== 'mother' && (o.state === 'attack' || (o.state === 'nestraid' && dist(o, nestPos()) < 220) || (o.state === 'stalk' && dist(o, G.p) < 120) || (o.state === 'hunt' && o.target === 'player' && (FIGHTERS.includes(o.sp) || o.sp === 'pachy')));
function thinkMother(e, dt, d) {
  const S = SPECIES.trex, p = G.p, F = G.F, n = nestPos(), slow = (F.momHp < 50 ? .65 : 1) * (F.motherFate === 'sick' ? .6 : 1);
  if (e.down) { e.moving = false; return; }
  if (G.carry && G.carry.by === e) { if (moveTo(e, G.carry.to[0], G.carry.to[1], S.speed * 1.8, dt)) dropPlayer(); return; }
  e.scanT = (e.scanT || 0) - dt;
  if (e.scanT <= 0) {
    e.scanT = .5;
    if (!['defend', 'hunt', 'fetch', 'return', 'cross', 'wade', 'pickup', 'carry'].includes(e.job) && d < 520 && F.motherFate !== 'sick') {
      const th = G.ents.find(o => !o.dead && isThreat(o) && dist(o, p) < 170);
      if (th) { e.job = 'defend'; e.target = th; for (const o of groupOf(th)) { o.foe = e; o.foeT = G.time + 8; } }
    }
  }
  switch (e.job) {
    case 'eat': return kinEat(e, dt);
    case 'defend': {
      const t = e.target; if (!t || t.dead || (t.state === 'flee' || t.state === 'leave') && dist(e, t) > 70) { e.job = 'idle'; break; }
      e.running = true; if (moveTo(e, t.x, t.y, S.run * .75 * slow, dt) || dist(e, t) < reach(t) + 8) momStrike(e, t); return;
    }
    case 'come': { e.running = d > 80; if (moveTo(e, p.x, p.y, d > 80 ? S.run * .65 * slow : S.speed, dt) || d < 40) e.job = 'idle'; return; }
    case 'pickup': {
      if (G.mode !== 'play') { e.moving = false; return; }
      e.running = d > 60;
      if (d < reach(e) * .8 || moveTo(e, p.x, p.y, d > 60 ? S.run * .9 : S.speed * 1.5, dt)) startCarry(e, e.next === 'water' ? G.waterSpot : [n.x + 6, n.y + 4]);
      return;
    }
    case 'guard': { e.moving = false; e.dir = Math.atan2(p.y - e.y, p.x - e.x); if (G.time > e.jobT || d > 200) e.job = 'idle'; return; }
    case 'fetch': {
      if (!e.fpt) e.job = 'idle';
      else if (moveTo(e, e.fpt[0], e.fpt[1], S.speed * 1.6, dt)) { if (!e.jobT) e.jobT = G.time + 15 + G.rng() * 15; if (G.time > e.jobT) { e.job = 'return'; e.carrying = 1; e.fpt = null; e.jobT = 0; } }
      return;
    }
    case 'return': {
      const tgt = F.nest ? { x: n.x + 10, y: n.y - 6 } : p;
      if (moveTo(e, tgt.x, tgt.y, S.speed * 1.6, dt) || dist(e, tgt) < 26) {
        e.carrying = 0; e.job = 'idle'; e.food = Math.min(100, (e.food || 0) + 45);
        carcass(e.x + Math.cos(e.dir) * 14, e.y + Math.sin(e.dir) * 14, F.nest ? 60 : 110, 'Thescelosaurus carcass');
        F.momFeeds = (F.momFeeds || 0) + 1;
        if (F.momFeeds === 1) F.momDropped = 1; else toast('Your mother has brought food.');
      }
      return;
    }
    case 'hunt': {
      const t = e.target; if (!t || t.dead) { e.job = 'idle'; G.F.motherFate = 'leave'; return; }
      e.running = true;
      if (moveTo(e, t.x, t.y, S.run * .6, dt) || dist(e, t) < reach(t) * .9) { F.momStruck = 1; e.job = 'wade'; e.moving = false; t.state = 'wander'; t.calm = G.time + 200; }
      return;
    }
    case 'cross': {
      if (!e.fpt) { e.job = 'idle'; F.motherFate = 'leave'; return; }
      moveTo(e, e.fpt[0], e.fpt[1], S.speed * 1.1, dt);
      if (inWater(e.x, e.y)) { F.momInWater = 1; e.job = 'wade'; }
      else if (e.stuck > 3) { e.job = 'idle'; F.motherFate = 'leave'; }
      return;
    }
    case 'wade': e.moving = false; return;
  }
  if (F.nest) {
    if ((p.food < 55 || e.begged) && G.time > (e.fedT || 0) && !nearestCarcass(n, 140) && !nearestCarcass(p, 100)) return startFetch(e);
    if (F.carriedWater && p.water < 40 && G.time > (e.waterT || 0)) { e.job = 'pickup'; e.next = 'water'; e.waterT = G.time + 200; toast('Your mother comes to take you to water.'); return; }
    if (d > NEST_ROAM && G.time > (e.retrT || 0) && !F.nightWander) { e.job = 'pickup'; e.next = 'nest'; e.retrT = G.time + 30; return; }
    const hx = n.x + 24, hy = n.y - 12;
    if (Math.hypot(hx - e.x, hy - e.y) > 10) moveTo(e, hx, hy, S.speed, dt);
    else { e.moving = false; let da = Math.atan2(p.y - e.y, p.x - e.x) - e.dir; da = Math.atan2(Math.sin(da), Math.cos(da)); e.dir += da * Math.min(1, dt * 1.5); }
    return;
  }
  // after the nest she ranges and you follow; she waits for you, and comes looking if you fall far behind
  if (d > 520) { e.running = true; moveTo(e, p.x, p.y, S.speed * 2 * slow, dt); return; }
  if (d > 230) { e.moving = false; e.dir = Math.atan2(p.y - e.y, p.x - e.x); return; }
  e.wait -= dt;
  if (e.wait <= 0) {
    e.wait = 7 + G.rng() * 8; const a = G.rng() * 6.28; let tx = e.x + Math.cos(a) * 160, ty = e.y + Math.sin(a) * 160;
    if (Math.hypot(tx - n.x, ty - n.y) > 650) { tx = (tx + n.x) / 2; ty = (ty + n.y) / 2; }
    if (canWalk(e, tx, ty)) { e.tx = tx; e.ty = ty; }
  }
  moveTo(e, e.tx, e.ty, S.speed * .8 * slow, dt);
  if (p.food < 35 && G.time > (e.fedT || 0) && !nearestCarcass(p, 200) && F.motherFate !== 'sick') startFetch(e);
}
function startFetch(m) {
  const F = G.F, a = G.rng() * 6.28;
  let pt = null; for (let k = 0; k < 10 && !pt; k++) { const b = a + k * .7, x = m.x + Math.cos(b) * 300, y = m.y + Math.sin(b) * 300; if (BIOME[bAt(tIdx(x, y))].pass && !inWater(x, y)) pt = [x, y]; }
  if (!pt) { m.fedT = G.time + 60; return; }
  m.job = 'fetch'; m.fpt = pt; m.jobT = 0; m.fedT = G.time + 120; m.begged = 0;
  if (!F.toldFetch) { F.toldFetch = 1; toast('Your mother walks off into the ferns, nose low.'); }
  // with her gone, the nest is unguarded
  if (F.nest && F.eggs > 0 && !F.raidSent && G.rng() < .7) {
    const n = nestPos(), b = a + Math.PI + (G.rng() - .5);
    const spot = findSpot(n.x + Math.cos(b) * 420, n.y + Math.sin(b) * 420, (X, Y) => landT(X, Y), 10);
    if (spot) { F.raidSent = 1; const t = ent('trood', spot[0], spot[1], { state: 'nestraid' }); t.calm = 0; }
  }
}
function momStrike(m, t) {
  const F = G.F; m.job = 'idle'; m.strikeT = G.time; burst(t.x, t.y, .4, { n: 18, color: '#8a7a5a', spread: 2, up: 2, size: .12 });
  const [pan, behind] = panFor(m); play('growl', pan, 1, behind);
  const name = SPECIES[t.sp].name;
  if ((t.sp === 'trood' || t.sp === 'didel' || (t.sp === 'raptor' && G.rng() < .35)) && G.rng() < .6) kill(t, 1, false);
  if (!t.dead) flee(t, m, 10);
  for (const o of groupOf(t)) o.calm = G.time + 200;
  if (t.sp === 'raptor') { const n = 6 + G.rng() * 18; F.momHp -= n; if (n > 15) toast('One of them laid her flank open before it ran.'); }
  if (t.sp === 'pachy') F.momHp -= G.rng() * 8;
  if (t.sp === 'trex') F.momHp -= 6 + G.rng() * 16;
  if (!F.momSaved) { F.momSaved = 1; log('Your mother drove off ' + (t.sp === 'raptor' ? 'Acheroraptors' : 'a ' + name) + ' that came for you, on day ' + day() + '.'); } else toast('Your mother drives it off.');
  if (F.momHp < 45 && !F.momHurtLogged) { F.momHurtLogged = 1; log('Your mother was badly hurt protecting you.'); }
}
function startCarry(m, to) {
  if (!to) { m.job = 'idle'; return; }
  m.job = 'carry'; G.carry = { by: m, to }; G.timeScale = 3;
  const p = G.p; p.crouch = false; p.eating = null; p.drinking = false;
  play('mother', 0, .5);
  if (m.next === 'nest') { if (!G.F.carriedBack) { G.F.carriedBack = 1; log('Your mother carried you back to the nest in her jaws.'); } else toast('Your mother scoops you up and carries you back.'); }
}
function dropPlayer() {
  const m = G.carry.by, p = G.p, nx = m.x + Math.cos(m.dir) * 16, ny = m.y + Math.sin(m.dir) * 16;
  if (BIOME[bAt(tIdx(nx, ny))].pass) { p.x = nx; p.y = ny; }
  G.carry = null; G.timeScale = 1;
  m.job = m.next === 'water' ? 'guard' : 'idle'; m.jobT = G.time + 45; m.retrT = G.time + 20;
  if (m.next === 'water') toast('She sets you down at the water\'s edge, and stands over you while you drink.');
}
// fates: chosen during the second chapter from how her life has gone, then played out in the world
function fateTick() {
  const F = G.F, m = findTag('mother');
  if (F.nest || F.motherGone || !m) return;
  if (!F.motherFate && F.momHp < 40) setFate('sick');
  if (!F.motherFate && F.fateT && G.time > F.fateT) setFate(weighted({ leave: 3 - (F.mbond >= 4 ? 1 : 0), stranger: F.strangerDead ? 0 : 2, gored: 1.4, croc: 1.1, sick: F.momHp < 75 ? 3 : .35 }));
  const near = dist(m, G.p) < 320;
  if (F.motherFate === 'gored' && !F.momStruck && m.job !== 'hunt' && near && !G.night && G.mode === 'play') {
    let t = G.ents.find(o => !o.dead && o.sp === 'trike' && dist(o, m) < 700);
    if (!t) { const a = G.rng() * 6.28, spot = findSpot(m.x + Math.cos(a) * 240, m.y + Math.sin(a) * 240, landT, 12); if (spot) t = ent('trike', spot[0], spot[1], { scale: 1 }); }
    if (t) { t.calm = G.time + 200; m.job = 'hunt'; m.target = t; if (!F.toldHunt) { F.toldHunt = 1; toast('Your mother has seen a Triceratops. She lowers her head.'); } } else F.motherFate = 'leave';
  }
  if (F.motherFate === 'croc' && !F.momInWater && m.job !== 'cross' && near && G.mode === 'play') {
    const spot = findSpot(m.x, m.y, (X, Y) => G.w.t[Y * W + X] === B.SHALLOW && G.w.depth[Y * W + X] > .35, 45);
    if (!spot) F.motherFate = 'leave';
    else { m.job = 'cross'; m.fpt = spot; if (!G.ents.some(o => !o.dead && o.sp === 'croc' && Math.hypot(o.x - spot[0], o.y - spot[1]) < 250)) ent('croc', spot[0], spot[1], { calm: G.time + 300 }); toast('Your mother turns toward the river.'); }
  }
  if (F.motherFate === 'sick') {
    if (!F.momDownT) F.momDownT = G.time + 100 + G.rng() * 80;
    if (G.time > F.momDownT && !m.down) { m.down = 1; toast('Your mother lies down, and does not get up.'); }
    if (m.down && G.time > F.momDownT + 160 && dist(m, G.p) > 400) { kill(m); F.momFate = 'sick'; F.momGoneDay = day(); log('Your mother died on day ' + day() + ', while you were somewhere else.'); }
  }
  if (F.motherFate && G.time > F.fateSetT + DAY * 1.3 && F.motherFate !== 'sick' && F.motherFate !== 'leave') F.motherFate = 'leave';
}
function setFate(k) { G.F.motherFate = k; G.F.fateSetT = G.time; }

function perceive(e, d) {
  const S = SPECIES[e.sp], p = G.p, F = G.F, st = stage(), ps = pSize();
  if (e.tag === 'sibling' || e.tag === 'mother' || e.state === 'leave' || e.state === 'thief' || e.state === 'attack' || e.state === 'stalk' || e.state === 'nestraid') return;
  if (G.carry) return;
  const calm = e.calm > G.time;
  const predator = e.sp === 'raptor' || e.tag === 'stranger' || e.tag === 'rival' || e.sp === 'croc' || e.tag === 'grudge';
  // scent: a predator downwind of you knows you are there, hidden or not
  if (predator && !calm && d < S.sense * 2.6 && e.state !== 'hunt' && smells(e, d)) {
    if (G.time > (G.scentT[e.g || e.id] || 0)) {
      G.scentT[e.g || e.id] = G.time + 90;
      const wants = e.sp === 'raptor' ? ps < S.sz * 3 && !momNear() && !(F.denClaimed && st >= 2) : e.tag === 'stranger' ? st < 3 && G.rng() < .5 : e.tag === 'rival' ? (F.rival || 0) < 0 : e.tag === 'grudge';
      if (wants) { for (const o of groupOf(e)) o.scented = 1; huntPlayer(e, 40); toast('The wind is carrying your scent.'); if (!F.scentLogged) { F.scentLogged = 1; log('A predator tracked you by your scent on day ' + day() + '.'); } return; }
    }
  }
  const noticed = d < S.sense * visibility() * (S.night && G.night ? 1.25 : 1);
  if (!noticed) return;
  e.alertT = G.time + 8;
  if (e.sp === 'gar') { if (d < 45 && p.moving && inWater(p.x, p.y) && e.state !== 'flee') flee(e, p, 3); return; }
  if (e.sp === 'mesodma') { if (d < 60 * (p.crouch ? .5 : 1) && e.state !== 'flee') { flee(e, p, 4); const [pan, b] = panFor(e); play('squeak', pan, .6, b); } return; }
  // crocodilians: only in and beside water
  if (e.sp === 'croc') { if (!calm && d < 110 && (inWater(p.x, p.y) || p.drinking) && e.state !== 'hunt') huntPlayer(e, 12); return; }
  // defensive herds and loners
  if (e.sp === 'edmonto' && st < 3 && !calm && d < 120 && groupOf(e).some(o => o.calf) && e.state !== 'hunt') { const L = groupOf(e).find(o => o.leader && !o.calf) || e; L.state = 'hunt'; L.target = 'player'; L.huntGiveUp = G.time + 6; return; }
  if (e.sp === 'pachy' && st <= 1 && !calm && d < 60 && e.state !== 'hunt') { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 5; return; }
  if (e.sp === 'trike' && st < 3 && d < 70 && !calm && e.state !== 'hunt') { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 6; return; }
  if (e.sp === 'ankylo' && st < 3 && d < 30 && !calm && e.state !== 'hunt') { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 4; return; }
  if (S.diet === 'plants' && ps > S.fear * S.sz * e.scale && e.state !== 'flee' && !calm && S.fear < 2) { if (e.sp !== 'thesc' || d < 80) flee(e, p, 5 + G.rng() * 4); return; }
  if (e.sp === 'thesc' || e.sp === 'didel') { if (d < 50 && !p.hidden && e.state !== 'flee' && G.rng() < .5) flee(e, p, 4); return; }
  if (e.sp === 'trood') {
    if (ps > S.sz * 1.6) { if (d < 120 && e.state !== 'flee') flee(e, p, 6); return; }
    if (!calm && G.night && st === 0 && !momNear() && e.state !== 'hunt' && G.rng() < .3) huntPlayer(e, 15);
    return;
  }
  if (e.sp === 'raptor') {
    if (ps > S.sz * 3 || momNear() || F.denClaimed && st >= 2) { if (e.state !== 'flee' && d < 160) flee(e, p, 6); return; }
    if (!calm && e.state !== 'hunt' && (G.night || st === 0 || p.hp < 50 || G.rng() < .3)) huntPlayer(e, 20);
    return;
  }
  if (e.tag === 'stranger') { if (!calm && st < 3 && d < 160 && e.state !== 'hunt') huntPlayer(e, 10); return; }
  if (e.tag === 'rival') { if (!calm && (F.rival || 0) < 0 && p.hp < 55 && e.state !== 'hunt') huntPlayer(e, 15); }
}

function kill(e, mul = 1, byNpc) {
  if (!e || e.dead) return null;
  const F = G.F;
  e.dead = 1;
  if (e.tag === 'stranger') F.strangerDead = 1;
  if (e.tag === 'rival') F.rivalDead = 1;
  if (e.tag === 'sibling') F.sibAlive = Math.max(0, (F.sibAlive || 0) - 1);
  if (e.tag === 'mother') { F.motherGone = 1; F.momDead = 1; const c = bodyOf(e, 700, 'Your mother'); c.mom = 1; return c; }
  const S = SPECIES[e.sp]; if (!S) return null;
  if (S.sz < 4 && byNpc) return null;     // predators swallow small things whole
  return bodyOf(e, S.meat * e.scale * mul, S.name + ' carcass');
}
// a carcass looks like the animal it was until it is half eaten
function bodyOf(e, meat, label) {
  const c = ent('carcass', e.x, e.y, { meat, max: meat, label, of: { sp: e.sp, scale: e.scale, col: e.col, milky: e.milky, notch: e.notch } }); c.dir = e.dir;
  if (G.sc && !G.sc.ended) { G.sc.take(e); c.hidden = 1; G.sc.held.push([e, c]); }
  return c;
}
function carcass(x, y, meat, label) {
  const sp = Object.keys(SPECIES).find(k => label.startsWith(SPECIES[k].name));
  return ent('carcass', x, y, { meat, max: meat, label, of: sp ? { sp, scale: clamp(Math.sqrt(meat / SPECIES[sp].meat), .45, 1) } : null });
}
function claim(c, e) { if (!c || !e) return; c.claimed = e; for (const o of groupOf(e)) { o.state = 'eat'; o.meal = c; o.eatT = G.time + 90; } if (G.p.eating === c) G.p.eating = null; }
function respawn() {
  const counts = {};
  for (const e of G.ents) if (!e.dead && POP[e.sp] && e.leader) counts[e.sp] = (counts[e.sp] || 0) + 1;
  for (const [sp, n] of Object.entries(POP)) if ((counts[sp] || 0) < n) spawnGroup(sp, G.p, 600);
}

/* =============== your attacks, sniffing and calling =============== */
function attack(kind) {
  if (!G || G.mode !== 'play' || G.carry) return;
  const p = G.p, A0 = ATK[kind];
  if (G.time < p.atkT || p.sta < A0.sta * .5) return;
  p.atkT = G.time + A0.cd * (has('ribs') ? 1.25 : 1); p.sta = Math.max(0, p.sta - A0.sta); p.lastAtk = G.time;
  const sneaking = p.crouch; p.crouch = false; $('tHide').classList.remove('on');
  if (kind === 'bite') { p.lunge = .16; G.punch = 1; fx('jaws'); play('bite', 0, .8); }
  if (kind === 'claw') { fx('claws'); play('whoosh', 0, .7); }
  if (kind === 'tail') { G.roll = .14 * (G.rng() < .5 ? -1 : 1); play('whoosh', 0, 1, true); }
  let best = null, bs = 1e9;
  for (const e of G.ents) {
    if (e.dead || e.sp === 'carcass') continue;
    const d = dist(e, p), rr = reach(e) * A0.reach + (kind === 'bite' ? pSize() * .3 : 0);
    if (d > rr) continue;
    let ra = relAngle(e); if (kind === 'tail') ra = Math.PI - Math.abs(ra);
    if (Math.abs(ra) > A0.arc) continue;
    const sc = d + Math.abs(ra) * 20; if (sc < bs) { bs = sc; best = e; }
  }
  if (best) hitEnt(best, kind, sneaking);
}
function hitEnt(e, kind, sneaking) {
  const S = SPECIES[e.sp], p = G.p, F = G.F, [pan] = panFor(e);
  if (e.tag === 'sibling') { toast('Your sibling squeals and skips out of reach.'); F.bond = (F.bond || 0) - .5; return; }
  if (e.tag === 'mother' || e.tag === 'oldmom') { toast('Your mother does not even look down.'); return; }
  const ambush = sneaking && (e.alertT || 0) < G.time && e.state !== 'flee' && e.state !== 'attack';
  const dmg = pSize() * ATK[kind].dmg * (kind === 'bite' && has('jaw') ? .65 : 1) * (.85 + G.rng() * .3) * (ambush ? 2.5 : 1);
  e.hp -= dmg; e.alertT = G.time + 10; G.shake = Math.max(G.shake, .25);
  play('hit', pan, .8); burst(e.x, e.y, Math.min(1.4, S.sz * e.scale * .06), { n: 10, color: '#7a1c14', spread: 1.2, up: 1.4, size: .05 });
  if (kind === 'tail') { const a = Math.atan2(e.y - p.y, e.x - p.x); if (S.sz < 30) { e.x += Math.cos(a) * 10; e.y += Math.sin(a) * 10; e.stun = G.time + .9; } }
  if (kind === 'claw' && S.sz < 12) e.stun = G.time + .35;
  if (ambush && !F.toldAmbush) { F.toldAmbush = 1; toast('A clean ambush, from cover.'); }
  if (e.hp <= 0 || (S.sz < 6 && kind !== 'tail')) return killByPlayer(e);
  react(e);
}
function killByPlayer(e) {
  const S = SPECIES[e.sp], F = G.F;
  if (e.sp === 'gar') { const [pan] = panFor(e); play('splash', pan, .8); }
  kill(e, 1, false);
  if (!F['killed_' + e.sp]) { F['killed_' + e.sp] = 1; log((S.sz < 6 ? 'Caught' : 'Killed') + ' your first ' + S.name + ' on day ' + day() + '.'); }
  else toast(S.sz < 6 ? 'Caught a ' + S.name + '.' : 'The ' + S.name + ' goes down.');
  if (e.g) for (const o of groupOf(e)) if (o.state === 'attack' && G.rng() < .6) { flee(o, G.p, 8); o.calm = G.time + 90; }
  if (e.tag === 'stranger' || e.tag === 'rival') log('Killed the ' + (e.tag === 'stranger' ? 'milky-eyed stranger' : 'notched-jaw rival') + ' on day ' + day() + '.');
}
// how a bitten animal answers: fighters fight back, defenders charge, everything else runs
function react(e) {
  const S = SPECIES[e.sp], p = G.p, st = stage();
  if (FIGHTERS.includes(e.sp)) { if (pSize() > S.sz * 3) flee(e, p, 8); else if (e.state !== 'attack') startAttack(e, 25); return; }
  if (e.sp === 'croc') { if (!raise('noticed', e)) flee(e, p, 6); return; }
  if (e.sp === 'trex') { if (e.tag === 'rival') G.F.rival = (G.F.rival || 0) - 1; if (!raise('noticed', e)) { e.calm = 0; huntPlayer(e, 10); } return; }
  if (e.sp === 'trike' || e.sp === 'ankylo' || (e.sp === 'pachy' && st <= 1)) { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 8; e.calm = 0; return; }
  flee(e, p, 8);
  if (e.sp === 'edmonto' && st < 3 && groupOf(e).some(o => o.calf)) { const L = groupOf(e).find(o => o.leader && !o.calf); if (L && L !== e) { L.state = 'hunt'; L.target = 'player'; L.huntGiveUp = G.time + 8; L.calm = 0; } }
}
// Short overlay effects (jaws, claws). The class comes off as soon as the animation ends, so nothing can stay on screen.
function fx(id) { if (reduced) return; const el = $(id); clearTimeout(fx[id]); fx[id] = setTimeout(() => el.classList.remove('fx-on'), 420); el.classList.remove('fx-on'); void el.offsetWidth; el.classList.add('fx-on'); }

// ---- footprints. Every land animal leaves prints as it walks, oldest first, so following the toes
// always ends at the animal itself. Herds leave one set each. You only notice them while sniffing.
const STEPS = 130;
const strideOf = e => Math.max(3, SPECIES[e.sp].sz * e.scale * .32);
const tracks = e => e.sp !== 'carcass' && e.sp !== 'gar' && e.sp !== 'croc';
function stepTrail(e) {
  if (!tracks(e)) return;
  const S = e.steps ||= [], l = S[S.length - 1];
  if (!l) { S.push({ x: e.x, y: e.y, t: G.time }); return; }
  if ((e.x - l.x) ** 2 + (e.y - l.y) ** 2 < strideOf(e) ** 2) return;
  S.push({ x: e.x, y: e.y, t: G.time }); if (S.length > STEPS) S.shift();
}
// the way a new group came, so there is already a trail to find
function oldTracks(group, pos) {
  const L = group[0]; if (!L || !tracks(L)) return;
  const n = SPECIES[L.sp].sz < 4 ? 45 : 105, st = strideOf(L), path = []; let x = pos[0], y = pos[1], a = G.rng() * 6.28;
  for (let i = 0; i < n; i++) {
    path.push({ x, y, t: G.time - i * st / SPECIES[L.sp].speed * 1.6 }); a += (G.rng() - .5) * .45;
    for (let k = 0; k < 8; k++) { const nx = x + Math.cos(a) * st, ny = y + Math.sin(a) * st; if (canWalk(L, nx, ny) && !inWater(nx, ny)) { x = nx; y = ny; break; } a += .8; }
  }
  path.reverse();
  for (const e of group) { const ox = e.x - pos[0], oy = e.y - pos[1]; e.steps = path.map(q => ({ x: q.x + ox, y: q.y + oy, t: q.t })).filter(q => canWalk(e, q.x, q.y)); }
}
// the print you are looking at, while the scent lasts: whose it is and how old
function trackAt() {
  if (!(G.sniffT > G.time) || !G.printAt) return null;
  let best = null, bd = 34 + pSize() * .5;
  for (const q of G.printAt) { const d = dist(q, G.p); if (d > bd || d > 5 && Math.abs(relAngle(q)) > .35 || q.e.dead) continue; bd = d; best = q; }
  if (!best) return null;
  const e = best.e, n = groupOf(e).length, old = G.time - best.t;
  return (e.tag === 'mother' ? 'Your mother' : e.tag === 'sibling' ? 'Your sibling' : e.tag === 'stranger' ? 'The milky-eyed stranger' : SPECIES[e.sp].name + (n > 2 ? SPECIES[e.sp].social === 'pack' ? ' pack' : ' herd' : '')) + (old < 45 ? ', just passed' : old < 160 ? ', a while ago' : ', long ago');
}

/* ---- scent: yellow is food, blue is water, red is something that hunts, green is family, white is prey too big for you ---- */
const SCENT = { food: [1, .78, .12], water: [.1, .42, 1], hunter: [1, .2, .12], kin: [.4, 1, .45], big: [.75, .75, .68] };
function scentOf(e) {
  if (e.sp === 'carcass') return 'food';
  if (e.tag === 'mother' || e.tag === 'sibling') return 'kin';
  const S = SPECIES[e.sp], sz = S.sz * e.scale;
  if (e.sp === 'trex' || e.sp === 'croc' || S.diet === 'meat' && sz > 6 && pSize() < sz * 3) return 'hunter';
  return sz <= pSize() * 4 ? 'food' : 'big';
}
// the way to the nearest water you can walk to, as a path of tiles
function waterPath() {
  const s = tIdx(G.p.x, G.p.y), from = new Int32Array(W * H).fill(-1), q = [s]; from[s] = s;
  for (let k = 0; k < q.length; k++) {
    const i = q[k]; if (BIOME[bAt(i)].drink) { const path = []; let j = i; while (j !== s) { path.push([(j % W + .5) * T, ((j / W | 0) + .5) * T]); j = from[j]; } return path.reverse(); }
    const x = i % W, y = i / W | 0;
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, 1], [1, -1], [-1, -1]]) { const X = x + dx, Y = y + dy; if (X < 1 || Y < 1 || X >= W - 1 || Y >= H - 1) continue; const j = Y * W + X; if (from[j] >= 0) continue; const b = BIOME[bAt(j)]; if (!b.pass && !b.drink) continue; if (dx && dy && (!BIOME[bAt(y * W + X)].pass || !BIOME[bAt(Y * W + x)].pass)) continue; from[j] = i; q.push(j); }
  }
  return null;
}
// a smell is a rough area on the map, never the exact spot
function markScent(kind, key, x, y, r) {
  const old = G.scents.find(s => s.key === key && Math.hypot(s.x - x, s.y - y) < r * .8);
  if (old) { old.t = G.time; return; }
  G.scents = G.scents.filter(s => s.key !== key); const a = G.rng() * 6.28, o = G.rng() * r * .55;
  G.scents.push({ kind, key, x: x + Math.cos(a) * o, y: y + Math.sin(a) * o, r, t: G.time });
  if (G.scents.length > 14) G.scents.shift();
}
const SCENT_LIFE = 170;

// Sniffing: for a few seconds scent trails hang in the air and footprints show on the ground. Scent travels
// downwind, so things upwind of you can be smelled from much further away. Water can always be found.
function sniff() {
  if (!G || G.mode !== 'play' || G.carry || G.time < (G.sniffCd || 0)) return;
  const p = G.p, F = G.F; G.sniffCd = G.time + 2.5; G.sniffT = G.time + 12; p.sniffing = G.time + 1; play('sniff', 0, 1);
  const range = 650 * (G.stormT > G.time ? .5 : 1), wx = Math.cos(G.wind), wy = Math.sin(G.wind);
  const pos = sniffPts.geometry.attributes.position.array, col = sniffPts.geometry.attributes.color.array, N = pos.length / 3;
  let n = 0; const found = [];
  const put = (x, y, c, h, k, w = .5) => { if (n >= N) return; pos[n * 3] = x * M + (Math.random() - .5) * w; pos[n * 3 + 1] = Math.max(heightAt(x, y), waterLevel()) + h; pos[n * 3 + 2] = y * M + (Math.random() - .5) * w; col[n * 3] = c[0] * k; col[n * 3 + 1] = c[1] * k; col[n * 3 + 2] = c[2] * k; n++; };
  const tall = .25 + pScale() * 1.6;
  // water first: a blue ribbon along a way you can actually walk
  const way = waterPath();
  if (way) {
    const end = way.length ? way[way.length - 1] : [p.x, p.y]; markScent('water', 'w' + Math.round(end[0] / 160) + '_' + Math.round(end[1] / 160), end[0], end[1], 130 + Math.min(120, way.length * 2));
    if (way.length > 1) { const pts = [[p.x, p.y], ...way.slice(0, 46)]; for (let i = 1; i < pts.length; i++) for (let k = 0; k < (i < 14 ? 44 : 16); k++) { const t = i === 1 ? .3 + Math.random() * .7 : Math.random(); put(lerp(pts[i - 1][0], pts[i][0], t), lerp(pts[i - 1][1], pts[i][1], t), SCENT.water, .1 + Math.random() * tall, 1 - i / 60, 1.2); } }
  }
  for (const e of G.ents) {
    if (e.dead || e.hidden) continue;
    const d = dist(e, p); if (d < 3) continue;
    const up = -((e.x - p.x) * wx + (e.y - p.y) * wy) / d;   // 1 = straight upwind of you
    const r = range * (.4 + Math.max(0, up) * 1.1) * (e.sp === 'carcass' ? 1.5 : 1);
    if (d <= r) found.push([e, d, scentOf(e)]);
  }
  found.sort((a, b) => (b[0].state === 'stalk') - (a[0].state === 'stalk') || a[1] - b[1]);
  // if no food is on the wind, the nearest there is still leaves a hint
  if (!found.some(f => f[2] === 'food')) { let best = null, bd = 2600; for (const e of G.ents) if (!e.dead && scentOf(e) === 'food' && e.sp !== 'gar') { const d = dist(e, p); if (d < bd) { bd = d; best = e; } } if (best) found.push([best, bd, 'food']); }
  const areas = new Set();
  for (const [e, d, kind] of found) {
    const c = SCENT[kind];
    if (kind === 'food') { const key = 'f' + (e.g || e.id); if (e.sp === 'carcass') e.known = 1; if (!areas.has(key) && areas.size < 6) { areas.add(key); markScent('food', key, e.x, e.y, 70 + Math.min(130, d * .2)); } }
    const pts = [...(e.steps || []).slice(-34), { x: e.x, y: e.y }], L = pts.length;
    for (let i = 1; i < L; i++) for (let k = 0; k < 4; k++) { const t = Math.random(); put(lerp(pts[i - 1].x, pts[i].x, t), lerp(pts[i - 1].y, pts[i].y, t), c, .08 + Math.random() * tall * .7, .25 + .7 * i / L); }
    const plume = e.sp === 'carcass' ? 46 : 10; for (let k = 0; k < plume; k++) put(e.x + (Math.random() - .5) * 10, e.y + (Math.random() - .5) * 10, c, Math.random() * (e.sp === 'carcass' ? 5 : 1.5), 1);
    if (e.sp === 'carcass' && d > 40) for (let k = 0; k < 90; k++) { const t = Math.random() * Math.min(1, 260 / d); put(lerp(p.x, e.x, .04 + t), lerp(p.y, e.y, .04 + t), c, .1 + Math.random() * tall, .8 - t * .5, 1.4); } // a ribbon on the wind
  }
  if (has('bleed')) for (let i = 1; i < G.trail.length; i++) for (let k = 0; k < 4; k++) put(lerp(G.trail[i - 1].x, G.trail[i].x, k / 4), lerp(G.trail[i - 1].y, G.trail[i].y, k / 4), [.8, .05, .05], .05, .8);
  sniffPts.geometry.setDrawRange(0, n);
  sniffPts.geometry.attributes.position.needsUpdate = true; sniffPts.geometry.attributes.color.needsUpdate = true;
  showPrints();
  const st = found.find(f => f[0].state === 'stalk');
  if (st) { const ra = relAngle(st[0]); toast('Something is following you, ' + (Math.abs(ra) < .6 ? 'ahead' : Math.abs(ra) > 2.4 ? 'behind you' : ra > 0 ? 'to your right' : 'to your left') + '.'); }
  if (!F.toldSniffColors) { F.toldSniffColors = 1; toast('Yellow leads to food, blue to water. Red hunts you. Green is family.'); toast('Footprints point the way the animal went. Follow the toes.'); }
}

/* ---- calls: one for help, one for food. The nearest of your family answers. ---- */
function family() {
  return G.ents.filter(o => !o.dead && (o.tag === 'mother' && !G.F.motherGone && !o.down && o.state !== 'leave' && !['carry', 'pickup', 'hunt', 'cross', 'wade'].includes(o.job) || o.tag === 'sibling' && !o.stay) && dist(o, G.p) < (o.tag === 'mother' ? 900 : 700)).sort((a, b) => dist(a, G.p) - dist(b, G.p));
}
// anything close that means you harm
function danger(o) {
  if (o.dead || o.hidden || o.sp === 'carcass' || o.tag === 'mother' || o.tag === 'sibling' || o.tag === 'oldmom' || o.state === 'flee' || o.state === 'leave') return false;
  const d = dist(o, G.p); if (d > 300) return false;
  return isThreat(o) || o.state === 'hunt' && o.target === 'player' || o.state === 'thief' || d < 190 && (o.sp === 'raptor' || o.sp === 'trood' && stage() < 2 || ['stranger', 'rival', 'thief', 'grudge'].includes(o.tag));
}
function callOut(food) {
  const p = G.p, st = stage(); G.callCd = G.time + 2.5; G.noiseT = G.time + 25; G.punch = .4;
  if (food) { play(st <= 1 ? 'chirp' : 'boom', 0, .8); setTimeout(() => play(st <= 1 ? 'chirp' : 'boom', 0, .7), 260); setTimeout(() => play(st <= 1 ? 'chirp' : 'boom', 0, .6), 520); } else play(st <= 1 ? 'chirp' : 'boom', 0, 1);
  if (st >= 2) { if (!food) for (const o of G.ents) if (!o.dead && (o.sp === 'raptor' || o.sp === 'trood') && dist(o, p) < 320) { flee(o, p, 8); o.calm = G.time + 60; } }
  else if (G.rng() < (G.night ? .4 : .15)) G.dirT = Math.min(G.dirT, 1);   // other things hear you too
}
const answerCall = o => { const [pan, behind] = panFor(o); setTimeout(() => play(o.tag === 'mother' ? 'mother' : 'chirp', pan, .8, behind), 600); o.headT = G.time + 1.6; };
// "Help": whoever is closest comes, and goes for whatever is after you
function call() {
  if (!G || G.mode !== 'play' || bigMap || G.carry || G.time < (G.callCd || 0)) return;
  callOut(false);
  const k = family()[0]; if (!k) return;
  const th = G.ents.filter(danger).sort((a, b) => dist(a, G.p) - dist(b, G.p))[0];
  answerCall(k); k.meal = null;
  if (th) { k.job = 'defend'; k.target = th; k.jobT = G.time + 25; for (const o of groupOf(th)) { o.foe = k; o.foeT = G.time + 14; } } else if (dist(k, G.p) > 50 && k.job !== 'fetch' && k.job !== 'return') k.job = 'come';
}
// "Food here": whoever is closest comes to eat, but only if hungry
function callFood() {
  if (!G || G.mode !== 'play' || bigMap || G.carry || G.time < (G.callCd || 0)) return;
  const c = nearestCarcass(G.p, 120), F = G.F; if (!c) { toast('There is no food here to share.'); return; }
  callOut(true);
  const k = family()[0]; if (!k) return;
  if (k.food < HUNGRY && !c.claimed) { answerCall(k); k.job = 'eat'; k.meal = c; k.shared = 1; return; }
  k.headT = G.time + 1.6;   // looks up, and goes back to what it was doing
  if (!F.toldFull) { F.toldFull = 1; toast((k.tag === 'mother' ? 'Your mother' : 'Your sibling') + ' is not hungry.'); }
}

/* =============== events =============== */
function ctx(e) {
  const p = G.p, b = biomeAt(p.x, p.y), F = G.F;
  const near = (k, r) => { let best = null, bd = r; for (const o of G.ents) if (!o.dead && (o.tag === k || o.sp === k)) { const d = dist(o, p); if (d < bd) { bd = d; best = o; } } return best; };
  const sibE = G.ents.filter(o => o.tag === 'sibling' && !o.dead).sort((a, c) => dist(a, p) - dist(c, p))[0], mom = findTag('mother');
  const meal = G.lastMeal && !G.lastMeal.dead && dist(G.lastMeal, p) < reach(G.lastMeal) + 20 ? G.lastMeal : null;
  const momOk = mom && !F.motherGone && mom.state !== 'leave';
  return { p, e, F, stage: stage(), day: day(), tod: tod(), night: G.night, biome: b.k, biomeName: b.name, cover: b.cover, wet: nearWater(p.x, p.y, 2), inWater: inWater(p.x, p.y), limp: has('limp') || has('fracture'), broken: has('fracture'), bleeding: has('bleed'), blind: p.blind, size: pSize(), near,
    len: o => SPECIES[o.sp].sz * o.scale, meal, nestDist: dist(p, nestPos()), strayed: dist(p, nestPos()) > NEST_LOST, nest: !!F.nest, eggs: F.eggs || 0, mbond: F.mbond || 0, momHp: F.momHp,
    sib: sibE && dist(sibE, p) < 100 ? sibE : null, sibFar: !!sibE && dist(sibE, p) > 700 && !sibE.stay, mom: momOk && dist(mom, p) < 500 ? mom : null,
    momClose: momOk && !mom.down && dist(mom, p) < 450 && mom.job !== 'fetch' && mom.job !== 'return', momBody: G.ents.find(o => o.mom && !o.dead && dist(o, p) < 250) || null,
    resting: !!(e && e.wasResting), rand: G.rng };
}
const A = {
  rand: () => G.rng(), roll: pr => G.rng() < clamp(pr, .03, .97),
  hurt: (n, cause, wound) => { hurt(n, cause, A.from); injure(n, wound); },
  heal: n => { G.p.hp = Math.min(100, G.p.hp + n); },
  eat: n => { const p = G.p; p.food = Math.min(100, p.food + n); p.growth = Math.min(100, p.growth + n * GROWTH_PER_FOOD); G.lastMealT = G.time; },
  drink: n => { G.p.water = Math.min(100, G.p.water + n); },
  tire: n => { G.p.sta = Math.max(0, G.p.sta - n); },
  wound: k => addWound(k),
  cure: k => { if (has(k)) healWound(k); },
  log: t => log(t),
  kill: (e, mul) => kill(e, mul),
  carcass: (x, y, m, l) => carcass(x, y, m, l),
  scare: (e, secs) => { if (e && !e.dead) for (const o of groupOf(e)) if (!o.dead) { flee(o, G.p, secs || 10); o.calm = Math.max(o.calm || 0, G.time + (secs || 10) + 20); } },
  calm: (e, secs) => { if (e) for (const o of groupOf(e)) o.calm = G.time + secs; },
  leave: e => { if (e) { e.state = 'leave'; e.calm = 1e9; } },
  remove: e => { if (e) e.dead = 1; },
  claim: (c, e) => claim(c, e),
  summon: e => { if (e) { e.job = 'come'; } },
  forget: key => { G.seen[key] = 0; G.F['forgot_' + key] = 1; },
  lose: tag => { const e = findTag(tag); if (tag === 'mother') { if (e) e.dead = 1; A.momGone('lost'); } if (tag === 'sibling' && e) { e.dead = 1; G.F.sibAlive = Math.max(0, (G.F.sibAlive || 0) - 1); } },
  trait: k => { G.p[k]++; },
  reveal: (r, key) => { if (key) { const L = G.w.L[key]; G.seen[key] = 1; G.F['forgot_' + key] = 0; reveal(L[0] * T, L[1] * T, 10); } else reveal(G.p.x, G.p.y, r); },
  spawn: (sp, o = {}) => { const a = G.rng() * 6.28, x = G.p.x + Math.cos(a) * (o.near || 160), y = G.p.y + Math.sin(a) * (o.near || 160);
    const g = spawnGroup(sp, null, 0, [x, y]); if (g[0] && o.hunt) huntPlayer(g[0], 25); if (g[0] && o.stalk) { for (const s of g) { s.state = 'stalk'; s.stalkEnd = G.time + 150; s.calm = 0; } } if (g[0] && o.raid) g[0].state = 'nestraid'; return g[0]; },
  end: kind => { G.ending = kind; },
  storm: secs => { G.stormT = G.time + secs; },
  advance: secs => { G.time += secs; G.p.food = Math.max(0, G.p.food - HUNGER * secs * .5); G.p.water = Math.max(0, G.p.water - THIRST * secs * .5); },
  // your mother
  mbond: n => { G.F.mbond = (G.F.mbond || 0) + n; },
  momHurt: n => { G.F.momHp -= n; },
  momGone: how => { const F = G.F; if (F.motherGone && F.momFate) return; F.motherGone = 1; F.momFate = how; F.momGoneDay = day(); F.nest = 0; if (how === 'stranger') F.twist = G.rng() < .55 ? 'remains' : 'seen'; if (how === 'leave') F.twist = (F.mbond >= 3 || F.momAnswered) && G.rng() < .6 ? 'return' : null; },
  momDies: () => { const m = findTag('mother'); if (m) { const c = kill(m); if (c) { c.x = m.x; c.y = m.y; } } G.F.momDead = 1; },
  momDefend: e => { const m = findTag('mother'); if (e && !e.dead) { flee(e, m || G.p, 12); for (const o of groupOf(e)) o.calm = G.time + 200; } if (m) { m.job = 'come'; m.x = lerp(m.x, G.p.x, .6); m.y = lerp(m.y, G.p.y, .6); } },
  momFetch: () => { const m = findTag('mother'); if (m) { m.fedT = 0; m.begged = 1; } },
  carry: where => { const m = findTag('mother'); if (m) { m.job = 'pickup'; m.next = where; } if (where === 'water') G.F.carriedWater = 1; },
  down: e => { if (e) e.down = 1; },
  nestLeave: () => { const F = G.F; F.nest = 0; F.fateT = G.time + DAY * (.45 + G.rng() * .8); F.nightWander = 0; chapter('wide'); const m = findTag('mother'); if (m) m.job = 'idle';
    setTimeout(() => { toast(`Press ${keyName('sniff')} to sniff. Scent drifts on the wind, so things upwind of you smell strongest.`); toast('The pale arrow on the map\'s rim shows which way your own scent is drifting.'); }, 4500); },
  sleep: () => { const f = frac(), to = f < .22 ? .24 - f : 1.24 - f; A.advance(to * DAY); A.heal(30); },
  hatch: () => { const F = G.F; if (!(F.eggs > 0)) return; F.eggs--; F.sibAlive = (F.sibAlive || 0) + 1; const n = nestPos(); return ent('trex', n.x + 3, n.y - 2, { tag: 'sibling', scale: pScale() * .7, col: '#86704e', runt: 1, food: 40 }); },
  eggLost: () => { const F = G.F; F.eggs = Math.max(0, (F.eggs || 0) - 1); F.eggStolen = 1; },
  fight: e => { G.pendingFight = e; },
  grudge: e => { if (e) { e.tag = 'grudge'; e.home = [e.x, e.y]; G.F.grudge = 1; } },
  sibStay: () => { const s = G.ents.find(o => o.tag === 'sibling' && !o.dead), b = G.ents.find(o => o.mom && !o.dead); if (s && b) s.stay = [b.x + 10, b.y + 6]; },
  sibFollow: () => { for (const s of G.ents) if (s.tag === 'sibling') s.stay = null; },
  oldMom: kind => { const a = G.rng() * 6.28, x = G.p.x + Math.cos(a) * 140, y = G.p.y + Math.sin(a) * 140;
    const m = ent('trex', x, y, { tag: 'oldmom', scale: 1, col: '#4e4032', calm: G.time + 300 }); m.state = 'wander'; m.dir = Math.atan2(G.p.y - y, G.p.x - x);
    if (kind === 'body') { m.dead = 1; m.x = x; m.y = y; const c = carcass(x, y, 300, 'Your mother'); c.of = { sp: 'trex', scale: 1, col: '#4e4032' }; c.mom = 1; c.max = 480; return c; }
    if (kind === 'feeding') carcass(x + 14, y + 8, 200, 'Edmontosaurus carcass');
    if (kind === 'limping') { m.state = 'leave'; }
    return m; }
};
function candidates(trig, e) {
  const c = ctx(e);
  return EVENTS.filter(ev => {
    if (ev.trig !== trig) return false;
    if (ev.sp && (!e || !ev.sp.includes(e.sp))) return false;
    if (ev.tag && (!e || e.tag !== ev.tag)) return false;
    if (ev.once && G.F['ev_' + ev.id]) return false;
    if (G.time - (G.evLast[ev.id] ?? -1e9) < ev.cool) return false;
    try { return !ev.when || ev.when(c); } catch (err) { console.error(ev.id, err); return false; }
  }).sort((a, b) => b.prio - a.prio);
}
function raise(trig, e, place) {
  if (G.mode !== 'play' || G.carry) return false;
  const list = place ? candidates(trig, e).filter(ev => ev.place === place) : candidates(trig, e);
  if (!list.length) return false;
  startEvent(list[0], e);
  return true;
}
// What the stage (js/stage.js) may touch in the world.
let stageEnv = null;
const makeEnv = () => ({
  get G() { return G; }, SP: SPECIES, M, lid, play, panFor, heightAt, fx, burst, ripple, pSize, groupOf, findTag, nestPos, stage,
  eye: () => SPECIES.trex.sz * pScale() * M * .3, pass: (x, y) => !!BIOME[bAt(tIdx(x, y))].pass, cover: () => biomeAt(G.p.x, G.p.y).cover, looked: () => looked,
  view: e => viewFor(e), add: o => scene.add(o), drop: o => o.removeFromParent(),
  makeEnt: (sp, x, y, o) => { const e = ent(sp, x, y, o); G.ents.pop(); return e; },
  water: () => { if (inWater(G.p.x, G.p.y)) return { x: G.p.x + Math.cos(G.p.yaw) * 6, y: G.p.y + Math.sin(G.p.yaw) * 6 }; const s = findSpot(G.p.x, G.p.y, (X, Y) => BIOME[bAt(Y * W + X)].drink, 14); return s ? { x: s[0], y: s[1] } : null; },
  near: (sp, from, r, test) => { let b = null, bd = r; for (const o of G.ents) if (!o.dead && o.sp === sp && (!test || test(o))) { const d = dist(o, from); if (d < bd) { bd = d; b = o; } } return b; },
  impact: (n, from) => { G.flash = Math.min(1, .45 + n / 30); G.shake = Math.max(G.shake, Math.min(.7, n / 30)); play('hurt', 0, Math.min(1, n / 15)); if (from) hitDir(from); },
  bolt: () => { if (!reduced) G.bolt = 2.2; },
  carry: (m, on) => { m.carrying = on ? 1 : 0; },
  // an egg in the nest: the last one still lying there, or (gone) the one that has just been lost
  eggMesh: gone => { const ev = nestView.userData.eggs, i = clamp((G.F.eggs || 0) - (gone ? 0 : 1), 0, ev.length - 1), m = ev[i]; if (!m) return null; m.updateWorldMatrix(true, false); const v = new THREE.Vector3().setFromMatrixPosition(m.matrixWorld); G.keepEgg = m; return { mesh: m, wx: v.x / M, wy: v.z / M, x: v.x / M, y: v.z / M }; },
  dropEgg: () => { G.keepEgg = null; },
  stealEgg: e => { G.keepEgg = null; const u = viewFor(e).userData, g = buildProp('egg'); g.position.set(u.hl * .85, -.2 * u.hl - .12, 0); g.scale.setScalar(.75 / e.scale); u.jaw.add(g); G.sc.props.push(g); },
  fxShell: (q, g, n) => { if (G.sc && G.sc.fast) return; const v = q.getWorldPosition(new THREE.Vector3()); burstM(v.x, v.y, v.z, { n, color: '#e6dcc4', spread: .5, up: .5, size: .018 }); },
  hold: (q, parent) => { parent.updateWorldMatrix(true, false); parent.attach(q); }, unhold: q => { scene.attach(q); G.sc.props.push(q); }
});

const EVHINT = () => touch && !pad.on ? 'Drag to look around.' : pad.on ? 'The right stick still looks around.' : document.pointerLockElement ? 'The mouse still looks around. W and S choose, E picks.' : 'Drag to look around. Click a choice, or press its number.';
function startEvent(ev, e) {
  stageEnv ||= makeEnv(); endStage();
  G.mode = 'event'; G.events++;
  G.evLast[ev.id] = G.time; if (ev.once) G.F['ev_' + ev.id] = 1;
  G.lastMeal = G.p.eating || (G.time - G.lastMealT < 10 ? G.lastMeal : null);
  G.p.eating = null; G.p.drinking = false; G.p.moving = false; keys = {};
  A.from = e && e.sp !== 'carcass' ? e : null;
  if (ev.setup) ev.setup(ctx(e), A);
  const c = ctx(e), sc = G.sc = new Stage(stageEnv, e), act = SCENES[ev.id];
  if (e) { sc.look(e, .5, -.05); if (e.sp !== 'carcass' && ev.trig === 'noticed') { sc.take(e); sc.turn(e, G.p, .3); } }
  G.ev = { ev, e, c, act, phase: 'intro', start: performance.now() };
  const S = e && e.sp !== 'carcass' && SPECIES[e.sp];
  const head = e && e.tag === 'stranger' ? 'The stranger' : e && e.tag === 'rival' ? 'The rival' : e && e.tag === 'mother' ? 'Your mother' : e && e.tag === 'sibling' ? 'Your sibling' : e && (e.tag === 'thief' || e.tag === 'grudge') ? 'A bigger tyrannosaur' : e && e.tag === 'oldmom' ? 'A big female tyrannosaur' : S ? S.name : e && e.label ? e.label : ev.place ? WORLD.NAMES[ev.place] : 'Day ' + day();
  $('evHead').textContent = head + ' · ' + c.biomeName + ', ' + c.tod;
  $('evText').innerHTML = ev.text(c).map(t => `<p>${esc(t)}</p>`).join('');
  $('evChoices').innerHTML = ev.choices.map((ch, i) => { const why = ch.need && ch.need(c);
    return `<button data-ch="${i}" ${why ? 'disabled' : ''}><kbd>${i + 1}</kbd><b>${esc(ch.t)}</b>${ch.d || why ? `<small>${esc(why || ch.d)}</small>` : ''}</button>`; }).join('');
  $('evTimer').hidden = !ev.timer; $('evBar').style.transform = 'none';
  $('event').hidden = false;
  // a threat does not wait: timed choices come up at once, over the action. Everything else plays first.
  if (ev.timer) { if (act) sc.play(act.intro(sc, c)); showChoices(); }
  else { evCard(false); if (act) sc.play(act.intro(sc, c), showChoices); else showChoices(); }
}
// the card, or (while something is playing) only a small skip button
function evCard(on) { $('evCard').hidden = !on; $('evSkip').hidden = on; G.ev.shown = performance.now(); if (!on) selectBtn(null); }
function showChoices() {
  const g = G.ev; if (!g || g.phase !== 'intro') return;
  g.phase = 'choose'; g.start = performance.now(); evCard(true);
  $('evHint').textContent = G.events <= 3 ? EVHINT() : ''; $('evHint').hidden = G.events > 3;
  if (!pad.on) selectBtn($('evChoices').querySelector('button:not([disabled])'));
  if (g.ev.timer) heartbeat();
}
function choose(i) {
  const g = G.ev; if (!g || g.phase !== 'choose') return;
  const ev = g.ev, sc = G.sc, c = ctx(g.e), p = G.p;
  let run, k = i;
  if (i === 'timeout') { k = ev.choices.findIndex(ch => !(ch.need && ch.need(c))); run = ev.timeout || ev.choices[k].run; }
  else { const ch = ev.choices[i]; if (!ch || (ch.need && ch.need(c))) return; run = ch.run; }
  g.phase = 'act'; sc.runs = []; sc.hud = { hp: p.hp, food: p.food, water: p.water, wounds: [...p.wounds], blind: p.blind };
  const t0 = G.time; G.timeShow = t0;
  // the outcome is decided now; the scene then shows what was decided
  const rec = new Proxy(A, { get: (t, key) => { const f = t[key]; if (typeof f !== 'function') return f; return (...a) => {
    if (['remove', 'leave', 'scare', 'calm', 'kill', 'fight'].includes(key) && a[0] && a[0].sp && a[0].sp !== 'carcass') sc.take(a[0]);
    const r = f(...a); sc.log.push({ k: key, args: a, result: r });
    if (key === 'hatch' && r) { sc.take(r); r.puppet.hide = 1; } if (key === 'carcass' && r) { r.hidden = 1; sc.held.push([r, r]); } return r; }; } });
  let out;
  try { out = run(c, rec) || { text: [] }; } catch (err) { console.error(ev.id, err); out = { text: ['(Something went wrong in this event.)'] }; }
  if (G.time === t0) G.timeShow = null;
  g.out = out; evCard(false);
  const gen = g.act && (i === 'timeout' && g.act.over ? g.act.over : g.act.out[k]);
  const done = () => { if (G.ev === g && g.phase === 'act') showResult(); };
  if (gen) sc.play(gen(sc, c), done); else done();
}
function showResult() {
  const g = G.ev, sc = G.sc; g.phase = 'result';
  if (sc.hurtN > 0 && !sc.struck) { sc.struck = true; stageEnv.impact(sc.hurtN, sc.hurtFrom); } sc.hud = null; G.timeShow = null;
  $('evHead').textContent = ''; $('evTimer').hidden = true; $('evHint').hidden = true;
  $('evText').innerHTML = (g.out.text || []).map(t => `<p>${esc(t)}</p>`).join('');
  $('evChoices').innerHTML = `<button class="go" id="evGo">Continue</button>`;
  evCard(true); if (!pad.on) selectBtn($('evGo'));
}
function skipScene() { const g = G.ev; if (g && (g.phase === 'intro' || g.phase === 'act') && G.sc) G.sc.skip(); }
// puts every actor back into the living world, exactly where the scene left it
function endStage() {
  const sc = G.sc; if (!sc) return; sc.ended = true;
  if (sc.hurtN > 0 && !sc.struck) stageEnv.impact(sc.hurtN, sc.hurtFrom);
  for (const [e, c] of sc.held) { if (e !== c) { c.x = e.x; c.y = e.y; c.dir = e.dir; } c.hidden = 0; }
  for (const e of sc.acts) { delete e.puppet; delete e.pose; e.moving = e.running = false; if (e.state === 'wander') { e.tx = e.x; e.ty = e.y; e.wait = 1; } if (!canWalk(e, e.x, e.y) && !e.dead && e.sp !== 'carcass') { const s = findSpot(e.x, e.y, (X, Y) => canWalk(e, X * T + 8, Y * T + 8), 20); if (s) { e.x = s[0]; e.y = s[1]; } } }
  for (const e of sc.extras) dropView(e);
  if (sc.egg) for (const q of sc.egg.userData.shards) q.removeFromParent();
  for (const m of sc.props) m.removeFromParent();
  G.camA = { ...sc.cam }; G.camA.roll = Math.atan2(Math.sin(G.camA.roll), Math.cos(G.camA.roll)); G.timeShow = null; G.keepEgg = null; G.p.moving = false; G.sc = null;
  if (sc.attach && !sc.attach.dead) { const m = sc.attach, n = nestPos(); startCarry(m, m.next === 'water' && G.waterSpot ? G.waterSpot : [n.x + 6, n.y + 4]); }
  for (const t of sc.toasts.slice(0, 2)) toast(t);
}
function closeEvent() {
  const g = G.ev;
  endStage();
  $('event').hidden = true; G.ev = null; G.mode = 'play'; G.gapUntil = G.time + 6; selectBtn(null);
  if (g && g.e) for (const o of groupOf(g.e)) o.ambush = 0;
  if (G.pendingFight && !G.pendingFight.dead) { startAttack(G.pendingFight, 30); toast(fightHint()); }
  G.pendingFight = null;
  if (G.p.hp <= 0) return endLife();
  if (G.ending) return endLife(G.ending);
  lockPointer();
}

function checkState() {
  if (G.mode !== 'play' || G.time < G.gapUntil || G.carry) return;
  const F = G.F;
  if (F.nest && F.motherGone) F.nest = 0;
  if (F.nightWander && !G.night) F.nightWander = 0;
  if (F.nest && F.hatched && day() >= 3 && !G.carry) { A.nestLeave(); toast('Your mother has abandoned the nest. You go where she goes now.'); }
  if (F.motherGone && !F.ch_alone) { if (!F.momFate) F.momFate = 'gone'; chapter('alone'); return; }
  if (stage() >= 2 && !F.ch_sub) { chapter('sub'); return; }
  if (stage() >= 3 && !F.ch_adult) { chapter('adult'); return; }
  fateTick();
  for (const [k, L] of Object.entries(G.w.L)) {
    const d = Math.hypot(G.p.x - L[0] * T, G.p.y - L[1] * T);
    if (d < 120 && !G.seen[k]) {
      G.seen[k] = 1;
      if (F['forgot_' + k]) { F['forgot_' + k] = 0; if (k === 'nest' && F.lost) { F.lost = 0; log('Found your way back to the nest on day ' + day() + '. It was empty.'); } else toast(WORLD.NAMES[k]); continue; }
      toast(WORLD.NAMES[k]); log('Found ' + WORLD.NAMES[k].replace(/^The/, 'the') + '.');
    }
    if (F['forgot_' + k]) continue;
    if (d < 60 && raise('place', null, k)) return;
  }
  raise('state', null);
}

/* =============== day cycle =============== */
function tick(dt) {
  G.time += dt;
  const f = frac();
  G.night = f < .22 || f > .78;
  G.wind += (WORLD.vnoise(G.time / 40, 3.3, G.seed) - .5) * dt * .12;
  const d = day();
  if (d !== G.lastDay) {
    G.lastDay = d; toast('Day ' + d);
    if (!G.F.stormDay || G.F.stormDay < d) G.F.stormDay = G.rng() < .35 ? d : G.F.stormDay;
    if (d >= 2 && !G.F.rivalSpawned) spawnRival();
    if (G.F.drought) G.dry = Math.min(.8, .35 + (d - 4) * .12);
  }
  if (G.F.drought && !G.dry) G.dry = .35;
  updatePlayer(dt);
  for (const e of G.ents) if (!e.dead) {
    stepTrail(e);
    const dd = dist(e, G.p), far = dd > 900 && !e.tag && e.state !== 'stalk' && e.state !== 'nestraid';
    if (far) { e.acc = (e.acc || 0) + dt; if (e.acc < .5) continue; think(e, e.acc); e.acc = 0; continue; }
    think(e, dt);
    if (e.sp === 'carcass') continue;
    if (dd < 420 && e.moving) sounds(e, dd, dt);
  }
  director(dt);
  if (G.rng() < dt * .06) { const h = G.ents.find(o => !o.dead && o.sp === 'edmonto' && dist(o, G.p) < 600); if (h) { const [pan, b] = panFor(h); play('honk', pan, .3 + .7 * (1 - dist(h, G.p) / 600), b); } }
  G.stateT -= dt;
  if (G.stateT <= 0) { G.stateT = 1; G.ents = G.ents.filter(e => !e.dead || (e.view && dropView(e))); if (G.rng() < .1) respawn(); for (const e of G.ents) if (e.sp === 'carcass' && !e.known && dist(e, G.p) < 170) e.known = 1; checkState(); }
  if (G.p.hp <= 0 && G.mode === 'play') endLife();
}
// footsteps and rustling from animals that are moving near you: how you hear a stalker coming
function sounds(e, d, dt) {
  const S = SPECIES[e.sp]; if (e.sp === 'gar') return;
  const size = S.sz * e.scale, range = size > 30 ? 420 : size > 8 ? 260 : 110;
  if (d > range) return;
  e.stepT = (e.stepT || 0) - dt; if (e.stepT > 0) return;
  e.stepT = (e.running ? .28 : .55) * (size > 30 ? 1.8 : size > 8 ? 1 : .55) * (e.creep ? 1.7 : 1) * (.85 + Math.random() * .3);
  const vol = Math.pow(1 - d / range, 1.5) * (e.creep ? .55 : 1), [pan, behind] = panFor(e), b = biomeAt(e.x, e.y);
  play(size > 30 ? 'stepBig' : size > 8 ? 'stepMid' : 'stepSmall', pan, vol, behind);
  if (b.cover >= .4 && Math.random() < .65) play('rustle', pan, vol * (size > 8 ? 1 : .4) * (.5 + b.cover), behind);
  if (b.k === 'forest' && Math.random() < .05) play('snap', pan, vol, behind);
  const hunting = e.state === 'stalk' || e.state === 'attack' || e.state === 'nestraid';
  if (hunting && Math.random() < .1) play(e.sp === 'raptor' || e.sp === 'trood' ? 'click' : 'growl', pan, vol, behind);
  if (size > 30 && d < 160 && e.running) G.shake = Math.max(G.shake, .12 * (1 - d / 160));
  if (hunting || (FIGHTERS.includes(e.sp) && e.state === 'hunt')) cue(e, vol);
}

/* =============== map and log =============== */
let mapImg, mapCv, mapDirty = true;
function initMap() { G.explored = new Uint8Array(W * H); mapCv = document.createElement('canvas'); mapCv.width = W; mapCv.height = H; mapImg = mapCv.getContext('2d').createImageData(W, H); }
function reveal(x, y, r) {
  const tx = Math.floor(x / T), ty = Math.floor(y / T), d = mapImg.data;
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
    if (dx * dx + dy * dy > r * r) continue; const X = tx + dx, Y = ty + dy; if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    const i = Y * W + X; if (G.explored[i]) continue; G.explored[i] = 1;
    const c = BIOME[G.w.t[i]].c; d[i * 4] = c[0]; d[i * 4 + 1] = c[1]; d[i * 4 + 2] = c[2]; d[i * 4 + 3] = 255;
  }
  mapDirty = true;
}
function log(t) { G.chron.push({ day: day(), t }); if (!G.sc || G.sc.ended) toast(t); }
function toast(t) { if (G.sc && !G.sc.ended) { G.sc.toasts.push(t); return; } G.toastQ.push(t); if (G.toastQ.length > 3) G.toastQ.shift(); renderToasts(); }
function renderToasts() { $('toasts').innerHTML = G.toastQ.map(t => `<div>${esc(t)}</div>`).join(''); clearTimeout(G.toastT); G.toastT = setTimeout(() => { G.toastQ.shift(); renderToasts(); }, 5000); }

/* =============== 3D scene =============== */
const M = 0.25; // metres per game unit
const renderer = new THREE.WebGLRenderer({ canvas: cv, antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.25));
renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
const camera = new THREE.PerspectiveCamera(75, 1, .05, 700);
let scene, hemi, sun, moon, moonDisc, sky, water, terrain, Hgrid, chunks = [], rain, stars, nestView, sniffPts, bits, prints;
let looked = 0; const lid = { k: 0 };   // looked: counts every time the player turns the camera. lid: eyelids, 0 open to 1 shut

function heightAt(x, y) {
  const fx = clamp(x / T - .5, 0, W - 1.001), fy = clamp(y / T - .5, 0, H - 1.001), ix = fx | 0, iy = fy | 0, ax = fx - ix, ay = fy - iy, i = iy * W + ix;
  return lerp(lerp(Hgrid[i], Hgrid[i + 1], ax), lerp(Hgrid[i + W], Hgrid[i + W + 1], ax), ay);
}
function waterLevel() { return G.dry ? -(.3 + G.dry * 1.4) - .05 : 0; }
function computeHeights() {
  const w = G.w, t = w.t, dW = new Float32Array(W * H).fill(99), q = [];
  for (let i = 0; i < W * H; i++) if (t[i] <= B.SHALLOW || t[i] === B.SWAMP) { dW[i] = 0; q.push(i); }
  for (let k = 0; k < q.length; k++) { const i = q[k], x = i % W, y = i / W | 0; for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const X = x + dx, Y = y + dy; if (X < 0 || Y < 0 || X >= W || Y >= H) continue; const j = Y * W + X; if (dW[j] > dW[i] + 1) { dW[j] = dW[i] + 1; if (dW[j] < 20) q.push(j); } } }
  const h = new Float32Array(W * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x, b = t[i], e = w.elev[i], n = WORLD.vnoise(x / 5, y / 5, 77);
    if (b === B.SEA) h[i] = -4; else if (b === B.DEEP) h[i] = -3.2;
    else if (b === B.SHALLOW || b === B.SWAMP) h[i] = -(.3 + w.depth[i] * 1.4);
    else {
      h[i] = Math.max(0, e - .5) * 95 * Math.min(1, dW[i] / 14) + n * 1.8 + .35;
      if (b === B.CLIFF) h[i] += 7 + n * 6;
      if (b === B.MUD) h[i] = .12 + n * .2;
      if (b === B.BEACH) h[i] = .3 + n * .3;
    }
  }
  Hgrid = new Float32Array(h);
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) { const i = y * W + x; if (h[i] > 0) Hgrid[i] = (h[i] * 4 + h[i - 1] + h[i + 1] + h[i - W] + h[i + W]) / 8; }
}
function noiseTexture(size, fn) { const c = document.createElement('canvas'); c.width = c.height = size; const g = c.getContext('2d'); fn(g, size); const tx = new THREE.CanvasTexture(c); tx.colorSpace = THREE.SRGBColorSpace; tx.wrapS = tx.wrapT = THREE.RepeatWrapping; tx.anisotropy = 4; return tx; }

function buildScene() {
  if (scene) disposeScene();
  scene = new THREE.Scene();
  computeHeights();
  sky = new THREE.Mesh(new THREE.SphereGeometry(600, 24, 12), new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false,
    uniforms: { top: { value: new THREE.Color() }, hor: { value: new THREE.Color() }, sunDir: { value: new THREE.Vector3() }, sunCol: { value: new THREE.Color() } },
    vertexShader: 'varying vec3 vp; void main(){ vp = normalize(position); gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
    fragmentShader: 'uniform vec3 top; uniform vec3 hor; uniform vec3 sunDir; uniform vec3 sunCol; varying vec3 vp; void main(){ float h = clamp(vp.y*1.6,0.0,1.0); vec3 c = mix(hor, top, pow(h,0.7)); float s = max(dot(vp, sunDir),0.0); c += sunCol * (pow(s, 600.0)*1.5 + pow(s, 8.0)*0.25); gl_FragColor = vec4(c,1.0); }'
  }));
  sky.renderOrder = -1; scene.add(sky);
  const sp = new Float32Array(900 * 3); for (let i = 0; i < 900; i++) { const a = Math.random() * 6.28, z = Math.random(); const r = Math.sqrt(1 - z * z); sp.set([Math.cos(a) * r * 550, z * 550, Math.sin(a) * r * 550], i * 3); }
  stars = new THREE.Points(new THREE.BufferGeometry().setAttribute('position', new THREE.BufferAttribute(sp, 3)), new THREE.PointsMaterial({ color: 0xffffff, size: 1.6, sizeAttenuation: false, transparent: true, fog: false, depthWrite: false }));
  scene.add(stars);
  moonDisc = new THREE.Mesh(new THREE.CircleGeometry(16, 24), new THREE.MeshBasicMaterial({ color: 0xe8eef8, fog: false, transparent: true }));
  scene.add(moonDisc);
  scene.fog = new THREE.FogExp2(0xcfe0d8, .006);
  hemi = new THREE.HemisphereLight(0xcfe3ff, 0x4a4030, 1); scene.add(hemi);
  sun = new THREE.DirectionalLight(0xfff1d6, 2.6); sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048); Object.assign(sun.shadow.camera, { left: -45, right: 45, top: 45, bottom: -45, near: 1, far: 260 }); sun.shadow.bias = -.0006; sun.shadow.normalBias = .04;
  scene.add(sun, sun.target);
  moon = new THREE.DirectionalLight(0x9db4e8, 0); scene.add(moon, moon.target);

  const pos = new Float32Array(W * H * 3), col = new Float32Array(W * H * 3), uv = new Float32Array(W * H * 2), w = G.w;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x;
    pos.set([(x + .5) * T * M, Hgrid[i], (y + .5) * T * M], i * 3);
    const b = w.t[i], c = BIOME[b].c, n = .9 + WORLD.vnoise(x / 3, y / 3, 5) * .2;
    const slope = x < W - 1 && y < H - 1 ? Math.abs(Hgrid[i] - Hgrid[i + 1]) + Math.abs(Hgrid[i] - Hgrid[i + W]) : 0;
    let r = c[0], g = c[1], bl = c[2];
    if (b === B.SHALLOW || b === B.SWAMP || b === B.DEEP || b === B.SEA) { r = 92; g = 82; bl = 60; }
    if (slope > 1.6 && b !== B.CLIFF) { r = lerp(r, 120, .5); g = lerp(g, 108, .5); bl = lerp(bl, 92, .5); }
    col.set([r / 255 * n, g / 255 * n, bl / 255 * n].map(v => Math.pow(v, 2.2)), i * 3);
    uv.set([x, y], i * 2);
  }
  const idx = new Uint32Array((W - 1) * (H - 1) * 6); let k = 0;
  for (let y = 0; y < H - 1; y++) for (let x = 0; x < W - 1; x++) { const a = y * W + x; idx.set([a, a + W, a + 1, a + 1, a + W, a + W + 1], k); k += 6; }
  const tg = new THREE.BufferGeometry();
  tg.setAttribute('position', new THREE.BufferAttribute(pos, 3)); tg.setAttribute('color', new THREE.BufferAttribute(col, 3)); tg.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  tg.setIndex(new THREE.BufferAttribute(idx, 1)); tg.computeVertexNormals();
  const ground = noiseTexture(256, (g, s) => { const img = g.createImageData(s, s); for (let i = 0; i < s * s; i++) { const v = 190 + WORLD.hash(i % s, i / s | 0, 9) * 65 * (WORLD.vnoise((i % s) / 16, (i / s | 0) / 16, 4) * .6 + .4); img.data.set([v, v, v, 255], i * 4); } g.putImageData(img, 0, 0); });
  terrain = new THREE.Mesh(tg, new THREE.MeshLambertMaterial({ vertexColors: true, map: ground }));
  terrain.receiveShadow = true; scene.add(terrain);
  water = new THREE.Mesh(new THREE.PlaneGeometry(W * T * M * 1.4, H * T * M * 1.4), new THREE.MeshStandardMaterial({ color: 0x3a6a6c, roughness: .12, metalness: .2, transparent: true, opacity: .78 }));
  water.rotation.x = -Math.PI / 2; water.position.set(W * T * M / 2, 0, H * T * M / 2); water.receiveShadow = true; scene.add(water);
  buildVegetation();
  const n = nestPos(); nestView = buildNest(); nestView.position.set(n.x * M, heightAt(n.x, n.y), n.y * M); scene.add(nestView);
  const N = 6000, sg = new THREE.BufferGeometry();
  sg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(N * 3), 3)); sg.setAttribute('color', new THREE.BufferAttribute(new Float32Array(N * 3), 3)); sg.setDrawRange(0, 0);
  sniffPts = new THREE.Points(sg, new THREE.PointsMaterial({ size: .2, map: noiseTexture(64, (g, s) => { g.clearRect(0, 0, s, s); const r = g.createRadialGradient(32, 32, 0, 32, 32, 31); r.addColorStop(0, 'rgba(255,255,255,1)'); r.addColorStop(.35, 'rgba(255,255,255,.85)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, s, s); }), vertexColors: true, transparent: true, opacity: 0, depthWrite: false, toneMapped: false, fog: false }));
  sniffPts.frustumCulled = false; scene.add(sniffPts);
  const rp = new Float32Array(3000 * 3); for (let i = 0; i < 3000; i++) rp.set([(Math.random() - .5) * 60, Math.random() * 30, (Math.random() - .5) * 60], i * 3);
  rain = new THREE.Points(new THREE.BufferGeometry().setAttribute('position', new THREE.BufferAttribute(rp, 3)), new THREE.PointsMaterial({ color: 0xbfd0dd, size: .08, transparent: true, opacity: .6 }));
  rain.visible = false; scene.add(rain);
  buildBits(); buildPrints();
  scene.add(camera);
}
// ---- bits: small lit fragments for dust, blood, water, leaves and eggshell; and rings on water
const BITS = 700, bitA = []; let bitI = 0; const rings = [];
function buildBits() {
  bits = new THREE.InstancedMesh(new THREE.TetrahedronGeometry(1, 0), new THREE.MeshLambertMaterial({ color: '#ffffff', flatShading: true }), BITS);
  bits.frustumCulled = false; bitA.length = 0; const z = new THREE.Matrix4().makeScale(0, 0, 0), c = new THREE.Color('#ffffff');
  for (let i = 0; i < BITS; i++) { bitA.push({ life: 0 }); bits.setMatrixAt(i, z); bits.setColorAt(i, c); }
  scene.add(bits); rings.length = 0;
  for (let i = 0; i < 8; i++) { const r = new THREE.Mesh(new THREE.RingGeometry(.82, 1, 24), new THREE.MeshBasicMaterial({ color: '#d8ecee', transparent: true, opacity: 0, depthWrite: false })); r.rotation.x = -Math.PI / 2; r.visible = false; r.userData = { t: 9, r: 1 }; scene.add(r); rings.push(r); }
}
const bitC = new THREE.Color();
function burstM(x, y, z, { n = 10, color = '#8a7a5a', spread = 1, up = 1, size = .06, grav = 7 } = {}) {
  if (!bits) return; if (reduced) n = Math.ceil(n / 2);
  for (let i = 0; i < n; i++) {
    const a = Math.random() * 6.28, v = spread * (.3 + Math.random() * .9), b = bitA[bitI]; Object.assign(b, { x: x + Math.cos(a) * .1 * spread, y, z: z + Math.sin(a) * .1 * spread, vx: Math.cos(a) * v, vy: up * (.4 + Math.random()), vz: Math.sin(a) * v, s: size * (.5 + Math.random()), g: grav, r: Math.random() * 6, life: grav > 1 ? 1.1 : 1.8, max: grav > 1 ? 1.1 : 1.8, floor: Math.max(heightAt(x / M, z / M), y < 0 ? -9 : -9) });
    bits.setColorAt(bitI, bitC.set(color).multiplyScalar(.8 + Math.random() * .4)); bitI = (bitI + 1) % BITS;
  }
  bits.instanceColor.needsUpdate = true;
}
const burst = (x, y, h, o) => burstM(x * M, Math.max(heightAt(x, y), inWater(x, y) ? waterLevel() : -99) + h, y * M, o);
function ripple(x, y, r) { const q = rings.reduce((a, b) => a.userData.t > b.userData.t ? a : b); q.userData = { t: 0, r }; q.position.set(x * M, Math.max(waterLevel(), heightAt(x, y)) + .04, y * M); }
const bitM = new THREE.Matrix4(), bitQ = new THREE.Quaternion(), bitE = new THREE.Euler(), bitP = new THREE.Vector3(), bitS = new THREE.Vector3(); let bitsLive = false;
function stepBits(dt) {
  if (!bits) return; let live = false;
  for (let i = 0; i < BITS; i++) { const b = bitA[i]; if (b.life <= 0) continue; live = true; b.life -= dt; b.vy -= b.g * dt; b.x += b.vx * dt; b.y += b.vy * dt; b.z += b.vz * dt; if (b.y < b.floor + .01) { b.y = b.floor + .01; b.vx *= .8; b.vz *= .8; b.vy = 0; }
    // a leaf right in front of a hatchling's eye would fill the screen, so fragments shrink close to the camera
    const s = b.life <= 0 ? 0 : b.s * Math.min(1, b.life / b.max * 2.5) * Math.min(1, .04 + camera.position.distanceTo(bitP.set(b.x, b.y, b.z)) * .3); bitM.compose(bitP.set(b.x, b.y, b.z), bitQ.setFromEuler(bitE.set(b.r + b.life * 5, b.r, b.life * 4)), bitS.setScalar(s)); bits.setMatrixAt(i, bitM); }
  if (live || bitsLive) bits.instanceMatrix.needsUpdate = true; bitsLive = live;
  for (const q of rings) { const u = q.userData; if (u.t > 1.6) { q.visible = false; continue; } u.t += dt; q.visible = true; q.scale.setScalar(u.r * (.2 + u.t * .9)); q.material.opacity = Math.max(0, .6 * (1 - u.t / 1.6)); }
}

// ---- footprints: one flat decal per print, drawn only while you sniff
const PRINT = { toes: ['trex', 'raptor', 'trood', 'thesc', 'pachy'], broad: ['edmonto'], round: ['trike', 'ankylo'], paw: ['didel', 'mesodma'] }, printOf = sp => Object.keys(PRINT).find(k => PRINT[k].includes(sp)) || 'toes';
function printTex(kind) {
  return noiseTexture(64, (g, s) => { g.clearRect(0, 0, s, s); g.fillStyle = '#fff'; g.strokeStyle = '#fff'; g.lineCap = 'round'; // toes point to the top of the canvas
    const toe = (x0, y0, x1, y1, w) => { g.lineWidth = w; g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1); g.stroke(); };
    if (kind === 'toes') { toe(32, 46, 32, 8, 9); toe(31, 46, 12, 20, 8); toe(33, 46, 52, 20, 8); toe(32, 46, 32, 56, 9); }
    if (kind === 'broad') { toe(32, 38, 32, 16, 18); toe(30, 42, 14, 26, 16); toe(34, 42, 50, 26, 16); toe(32, 44, 32, 50, 22); }
    if (kind === 'round') { g.beginPath(); g.ellipse(32, 40, 20, 18, 0, 0, 7); g.fill(); for (const x of [14, 26, 38, 50]) { g.beginPath(); g.ellipse(x, 16 + Math.abs(x - 32) * .3, 5, 7, 0, 0, 7); g.fill(); } }
    if (kind === 'paw') { g.beginPath(); g.ellipse(32, 42, 13, 11, 0, 0, 7); g.fill(); for (const x of [12, 24, 40, 52]) { g.beginPath(); g.ellipse(x, 20 + Math.abs(x - 32) * .4, 5, 8, 0, 0, 7); g.fill(); } }
  });
}
function buildPrints() {
  prints = { list: [] };
  for (const k of Object.keys(PRINT)) { const m = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2).rotateY(-Math.PI / 2), new THREE.MeshBasicMaterial({ map: printTex(k), transparent: true, depthWrite: false, fog: false, toneMapped: false, opacity: 0, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4 }), 1200); m.count = 0; m.frustumCulled = false; m.visible = false; m.renderOrder = 2; m.setColorAt(0, new THREE.Color()); prints[k] = m; prints.list.push(m); scene.add(m); }
}
function showPrints() {
  const R = 300, p = G.p, up = new THREE.Vector3(), q0 = new THREE.Quaternion(), yA = new THREE.Vector3(0, 1, 0), all = []; G.printAt = [];
  for (const m of prints.list) m.count = 0;
  for (const e of G.ents) { if (e.dead || e.hidden || !e.steps || dist(e, p) > 2600) continue; const S = e.steps; for (let i = 0; i < S.length; i++) { const d = dist(S[i], p); if (d < R) all.push([d, e, S, i]); } }
  all.sort((a, b) => a[0] - b[0]);
  for (const [, e, S, i] of all) {
    const m = prints[printOf(e.sp)]; if (m.count >= 1200) continue;
    const s = S[i], n = S[i + 1] || e, a = Math.atan2(n.y - s.y, n.x - s.x), L = SPECIES[e.sp].sz * e.scale, side = (i % 2 ? 1 : -1) * L * .05, x = s.x - Math.sin(a) * side, y = s.y + Math.cos(a) * side;
    if (inWater(x, y)) continue;
    const h = heightAt(x, y); up.set(heightAt(x - 2, y) - heightAt(x + 2, y), 4 * M, heightAt(x, y - 2) - heightAt(x, y + 2)).normalize();
    bitQ.setFromUnitVectors(yA, up).multiply(q0.setFromAxisAngle(yA, -a)); const z = Math.max(.13, L * M * .085);
    bitM.compose(bitP.set(x * M, h + .035, y * M), bitQ, bitS.set(z, 1, z)); m.setMatrixAt(m.count, bitM);
    const c = SCENT[scentOf(e)], f = .35 + .65 * Math.pow(i / S.length, 1.5); m.setColorAt(m.count, bitC.setRGB(c[0] * f, c[1] * f, c[2] * f)); m.count++;
    G.printAt.push({ x, y, e, t: s.t });
  }
  for (const m of prints.list) { m.instanceMatrix.needsUpdate = true; if (m.instanceColor) m.instanceColor.needsUpdate = true; }
}

function disposeScene() {
  scene.traverse(o => { if (o.geometry && !o.userData.shared) o.geometry.dispose?.(); });
  chunks = [];
}

// Trees, ferns, rocks and reeds, instanced per 24x24-tile chunk so distant chunks can be hidden.
function buildVegetation() {
  const CH = 24, w = G.w, seed = G.seed;
  const fernTex = noiseTexture(128, (g, s) => {
    g.clearRect(0, 0, s, s); g.translate(s / 2, s); g.strokeStyle = '#4f7a34'; g.lineCap = 'round';
    for (let j = -3; j <= 3; j++) { g.save(); g.rotate(j * .32); g.lineWidth = 3; g.beginPath(); g.moveTo(0, 0); g.quadraticCurveTo(j * 4, -s * .5, j * 10, -s * .95); g.stroke(); g.lineWidth = 2.2;
      for (let t = .15; t < .95; t += .08) { const y = -s * t, x = j * 10 * t * t; g.beginPath(); g.moveTo(x, y); g.lineTo(x - 13 * (1 - t), y - 6); g.moveTo(x, y); g.lineTo(x + 13 * (1 - t), y - 6); g.stroke(); } g.restore(); }
  });
  const fernGeo = (() => { const a = new THREE.PlaneGeometry(1, 1); a.translate(0, .5, 0); const b = a.clone(); b.rotateY(Math.PI / 2); return mergeGeometries([a, b]); })();
  const fernMat = new THREE.MeshLambertMaterial({ map: fernTex, alphaTest: .5, side: THREE.DoubleSide });
  const tint = (g, c) => { const n = g.attributes.position.count, a = new Float32Array(n * 3); const col = new THREE.Color(c); for (let i = 0; i < n; i++) a.set([col.r, col.g, col.b], i * 3); g.setAttribute('color', new THREE.BufferAttribute(a, 3)); return g; };
  const treeGeo = mergeGeometries([
    tint(new THREE.CylinderGeometry(.06, .1, 1, 6).translate(0, .5, 0), '#4a3424'),
    tint(new THREE.ConeGeometry(.24, .55, 8).translate(0, .5, 0), '#2e4a2a'),
    tint(new THREE.ConeGeometry(.18, .42, 8).translate(0, .72, 0), '#355a30'),
    tint(new THREE.ConeGeometry(.11, .3, 8).translate(0, .9, 0), '#3d6636')
  ]);
  const snagGeo = tint(new THREE.CylinderGeometry(.04, .09, 1, 5).translate(0, .5, 0), '#2a221c');
  const rockGeo = tint(new THREE.DodecahedronGeometry(1, 0), '#7a7064');
  const shrubGeo = tint(new THREE.IcosahedronGeometry(1, 0), '#5e6a36');
  const reedGeo = tint(new THREE.ConeGeometry(.04, 1, 3).translate(0, .5, 0), '#7c8650');
  const vmat = new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true });
  const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), ps = new THREE.Vector3(), yAx = new THREE.Vector3(0, 1, 0), cc = new THREE.Color();
  const nest = G.w.L.nest;
  for (let cy = 0; cy < H; cy += CH) for (let cx = 0; cx < W; cx += CH) {
    const L = { tree: [], fern: [], rock: [], shrub: [], reed: [], snag: [] };
    for (let ty = cy; ty < Math.min(H, cy + CH); ty++) for (let tx = cx; tx < Math.min(W, cx + CH); tx++) {
      const i = ty * W + tx, b = w.t[i];
      const atNest = Math.abs(tx - nest[0]) <= 1 && Math.abs(ty - nest[1]) <= 1;
      for (let s = 0; s < 3; s++) {
        const h = WORLD.hash(tx * 3 + s, ty, seed), jx = (tx + WORLD.hash(tx, ty * 3 + s, 11)) * T, jy = (ty + WORLD.hash(tx * 7 + s, ty, 13)) * T;
        const put = (type, sxz, sy) => L[type].push([jx, jy, sxz, sy, WORLD.hash(tx, ty, s + 31)]);
        if (atNest) { if (s === 0 && b === B.FERN && h < .3) put('fern', .8, .6); continue; }
        if (b === B.FOREST) { if (s === 0 && h < .55) put('tree', 14 + h * 26, 14 + h * 26); else if (h < .45) put('fern', 1 + h * 1.6, .9 + h * 1.4); }
        else if (b === B.FERN) { if (h < .8) put('fern', .9 + h * 1.2, .7 + h * 1.3); if (s === 0 && h < .04) put('tree', 16, 16); }
        else if (b === B.SWAMP) { if (s === 0 && h < .15) put('snag', 8 + h * 30, 8 + h * 30); else if (h < .35) put('reed', 1.5, 1.4 + h * 2); }
        else if (b === B.MUD && h < .2) put('reed', 1.5, 1 + h * 3);
        else if (b === B.FLATS) { if (s === 0 && h < .08) put('shrub', .6 + h * 6, .5 + h * 4); else if (s === 1 && h < .05) put('rock', .3 + h * 8, .3 + h * 6); }
        else if (b === B.UPLAND && s === 0 && h < .12) put('rock', .5 + h * 14, .4 + h * 8);
        else if (b === B.CLIFF && s === 0 && h < .6) put('rock', 2 + h * 5, 2 + h * 6);
        else if (b === B.BURNED && s === 0 && h < .3) put('snag', 6 + h * 20, 6 + h * 20);
      }
    }
    const group = new THREE.Group();
    for (const [type, list] of Object.entries(L)) {
      if (!list.length) continue;
      const g = { tree: treeGeo, fern: fernGeo, rock: rockGeo, shrub: shrubGeo, reed: reedGeo, snag: snagGeo }[type];
      const im = new THREE.InstancedMesh(g, type === 'fern' ? fernMat : vmat, list.length);
      list.forEach(([x, y, sxz, sy, r], n) => {
        ps.set(x * M, heightAt(x, y) - (type === 'rock' ? sy * .3 : 0), y * M);
        q.setFromAxisAngle(yAx, r * 6.28); sc.set(type === 'tree' || type === 'snag' ? sxz * .7 : sxz, sy, type === 'tree' || type === 'snag' ? sxz * .7 : sxz);
        m4.compose(ps, q, sc); im.setMatrixAt(n, m4);
        cc.setHSL(0, 0, .82 + r * .3); if (type === 'fern') cc.setRGB(.8 + r * .4, .85 + r * .3, .7 + r * .3); im.setColorAt(n, cc);
      });
      im.castShadow = type === 'tree' || type === 'rock' || type === 'snag'; im.receiveShadow = type !== 'fern';
      im.computeBoundingSphere(); group.add(im);
    }
    group.userData.c = [(cx + CH / 2) * T * M, (cy + CH / 2) * T * M];
    scene.add(group); chunks.push(group);
  }
  for (const g of [fernGeo, treeGeo, snagGeo, rockGeo, shrubGeo, reedGeo]) g.userData.shared = true;
}

// animal meshes are created when an animal comes within view distance and dropped when it leaves
function viewFor(e) {
  if (e.view) return e.view;
  if (e.sp === 'carcass') {
    if (e.of && e.meat > e.max * .45) { // still whole: the animal itself, on its side, torn open
      const o = e.of, S = SPECIES[o.sp]; e.view = buildAnimal(S.shape, S.sz * M, { col: o.col || S.col, pat: S.pat, milky: o.milky, notch: o.notch }); animate(e.view, 0, 0, 0); applyPose(e.view, { ...REST, neck: -.1, nod: -.2, mouth: .4 });
      const L = S.sz * M, u = e.view.userData; if (u.body) { const f = new THREE.Mesh(new THREE.SphereGeometry(1, 8, 6), mat('#6a2a22')); f.scale.set(L * .07, L * .045, L * .03); f.position.set(L * .03, -L * .01, -(u.bw || L * .08) * .85); u.body.add(f); }
      e.view.scale.setScalar(o.scale); e.view.rotation.order = 'YXZ'; e.view.userData.whole = 1;
    } else e.view = buildCarcass(e.max);
  }
  else {
    const S = SPECIES[e.sp]; e.view = buildAnimal(S.shape, S.sz * M, { col: e.col || S.col, pat: S.pat, milky: e.milky, notch: e.notch });
    if (e.tag === 'mother' && e.view.userData.jaw) { const pr = buildPrey(S.sz * M * .12); pr.position.set(e.view.userData.hl * .9, -e.view.userData.hl * .25, 0); pr.visible = false; e.view.userData.jaw.add(pr); e.view.userData.prey = pr; }
    e.view.rotation.order = 'YXZ';
  }
  e.view.traverse(o => { if (o.isMesh) o.castShadow = true; });
  scene.add(e.view); return e.view;
}
function dropView(e) { if (e.view) { scene.remove(e.view); e.view = null; } return false; }

const tmpV = new THREE.Vector3(), cA = new THREE.Color(), cB = new THREE.Color();
function sceneLight() {
  const f = ((G.timeShow ?? G.time) % DAY) / DAY, el = Math.sin((f - .25) / .5 * Math.PI), day01 = clamp(el * 2.2 + .25, 0, 1), warm = clamp(1 - Math.abs(el) * 3.5, 0, 1);
  const storm = G.stormT > G.time ? 1 : 0;
  const top = cA.set('#0d1830').lerp(cB.set('#4f8ec0'), day01).lerp(cB.set('#3a2c48'), warm * .5).lerp(cB.set('#4a5560'), storm * .7 * day01);
  const hor = new THREE.Color('#22324a').lerp(cB.set('#d6e2d6'), day01).lerp(cB.set('#e48a52'), warm * .75).lerp(cB.set('#7a848a'), storm * .7 * day01);
  sky.material.uniforms.top.value.copy(top); sky.material.uniforms.hor.value.copy(hor);
  scene.fog.color.copy(hor);
  scene.fog.density = lerp(.0105, .0055, day01) + storm * .02 + (G.p.crouch ? .002 : 0) + (G.p.blind ? .002 : 0);
  const az = f * 6.28 - Math.PI / 2;
  const sd = tmpV.set(Math.cos(az) * Math.cos(Math.asin(clamp(el, -1, 1))), el, .35).normalize();
  sky.material.uniforms.sunDir.value.copy(sd);
  sky.material.uniforms.sunCol.value.set(el > -.05 ? (warm > .3 ? '#ffb070' : '#fff3d8') : '#000000');
  const P = camera.position;
  sun.position.set(P.x + sd.x * 120, P.y + Math.max(.1, sd.y) * 120, P.z + sd.z * 120); sun.target.position.copy(P);
  sun.intensity = Math.max(0, el) * 2.8 * (1 - storm * .7); sun.color.set(warm > .3 ? '#ffc890' : '#fff1d6');
  // moonlight: a cool key light opposite the sun, a visible disc, and a bluish sky fill
  const night = 1 - day01;
  moon.position.set(P.x - sd.x * 100, P.y + 80, P.z - sd.z * 100); moon.target.position.copy(P); moon.intensity = night * .95 * (1 - storm * .6);
  moonDisc.position.set(P.x - sd.x * 480, P.y + Math.max(60, -sd.y * 480), P.z - sd.z * 480); moonDisc.lookAt(P); moonDisc.material.opacity = night * (1 - storm);
  // during an event your eyes adjust a little, so faces against the sky are not just silhouettes
  G.fill = (G.fill || 0) + ((G.sc ? .75 : 0) - (G.fill || 0)) * .04;
  hemi.intensity = .42 + day01 * .68 + G.bolt + G.fill; G.bolt = Math.max(0, G.bolt - .12);
  hemi.color.copy(hor).lerp(cB.set(night > .5 ? '#8ea6d8' : '#ffffff'), .35); hemi.groundColor.set(night > .5 ? '#2a2e38' : '#4a4030');
  stars.material.opacity = night * (1 - storm); stars.position.copy(P); sky.position.copy(P);
  renderer.toneMappingExposure = lerp(1.75, 1.05, day01);
}
const NOCAM = { dip: 0, dy: 0, dx: 0, roll: 0, pitch: 0 };
// what an animal is doing shows in its body: grazing, feeding, creeping, snapping at you
function autoPose(e, v, t, dt) {
  const u = v.userData; if (!u.body) return REST;
  const S = SPECIES[e.sp], o = e.ap ||= { ...REST }; let g = REST, mouth = 0, rate = 7;
  const strike = G.time - (e.strikeT ?? -9);
  if (strike < .4) { g = { ...REST, pitch: -.1, neck: strike < .2 ? .1 : -.3, y: -.08 }; mouth = strike < .22 ? 1 : 0; rate = 20; }
  else if (!e.moving && (e.state === 'eat' || e.job === 'eat')) { g = reachPose(u, .3 / e.scale).pose; mouth = Math.max(0, Math.sin(t * 7 + e.id)) * .6; g.neckY = Math.sin(t * 3 + e.id) * .25; }
  else if (e.headT > G.time) g = { ...REST, neck: .25, pitch: .05, neckY: clamp(Math.atan2(Math.sin(e.dir - Math.atan2(G.p.y - e.y, G.p.x - e.x)), Math.cos(e.dir - Math.atan2(G.p.y - e.y, G.p.x - e.x))), -1, 1) };
  else if (e.state === 'attack' || e.job === 'defend') { g = { ...REST, y: -.08, neck: -.15 }; mouth = .5; }
  else if (e.creep || e.state === 'stalk') g = { ...REST, y: -.22, neck: -.25 };
  else if (!e.moving && S.diet === 'plants' && S.sz > 6 && Math.sin(t * .23 + e.id * 2.1) > -.1 && !(e.alertT > G.time)) g = reachPose(u, .3 / e.scale).pose;
  const k = Math.min(1, dt * rate); for (const q in o) o[q] += ((q === 'mouth' ? mouth : g[q]) - o[q]) * k;
  return o;
}
function drawEnt(e, t, dt, wl) {
  const P = e.puppet, p = G.p;
  if (e.dead && !P) { dropView(e); return; }
  if (e.hidden || P && (P.hide || P.gone)) { if (e.view) e.view.visible = false; return; }
  const d = dist(e, p), S = SPECIES[e.sp];
  if (d > (S && S.view || 900)) { dropView(e); return; }
  if (e.sp === 'carcass') {
    if (e.view && e.view.userData.whole && e.meat <= e.max * .45) dropView(e);
    const v = viewFor(e), y = heightAt(e.x, e.y); v.visible = true; v.position.set(e.x * M, Math.max(y, inWater(e.x, e.y) ? wl - .3 : y), e.y * M); v.rotation.y = -e.dir;
    if (v.userData.whole) v.rotation.x = 1.35; else v.children[0].scale.y = Math.max(.05, clamp(e.meat / e.max, .2, 1));
    return;
  }
  const v = viewFor(e), y = heightAt(e.x, e.y); v.visible = true;
  let vy = y;
  if (e.sp === 'croc') vy = P ? Math.max(y, wl - .45) : Math.max(y, wl - (e.state === 'hunt' ? .3 : .75));
  if (e.sp === 'gar') vy = wl - .14 + Math.max(0, Math.sin(t * .4 + e.id * 1.7) - .8) * .5;
  if (P) vy += P.h;
  v.position.set(e.x * M, vy, e.y * M);
  const o = P ? e.pose : autoPose(e, v, t, dt);
  v.rotation.y = -e.dir; v.rotation.x = (P ? 0 : e.down ? 1.35 : 0) + o.roll;
  v.scale.setScalar(e.scale);
  if (v.userData.prey) v.userData.prey.visible = !!e.carrying;
  animate(v, t, P ? P.speed : e.moving && G.mode !== 'event' ? (e.running ? 2 : 1) : 0, e.id);
  applyPose(v, o);
}
function render(t, dt = .016) {
  const p = G.p, s = pScale(), Lm = SPECIES.trex.sz * s * M;
  const sc = G.sc, ca = sc ? sc.cam : G.camA || NOCAM, eye0 = Lm * .3;
  if (!sc && G.camA) { let left = 0; for (const k in G.camA) { G.camA[k] *= Math.max(0, 1 - dt * 5); left += Math.abs(G.camA[k]); } if (left < .01) G.camA = null; }
  if (!sc && G.mode === 'chapter' && !G.F.hatched) lid.k = 1; else if (!sc && lid.k > 0) lid.k = Math.max(0, lid.k - dt * 2);
  const eye = Math.max(.09, eye0 * (p.crouch ? .55 : 1) * (1 + ca.dip) + ca.dy * eye0) + (p.moving && !reduced ? Math.sin(p.bob) * Lm * .012 : 0) - (p.sniffing > G.time ? Lm * .08 : 0);
  const gy = heightAt(p.x, p.y), wl = waterLevel();
  camera.position.set(p.x * M - Math.sin(p.yaw) * ca.dx * eye0, gy + eye + (inWater(p.x, p.y) ? Math.max(0, wl - gy) * .6 : 0), p.y * M + Math.cos(p.yaw) * ca.dx * eye0);
  const held = G.carry ? G.carry.by : sc && sc.attach;
  G.heldK = held ? Math.min(1, (G.heldK || 0) + dt * (G.carry ? 9 : 3)) : 0;
  if (held && held.view) { const v = held.view; v.updateMatrixWorld(true); v.userData.jaw.localToWorld(tmpV.set(v.userData.hl * .8, -v.userData.hh * .55, 0)); tmpV.y -= Lm * .12; camera.position.lerp(tmpV, G.heldK); }
  if (G.shake > 0 && !reduced) { camera.position.x += (Math.random() - .5) * G.shake * .06; camera.position.y += (Math.random() - .5) * G.shake * .06; }
  const pt = clamp(p.pitch + ca.pitch, -1.45, 1.45), cp = Math.cos(pt);
  camera.lookAt(camera.position.x + Math.cos(p.yaw) * cp, camera.position.y + Math.sin(pt), camera.position.z + Math.sin(p.yaw) * cp);
  if ((G.roll || ca.roll) && !reduced) camera.rotateZ(G.roll + ca.roll);
  // in an event your eyes focus on what matters: a small or distant actor is drawn a little closer, as long as you face it
  let near = 1; const fe = sc && (sc.focus || sc.e);
  if (fe && SPECIES[fe.sp] && !(fe.puppet && (fe.puppet.gone || fe.puppet.hide)) && Math.abs(relAngle(fe)) < .75) near = clamp(SPECIES[fe.sp].sz * fe.scale / Math.max(4, dist(fe, p)) / .55, .52, 1);
  G.zoom = (G.zoom || 1) + (near - (G.zoom || 1)) * Math.min(1, dt * 1.8);
  const fov = 75 * G.zoom - G.punch * 6; if (camera.fov !== fov) { camera.fov = fov; camera.updateProjectionMatrix(); }
  for (const c of chunks) c.visible = Math.hypot(c.userData.c[0] - camera.position.x, c.userData.c[1] - camera.position.z) < 230;
  water.position.y = wl;
  const ev = nestView.userData.eggs; for (let i = 0; i < ev.length; i++) ev[i].visible = i < (G.F.eggs || 0) || ev[i] === G.keepEgg;
  for (const e of G.ents) drawEnt(e, t, dt, wl);
  if (sc) for (const e of sc.extras) drawEnt(e, t, dt, wl);
  sceneLight();
  sniffPts.material.opacity = clamp((G.sniffT - G.time) / 3, 0, 1) * .95; sniffPts.position.y = Math.max(0, 9 - (G.sniffT - G.time)) * .03;
  if (G.stormT > G.time) { rain.visible = true; rain.position.set(camera.position.x, camera.position.y - 10 + ((t * 25) % 10) * -1 + 10, camera.position.z); } else rain.visible = false;
  for (const m of prints.list) { m.material.opacity = sniffPts.material.opacity; m.visible = m.count > 0 && m.material.opacity > .01; }
  renderer.render(scene, camera);
}
function resize() {
  const w = innerWidth, h = innerHeight;
  renderer.setSize(w, h, false); cv.style.width = w + 'px'; cv.style.height = h + 'px';
  camera.aspect = w / h; camera.updateProjectionMatrix();
}

/* =============== HUD =============== */
function buildHud() {
  $('mbMeat').innerHTML = `<path d="${STAT.meat}"/>`;
  $('sHp').innerHTML = svgStat('sHp', STAT.heart); $('sFood').innerHTML = svgStat('sFood', STAT.stomach); $('sWater').innerHTML = svgStat('sWater', STAT.drop);
}
function setStat(id, v, low = 22) { const r = $(id + 'R'); if (!r) return; const h = clamp(v, 0, 100) * .24; r.setAttribute('y', 24 - h); r.setAttribute('height', h); $(id).classList.toggle('low', v < low); }
let lastStage = -1, lastConds = '', lastTod = '';
function hud() {
  const p = G.p, st = stage(), F = G.F;
  const q = G.sc && G.sc.hud || p;   // during an event the icons wait for the blow (or the meal) to land
  setStat('sHp', q.hp, 30); setStat('sFood', q.food); setStat('sWater', q.water);
  if (st !== lastStage) { lastStage = st; $('sAge').innerHTML = svgStat('sAge', st === 0 ? STAT.egg : STAT.foot); $('sAge').dataset.st = st; }
  setStat('sAge', st === 3 ? 100 : (p.growth - [0, 20, 55, 100][st]) / [20, 35, 45, 1][st] * 100, -1);
  $('sHp').title = 'Health ' + Math.round(p.hp); $('sFood').title = 'Hunger ' + Math.round(p.food); $('sWater').title = 'Thirst ' + Math.round(p.water); $('sAge').title = STAGES[st] + ', growth ' + Math.round(p.growth) + '%';
  $('ageName').textContent = STAGES[st];
  // stamina: a ring round the crosshair, only while it is not full
  const ring = $('staRing'); ring.style.strokeDashoffset = String(88 * (1 - p.sta / 100)); $('sta').classList.toggle('show', p.sta < 99); $('sta').classList.toggle('low', p.sta < 20);
  // injuries and conditions, each its own icon; its name shows for a few seconds when it first appears
  const conds = [];
  for (const w of q.wounds) conds.push([w === 'fracture' ? 'fracture' : w, WOUND[w].name, w === 'flank' ? '' : 'bad']);
  if (scentMul() > 1.4) conds.push(['scent', 'Strong scent', 'bad']);
  if (p.resting && !p.hidden && !momNear()) conds.push(['exposed', 'Resting in the open', 'bad']);
  else if (p.hidden) conds.push(['hidden', 'Hidden', 'ok']);
  if (p.resting) conds.push(['rest', 'Resting', 'ok']);
  if (inWater(p.x, p.y)) conds.push(['water', 'In the water', 'bad']);
  if (F.lost) conds.push(['lost', 'Lost', 'bad']);
  if (G.stormT > G.time) conds.push(['storm', 'Storm', '']);
  if (F.drought) conds.push(['drought', 'Drought', 'bad']);
  if (p.eating) conds.push(['eating', 'Eating', 'ok']); if (p.drinking) conds.push(['drinking', 'Drinking', 'ok']);
  if (G.sniffT > G.time) conds.push(['sniff', 'Scenting', 'ok']);
  const now = performance.now();
  for (const k of Object.keys(G.condFirst)) if (!conds.some(c => c[0] === k)) delete G.condFirst[k];
  for (const c of conds) if (!G.condFirst[c[0]]) G.condFirst[c[0]] = now;
  const key = conds.map(c => c[0] + (now - G.condFirst[c[0]] < 6000 ? '+' : '')).join(',');
  if (key !== lastConds) { lastConds = key; $('conds').innerHTML = conds.map(([k, label, cls]) => `<div class="cd ${cls}${now - G.condFirst[k] < 6000 ? ' fresh' : ''}" title="${esc(label)}" aria-label="${esc(label)}">${svgCond(k)}<span>${esc(label)}</span></div>`).join(''); }
  const td = tod();
  if (td + day() !== lastTod) { lastTod = td + day(); $('dayTxt').textContent = 'Day ' + day(); $('todTxt').textContent = td[0].toUpperCase() + td.slice(1); $('clock').classList.toggle('night', !!G.night); }
  $('blind').className = q.blind ? 'on ' + q.blind : '';
  const pr = promptFor(); G.prompt = pr;
  $('prompt').hidden = !pr || G.mode !== 'play'; if (pr) { $('promptText').textContent = pr.label; $('promptKey').hidden = !!pr.note; if (!pr.note) setKey($('promptKey'), pr.key || 'interact'); }
  $('lookHint').hidden = touch || pad.on || G.mode !== 'play' || !!document.pointerLockElement;
  if (showNums) $('nums').textContent = `seed ${G.seed}  fps ${fps}  animals ${G.ents.filter(e => !e.dead && e.sp !== 'carcass').length}  meshes ${G.ents.filter(e => e.view).length}  events ${G.events}  growth ${p.growth.toFixed(1)}  vis ${visibility().toFixed(2)}  nest ${Math.round(dist(p, nestPos()) * M)} m  stalkers ${G.ents.filter(e => !e.dead && e.state === 'stalk').length}\nflags ${JSON.stringify(G.F)}`;
  ambience(G.night, G.stormT > G.time, nearWater(p.x, p.y, 3), .5 + Math.sin(G.wind * 3) * .5);
}
function promptFor() {
  const p = G.p;
  if (G.carry) return null;
  let best = null, bd = 1e9;
  for (const e of G.ents) {
    if (e.dead) continue; const d = dist(e, p); if (d > reach(e) * (SPECIES[e.sp] && SPECIES[e.sp].sz < 6 ? 1.3 : 1)) continue;
    let da = relAngle(e); da = Math.abs(da);
    if (da > .75 && d > 6) continue;
    if (d + da * 10 < bd) { bd = d + da * 10; best = e; }
  }
  if (best) {
    const evs = candidates('approach', best);
    if (evs.length) return { label: evs[0].prompt(ctx(best)), act: () => startEvent(evs[0], best) };
    if (best.sp === 'carcass') {
      if (best.claimed && !best.claimed.dead) return { label: 'Something bigger is feeding here', act: () => {} };
      const nm = best.mom ? 'from your mother\'s body' : 'the ' + best.label.toLowerCase();
      return { label: p.eating === best ? 'Stop eating' : 'Eat ' + nm, act: () => { p.eating = p.eating === best ? null : best; } };
    }
    const S = SPECIES[best.sp];
    if (S.sz < 6 || FIGHTERS.includes(best.sp)) return { label: (best.sp === 'gar' ? 'Snap at the ' : 'Bite the ') + S.name, key: 'bite', act: () => attack('bite') };
  }
  if (nearWater(p.x, p.y, 1)) return { label: p.drinking ? 'Stop drinking' : 'Drink', act: () => { p.drinking = !p.drinking; } };
  const tr = trackAt(); if (tr) return { label: tr, note: 1, act: () => {} };   // whose footprints these are
  return null;
}
/* ---- the map. Small and round in the corner; open it to zoom and look around ---- */
const mapView = { z: 2, c: null };
const inkPath = {}; const ink = k => inkPath[k] ||= new Path2D(STAT[k]);
function zoomMap(f) { mapView.z = clamp(mapView.z * f, 1, 8); }
function mapKeys(dt) { // held keys; the controller does the same in pollPad
  const z = (keys['='] || keys['+'] || keys.e ? 1 : 0) - (keys['-'] || keys['_'] || keys.q ? 1 : 0); if (z) zoomMap(Math.exp(z * 1.6 * dt));
  panMap((keys.d || keys.arrowright ? 1 : 0) - (keys.a || keys.arrowleft ? 1 : 0), (keys.s || keys.arrowdown ? 1 : 0) - (keys.w || keys.arrowup ? 1 : 0), dt);
}
function panMap(x, y, dt) {
  if (!x && !y) return; const span = W / mapView.z, c = mapView.c ||= { x: G.p.x / T, y: G.p.y / T };
  c.x = clamp(c.x + x * span * .7 * dt, span / 2, W - span / 2); c.y = clamp(c.y + y * span * .7 * dt, span / 2, H - span / 2);
}
function drawMap() {
  const m = $('mini'), big = bigMap, size = big ? Math.min(innerWidth * .92, innerHeight * .8) : (innerWidth < 600 ? 104 : 150);
  m.style.width = m.style.height = size + 'px';
  const dpr = Math.min(2, devicePixelRatio || 1), s = Math.round(size * dpr); if (m.width !== s || m.height !== s) { m.width = s; m.height = s; }
  const g = m.getContext('2d');
  if (mapDirty) { mapCv.getContext('2d').putImageData(mapImg, 0, 0); mapDirty = false; }
  g.fillStyle = '#0b1210'; g.fillRect(0, 0, s, s);
  const p = G.p, F = G.F, span = big ? W / mapView.z : 70, c = big && mapView.c || { x: p.x / T, y: p.y / T };
  const sx = clamp(c.x - span / 2, 0, W - span), sy = clamp(c.y - span / 2, 0, H - span), k = s / span, px = dpr * (big ? 1 : .75); // px: one screen pixel, so icons keep their size at any zoom
  g.imageSmoothingEnabled = true; g.drawImage(mapCv, sx, sy, span, span, 0, 0, s, s);
  const X = x => (x / T - sx) * k, Y = y => (y / T - sy) * k;
  const icon = (name, x, y, r, fill) => { g.save(); g.translate(x - r, y - r); g.scale(r / 12, r / 12); g.lineWidth = 3.2; g.lineJoin = 'round'; g.strokeStyle = 'rgba(8,10,8,.85)'; g.stroke(ink(name)); g.fillStyle = fill; g.fill(ink(name)); g.restore(); };
  // scents: soft patches, yellow for food and blue for water, fading as the smell goes stale
  G.scents = G.scents.filter(q => G.time - q.t < SCENT_LIFE);
  for (const q of G.scents) {
    const a = 1 - Math.max(0, (G.time - q.t) / SCENT_LIFE - .5) * 1.7, x = X(q.x), y = Y(q.y), r = q.r / T * k, rgb = q.kind === 'food' ? '255,205,50' : '80,160,255';
    const gr = g.createRadialGradient(x, y, 0, x, y, r); gr.addColorStop(0, `rgba(${rgb},${.5 * a})`); gr.addColorStop(.7, `rgba(${rgb},${.3 * a})`); gr.addColorStop(1, `rgba(${rgb},0)`);
    g.fillStyle = gr; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill();
    g.setLineDash([5 * px, 5 * px]); g.lineWidth = 1.5 * px; g.strokeStyle = `rgba(${rgb},${.85 * a})`; g.beginPath(); g.arc(x, y, r * .85, 0, 7); g.stroke(); g.setLineDash([]);
    if (big) { g.globalAlpha = a; icon(q.kind === 'food' ? 'foot' : 'drop', x, y, 8 * px, `rgb(${rgb})`); g.globalAlpha = 1; }
  }
  g.font = `600 ${13 * dpr}px "Alegreya Sans", sans-serif`; g.textAlign = 'center';
  for (const [key, L] of Object.entries(G.w.L)) if (G.seen[key]) { const x = X(L[0] * T + 8), y = Y(L[1] * T + 8); g.fillStyle = '#f3ead2'; g.beginPath(); g.arc(x, y, 3 * px, 0, 7); g.fill(); if (big) { g.lineWidth = 3 * dpr; g.strokeStyle = 'rgba(0,0,0,.7)'; g.strokeText(WORLD.NAMES[key], x, y - 7 * px); g.fillText(WORLD.NAMES[key], x, y - 7 * px); } }
  // meat: carcasses you have seen or smelled
  for (const e of G.ents) if (e.sp === 'carcass' && e.known && !e.dead && !e.hidden) icon('meat', X(e.x), Y(e.y), (big ? 11 : 9) * px, '#e8785a');
  // family, in the same green as their scent
  for (const e of G.ents) if (!e.dead && (e.tag === 'mother' && !F.motherGone || e.tag === 'sibling')) { g.fillStyle = '#8ee08a'; g.strokeStyle = 'rgba(8,10,8,.8)'; g.lineWidth = 1.5 * px; g.beginPath(); g.arc(X(e.x), Y(e.y), (e.tag === 'mother' ? 5 : 3.4) * px, 0, 7); g.fill(); g.stroke(); }
  g.save(); g.translate(X(p.x), Y(p.y)); g.rotate(p.yaw); g.scale(px * 1.3, px * 1.3);
  g.fillStyle = '#fff6e0'; g.strokeStyle = '#1a0f0a'; g.lineWidth = 1.4; g.beginPath(); g.moveTo(8, 0); g.lineTo(-5, 5); g.lineTo(-2.5, 0); g.lineTo(-5, -5); g.closePath(); g.stroke(); g.fill();
  g.restore();
  if (!big) {   // the wind: a pale chevron on the rim, pointing where your scent drifts
    const c = s / 2, r = c - 9 * dpr, a = G.wind;
    g.save(); g.translate(c + Math.cos(a) * r, c + Math.sin(a) * r); g.rotate(a);
    g.fillStyle = '#dcecff'; g.strokeStyle = 'rgba(0,0,0,.6)'; g.lineWidth = 2 * dpr;
    g.beginPath(); g.moveTo(7 * dpr, 0); g.lineTo(-5 * dpr, 6 * dpr); g.lineTo(-2 * dpr, 0); g.lineTo(-5 * dpr, -6 * dpr); g.closePath(); g.stroke(); g.fill();
    g.restore();
  }
}
// a hit from somewhere: a red arc round the crosshair, pointing at it
function hitDir(e) { if (reduced) return; const el = $('hitdir'); el.style.transform = `translate(-50%,-50%) rotate(${relAngle(e)}rad)`; el.classList.remove('fx-on'); void el.offsetWidth; el.classList.add('fx-on'); }
// with sound off, footsteps of things hunting you show as soft marks at the edge of the view
function cue(e, vol) {
  if (audible() || G.time < (e.cueT || 0)) return;
  e.cueT = G.time + .8;
  const ra = relAngle(e), el = document.createElement('i');
  el.style.left = (50 + Math.sin(ra) * 42) + '%'; el.style.top = (50 - Math.cos(ra) * 40) + '%'; el.style.opacity = String(clamp(vol * 2, .25, 1));
  $('cues').appendChild(el); setTimeout(() => el.remove(), 1200);
}

/* =============== end of a life =============== */
function endLife(kind) {
  G.mode = 'end'; $('event').hidden = true; if (document.pointerLockElement) document.exitPointerLock();
  const p = G.p, E = kind && ENDINGS[kind];
  $('endTitle').textContent = E ? E.title : 'Your life ended';
  $('endCause').textContent = E ? E.text : 'On day ' + day() + ', as a ' + STAGES[stage()].toLowerCase() + ', you ' + (/^(starved|died|bled|drowned)/.test(p.cause || '') ? '' : 'were ') + (p.cause || 'lost') + '.';
  $('endStats').innerHTML = [['Days lived', day()], ['Reached', STAGES[stage()]], ['Chapters', G.F.chapter || 1], ['Scars and wounds', p.wounds.length || 'None'], ['Temperament', p.bold - p.wary > 2 ? 'Bold' : p.wary - p.bold > 2 ? 'Wary' : 'Balanced']].map(([k, v]) => `<div><small>${k}</small><b>${esc(v)}</b></div>`).join('');
  $('endLog').innerHTML = G.chron.map(c => c.ch ? `<li class="ch">Chapter ${ROMAN[c.ch - 1] || c.ch}</li>` : `<li><span>Day ${c.day}</span>${esc(c.t)}</li>`).join('');
  $('endSeed').textContent = G.seed;
  $('end').hidden = false; $('hud').hidden = true;
  $('again').focus({ preventScroll: true });
}

/* =============== sound =============== */
function heartbeat() {
  const go = () => { if (!G.ev || G.ev.phase !== 'choose') return; if (G.mode === 'event') play('heart', 0, 1);
    const left = 1 - (performance.now() - G.ev.start) / (G.ev.ev.timer * 1000); setTimeout(go, 400 + 400 * Math.max(0, left)); };
  go();
}

/* =============== pause =============== */
function pause() {
  if (!G || (G.mode !== 'play' && G.mode !== 'event')) return;
  G.prevMode = G.mode; G.mode = 'pause'; G.pausedAt = performance.now(); keys = {};
  $('pause').hidden = false; $('resume').focus({ preventScroll: true });
  if (document.pointerLockElement) document.exitPointerLock();
}
function resume() {
  if (!G || G.mode !== 'pause') return;
  G.mode = G.prevMode; if (G.ev) G.ev.start += performance.now() - G.pausedAt;
  $('pause').hidden = true;
  if (G.mode === 'play') lockPointer();
}

/* =============== loop and input =============== */
let last = 0;
function frame(now) {
  const real = (now - last) / 1000 || 0, dt = Math.min(.05, real); last = now;
  pollPad(Math.min(.12, real), now); // the camera keeps its turn speed even when frames are slow
  fps = Math.round(fps * .9 + (1 / Math.max(dt, .001)) * .1);
  if (G) {
    if (G.mode === 'play' && G.chapQ.length) showChapter(G.chapQ.shift());
    if (G.mode === 'chapter' && now >= G.chapEnd) { $('chap').hidden = true; G.mode = 'play'; if (G.F.nest && !G.F.hatched && !G.F.ev_hatch) startEvent(EVENTS.find(e => e.id === 'hatch'), null); }
    if (G.mode === 'play' && !bigMap) for (let i = 0; i < (G.timeScale || 1); i++) tick(dt);
    if (G.mode === 'title') { G.p.yaw += dt * .05; }
    if (G.mode === 'event' && G.sc) G.sc.update(dt);
    if (G.mode === 'event' && G.ev && G.ev.phase === 'choose' && G.ev.ev.timer) {
      const left = 1 - (now - G.ev.start) / (G.ev.ev.timer * 1000);
      $('evBar').style.transform = `scaleX(${Math.max(0, left)})`;
      if (left <= 0) choose('timeout');
    }
    stepBits(G.mode === 'pause' ? 0 : dt); if (bigMap) mapKeys(dt);
    $('lidT').style.transform = `translateY(${(lid.k - 1) * 101}%)`; $('lidB').style.transform = `translateY(${(1 - lid.k) * 101}%)`;
    render(now / 1000, dt);
    G.shake = Math.max(0, G.shake - dt * 2); G.roll *= Math.max(0, 1 - dt * 8); G.punch = Math.max(0, G.punch - dt * 5);
    if (G.flash > 0) { G.flash = Math.max(0, G.flash - dt * 1.5); $('flash').style.opacity = reduced ? 0 : G.flash; }
    G.hudT = (G.hudT || 0) - dt; if (G.hudT <= 0) { G.hudT = .1; hud(); drawMap(); } else if (bigMap) drawMap();
  }
}
function interact() { if (G && G.mode === 'play' && G.prompt) G.prompt.act(); }
function toggleCrouch() { if (G && !G.carry) { G.p.crouch = !G.p.crouch; $('tHide').classList.toggle('on', G.p.crouch); } }
function hideOverlays() { for (const id of ['title', 'end', 'event', 'pause', 'chap']) $(id).hidden = true; $('hud').hidden = false; bigMap = false; $('mini').classList.remove('big'); $('mapBar').hidden = true; document.body.classList.remove('mapOpen'); }
function lockPointer() { if (touch || pad.on || !G || G.mode !== 'play') return; try { const r = cv.requestPointerLock?.(); r?.catch?.(() => {}); } catch (_) {} }
function toggleMap() { if (!G || G.mode !== 'play') return; bigMap = !bigMap; mapView.c = null; keys = {}; $('mini').classList.toggle('big', bigMap); $('mapBar').hidden = !bigMap; document.body.classList.toggle('mapOpen', bigMap); drawMap(); if (!bigMap) lockPointer(); }

/* =============== controller =============== */
// PlayStation names. Every action also has a key, and prompts follow whichever was used last.
const KEY = {
  interact: ['E', '✕', 'cross'], crouch: ['C', '○', 'circle'], sniff: ['Q', '□', 'square'], call: ['V', '△', 'triangle'], food: ['B', 'D-pad ↓'],
  bite: ['Click', 'R2'], claw: ['Right-click', 'R1'], tail: ['R', 'L1'],
};
const PRESS = { cross: interact, circle: toggleCrouch, square: () => sniff(), triangle: () => call(), r2: () => attack('bite'), r1: () => attack('claw'), l1: () => attack('tail'), down: () => callFood(), up: toggleMap, touchpad: toggleMap, create: toggleMap };
const LOOK = [['Slow', 1.5], ['Normal', 2.4], ['Fast', 3.4], ['Very fast', 4.6]]; // turn rate in radians a second at full stick
const pad = { on: false, seen: false, mx: 0, my: 0, run: false, runTog: false, down: {}, idx: null, sel: null, menu: null, guard: 0, navT: 0, nav: '' };
const opts = { speed: 1, invert: false };
try { const o = JSON.parse(localStorage.getItem('yt-pad') || '{}'); if (LOOK[o.speed]) opts.speed = o.speed; opts.invert = !!o.invert; } catch (_) {}
function showOpts() { $('lookSpd').textContent = 'Look speed: ' + LOOK[opts.speed][0].toLowerCase(); $('lookInv').textContent = 'Invert look: ' + (opts.invert ? 'on' : 'off'); }
function saveOpts() { showOpts(); try { localStorage.setItem('yt-pad', JSON.stringify(opts)); } catch (_) {} }
const keyName = a => pad.on ? KEY[a][1] : KEY[a][0];
const fightHint = () => pad.on ? 'Fight: bite (R2), claw (R1), tail (L1).' : 'Fight: bite (click or F), claw (right-click or G), tail (R).';
function setKey(el, a) { el.textContent = touch && a === 'bite' && !pad.on ? 'Bite' : keyName(a); el.className = pad.on && KEY[a][2] || ''; }
function setPad(on) {
  if (pad.on === on) return;
  pad.on = on; document.body.classList.toggle('pad', on); pad.menu = null;
  if (!on) { pad.mx = pad.my = 0; pad.run = pad.runTog = false; selectBtn(null); }
}
function selectBtn(b) {
  if (pad.sel && pad.sel !== b) pad.sel.classList.remove('sel');
  pad.sel = b; if (b) { b.classList.add('sel'); b.focus({ preventScroll: true }); b.scrollIntoView({ block: 'nearest' }); }
}
const openMenu = () => ['pause', 'end', 'event', 'title'].map($).find(el => !el.hidden) || null;

const menuBtns = menu => [...menu.querySelectorAll('button:not([disabled])')].filter(b => b.offsetWidth > 0);
// move to the nearest button in that direction, wrapping round when there is none
function moveSel(btns, dir) {
  const i = btns.indexOf(pad.sel); if (i < 0) return selectBtn(btns[0]);
  const mid = b => { const r = b.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }, [x, y] = mid(pad.sel), v = dir === 'up' || dir === 'down', sg = dir === 'down' || dir === 'right' ? 1 : -1;
  let best = null, bd = 1e9; for (const b of btns) { if (b === pad.sel) continue; const [X, Y] = mid(b), along = (v ? Y - y : X - x) * sg, off = Math.abs(v ? X - x : Y - y); if (along < 8 || !v && off > 30) continue; const d = along + off * .6; if (d < bd) { bd = d; best = b; } }
  selectBtn(best || btns[(i + sg + btns.length) % btns.length]);
}

function padMenu(menu, st, hit, dt, now) {
  const btns = menuBtns(menu); if (!btns.length) return;
  // a new card: start on its main button, and ignore presses for a moment so a button mashed in a fight cannot choose for you
  const card = menu.id + (menu.id === 'event' && G.ev ? G.ev.phase + G.ev.ev.id : '');
  if (pad.menu !== card) { pad.menu = card; pad.guard = now + (menu.id !== 'event' ? 200 : G.ev.phase === 'intro' || G.ev.phase === 'act' ? 900 : 450); selectBtn(null); }
  if (!btns.includes(pad.sel)) selectBtn(menu.id === 'event' ? btns[0] : btns.find(b => b.classList.contains('go')) || btns[0]);
  const d = st.down, lx = st.left.x, ly = st.left.y;
  const dir = d.down || ly > .5 ? 'down' : d.up || ly < -.5 ? 'up' : d.right || lx > .6 ? 'right' : d.left || lx < -.6 ? 'left' : '';
  if (dir !== pad.nav || dir && now > pad.navT) { pad.navT = now + (dir !== pad.nav ? 380 : 170); pad.nav = dir; if (dir) moveSel(btns, dir); }
  const c = menu.querySelector('.card'); if (c && st.right.y && menu.id !== 'event') c.scrollTop += st.right.y * 900 * dt;
  if (now < pad.guard) return;
  if (hit('cross')) { const b = pad.sel; b.click(); if (['begin', 'again', 'same'].includes(b.id)) soundHint(); }
  else if (hit('circle') && menu.id === 'pause') resume();
}
// browsers only let sound start after a click or key press, and a controller button does not count
function soundHint() { setTimeout(() => { if (pad.on && !soundOff && !audible()) toast('To turn the sound on, press any key on the keyboard once.'); }, 4500); }
for (const ev of ['pointerdown', 'keydown']) addEventListener(ev, () => { if (G && G.mode !== 'title' && !soundOff && !audible()) initAudio(); });

function padLook(st, dt) {
  if (!st.right.x && !st.right.y) return; const p = G.p, rate = LOOK[opts.speed][1]; looked++;
  p.yaw += st.right.x * rate * dt; p.pitch = clamp(p.pitch - st.right.y * rate * .65 * dt * (opts.invert ? -1 : 1), -1.1, 1.1);
}
function pollPad(dt, now) {
  pad.mx = pad.my = 0; pad.run = false;
  const { blocked, pads } = listPads();
  if (G && G.mode === 'title') $('padMsg').textContent = blocked ? 'This page is not allowed to see controllers, so keyboard and mouse only here.' : pad.seen ? 'Controller connected.' : 'PS5 controller: connect it by Bluetooth or USB, then press any button on it.';
  if (pad.idx != null && !pads.some(g => g.index === pad.idx)) { // unplugged, asleep or out of battery
    pad.idx = null; pad.down = {}; pad.seen = false;
    if (pad.on) { setPad(false); pause(); }
  }
  // the pad that was touched last is the one in use
  for (const g of pads) if (g.index !== pad.idx && (pad.idx == null || Object.values(readPad(g).down).some(Boolean))) { pad.idx = g.index; pad.down = {}; pad.seen = true; }
  const gp = pads.find(g => g.index === pad.idx); if (!gp || !G || document.hidden) return;
  const was = pad.down, st = readPad(gp, was); pad.down = st.down;
  const hit = n => st.down[n] && !was[n];
  if (Object.keys(st.down).some(hit) || Math.hypot(st.left.x, st.left.y) > .3 || Math.hypot(st.right.x, st.right.y) > .3) setPad(true);
  if (!pad.on) return;
  if (hit('options')) { if (G.mode === 'pause') return resume(); if (G.mode === 'play' || G.mode === 'event') { if (bigMap) toggleMap(); return pause(); } }
  // the camera stays yours while an event plays; the left stick and D-pad handle the choices
  if (G.mode === 'event') padLook(st, dt);
  const menu = openMenu();
  if (menu) return padMenu(menu, st, hit, dt, now);
  if (pad.sel) selectBtn(null);
  pad.menu = null;
  if (G.mode !== 'play') return;
  if (bigMap) {
    if (['circle', 'up', 'touchpad', 'create'].some(hit)) return toggleMap();
    const z = (st.down.r2 || st.down.r1 ? 1 : 0) - (st.down.l2 || st.down.l1 ? 1 : 0); if (z) zoomMap(Math.exp(z * 1.6 * dt));
    if (hit('r3') || hit('cross')) mapView.c = null;
    return panMap(clamp(st.left.x + st.right.x, -1, 1), clamp(st.left.y + st.right.y, -1, 1), dt);
  }
  pad.mx = st.left.x; pad.my = st.left.y;
  padLook(st, dt);
  if (hit('l3')) pad.runTog = !pad.runTog;
  if (!pad.mx && !pad.my) pad.runTog = false;
  pad.run = !!st.down.l2 || pad.runTog;
  for (const n in PRESS) if (hit(n)) { PRESS[n](); if (G.mode !== 'play') break; }
}
showOpts();

addEventListener('keydown', e => {
  setPad(false);
  const k = e.key.toLowerCase();
  if (e.metaKey || e.ctrlKey || e.altKey || e.target.tagName === 'INPUT') return;
  if (!G) return;
  if (k === 'escape' || k === 'p') { if (G.mode === 'pause') { e.preventDefault(); return resume(); } if (bigMap) { e.preventDefault(); return toggleMap(); } if (G.mode === 'play' || G.mode === 'event') { e.preventDefault(); return pause(); } }
  if (G.mode === 'event') {
    if (G.ev.phase === 'choose' && /^[1-9]$/.test(k)) { e.preventDefault(); return choose(+k - 1); }
    const dir = { w: 'up', s: 'down', a: 'left', d: 'right', arrowup: 'up', arrowdown: 'down', arrowleft: 'left', arrowright: 'right' }[k];
    if (dir) { e.preventDefault(); const bs = menuBtns($('event')); if (bs.length) moveSel(bs, dir); }
    if (k === 'e' || k === 'enter' || k === ' ') { e.preventDefault(); if (!e.repeat) pickSel(); }
    return;
  }
  if (G.mode !== 'play') return;
  keys[k] = true;
  if (k.startsWith('arrow')) e.preventDefault();
  if (e.repeat) return;
  if (bigMap) { if (k === 'm') toggleMap(); if (k === 'c') mapView.c = null; return; }
  if (k === 'e' || k === ' ') { e.preventDefault(); interact(); }
  if (k === 'c') toggleCrouch();
  if (k === 'f') attack('bite');
  if (k === 'g') attack('claw');
  if (k === 'r') attack('tail');
  if (k === 'q') sniff();
  if (k === 'v') call();
  if (k === 'b') callFood();
  if (k === 'm') toggleMap();
  if (k === 'n') { showNums = !showNums; $('nums').hidden = !showNums; }
});
addEventListener('keyup', e => { keys[e.key.toLowerCase()] = false; });
addEventListener('blur', () => { keys = {}; if (G && G.mode === 'play') pause(); });
document.addEventListener('pointerlockchange', () => { if (!document.pointerLockElement && G && (G.mode === 'play' || G.mode === 'event') && !bigMap) pause(); });
// looking: pointer lock on desktop, or drag when lock is refused; touch: left half moves, right half looks
let drag = null; const joy = { active: false, x: 0, y: 0, id: null, ox: 0, oy: 0 };
// E, Enter or a click picks the marked choice. A card ignores presses for a moment, so a key mashed in a fight cannot choose for you.
function pickSel() { const g = G.ev, quick = g.phase === 'choose' || g.phase === 'result'; if (performance.now() - g.shown < (quick ? 450 : 900)) return; if (!quick) return skipScene(); const b = pad.sel && pad.sel.offsetWidth ? pad.sel : menuBtns($('event'))[0]; if (b) b.click(); }
const look = (dx, dy) => { if (!G || G.mode !== 'play' && G.mode !== 'event') return; looked++; G.p.yaw += dx * .0025; G.p.pitch = clamp(G.p.pitch - dy * .0025, -1.1, 1.1); };
cv.addEventListener('click', () => { if (!document.pointerLockElement) lockPointer(); });
cv.addEventListener('contextmenu', e => e.preventDefault());
addEventListener('mousemove', e => { if (document.pointerLockElement === cv) look(e.movementX, e.movementY); else if (drag && drag.mouse) { look(e.clientX - drag.x, e.clientY - drag.y); drag.x = e.clientX; drag.y = e.clientY; } });
cv.addEventListener('mousedown', e => {
  if (document.pointerLockElement === cv) { if (G && G.mode === 'event') return pickSel(); if (e.button === 0) attack('bite'); if (e.button === 2) attack('claw'); return; }
  drag = { mouse: 1, x: e.clientX, y: e.clientY };
});
addEventListener('mouseup', () => { drag = null; });
addEventListener('mousedown', () => setPad(false), true);
cv.addEventListener('touchstart', e => { for (const t of e.changedTouches) { if (t.clientX < innerWidth / 2 && joy.id == null) Object.assign(joy, { active: true, id: t.identifier, ox: t.clientX, oy: t.clientY, x: 0, y: 0 }); else drag = { id: t.identifier, x: t.clientX, y: t.clientY }; } e.preventDefault(); }, { passive: false });
cv.addEventListener('touchmove', e => { for (const t of e.changedTouches) { if (t.identifier === joy.id) { joy.x = clamp((t.clientX - joy.ox) / 50, -1, 1); joy.y = clamp((t.clientY - joy.oy) / 50, -1, 1); } else if (drag && t.identifier === drag.id) { look((t.clientX - drag.x) * 1.6, (t.clientY - drag.y) * 1.6); drag.x = t.clientX; drag.y = t.clientY; } } e.preventDefault(); }, { passive: false });
cv.addEventListener('touchend', e => { for (const t of e.changedTouches) { if (t.identifier === joy.id) Object.assign(joy, { active: false, id: null, x: 0, y: 0 }); else drag = null; } });
const setSound = off => { soundOff = off; setMuted(off); for (const b of document.querySelectorAll('.sndBtn')) b.textContent = off ? 'Sound: off' : 'Sound: on'; };
document.addEventListener('click', ev => {
  const b = ev.target.closest('button'); if (!b) return;
  if (b.dataset.ch != null) return choose(+b.dataset.ch);
  switch (b.id) {
    case 'evGo': return closeEvent();
    case 'evSkip': return skipScene();
    case 'zIn': return zoomMap(1.6);
    case 'zOut': return zoomMap(1 / 1.6);
    case 'zX': return toggleMap();
    case 'tFood': return callFood();
    case 'begin': { initAudio(); setMuted(soundOff); const v = $('seedIn').value.trim(); newLife(v ? (/^\d+$/.test(v) ? +v : hashStr(v)) : G.seed); return lockPointer(); }
    case 'again': initAudio(); newLife(Math.floor(Math.random() * 1e9)); return lockPointer();
    case 'same': initAudio(); newLife(G.seed); return lockPointer();
    case 'resume': return resume();
    case 'restart': if (confirmRestart(b)) { newLife(Math.floor(Math.random() * 1e9)); lockPointer(); } return;
    case 'lookSpd': opts.speed = (opts.speed + 1) % LOOK.length; return saveOpts();
    case 'lookInv': opts.invert = !opts.invert; return saveOpts();
    case 'pauseBtn': return G && G.mode === 'pause' ? resume() : pause();
    case 'tInteract': return interact();
    case 'tBite': return attack('bite');
    case 'tClaw': return attack('claw');
    case 'tTail': return attack('tail');
    case 'tSniff': return sniff();
    case 'tCall': return call();
    case 'tHide': return toggleCrouch();
    case 'tRun': G.runLock = !G.runLock; b.classList.toggle('on', G.runLock); return;
    case 'tMap': return toggleMap();
  }
  if (b.classList.contains('sndBtn')) { initAudio(); setSound(!soundOff); }
});
function confirmRestart(b) { if (b.dataset.sure) return true; b.dataset.sure = 1; b.textContent = 'Press again to give up this life'; setTimeout(() => { delete b.dataset.sure; b.textContent = 'Start a new life'; }, 3000); return false; }
// the map: wheel or buttons zoom, dragging moves it, a click on the small one opens it
let mapDrag = null;
$('mini').addEventListener('pointerdown', e => { mapDrag = { x: e.clientX, y: e.clientY, far: 0 }; if (bigMap) $('mini').setPointerCapture(e.pointerId); });
$('mini').addEventListener('pointermove', e => { if (!mapDrag || !bigMap) return; const dx = e.clientX - mapDrag.x, dy = e.clientY - mapDrag.y; mapDrag.x = e.clientX; mapDrag.y = e.clientY; mapDrag.far += Math.hypot(dx, dy); const k = 1 / $('mini').clientWidth / .7; panMap(-dx * k, -dy * k, 1); });
$('mini').addEventListener('click', () => { if (!mapDrag || mapDrag.far < 6) toggleMap(); mapDrag = null; });
addEventListener('wheel', e => { if (bigMap) { e.preventDefault(); zoomMap(Math.exp(-e.deltaY * .0025)); } }, { passive: false });
const hashStr = s => { let h = 2166136261; for (const ch of s) h = Math.imul(h ^ ch.charCodeAt(0), 16777619); return h >>> 0; };
window.__yt = { get G() { return G; }, get fps() { return fps; }, startEvent, EVENTS, carcass, mealThief, spawnGroup, tick, startStalk, attack, sniff, call, callFood, family, chapter, A, pad, SCENES, mapView, lid, choose, closeEvent, skipScene, waterPath, drawMap, render, stepBits, endStage, carcass, ent,
  renderer, scene: () => scene, camera }; // debug hook for play-testing
addEventListener('resize', resize); resize();
buildHud();

const hot = window.claude?.hot;
hot?.snapshot?.(() => G && (G.mode === 'play' || G.mode === 'event' || G.mode === 'pause') ? { seed: G.seed, time: G.time, p: { ...G.p, eating: null }, F: G.F, chron: G.chron, seen: G.seen, evLast: G.evLast } : {});
const start = d => {
  $('loading').hidden = true;
  if (d && d.seed != null && d.p) {
    newLife(d.seed);
    Object.assign(G, { time: d.time, F: d.F, chron: d.chron, seen: d.seen, evLast: d.evLast || {}, lastDay: Math.floor(d.time / DAY) + 1, chapQ: [] });
    Object.assign(G.p, d.p);
    for (const e of G.ents) dropView(e);
    G.ents = []; populate(); reveal(G.p.x, G.p.y, 8);
    if (G.F.drought) G.dry = Math.min(.8, .35 + (day() - 4) * .12);
  } else {
    newLife(Math.floor(Math.random() * 1e9));
    G.mode = 'title'; G.chron = []; G.toastQ = []; G.chapQ = []; G.F.ch_hatch = 0; G.F.chapter = 0; renderToasts();
    $('title').hidden = false; $('hud').hidden = true; $('seedIn').placeholder = 'This world: ' + G.seed;
  }
  renderer.setAnimationLoop(frame);
};
hot?.ready ? hot.ready(start) : start(hot?.data ?? {});
