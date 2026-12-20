// Young tyrant, open-world prototype: loop, player, animals, events, rendering and HUD.
{
const { T, W, H, B, BIOME } = WORLD;
// ---- tuning: change these, play again ----
const DAY = 240;                 // seconds per in-game day
const HUNGER = .28, THIRST = .32; // per second
const GROWTH_PER_FOOD = .3;      // growth points per point of food eaten (100 = adult)
const SPRINT = 1.85, CROUCH = .5;
const POP = { edmonto: 9, trike: 7, ankylo: 5, pachy: 5, thesc: 32, didel: 30, raptor: 4, croc: 14 };

const $ = id => document.getElementById(id);
const cv = $('cv'), cx = cv.getContext('2d');
const esc = s => String(s).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
let G = null, keys = {}, dpr = 1, vw = 0, vh = 0, last = 0, fps = 0, showNums = false, bigMap = false, journal = false;
let ac = null;

/* =============== world helpers =============== */
const tIdx = (x, y) => clamp(Math.floor(y / T), 0, H - 1) * W + clamp(Math.floor(x / T), 0, W - 1);
function bAt(i) {
  const b = G.w.t[i];
  if (G.dry && (b === B.SHALLOW || b === B.SWAMP) && G.w.depth[i] < G.dry) return B.MUD;
  return b;
}
const biomeAt = (x, y) => BIOME[bAt(tIdx(x, y))];
function nearWater(x, y, r) {
  const tx = Math.floor(x / T), ty = Math.floor(y / T);
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) { const X = tx + dx, Y = ty + dy; if (X >= 0 && Y >= 0 && X < W && Y < H && BIOME[bAt(Y * W + X)].drink) return true; }
  return false;
}
const pScale = () => .28 + .72 * G.p.growth / 100;
const pSize = () => SPECIES.trex.sz * pScale();
const stage = () => G.p.growth < 20 ? 0 : G.p.growth < 55 ? 1 : G.p.growth < 100 ? 2 : 3;
const STAGES = ['Hatchling', 'Juvenile', 'Subadult', 'Adult'];
const day = () => Math.floor(G.time / DAY) + 1;
const frac = () => (G.time % DAY) / DAY;
const tod = () => { const f = frac(); return f < .2 ? 'night' : f < .3 ? 'dawn' : f < .7 ? 'day' : f < .8 ? 'dusk' : 'night'; };
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

/* =============== entities =============== */
function ent(sp, x, y, o = {}) {
  const e = Object.assign({ id: G.nextId++, sp, x, y, dir: G.rng() * 6.28, scale: 1, state: 'wander', tx: x, ty: y, wait: 0, calm: 0, fleeT: 0, hungerT: G.time + 60 + G.rng() * 200, moving: false, running: false }, o);
  G.ents.push(e); return e;
}
function randomTile(test, avoid, minD, tries = 600) {
  for (let k = 0; k < tries; k++) {
    const x = (4 + G.rng() * (W - 8)) * T, y = (4 + G.rng() * (H - 8)) * T;
    if (test(biomeAt(x, y).k) && (!avoid || Math.hypot(x - avoid.x, y - avoid.y) > minD)) return [x, y];
  }
  return null;
}
function spawnGroup(sp, avoid, minD, at) {
  const S = SPECIES[sp], pos = at || randomTile(k => S.biomes.includes(k), avoid, minD);
  if (!pos) return [];
  const n = S.group[0] + Math.floor(G.rng() * (S.group[1] - S.group[0] + 1)), g = G.nextId, out = [];
  for (let i = 0; i < n; i++) {
    const a = G.rng() * 6.28, r = i ? 20 + G.rng() * 40 : 0, x = pos[0] + Math.cos(a) * r, y = pos[1] + Math.sin(a) * r;
    const scale = sp === 'edmonto' && i > 2 && G.rng() < .5 ? .45 : .82 + G.rng() * .3;
    out.push(ent(sp, x, y, { g, leader: i === 0, scale }));
  }
  return out;
}
function canWalk(e, x, y) {
  const b = BIOME[bAt(tIdx(x, y))];
  if (e.sp === 'croc') return b.k === 'shallow' || b.k === 'deep' || b.k === 'swamp';
  return b.pass;
}
const groupOf = e => e.g ? G.ents.filter(o => o.g === e.g && !o.dead) : [e];

function populate() {
  const p = G.p, F = G.F;
  for (const [sp, n] of Object.entries(POP)) for (let i = 0; i < n; i++) spawnGroup(sp, p, sp === 'raptor' || sp === 'croc' ? 700 : 260);
  // the raptor pack that lives in the thicket
  const den = G.w.L.den; spawnGroup('raptor', null, 0, [den[0] * T, den[1] * T]).forEach(e => e.home = [den[0] * T, den[1] * T]);
  const r = G.w.L.range;
  ent('trex', r[0] * T, r[1] * T, { tag: 'stranger', scale: 1.12, col: '#3a2e2a', milky: 1, home: [r[0] * T, r[1] * T] });
  if (!F.motherGone) ent('trex', p.x + 70, p.y - 30, { tag: 'mother', scale: 1, col: '#4e4032' });
  if (F.sibAlive) ent('trex', p.x - 30, p.y + 20, { tag: 'sibling', scale: pScale() * .9, col: '#7a6448' });
  if (day() >= 2 && !F.rivalDead) spawnRival();
}
function spawnRival() {
  const pos = randomTile(k => k === 'fern' || k === 'forest', G.p, 700) || [G.p.x + 800, G.p.y];
  ent('trex', pos[0], pos[1], { tag: 'rival', scale: pScale() * 1.05, col: '#6a4c38', notch: 1 });
  G.F.rivalSpawned = 1;
}
const findTag = t => G.ents.find(e => e.tag === t && !e.dead);

/* =============== new life =============== */
function newLife(seed) {
  const w = WORLD.make(seed >>> 0);
  G = { seed: seed >>> 0, w, ents: [], nextId: 1, F: {}, time: DAY * .32, chron: [], mode: 'play', ev: null, seen: {}, evLast: {}, gapUntil: 0, events: 0, dry: 0, stormT: 0, flash: 0, toastQ: [], lastDay: 1, ending: null, stateT: 0 };
  G.rng = WORLD.mulberry(seed ^ 0x9e3779b9);
  const [nx, ny] = w.L.nest;
  G.p = { x: nx * T + 8, y: ny * T + 8, dir: 0, hp: 100, food: 70, water: 80, sta: 100, growth: 4, wounds: [], bold: 0, wary: 0, crouch: false, hidden: false, sprint: false, cause: null, eating: null, drinking: false, goal: null, moving: false };
  const F = G.F;
  F.motherFate = G.rng() < .5 ? 'leave' : 'stranger';
  F.sibAlive = G.rng() < .7 ? 1 : 0;
  F.strangerOld = G.rng() < .4 ? 1 : 0;
  F.bond = 0; F.rival = 0;
  F.stormDay = G.rng() < .5 ? 1 + Math.floor(G.rng() * 3) : 0;
  initRender();
  populate();
  log(F.sibAlive ? 'Hatched at the nest, with one sibling.' : 'Hatched at the nest, the only one of the clutch to live.');
  reveal(G.p.x, G.p.y, 10);
  G.seen.nest = 1;
  G.gapUntil = G.time + 30; // a quiet first half-minute to look around
  hideOverlays();
}

/* =============== player =============== */
function updatePlayer(dt) {
  const p = G.p;
  let ix = (keys.d || keys.arrowright ? 1 : 0) - (keys.a || keys.arrowleft ? 1 : 0), iy = (keys.s || keys.arrowdown ? 1 : 0) - (keys.w || keys.arrowup ? 1 : 0);
  if (ix || iy) p.goal = null;
  else if (p.goal) { const dx = p.goal.x - p.x, dy = p.goal.y - p.y, d = Math.hypot(dx, dy); if (d < 6) p.goal = null; else { ix = dx / d; iy = dy / d; } }
  const len = Math.hypot(ix, iy);
  p.moving = len > 0;
  const bio = biomeAt(p.x, p.y);
  const sprinting = p.moving && (keys.shift || G.runLock) && p.sta > 1 && !p.crouch;
  p.sprint = sprinting;
  if (p.moving) {
    p.eating = null; p.drinking = false;
    const base = 48 + p.growth * .36;
    const sp = base * Math.max(.35, bio.speed) * (p.crouch ? CROUCH : 1) * (sprinting ? SPRINT - stage() * .05 : 1) * (p.wounds.includes('limp') ? .8 : 1);
    const vx = ix / len * sp * dt, vy = iy / len * sp * dt;
    if (BIOME[bAt(tIdx(p.x + vx, p.y))].pass) p.x += vx;
    if (BIOME[bAt(tIdx(p.x, p.y + vy))].pass) p.y += vy;
    const want = Math.atan2(iy, ix); let da = want - p.dir; da = Math.atan2(Math.sin(da), Math.cos(da)); p.dir += da * Math.min(1, dt * 10);
    const ti = tIdx(p.x, p.y); if (ti !== G.lastTile) { G.lastTile = ti; reveal(p.x, p.y, G.night ? 6 : 10); }
  }
  // stamina and needs
  p.sta = clamp(p.sta + (sprinting ? -15 : 9 * (p.food < 15 ? .5 : 1)) * dt, 0, 100);
  p.food = clamp(p.food - HUNGER * dt * (sprinting ? 1.6 : 1), 0, 100);
  p.water = clamp(p.water - THIRST * dt * (G.F.drought ? 1.25 : 1) * (sprinting ? 1.4 : 1), 0, 100);
  if (p.food <= 0) hurt(.7 * dt, 'starved');
  if (p.water <= 0) hurt(1.1 * dt, 'died of thirst');
  if (p.wounds.includes('infection')) hurt(.1 * dt, 'killed by an infected wound');
  if (p.food > 35 && p.water > 35 && !p.wounds.includes('infection')) p.hp = Math.min(100, p.hp + (p.crouch && !p.moving ? .6 : .22) * dt);
  // hiding
  p.hidden = p.crouch && bio.cover >= .5 || (G.stormT > G.time && G.F.stormHunt);
  // eating and drinking
  if (p.eating) {
    const c = p.eating;
    if (c.dead || dist(c, p) > reach(c) + 20 || p.food >= 99.5) p.eating = null;
    else { const amt = Math.min(15 * dt, c.meat, 100 - p.food); c.meat -= amt; p.food += amt; p.growth = Math.min(100, p.growth + amt * GROWTH_PER_FOOD); if (c.meat <= 0) c.dead = 1; }
  }
  if (p.drinking) {
    if (!nearWater(p.x, p.y, 1) || p.water >= 99.5) p.drinking = false;
    else {
      p.water = Math.min(100, p.water + 24 * dt);
      const croc = G.ents.find(e => e.sp === 'croc' && !e.dead && e.calm < G.time && dist(e, p) < 190);
      if (croc && G.rng() < dt * .6) raise('drink', croc);
    }
  }
}
const reach = e => 26 + (e.sp === 'carcass' ? Math.sqrt(e.max) * 1.6 : SPECIES[e.sp].sz * e.scale * .5) + pSize() * .35;

function hurt(n, cause) { const p = G.p; p.hp -= n; if (n > 2) G.flash = 1; p.cause = cause; }

/* =============== animals =============== */
function visibility() {
  const p = G.p, b = biomeAt(p.x, p.y);
  let v = 1 - b.cover * (p.crouch ? 1 : .35);
  if (G.stormT > G.time) v *= .55;
  return v * (.65 + pScale() * .55);
}
function moveTo(e, tx, ty, speed, dt) {
  const dx = tx - e.x, dy = ty - e.y, d = Math.hypot(dx, dy);
  if (d < Math.max(4, speed * dt)) { e.moving = false; return true; }
  const b = BIOME[bAt(tIdx(e.x, e.y))];
  const s = speed * (e.sp === 'croc' ? 1 : Math.max(.4, b.speed || .5)) * dt;
  const nx = e.x + dx / d * s, ny = e.y + dy / d * s;
  let moved = false;
  if (canWalk(e, nx, e.y)) { e.x = nx; moved = true; }
  if (canWalk(e, e.x, ny)) { e.y = ny; moved = true; }
  e.moving = moved;
  e.stuck = moved ? 0 : (e.stuck || 0) + dt;
  if (!moved) { e.wait = 0; e.tx = e.x + (G.rng() - .5) * 300; e.ty = e.y + (G.rng() - .5) * 300; }
  const want = Math.atan2(dy, dx); let da = want - e.dir; da = Math.atan2(Math.sin(da), Math.cos(da)); e.dir += da * Math.min(1, dt * 6);
  return false;
}
function pickWander(e, r, home) {
  const S = SPECIES[e.sp];
  for (let k = 0; k < 8; k++) {
    const cx0 = home ? home[0] : e.x, cy0 = home ? home[1] : e.y;
    const x = cx0 + (G.rng() - .5) * r * 2, y = cy0 + (G.rng() - .5) * r * 2;
    const b = biomeAt(x, y);
    if (canWalk(e, x, y) && (!S.biomes || S.biomes.includes(b.k) || k > 5)) { e.tx = x; e.ty = y; return; }
  }
}
function flee(e, from, secs) {
  for (const o of groupOf(e)) { o.state = 'flee'; o.fleeT = G.time + secs; const a = Math.atan2(o.y - from.y, o.x - from.x) + (G.rng() - .5) * .6; o.tx = o.x + Math.cos(a) * 600; o.ty = o.y + Math.sin(a) * 600; }
}
function prey(e) {
  let best = null, bd = SPECIES[e.sp].sense;
  for (const o of G.ents) {
    if (o.dead || o === e) continue;
    const ok = e.sp === 'raptor' ? (o.sp === 'thesc' || o.sp === 'didel') : e.tag === 'stranger' ? (o.sp === 'edmonto' || o.sp === 'trike' || o.sp === 'pachy') : false;
    if (!ok) continue; const d = dist(o, e); if (d < bd) { bd = d; best = o; }
  }
  return best;
}
function nearestCarcass(e, r) { let best = null, bd = r; for (const o of G.ents) if (o.sp === 'carcass' && !o.dead && o.meat > 5) { const d = dist(o, e); if (d < bd) { bd = d; best = o; } } return best; }

function think(e, dt) {
  const S = SPECIES[e.sp], p = G.p, d = dist(e, p), F = G.F;
  if (e.sp === 'carcass') { e.meat -= dt * .04; if (e.meat <= 0) e.dead = 1; return; }
  e.running = false;
  // perception of the player, 4 times a second, staggered
  e.pt = (e.pt || G.rng() * .25) - dt;
  if (e.pt <= 0 && G.mode === 'play') { e.pt = .25; perceive(e, d); }

  switch (e.state) {
    case 'flee':
      e.running = true;
      if (moveTo(e, e.tx, e.ty, S.run * .9, dt) || G.time > e.fleeT) { e.state = 'wander'; e.wait = 1; }
      return;
    case 'leave': {
      const a = Math.atan2(e.y - p.y, e.x - p.x); moveTo(e, e.x + Math.cos(a) * 200, e.y + Math.sin(a) * 200, S.speed * 1.3, dt);
      if (d > 1400) e.dead = 1; return;
    }
    case 'hunt': {
      const tgt = e.target === 'player' ? p : e.target;
      if (!tgt || tgt.dead || (e.target === 'player' && (e.calm > G.time || G.mode !== 'play'))) { e.state = 'wander'; e.target = null; return; }
      e.running = true;
      const td = dist(e, tgt);
      if (e.target === 'player') {
        if (td < reach(e) * .9) { e.state = 'wander'; e.target = null; if (!raise('noticed', e)) { e.calm = G.time + 40; } return; }
        if (td > S.sense * 1.8 || (p.hidden && td > 140 && G.rng() < dt * .8)) { e.state = 'wander'; e.target = null; e.calm = G.time + 8; return; }
      } else if (td < S.sz * e.scale * .6 + 10) { kill(tgt, 1, true); e.state = 'eat'; e.eatT = G.time + 25; e.hungerT = G.time + 150 + G.rng() * 150; return; }
      if (G.time > (e.huntGiveUp || 1e9) || e.stuck > 1.5) { if (e.target === 'player') e.calm = G.time + 10; e.state = 'wander'; e.target = null; e.stuck = 0; return; }
      moveTo(e, tgt.x, tgt.y, (e.target === 'player' && e.sp !== 'raptor' ? S.run * .75 : S.run) * (e.tag ? 1 : .95), dt);
      return;
    }
    case 'eat': {
      const c = nearestCarcass(e, 260);
      if (!c || G.time > e.eatT) { e.state = 'wander'; return; }
      if (dist(e, c) > 30 + Math.sqrt(c.max)) moveTo(e, c.x, c.y, S.speed, dt); else { e.moving = false; c.meat -= dt * 2; }
      return;
    }
  }
  // wander, by kind
  if (e.tag === 'sibling') {
    e.scale = Math.max(e.scale, pScale() * .9);
    if (p.eating && !p.eating.dead && dist(e, p.eating) < 200) { const c = p.eating; if (dist(e, c) > reach(c) * .6) moveTo(e, c.x + 20, c.y - 20, S.speed * 1.4, dt); else { e.moving = false; c.meat -= dt * 3; } return; }
    if (d > 70) { e.running = d > 220; moveTo(e, p.x - Math.cos(p.dir) * 50, p.y - Math.sin(p.dir) * 50, d > 220 ? 48 * SPRINT + p.growth : 48 + p.growth * .4, dt); } else e.moving = false;
    return;
  }
  if (e.tag === 'mother') {
    if (d > 260 || e.wait <= 0) { e.wait = 4 + G.rng() * 6; e.tx = p.x + (G.rng() - .5) * 260; e.ty = p.y + (G.rng() - .5) * 260; }
    e.wait -= dt; if (d > 600) { e.x = p.x + 300; e.y = p.y; }
    moveTo(e, e.tx, e.ty, d > 260 ? S.speed * 1.4 : S.speed * .6, dt);
    // she keeps her young fed while she is with them
    if (p.food < 35 && G.time > (e.fedT || 0) && !nearestCarcass(p, 500)) { e.fedT = G.time + 100; carcass(e.x + 30, e.y + 20, 90, 'Thescelosaurus carcass'); toast('Your mother has made a kill.'); }
    return;
  }
  // predators look for food
  if ((e.sp === 'raptor' && e.leader || e.tag === 'stranger') && G.time > e.hungerT && (e.sp !== 'raptor' || G.night || G.rng() < .3)) {
    const c = nearestCarcass(e, 500);
    if (c) { for (const o of groupOf(e)) { o.state = 'eat'; o.eatT = G.time + 30; } e.hungerT = G.time + 120; return; }
    const t = prey(e); if (t) { for (const o of groupOf(e)) { o.state = 'hunt'; o.target = t; o.huntGiveUp = G.time + 25; } }
    else e.hungerT = G.time + 30;
  }
  if (e.tag === 'rival' && G.rng() < dt * .1) { const c = nearestCarcass(e, 700); if (c) { e.state = 'eat'; e.eatT = G.time + 40; return; } }
  // herd members follow the leader; others wander
  if (e.g && !e.leader) {
    const L = groupOf(e).find(o => o.leader);
    if (L) { if (!e.off) e.off = [(G.rng() - .5) * 120, (G.rng() - .5) * 120]; const tx = L.x + e.off[0], ty = L.y + e.off[1]; if (Math.hypot(tx - e.x, ty - e.y) > 30) moveTo(e, tx, ty, S.speed * 1.15, dt); else e.moving = false; return; }
    e.leader = true;
  }
  e.wait -= dt;
  if (e.wait > 0) { e.moving = false; return; }
  const home = e.home || (e.tag === 'rival' ? [p.x, p.y] : null);
  if (!e.tx || moveTo(e, e.tx, e.ty, S.speed, dt)) { e.wait = 2 + G.rng() * 6; pickWander(e, e.tag === 'rival' ? 900 : e.home ? 600 : 320, home); }
}

function perceive(e, d) {
  const S = SPECIES[e.sp], p = G.p, F = G.F, st = stage(), ps = pSize();
  if (e.tag === 'sibling' || e.tag === 'mother' || e.state === 'leave') return;
  const noticed = d < S.sense * visibility() * (S.night && G.night ? 1.25 : 1);
  if (!noticed) return;
  const calm = e.calm > G.time;
  const momNear = !F.motherGone && findTag('mother') && dist(findTag('mother'), p) < 320;
  // prey flee from something big enough to eat them
  if (S.diet === 'plants' && ps > S.fear * S.sz * e.scale && e.state !== 'flee' && !calm) {
    if (e.sp === 'trike' && st < 3 && d < 110 && !calm) { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 6; return; }
    if (S.fear < 2) flee(e, p, 5 + G.rng() * 4);
    return;
  }
  if (e.sp === 'trike' && st < 3 && d < 95 && !calm && e.state !== 'hunt') { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 6; return; }
  if (e.sp === 'thesc' || e.sp === 'didel') { if (d < 120 && !p.hidden && e.state !== 'flee' && G.rng() < .5) flee(e, p, 4); return; }
  if (e.sp === 'raptor') {
    if (ps > S.sz * 3.2 || momNear || F.denClaimed && st >= 2) { if (e.state !== 'flee' && d < 300) flee(e, p, 6); return; }
    if (!calm && e.state !== 'hunt' && (G.night || st === 0 || p.hp < 50 || G.rng() < .35)) for (const o of groupOf(e)) { o.state = 'hunt'; o.target = 'player'; o.huntGiveUp = G.time + 20; }
    return;
  }
  if (e.tag === 'stranger') { if (!calm && st < 3 && d < 300 && e.state !== 'hunt') { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 10; } return; }
  if (e.tag === 'rival') { if (!calm && (F.rival || 0) < 0 && p.hp < 55 && e.state !== 'hunt') { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 15; } return; }
}

function kill(e, mul = 1, byNpc) {
  if (!e || e.dead) return;
  e.dead = 1;
  if (e.tag === 'stranger') G.F.strangerDead = 1;
  if (e.tag === 'rival') G.F.rivalDead = 1;
  if (e.tag === 'sibling') G.F.sibAlive = 0;
  const S = SPECIES[e.sp], m = S.sz * e.scale * 1.5 * mul;
  if (S.sz < 20 && !byNpc) return;
  carcass(e.x, e.y, m, S.name + ' carcass');
}
function carcass(x, y, meat, label) { return ent('carcass', x, y, { meat, max: meat, label }); }

function respawn() {
  const counts = {};
  for (const e of G.ents) if (!e.dead && POP[e.sp] && e.leader !== false) counts[e.sp] = (counts[e.sp] || 0) + (e.g && !e.leader ? 0 : 1);
  for (const [sp, n] of Object.entries(POP)) if ((counts[sp] || 0) < n) spawnGroup(sp, G.p, 1000);
}

/* =============== events =============== */
function ctx(e) {
  const p = G.p, b = biomeAt(p.x, p.y);
  const near = (k, r) => { let best = null, bd = r; for (const o of G.ents) if (!o.dead && (o.tag === k || o.sp === k)) { const d = dist(o, p); if (d < bd) { bd = d; best = o; } } return best; };
  const sibE = findTag('sibling'), mom = findTag('mother');
  return { p, e, F: G.F, stage: stage(), day: day(), tod: tod(), night: G.night, biome: b.k, biomeName: b.name, cover: b.cover, wet: nearWater(p.x, p.y, 2), limp: p.wounds.includes('limp'), size: pSize(), near,
    sib: sibE && dist(sibE, p) < 280 ? sibE : null, sibFar: !!sibE && dist(sibE, p) > 1100, len: o => SPECIES[o.sp].sz * o.scale, mom: mom && !G.F.motherGone && mom.state !== 'leave' ? mom : null, rand: G.rng };
}
const A = {
  rand: () => G.rng(), roll: pr => G.rng() < clamp(pr, .03, .97),
  hurt: (n, cause, wound) => { hurt(n, cause); if (wound) A.wound(wound); },
  heal: n => { G.p.hp = Math.min(100, G.p.hp + n); },
  eat: n => { const p = G.p; p.food = Math.min(100, p.food + n); p.growth = Math.min(100, p.growth + n * GROWTH_PER_FOOD); },
  drink: n => { G.p.water = Math.min(100, G.p.water + n); },
  tire: n => { G.p.sta = Math.max(0, G.p.sta - n); },
  wound: k => { if (k && !G.p.wounds.includes(k)) G.p.wounds.push(k); },
  cure: k => { G.p.wounds = G.p.wounds.filter(w => w !== k); },
  log: t => log(t),
  kill: (e, mul) => kill(e, mul),
  carcass: (x, y, m, l) => carcass(x, y, m, l),
  scare: (e, secs) => { if (e && !e.dead) flee(e, G.p, secs || 10); },
  calm: (e, secs) => { if (e) for (const o of groupOf(e)) o.calm = G.time + secs; },
  leave: e => { if (e) { e.state = 'leave'; e.calm = 1e9; } },
  remove: e => { if (e) e.dead = 1; },
  trait: k => { G.p[k]++; },
  reveal: (r, key) => { if (key) { const L = G.w.L[key]; G.seen[key] = 1; reveal(L[0] * T, L[1] * T, 12); } else reveal(G.p.x, G.p.y, r); },
  spawn: (sp, o = {}) => { const a = G.rng() * 6.28, x = G.p.x + Math.cos(a) * (o.near || 300), y = G.p.y + Math.sin(a) * (o.near || 300);
    const g = spawnGroup(sp, null, 0, [x, y]); if (o.hunt) for (const e of g) { e.state = 'hunt'; e.target = 'player'; e.huntGiveUp = G.time + 25; } return g[0]; },
  end: kind => { G.ending = kind; },
  storm: secs => { G.stormT = G.time + secs; },
  advance: secs => { G.time += secs; G.p.food = Math.max(0, G.p.food - HUNGER * secs * .5); G.p.water = Math.max(0, G.p.water - THIRST * secs * .5); }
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
  if (G.mode !== 'play') return false;
  const list = place ? candidates(trig, e).filter(ev => ev.place === place) : candidates(trig, e);
  if (!list.length) return false;
  startEvent(list[0], e);
  return true;
}
function startEvent(ev, e) {
  G.mode = 'event'; G.events++;
  G.evLast[ev.id] = G.time; if (ev.once) G.F['ev_' + ev.id] = 1;
  G.p.eating = null; G.p.drinking = false; G.p.goal = null; keys = {};
  const c = ctx(e);
  if (ev.setup) ev.setup(c, A);
  G.ev = { ev, e, phase: 'choose', start: performance.now() };
  const S = e && e.sp !== 'carcass' && SPECIES[e.sp];
  const head = e && e.tag === 'stranger' ? 'The stranger' : e && e.tag === 'rival' ? 'The rival' : e && e.tag === 'mother' ? 'Your mother' : e && e.tag === 'sibling' ? 'Your sibling' : S ? S.name : e && e.label ? e.label : ev.place ? WORLD.NAMES[ev.place] : 'Day ' + day();
  $('evHead').textContent = head + ' · ' + c.biomeName + ', ' + c.tod;
  $('evText').innerHTML = ev.text(c).map(t => `<p>${esc(t)}</p>`).join('');
  $('evNote').hidden = true;
  $('evChoices').innerHTML = ev.choices.map((ch, i) => { const why = ch.need && ch.need(c);
    return `<button data-ch="${i}" ${why ? 'disabled' : ''}><kbd>${i + 1}</kbd><b>${esc(ch.t)}</b>${ch.d || why ? `<small>${esc(why || ch.d)}</small>` : ''}</button>`; }).join('');
  $('evTimer').hidden = !ev.timer;
  $('event').hidden = false;
  $('evChoices').querySelector('button:not([disabled])')?.focus({ preventScroll: true });
  if (ev.timer) heartbeat();
}
function choose(i) {
  const g = G.ev; if (!g || g.phase !== 'choose') return;
  const ev = g.ev, c = ctx(g.e);
  let run;
  if (i === 'timeout') run = ev.timeout || ev.choices.find(ch => !(ch.need && ch.need(c))).run;
  else { const ch = ev.choices[i]; if (!ch || (ch.need && ch.need(c))) return; run = ch.run; }
  let out;
  try { out = run(c, A) || { text: [] }; } catch (err) { console.error(ev.id, err); out = { text: ['(Something went wrong in this event.)'] }; }
  g.phase = 'result';
  $('evTimer').hidden = true;
  $('evText').innerHTML = (out.text || []).map(t => `<p>${esc(t)}</p>`).join('');
  $('evNote').hidden = !out.note; $('evNote').textContent = out.note || '';
  $('evChoices').innerHTML = `<button class="go" id="evGo">Continue</button>`;
  $('evGo').focus({ preventScroll: true });
}
function closeEvent() {
  $('event').hidden = true; G.ev = null; G.mode = 'play'; G.gapUntil = G.time + 6;
  if (G.p.hp <= 0) return endLife();
  if (G.ending) return endLife(G.ending);
}
function checkState() {
  if (G.mode !== 'play' || G.time < G.gapUntil) return;
  // places
  for (const [k, L] of Object.entries(G.w.L)) {
    const d = Math.hypot(G.p.x - L[0] * T, G.p.y - L[1] * T);
    if (d < 140 && !G.seen[k]) { G.seen[k] = 1; toast(WORLD.NAMES[k]); log('Found ' + WORLD.NAMES[k].replace(/^The/, 'the') + '.'); }
    if (d < 80 && raise('place', null, k)) return;
  }
  raise('state', null);
}

/* =============== day cycle =============== */
function tick(dt) {
  G.time += dt;
  const f = frac();
  G.night = f < .22 || f > .78;
  const d = day();
  if (d !== G.lastDay) {
    G.lastDay = d;
    toast('Day ' + d);
    if (!G.F.stormDay || G.F.stormDay < d) G.F.stormDay = G.rng() < .35 ? d : G.F.stormDay;
    if (d >= 2 && !G.F.rivalSpawned) spawnRival();
    if (G.F.drought) { G.dry = Math.min(.8, .35 + (d - 4) * .12); paintGround(); }
  }
  if (G.F.drought && !G.dry) { G.dry = .35; paintGround(); }
  updatePlayer(dt);
  for (const e of G.ents) if (!e.dead) {
    const far = dist(e, G.p) > 1600 && !e.tag;
    if (far) { e.acc = (e.acc || 0) + dt; if (e.acc < .5) continue; think(e, e.acc); e.acc = 0; } else think(e, dt);
  }
  G.stateT -= dt;
  if (G.stateT <= 0) { G.stateT = 1; G.ents = G.ents.filter(e => !e.dead); if (G.rng() < .1) respawn(); checkState(); }
  if (G.p.hp <= 0 && G.mode === 'play') endLife();
}

/* =============== exploration and log =============== */
let mapImg, mapCv, mapDirty = true;
function reveal(x, y, r) {
  const tx = Math.floor(x / T), ty = Math.floor(y / T), d = mapImg.data;
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
    if (dx * dx + dy * dy > r * r) continue; const X = tx + dx, Y = ty + dy; if (X < 0 || Y < 0 || X >= W || Y >= H) continue;
    const i = Y * W + X; if (G.explored[i]) continue; G.explored[i] = 1;
    const c = BIOME[G.w.t[i]].c; d[i * 4] = c[0]; d[i * 4 + 1] = c[1]; d[i * 4 + 2] = c[2]; d[i * 4 + 3] = 255;
  }
  mapDirty = true;
}
function log(t) { G.chron.push({ day: day(), t }); toast(t); }
function toast(t) { G.toastQ.push(t); if (G.toastQ.length > 3) G.toastQ.shift(); renderToasts(); }
function renderToasts() { $('toasts').innerHTML = G.toastQ.map(t => `<div>${esc(t)}</div>`).join(''); clearTimeout(G.toastT); G.toastT = setTimeout(() => { G.toastQ.shift(); renderToasts(); }, 4200); }

/* =============== rendering =============== */
let ground, spr = {};
function initRender() {
  G.explored = new Uint8Array(W * H);
  mapCv = document.createElement('canvas'); mapCv.width = W; mapCv.height = H;
  mapImg = mapCv.getContext('2d').createImageData(W, H);
  paintGround();
  makeSprites();
}
function paintGround() {
  const S = 4; ground = ground || document.createElement('canvas'); ground.width = W * S; ground.height = H * S;
  const g = ground.getContext('2d'), img = g.createImageData(W * S, H * S), d = img.data, w = G.w;
  for (let y = 0; y < H * S; y++) for (let x = 0; x < W * S; x++) {
    const tx = x / S | 0, ty = y / S | 0, i = ty * W + tx;
    // warp the lookup so biome edges are organic instead of square tiles
    const wx = clamp((x + (WORLD.vnoise(x / 6, y / 6, 21) - .5) * S * 2.2) / S | 0, 0, W - 1), wy = clamp((y + (WORLD.vnoise(x / 6 + 50, y / 6, 22) - .5) * S * 2.2) / S | 0, 0, H - 1);
    const b = bAt(wy * W + wx), c = BIOME[b].c;
    const n = WORLD.hash(x, y, 7) * .14 - .07 + (WORLD.vnoise(x / 9, y / 9, 3) - .5) * .16;
    const sl = tx < W - 1 && ty < H - 1 ? (w.elev[i] - w.elev[i + W + 1]) * 30 : 0;
    let f = 1 + n + clamp(sl, -.15, .15);
    if (b === B.SHALLOW || b === B.DEEP || b === B.SEA) f = 1 + n * .4 + (b === B.SHALLOW ? (1 - w.depth[i]) * .25 : 0);
    const o = (y * W * S + x) * 4; d[o] = c[0] * f; d[o + 1] = c[1] * f; d[o + 2] = c[2] * f; d[o + 3] = 255;
  }
  g.putImageData(img, 0, 0);
}
function sprite(w, h, fn) { const c = document.createElement('canvas'); c.width = w; c.height = h; fn(c.getContext('2d')); return c; }
function makeSprites() {
  spr.tree = [0, 1, 2].map(k => sprite(72, 72, g => {
    const R = 22 + k * 6; g.translate(36, 36);
    g.fillStyle = '#1f3320'; g.beginPath(); for (let a = 0; a < 6.28; a += .35) { const r = R * (.82 + .18 * Math.sin(a * 5 + k)); g.lineTo(Math.cos(a) * r, Math.sin(a) * r); } g.fill();
    for (let j = 0; j < 7; j++) { const a = j * .9 + k, r = R * .45; g.fillStyle = j < 3 ? '#3d6038' : '#2c4a2a'; g.beginPath(); g.arc(Math.cos(a) * r - 4, Math.sin(a) * r - 4, R * .45, 0, 7); g.fill(); }
    g.fillStyle = '#56804a'; g.beginPath(); g.arc(-R * .3, -R * .3, R * .3, 0, 7); g.fill();
  }));
  spr.snag = sprite(40, 40, g => { g.strokeStyle = '#1e1a17'; g.lineWidth = 4; g.lineCap = 'round'; g.translate(20, 20); for (let a = 0; a < 6.28; a += 1.3) { g.beginPath(); g.moveTo(0, 0); g.lineTo(Math.cos(a) * 15, Math.sin(a) * 15); g.stroke(); } g.fillStyle = '#121010'; g.beginPath(); g.arc(0, 0, 5, 0, 7); g.fill(); });
  spr.fern = [0, 1].map(k => sprite(44, 44, g => { g.translate(22, 22); g.strokeStyle = k ? '#4c6e30' : '#3e5e28'; g.lineWidth = 2.2; g.lineCap = 'round';
    for (let j = 0; j < 7; j++) { const a = j * .9 + k, L = 14 + (j % 3) * 3; g.beginPath(); g.moveTo(0, 0); g.quadraticCurveTo(Math.cos(a) * L * .6 + 3, Math.sin(a) * L * .6 - 3, Math.cos(a) * L, Math.sin(a) * L); g.stroke();
      for (let s = .3; s < 1; s += .2) { const x = Math.cos(a) * L * s, y = Math.sin(a) * L * s; g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a + 1.2) * 4, y + Math.sin(a + 1.2) * 4); g.moveTo(x, y); g.lineTo(x + Math.cos(a - 1.2) * 4, y + Math.sin(a - 1.2) * 4); g.stroke(); } } }));
  spr.rock = sprite(30, 24, g => { g.fillStyle = '#5e544a'; g.beginPath(); g.ellipse(15, 13, 13, 9, .2, 0, 7); g.fill(); g.fillStyle = '#8c8070'; g.beginPath(); g.ellipse(12, 10, 8, 5, .2, 0, 7); g.fill(); });
  spr.shrub = sprite(26, 26, g => { g.fillStyle = '#6f6a3e'; for (let j = 0; j < 5; j++) { g.beginPath(); g.arc(13 + Math.cos(j * 1.3) * 5, 13 + Math.sin(j * 1.3) * 5, 5, 0, 7); g.fill(); } g.fillStyle = '#8f8a52'; g.beginPath(); g.arc(11, 10, 4, 0, 7); g.fill(); });
  spr.reed = sprite(24, 24, g => { g.strokeStyle = '#7c8650'; g.lineWidth = 1.6; for (let j = 0; j < 6; j++) { g.beginPath(); g.moveTo(12 + j - 3, 22); g.lineTo(6 + j * 2.4, 3 + (j % 2) * 4); g.stroke(); } });
}
function resize() {
  dpr = Math.min(2, devicePixelRatio || 1); vw = innerWidth; vh = innerHeight;
  cv.width = vw * dpr; cv.height = vh * dpr; cv.style.width = vw + 'px'; cv.style.height = vh + 'px';
}
let dark = null;
function draw(t) {
  const p = G.p, ps = pScale();
  const zoom = (1.45 - ps * .55) * clamp(Math.min(vw, vh) / 760, .62, 1.15);
  G.zoom = zoom;
  cx.setTransform(dpr, 0, 0, dpr, 0, 0);
  cx.fillStyle = '#0b1210'; cx.fillRect(0, 0, vw, vh);
  const camX = p.x - vw / 2 / zoom, camY = p.y - vh / 2 / zoom;
  G.cam = { x: camX, y: camY };
  cx.setTransform(dpr * zoom, 0, 0, dpr * zoom, -camX * zoom * dpr, -camY * zoom * dpr);
  cx.imageSmoothingEnabled = true;
  cx.drawImage(ground, 0, 0, W * T, H * T);
  // decorations under animals, canopies over them
  const x0 = Math.max(0, Math.floor(camX / T) - 2), y0 = Math.max(0, Math.floor(camY / T) - 2), x1 = Math.min(W - 1, Math.ceil((camX + vw / zoom) / T) + 2), y1 = Math.min(H - 1, Math.ceil((camY + vh / zoom) / T) + 2);
  const trees = [], seed = G.seed;
  for (let ty = y0; ty <= y1; ty++) for (let tx = x0; tx <= x1; tx++) {
    const i = ty * W + tx, b = bAt(i), h = WORLD.hash(tx, ty, seed), jx = tx * T + WORLD.hash(tx, ty, 11) * T, jy = ty * T + WORLD.hash(tx, ty, 13) * T;
    if (b === B.FOREST && h < .42) trees.push([jx, jy, h]);
    else if (b === B.FERN && h < .34) cx.drawImage(spr.fern[h < .17 ? 0 : 1], jx - 22, jy - 22);
    else if (b === B.FOREST && h < .6) cx.drawImage(spr.fern[0], jx - 22, jy - 22);
    else if (b === B.SWAMP && h < .14) trees.push([jx, jy, h, 1]);
    else if (b === B.SWAMP && h < .4) cx.drawImage(spr.reed, jx - 12, jy - 12);
    else if (b === B.MUD && h < .12) cx.drawImage(spr.reed, jx - 12, jy - 12);
    else if (b === B.FLATS && h < .07) cx.drawImage(spr.shrub, jx - 13, jy - 13);
    else if ((b === B.UPLAND && h < .1) || (b === B.CLIFF && h < .4) || (b === B.FLATS && h < .085)) cx.drawImage(spr.rock, jx - 15, jy - 12);
    else if (b === B.BURNED && h < .3) cx.drawImage(spr.snag, jx - 20, jy - 20);
  }
  // tree shadows
  cx.fillStyle = 'rgba(0,0,0,.22)';
  for (const [x, y, h, dead] of trees) if (!dead) { cx.beginPath(); cx.ellipse(x + 8, y + 10, 26 + h * 20, 20 + h * 14, 0, 0, 7); cx.fill(); }
  // animals and carcasses, back to front
  const vis = G.ents.filter(e => !e.dead && e.x > camX - 200 && e.y > camY - 200 && e.x < camX + vw / zoom + 200 && e.y < camY + vh / zoom + 200);
  vis.push({ player: 1, x: p.x, y: p.y });
  vis.sort((a, b) => a.y - b.y);
  for (const e of vis) {
    if (e.player) { drawPlayer(t); continue; }
    if (e.sp === 'carcass') { drawCarcass(e); continue; }
    const L = SPECIES[e.sp].sz * e.scale;
    cx.fillStyle = 'rgba(0,0,0,.25)'; cx.beginPath(); cx.ellipse(e.x + 4, e.y + 6, L * .5, L * .2, e.dir, 0, 7); cx.fill();
    if (e.sp === 'croc' && !e.moving) cx.globalAlpha = .55;
    drawAnimal(cx, e, t); cx.globalAlpha = 1;
  }
  // canopies
  for (const [x, y, h, dead] of trees) {
    if (dead) { cx.drawImage(spr.snag, x - 20, y - 20); continue; }
    const under = Math.hypot(p.x - x, p.y - y) < 34 + h * 20;
    cx.globalAlpha = under ? .38 : 1;
    const s = spr.tree[Math.floor(h * 7) % 3], sz = 62 + h * 40; cx.drawImage(s, x - sz / 2, y - sz / 2, sz, sz);
  }
  cx.globalAlpha = 1;
  // landmark markers
  for (const [k, L] of Object.entries(G.w.L)) if (G.seen[k] && k !== 'range') {
    const x = L[0] * T, y = L[1] * T;
    if (Math.abs(x - p.x) < vw / zoom && Math.abs(y - p.y) < vh / zoom) { cx.font = '600 15px "Alegreya Sans", sans-serif'; cx.textAlign = 'center'; cx.lineWidth = 4; cx.strokeStyle = 'rgba(0,0,0,.6)'; cx.strokeText(WORLD.NAMES[k], x, y - 30); cx.fillStyle = '#f3ead2'; cx.fillText(WORLD.NAMES[k], x, y - 30); }
  }
  // light: night, dusk, storm
  cx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const f = frac(); const nightA = f < .2 ? .64 : f < .3 ? .64 - (f - .2) * 6 : f < .7 ? .04 : f < .8 ? (f - .7) * 6 : .64;
  const warm = (f > .2 && f < .32) || (f > .68 && f < .8);
  if (warm) { cx.fillStyle = 'rgba(255,120,60,.13)'; cx.fillRect(0, 0, vw, vh); }
  if (nightA > .05) {
    if (!dark || dark.width !== cv.width) { dark = document.createElement('canvas'); }
    dark.width = cv.width; dark.height = cv.height; const dg = dark.getContext('2d');
    dg.fillStyle = `rgba(6,10,24,${nightA})`; dg.fillRect(0, 0, dark.width, dark.height);
    dg.globalCompositeOperation = 'destination-out';
    const r = (180 + pSize() * 1.2) * zoom * dpr, gx = vw / 2 * dpr, gy = vh / 2 * dpr, gr = dg.createRadialGradient(gx, gy, r * .2, gx, gy, r);
    gr.addColorStop(0, 'rgba(0,0,0,.85)'); gr.addColorStop(1, 'rgba(0,0,0,0)'); dg.fillStyle = gr; dg.beginPath(); dg.arc(gx, gy, r, 0, 7); dg.fill();
    cx.setTransform(1, 0, 0, 1, 0, 0); cx.drawImage(dark, 0, 0); cx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }
  if (G.stormT > G.time) {
    cx.fillStyle = 'rgba(40,50,60,.3)'; cx.fillRect(0, 0, vw, vh);
    if (!reduced) { cx.strokeStyle = 'rgba(200,215,230,.35)'; cx.lineWidth = 1; cx.beginPath(); for (let k = 0; k < 160; k++) { const x = (WORLD.hash(k, Math.floor(t * 9), 5) * vw), y = (WORLD.hash(k, Math.floor(t * 9), 6) * vh); cx.moveTo(x, y); cx.lineTo(x - 6, y + 18); } cx.stroke(); }
  }
  if (G.flash > 0) { cx.fillStyle = `rgba(180,20,10,${G.flash * .35})`; cx.fillRect(0, 0, vw, vh); G.flash = Math.max(0, G.flash - .04); }
  const vg = cx.createRadialGradient(vw / 2, vh / 2, Math.min(vw, vh) * .4, vw / 2, vh / 2, Math.max(vw, vh) * .75);
  vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(1, `rgba(0,0,0,${p.hp < 30 ? .6 : .35})`); cx.fillStyle = vg; cx.fillRect(0, 0, vw, vh);
}
function drawPlayer(t) {
  const p = G.p, L = pSize();
  cx.fillStyle = 'rgba(0,0,0,.28)'; cx.beginPath(); cx.ellipse(p.x + 4, p.y + 6, L * .5, L * .2, p.dir, 0, 7); cx.fill();
  cx.strokeStyle = 'rgba(243,234,210,.55)'; cx.lineWidth = 1.5; cx.beginPath(); cx.ellipse(p.x, p.y, L * .55, L * .55, 0, 0, 7); cx.stroke();
  if (p.hidden) cx.globalAlpha = .6;
  drawAnimal(cx, { sp: 'trex', x: p.x, y: p.y, dir: p.dir, scale: pScale(), col: '#8a6644', id: 0, moving: p.moving, running: p.sprint }, t);
  cx.globalAlpha = 1;
}
function drawCarcass(e) {
  const r = Math.sqrt(e.max) * 1.7, k = clamp(e.meat / e.max, .15, 1);
  cx.fillStyle = 'rgba(70,10,8,.35)'; cx.beginPath(); cx.ellipse(e.x, e.y + 3, r * 1.1, r * .6, 0, 0, 7); cx.fill();
  cx.fillStyle = `rgb(${90 + 40 * k},${40 + 10 * k},${34})`; cx.beginPath(); cx.ellipse(e.x, e.y, r * k + 4, r * .45 * k + 3, .3, 0, 7); cx.fill();
  cx.strokeStyle = '#e2d4ba'; cx.lineWidth = 2; for (let j = -2; j <= 2; j++) { cx.beginPath(); cx.moveTo(e.x + j * r * .22, e.y - r * .3); cx.quadraticCurveTo(e.x + j * r * .22 + 3, e.y, e.x + j * r * .22, e.y + r * .3); cx.stroke(); }
}

/* =============== HUD =============== */
function bar(id, v) { const el = $(id); el.style.width = clamp(v, 0, 100) + '%'; el.parentElement.classList.toggle('low', v < 22); }
function hud() {
  const p = G.p, st = stage();
  bar('bHp', p.hp); bar('bFood', p.food); bar('bWater', p.water); bar('bSta', p.sta);
  $('bGrow').style.width = (st === 3 ? 100 : (p.growth - [0, 20, 55, 100][st]) / ([20, 35, 45, 1][st]) * 100) + '%';
  $('stageName').textContent = STAGES[st];
  const td = tod(); $('clock').textContent = `Day ${day()} · ${td[0].toUpperCase() + td.slice(1)}`;
  const chips = [];
  if (p.hidden) chips.push(['Hidden', 'ok']); else if (p.crouch) chips.push(['Crouching', '']);
  if (p.sprint) chips.push(['Running', '']);
  if (p.wounds.includes('limp')) chips.push(['Limping', 'bad']);
  if (p.wounds.includes('infection')) chips.push(['Infected wound', 'bad']);
  if (p.wounds.includes('flank')) chips.push(['Scarred flank', '']);
  if (p.wounds.includes('jaw')) chips.push(['Torn jaw', '']);
  if (G.stormT > G.time) chips.push(['Storm', '']);
  if (G.F.drought) chips.push(['Drought', 'bad']);
  if (p.eating) chips.push(['Eating', 'ok']); if (p.drinking) chips.push(['Drinking', 'ok']);
  const temper = p.bold - p.wary > 2 ? 'Bold' : p.wary - p.bold > 2 ? 'Wary' : null;
  if (temper) chips.push([temper, '']);
  $('chips').innerHTML = chips.map(([t, k]) => `<span class="${k}">${t}</span>`).join('');
  const kin = []; const mom = findTag('mother'), sib = findTag('sibling');
  if (mom && !G.F.motherGone) kin.push('mother'); if (sib) kin.push(dist(sib, p) > 600 ? 'sibling (far behind)' : 'sibling');
  $('kin').textContent = kin.length ? 'With ' + kin.join(' and ') : 'Alone';
  // the prompt
  const pr = promptFor(); G.prompt = pr;
  $('prompt').hidden = !pr || G.mode !== 'play'; if (pr) $('promptText').textContent = pr.label;
  if (showNums) $('nums').textContent = `seed ${G.seed}  fps ${fps}  animals ${G.ents.filter(e => !e.dead && e.sp !== 'carcass').length}  carcasses ${G.ents.filter(e => !e.dead && e.sp === 'carcass').length}  events ${G.events}  growth ${p.growth.toFixed(1)}  vis ${visibility().toFixed(2)}\nflags ${JSON.stringify(G.F)}`;
}
function promptFor() {
  const p = G.p;
  let best = null, bd = 1e9;
  for (const e of G.ents) { if (e.dead) continue; const d = dist(e, p); if (d < reach(e) && d < bd) { bd = d; best = e; } }
  if (best) {
    const evs = candidates('approach', best);
    if (evs.length) return { label: evs[0].prompt(ctx(best)), act: () => startEvent(evs[0], best) };
    if (best.sp === 'carcass') return { label: p.eating === best ? 'Stop eating' : 'Eat the ' + best.label.toLowerCase(), act: () => { p.eating = p.eating === best ? null : best; } };
  }
  if (nearWater(p.x, p.y, 1)) return { label: p.drinking ? 'Stop drinking' : 'Drink', act: () => { p.drinking = !p.drinking; } };
  return null;
}
function drawMap() {
  const m = $('mini'), big = bigMap, size = big ? Math.min(vw, vh) * .86 : (vw < 600 ? 104 : 168);
  m.style.width = m.style.height = size + 'px';
  const s = Math.round(size * dpr); if (m.width !== s) { m.width = s; m.height = s; }
  const g = m.getContext('2d');
  if (mapDirty) { mapCv.getContext('2d').putImageData(mapImg, 0, 0); mapDirty = false; }
  g.fillStyle = '#0b1210'; g.fillRect(0, 0, s, s);
  const p = G.p, k = s / W;
  if (big) { g.imageSmoothingEnabled = true; g.drawImage(mapCv, 0, 0, s, s); }
  else { const span = 90, sx = clamp(p.x / T - span / 2, 0, W - span), sy = clamp(p.y / T - span / 2, 0, H - span); g.drawImage(mapCv, sx, sy, span, span, 0, 0, s, s); g.save(); g.scale(s / span, s / span); g.translate(-sx, -sy); mapMarks(g, 1, s / span); g.restore(); return; }
  g.save(); g.scale(k, k); mapMarks(g, 1, k); g.restore();
}
function mapMarks(g, _, k) {
  const p = G.p;
  g.font = `600 ${13 / k}px "Alegreya Sans", sans-serif`; g.textAlign = 'center';
  for (const [key, L] of Object.entries(G.w.L)) if (G.seen[key]) { g.fillStyle = '#f3ead2'; g.beginPath(); g.arc(L[0] + .5, L[1] + .5, 2.5 / k * 1.5, 0, 7); g.fill(); if (bigMap) { g.lineWidth = 3 / k; g.strokeStyle = 'rgba(0,0,0,.7)'; g.strokeText(WORLD.NAMES[key], L[0], L[1] - 6 / k); g.fillText(WORLD.NAMES[key], L[0], L[1] - 6 / k); } }
  g.fillStyle = '#e3583c'; g.beginPath(); g.arc(p.x / T, p.y / T, 4 / k, 0, 7); g.fill();
  g.strokeStyle = '#fff'; g.lineWidth = 1.2 / k; g.stroke();
}

/* =============== end of a life =============== */
function endLife(kind) {
  G.mode = 'end'; $('event').hidden = true;
  const p = G.p, E = kind && ENDINGS[kind];
  const title = E ? E.title : 'Your life ended';
  const cause = E ? E.text : 'On day ' + day() + ', as a ' + STAGES[stage()].toLowerCase() + ', you were ' + (p.cause || 'lost') + '.';
  $('endTitle').textContent = title;
  $('endCause').textContent = cause;
  $('endStats').innerHTML = [['Days lived', day()], ['Reached', STAGES[stage()]], ['Scars', p.wounds.length || 'None'], ['Temperament', p.bold - p.wary > 2 ? 'Bold' : p.wary - p.bold > 2 ? 'Wary' : 'Balanced'], ['Places found', Object.keys(G.seen).length + ' of ' + Object.keys(WORLD.NAMES).length]].map(([k, v]) => `<div><small>${k}</small><b>${esc(v)}</b></div>`).join('');
  $('endLog').innerHTML = G.chron.map(c => `<li><span>Day ${c.day}</span>${esc(c.t)}</li>`).join('');
  $('endSeed').textContent = G.seed;
  $('end').hidden = false;
  $('again').focus({ preventScroll: true });
}

/* =============== sound =============== */
function heartbeat() {
  if (!ac || $('snd').dataset.off) return;
  const go = () => { if (!G.ev || G.ev.phase !== 'choose') return; const t = ac.currentTime; for (const [o, v] of [[0, .5], [.17, .3]]) { const os = ac.createOscillator(), gn = ac.createGain(); os.frequency.setValueAtTime(62, t + o); os.frequency.exponentialRampToValueAtTime(32, t + o + .16); gn.gain.setValueAtTime(.0001, t + o); gn.gain.exponentialRampToValueAtTime(v, t + o + .012); gn.gain.exponentialRampToValueAtTime(.0001, t + o + .2); os.connect(gn).connect(ac.destination); os.start(t + o); os.stop(t + o + .22); }
    const left = 1 - (performance.now() - G.ev.start) / (G.ev.ev.timer * 1000); setTimeout(go, 400 + 400 * Math.max(0, left)); };
  go();
}

/* =============== loop and input =============== */
function frame(now) {
  const dt = Math.min(.05, (now - last) / 1000 || 0); last = now;
  fps = Math.round(fps * .9 + (1 / Math.max(dt, .001)) * .1);
  if (G) {
    if (G.mode === 'play' && !bigMap && !journal) tick(dt);
    if (G.mode === 'event' && G.ev && G.ev.phase === 'choose' && G.ev.ev.timer) {
      const left = 1 - (now - G.ev.start) / (G.ev.ev.timer * 1000);
      $('evBar').style.transform = `scaleX(${Math.max(0, left)})`;
      if (left <= 0) choose('timeout');
    }
    draw(now / 1000);
    G.hudT = (G.hudT || 0) - dt; if (G.hudT <= 0) { G.hudT = .1; hud(); drawMap(); }
  }
  requestAnimationFrame(frame);
}
function interact() { if (G && G.mode === 'play' && G.prompt) G.prompt.act(); }
function toggleCrouch() { if (G) G.p.crouch = !G.p.crouch; }
function hideOverlays() { for (const id of ['title', 'end', 'event', 'journal']) $(id).hidden = true; $('hud').hidden = false; journal = false; bigMap = false; }
function openJournal() {
  if (!G || G.mode === 'end') return; journal = !journal; $('journal').hidden = !journal;
  if (journal) $('jLog').innerHTML = G.chron.map(c => `<li><span>Day ${c.day}</span>${esc(c.t)}</li>`).join('');
}

addEventListener('keydown', e => {
  const k = e.key.toLowerCase();
  if (e.metaKey || e.ctrlKey || e.altKey || e.target.tagName === 'INPUT') return;
  if (!G) return;
  if (G.mode === 'event') {
    if (G.ev.phase === 'choose' && /^[1-9]$/.test(k)) { e.preventDefault(); choose(+k - 1); }
    return;
  }
  if (G.mode !== 'play') return;
  keys[k] = true;
  if (k === 'e' || k === ' ') { e.preventDefault(); interact(); }
  if (k === 'c') toggleCrouch();
  if (k === 'j') openJournal();
  if (k === 'm') { bigMap = !bigMap; $('mini').classList.toggle('big', bigMap); }
  if (k === 'n') { showNums = !showNums; $('nums').hidden = !showNums; }
  if (k.startsWith('arrow')) e.preventDefault();
});
addEventListener('keyup', e => { keys[e.key.toLowerCase()] = false; });
addEventListener('blur', () => { keys = {}; });
let dragging = false;
const toWorld = ev => ({ x: G.cam.x + ev.clientX / G.zoom, y: G.cam.y + ev.clientY / G.zoom });
cv.addEventListener('pointerdown', ev => { if (!G || G.mode !== 'play') return; dragging = true; G.p.goal = toWorld(ev); });
cv.addEventListener('pointermove', ev => { if (dragging && G && G.mode === 'play') G.p.goal = toWorld(ev); });
addEventListener('pointerup', () => { dragging = false; });
document.addEventListener('click', ev => {
  const b = ev.target.closest('button'); if (!b) return;
  if (b.dataset.ch != null) return choose(+b.dataset.ch);
  switch (b.id) {
    case 'evGo': return closeEvent();
    case 'begin': { try { ac = ac || new (window.AudioContext || window.webkitAudioContext)(); ac.resume(); } catch (_) { ac = null; } const v = $('seedIn').value.trim(); return newLife(v ? (/^\d+$/.test(v) ? +v : hashStr(v)) : G.seed); }
    case 'again': return newLife(Math.floor(Math.random() * 1e9));
    case 'same': return newLife(G.seed);
    case 'tInteract': return interact();
    case 'tHide': toggleCrouch(); b.classList.toggle('on', G.p.crouch); return;
    case 'tRun': G.runLock = !G.runLock; b.classList.toggle('on', G.runLock); return;
    case 'tJournal': case 'jClose': return openJournal();
    case 'tMap': bigMap = !bigMap; $('mini').classList.toggle('big', bigMap); return;
    case 'snd': if (b.dataset.off) { delete b.dataset.off; b.textContent = 'Sound on'; } else { b.dataset.off = 1; b.textContent = 'Sound off'; } return;
  }
});
window.__yt = { get G() { return G; }, get fps() { return fps; }, startEvent, EVENTS }; // debug hook for play-testing
const hashStr = s => { let h = 2166136261; for (const ch of s) h = Math.imul(h ^ ch.charCodeAt(0), 16777619); return h >>> 0; };
$('seedIn').value = '';
addEventListener('resize', resize); resize();

// Keep the life across a page reload when the host supports it.
const hot = window.claude?.hot;
hot?.snapshot?.(() => G && (G.mode === 'play' || G.mode === 'event') ? { seed: G.seed, time: G.time, p: { ...G.p, eating: null, goal: null }, F: G.F, chron: G.chron, seen: G.seen, evLast: G.evLast } : {});
const start = d => {
  if (d && d.seed != null && d.p) {
    newLife(d.seed);
    Object.assign(G, { time: d.time, F: d.F, chron: d.chron, seen: d.seen, evLast: d.evLast || {}, lastDay: Math.floor(d.time / DAY) + 1 });
    Object.assign(G.p, d.p);
    G.ents = []; populate(); reveal(G.p.x, G.p.y, 10);
    if (G.F.drought) { G.dry = Math.min(.8, .35 + (day() - 4) * .12); paintGround(); }
  } else {
    newLife(Math.floor(Math.random() * 1e9));
    G.mode = 'title'; G.chron = []; G.toastQ = []; renderToasts();
    $('title').hidden = false; $('hud').hidden = true; $('seedIn').placeholder = 'This world: ' + G.seed;
  }
  requestAnimationFrame(frame);
};
hot?.ready ? hot.ready(start) : start(hot?.data ?? {});
}
