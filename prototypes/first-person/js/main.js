// Young tyrant, first-person prototype: the screen, the map and the controls.
// rules.js holds the numbers, sim.js the living world, view.js what you see. This file connects them to you.
import { STAGE, COND, WARY } from './rules.js';
import * as S from './sim.js';
import { G, ui, input, clamp, stage, dist, pScale, pSize, sizeOf, nestPos, day, tod, has, conditions, raining, relAngle, visibility, nearWater, inWater, sniff, attack, dodge, call, call2, knows } from './sim.js';
import * as V from './view.js';
import { render, stepBits, resize, reduced, lid } from './view.js';
import { initAudio, play, ambience, setMuted, audible } from './audio.js';
import { STAT, svgStat, svgCond } from './icons.js';
import { readPad, listPads } from './gamepad.js';

const { T, W, H, BIOME } = WORLD, M = .25;
const ROMAN = ['I', 'II', 'III', 'IV', 'V'];
const $ = id => document.getElementById(id), cv = $('cv');
const esc = s => String(s).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
const touch = matchMedia('(pointer: coarse)').matches;
let keys = {}, fps = 60, showNums = false, bigMap = false, soundOff = false, toasts = [], toastT = 0, pausedFrom = 'play';

/* =============== messages from the simulation =============== */
function toast(t) { if (toasts[toasts.length - 1] === t) return; toasts.push(t); if (toasts.length > 3) toasts.shift(); renderToasts(); }
function renderToasts() { $('toasts').innerHTML = toasts.map(t => `<div>${esc(t)}</div>`).join(''); clearTimeout(toastT); if (toasts.length) toastT = setTimeout(() => { toasts.shift(); renderToasts(); }, 5200); }
const fxEl = { jaws: 'jaws', claws: 'claws' };
function flashEl(el) { el.classList.remove('fx-on'); void el.offsetWidth; el.classList.add('fx-on'); }
Object.assign(ui, {
  toast, burst: V.burst, ripple: V.ripple, drop: V.dropView, built: V.buildPlaces, scent: V.showScent, reveal, cue,
  fx: k => { if (!reduced || k === 'jaws') flashEl($(fxEl[k])); },
  hitDir: e => { const el = $('hitdir'); el.style.transform = `translate(-50%,-50%) rotate(${relAngle(e)}rad)`; flashEl(el); },
  rumble: (a, b, ms) => rumble(a, b, ms),
  tell: e => { const el = $('tell'); el.style.transform = `translate(-50%,-50%) rotate(${relAngle(e)}rad)`; flashEl(el); rumble(.15, .35, 120); if (S.inFight() && !G.F.toldDodge) { G.F.toldDodge = 1; toast(`Move and press ${keyName('dodge')} to dodge a blow.`); } },
  vomit: () => { play('splash', 0, .5); G.roll = .12; V.burst(G.p.x + Math.cos(G.p.yaw) * 4, G.p.y + Math.sin(G.p.yaw) * 4, .1, { n: 14, color: '#8a8a3a', spread: .8, up: .5, size: .04 }); },
  end: endLife, keyName: a => keyName(a),
  newLife: () => { lastStage = -1; fightT = -9; lastConds = null; toasts = []; renderToasts(); initMap(); V.buildScene(); hideOverlays(); buildKeys(); }
});
function rumble(strong, weak, ms) { if (!pad.on || pad.idx == null) return; try { const g = navigator.getGamepads()[pad.idx]; g?.vibrationActuator?.playEffect?.('dual-rumble', { duration: ms, strongMagnitude: strong, weakMagnitude: weak })?.catch?.(() => {}); } catch (_) {} }

/* =============== map =============== */
let mapImg, mapCv, mapDirty = true, explored;
function initMap() { explored = new Uint8Array(W * H); mapCv = document.createElement('canvas'); mapCv.width = W; mapCv.height = H; mapImg = mapCv.getContext('2d').createImageData(W, H); }
function reveal(x, y, r) {
  const tx = Math.floor(x / T), ty = Math.floor(y / T), d = mapImg.data;
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) { if (dx * dx + dy * dy > r * r) continue; const X = tx + dx, Y = ty + dy; if (X < 0 || Y < 0 || X >= W || Y >= H) continue; const i = Y * W + X; if (explored[i]) continue; explored[i] = 1; const c = BIOME[G.w.t[i]].c; d.set([c[0], c[1], c[2], 255], i * 4); }
  mapDirty = true;
}
const mapView = { z: 3, c: null }, inkPath = {}, ink = k => inkPath[k] ||= new Path2D(STAT[k]);
function zoomMap(f) { mapView.z = clamp(mapView.z * f, 1, 8); }
function mapKeys(dt) { const z = (keys['='] || keys['+'] || keys.e ? 1 : 0) - (keys['-'] || keys['_'] || keys.q ? 1 : 0); if (z) zoomMap(Math.exp(z * 1.6 * dt)); panMap((keys.d || keys.arrowright ? 1 : 0) - (keys.a || keys.arrowleft ? 1 : 0), (keys.s || keys.arrowdown ? 1 : 0) - (keys.w || keys.arrowup ? 1 : 0), dt); }
function panMap(x, y, dt) { if (!x && !y) return; const span = W / mapView.z, c = mapView.c ||= { x: G.p.x / T, y: G.p.y / T }; c.x = clamp(c.x + x * span * .7 * dt, span / 2, W - span / 2); c.y = clamp(c.y + y * span * .7 * dt, span / 2, H - span / 2); }
const RGB = { food: '255,205,50', water: '80,160,255', mate: '255,130,190' };
function drawMap() {
  const m = $('mini'), big = bigMap; let size = innerWidth < 600 ? 104 : 150;
  if (big) { const top = $('mapTop').offsetHeight + 22, bot = $('mapBar').offsetHeight + 22, side = innerWidth > 900 ? $('mapSide').offsetWidth * 2 + 60 : 20; size = Math.max(160, Math.min(innerWidth - side, innerHeight - top - bot)); m.style.top = top + (innerHeight - top - bot) / 2 + 'px'; } else m.style.top = '';
  m.style.width = m.style.height = size + 'px'; const dpr = Math.min(2, devicePixelRatio || 1), s = Math.round(size * dpr); if (m.width !== s || m.height !== s) { m.width = s; m.height = s; }
  const g = m.getContext('2d'); if (mapDirty) { mapCv.getContext('2d').putImageData(mapImg, 0, 0); mapDirty = false; }
  g.fillStyle = '#0b1210'; g.fillRect(0, 0, s, s);
  const p = G.p, F = G.F, span = big ? W / mapView.z : 70, c = big && mapView.c || { x: p.x / T, y: p.y / T }, sx = clamp(c.x - span / 2, 0, W - span), sy = clamp(c.y - span / 2, 0, H - span), k = s / span, px = dpr * (big ? 1 : .75);
  g.imageSmoothingEnabled = true; g.drawImage(mapCv, sx, sy, span, span, 0, 0, s, s); const X = x => (x / T - sx) * k, Y = y => (y / T - sy) * k;
  const icon = (name, x, y, r, fill) => { g.save(); g.translate(x - r, y - r); g.scale(r / 12, r / 12); g.lineWidth = 3.2; g.lineJoin = 'round'; g.strokeStyle = 'rgba(8,10,8,.85)'; g.stroke(ink(name)); g.fillStyle = fill; g.fill(ink(name)); g.restore(); };
  const label = (t, x, y, col = '#f3ead2') => { g.font = `600 ${13 * dpr}px "Alegreya Sans", sans-serif`; g.textAlign = 'center'; g.lineWidth = 3 * dpr; g.strokeStyle = 'rgba(0,0,0,.7)'; g.strokeText(t, x, y); g.fillStyle = col; g.fillText(t, x, y); };
  G.scents = G.scents.filter(q => G.time - q.t < S.SCENT_LIFE);
  for (const q of G.scents) { const a = 1 - Math.max(0, (G.time - q.t) / S.SCENT_LIFE - .5) * 1.7, x = X(q.x), y = Y(q.y), r = q.r / T * k, rgb = RGB[q.kind], gr = g.createRadialGradient(x, y, 0, x, y, r);
    gr.addColorStop(0, `rgba(${rgb},${.5 * a})`); gr.addColorStop(.7, `rgba(${rgb},${.3 * a})`); gr.addColorStop(1, `rgba(${rgb},0)`); g.fillStyle = gr; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); g.setLineDash([5 * px, 5 * px]); g.lineWidth = 1.5 * px; g.strokeStyle = `rgba(${rgb},${.85 * a})`; g.beginPath(); g.arc(x, y, r * .85, 0, 7); g.stroke(); g.setLineDash([]);
    if (big || q.kind === 'mate') { g.globalAlpha = a; icon(q.kind === 'food' ? 'foot' : q.kind === 'mate' ? 'heart' : 'drop', x, y, 8 * px, `rgb(${rgb})`); g.globalAlpha = 1; } }
  for (const [key, L] of Object.entries(G.w.L)) if (G.seen[key]) { const x = X(L[0] * T + 8), y = Y(L[1] * T + 8); g.fillStyle = '#f3ead2'; g.beginPath(); g.arc(x, y, 3 * px, 0, 7); g.fill(); if (big) label(WORLD.NAMES[key], x, y - 7 * px); }
  // what your goals point at: things to find as a baby, ground to mark as an adult, your own nest
  if (stage() === 0) for (const q of G.spots) if (!q.done) { const x = X(q.x), y = Y(q.y), r = (big ? 10 : 7) * px; g.fillStyle = '#f6e7a8'; g.strokeStyle = 'rgba(8,10,8,.85)'; g.lineWidth = 2 * px; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); g.stroke(); g.fillStyle = '#20180a'; g.font = `700 ${r * 1.6}px "Alegreya Sans", sans-serif`; g.textAlign = 'center'; g.fillText('?', x, y + r * .55); }
  if (stage() === 3) for (const q of G.marks) { const x = X(q.x), y = Y(q.y), r = (big ? 9 : 6) * px; g.fillStyle = q.done ? '#9fc27a' : '#f6e7a8'; g.strokeStyle = 'rgba(8,10,8,.85)'; g.lineWidth = 2 * px; g.beginPath(); g.moveTo(x, y - r); g.lineTo(x + r, y); g.lineTo(x, y + r); g.lineTo(x - r, y); g.closePath(); g.fill(); g.stroke(); if (big) label(q.done ? 'Marked' : 'Mark here', x, y - r - 4 * px); }
  if (F.home) { icon('egg', X(F.home.x), Y(F.home.y), (big ? 11 : 9) * px, '#f3ead2'); if (big) label('Your nest', X(F.home.x), Y(F.home.y) - 14 * px); }
  for (const e of G.ents) if (e.sp === 'carcass' && e.known && !e.dead) icon('meat', X(e.x), Y(e.y), (big ? 11 : 9) * px, '#e8785a');
  for (const e of G.ents) if (!e.dead && (S.kin(e) && e.state !== 'leave')) { g.fillStyle = '#8ee08a'; g.strokeStyle = 'rgba(8,10,8,.8)'; g.lineWidth = 1.5 * px; g.beginPath(); g.arc(X(e.x), Y(e.y), (e.tag === 'mother' || e.tag === 'mate' ? 5 : 3.4) * px, 0, 7); g.fill(); g.stroke(); }
  if (G.raid && (G.time * 3 | 0) % 2) { const h = F.home || p; g.strokeStyle = '#ff7a5c'; g.lineWidth = 3 * px; g.beginPath(); g.arc(X(h.x), Y(h.y), 16 * px, 0, 7); g.stroke(); }
  g.save(); g.translate(X(p.x), Y(p.y)); g.rotate(p.yaw); g.scale(px * 1.3, px * 1.3); g.fillStyle = '#fff6e0'; g.strokeStyle = '#1a0f0a'; g.lineWidth = 1.4; g.beginPath(); g.moveTo(8, 0); g.lineTo(-5, 5); g.lineTo(-2.5, 0); g.lineTo(-5, -5); g.closePath(); g.stroke(); g.fill(); g.restore();
  if (!big && !raining()) { const c = s / 2, r = c - 9 * dpr, a = G.wind; g.save(); g.translate(c + Math.cos(a) * r, c + Math.sin(a) * r); g.rotate(a); g.fillStyle = '#dcecff'; g.strokeStyle = 'rgba(0,0,0,.6)'; g.lineWidth = 2 * dpr; g.beginPath(); g.moveTo(7 * dpr, 0); g.lineTo(-5 * dpr, 6 * dpr); g.lineTo(-2 * dpr, 0); g.lineTo(-5 * dpr, -6 * dpr); g.closePath(); g.stroke(); g.fill(); g.restore(); }   // the wind: a pale chevron on the rim, pointing where your scent drifts
}
// the top of the map: who you are now, what you want, and how far along you are. Beside it: your body.
function fillMap() {
  const st = stage(), p = G.p, goals = S.goalsNow();
  $('mapTop').innerHTML = `<div class="gh"><b>${STAGE[st].name}</b><span>${esc(STAGE[st].goal)}</span></div><div class="gl">${goals.map(g => `<div class="${g.done ? 'done' : ''}"><i>${g.done ? '✓' : ''}</i><span>${esc(g.label)}</span><em>${g.done ? 'Done' : g.need > 1 ? `${g.n} of ${g.need}` : ''}</em></div>`).join('')}</div><small>${goals.every(g => g.done) ? 'All done. You will grow up once you are safe.' : 'Every goal you finish makes you grow.'}</small>`;
  const list = conditions(), word = v => v > 70 ? 'good' : v > 35 ? 'fair' : v > 12 ? 'low' : 'very low', bar = (n, v, c) => `<div class="vb"><span>${n}</span><i><u style="width:${clamp(v, 0, 100)}%;background:${c}"></u></i><em>${word(v)}</em></div>`;
  $('mapSide').innerHTML = `<h3>Your body</h3>${bar('Health', p.hp, '#d0563e')}${bar('Food', p.food, '#c99a52')}${bar('Water', p.water, '#5aa3b0')}${bar('Breath', p.sta, '#b9c98a')}${list.length ? list.map(k => `<div class="mc">${svgCond(k)}<div><b>${COND[k].name}</b><span>${COND[k].tip}</span></div></div>`).join('') : '<p>No injuries or sickness.</p>'}${raining() ? '<p class="rn">It is raining. Nothing can smell you.</p>' : ''}`;
}
function toggleMap() { if (!G || G.mode !== 'play') return; bigMap = !bigMap; mapView.c = null; keys = {}; $('mini').classList.toggle('big', bigMap); for (const id of ['mapBar', 'mapTop', 'mapSide']) $(id).hidden = !bigMap; document.body.classList.toggle('mapOpen', bigMap); if (bigMap) { fillMap(); if (document.pointerLockElement) document.exitPointerLock(); } drawMap(); if (!bigMap) lockPointer(); }

/* =============== HUD =============== */
function buildHud() { $('mbMeat').innerHTML = `<path d="${STAT.meat}"/>`; $('sHp').innerHTML = svgStat('sHp', STAT.heart); $('sFood').innerHTML = svgStat('sFood', STAT.stomach); $('sWater').innerHTML = svgStat('sWater', STAT.drop); }
function setStat(id, v, low, name) { const r = $(id + 'R'); if (!r) return; const h = clamp(v, 0, 100) * .24; r.setAttribute('y', 24 - h); r.setAttribute('height', h); $(id).classList.toggle('low', v < low); $(id).dataset.name = name; }
let lastStage = -1, lastConds = null, lastTod = '', lastPrompt = '', condSeen = {}, prompts = [], lastNote = '', lastFoe = null;
function hud() {
  const p = G.p, st = stage(), F = G.F;
  setStat('sHp', p.hp, 30, 'Health'); setStat('sFood', p.food, 22, 'Food'); setStat('sWater', p.water, 22, 'Water');
  if (st !== lastStage) { lastStage = st; $('sAge').innerHTML = svgStat('sAge', st === 0 ? STAT.egg : STAT.foot); $('sAge').dataset.st = st; $('ageName').textContent = STAGE[st].name; $('tCall').textContent = st < 2 ? 'Help' : 'Threat'; $('tFood').textContent = st === 0 ? 'Food' : 'Mate'; $('tFood').hidden = st === 1; $('tClaw').hidden = st < 1; $('tTail').hidden = st < 2; buildKeys(); }
  setStat('sAge', (p.growth - STAGE[st].from) / (STAGE[st].to - STAGE[st].from) * 100, -1, 'Growth');
  $('staRing').style.strokeDashoffset = String(88 * (1 - p.sta / 100)); $('sta').classList.toggle('show', p.sta < 99); $('sta').classList.toggle('low', p.winded || p.sta < 20);
  // the seven conditions. Each shows its name when it starts, when you point at it, and on the map
  const list = conditions(), now = performance.now(); for (const k of Object.keys(condSeen)) if (!list.includes(k)) delete condSeen[k]; for (const k of list) condSeen[k] ||= now;
  const key = list.map(k => k + (now - condSeen[k] < 6000 ? '+' : '')).join(); if (key !== lastConds) { lastConds = key; $('conds').innerHTML = list.map(k => `<div class="cd bad${now - condSeen[k] < 6000 ? ' fresh' : ''}" tabindex="-1" aria-label="${COND[k].name}">${svgCond(k)}<span>${COND[k].name}</span></div>`).join(''); }
  // plain words for where you stand
  const calm = p.hidden && !G.ents.some(e => !e.dead && e.target === 'player' && e.state === 'fight' && dist(e, p) < 60), note = [raining() ? 'Raining: nothing can smell you' : '', G.carry ? 'In your mother\'s jaws' : p.asleep ? 'Asleep' : calm ? (p.resting ? 'Hidden, resting' : 'Hidden') : p.resting ? 'Crouching in the open' : p.crouch ? 'Crouching' : '', p.meat ? 'Carrying meat' : '', F.herdT > G.time ? 'The herd is watching over you' : ''].filter(Boolean).join('|');
  if (note !== lastNote) { lastNote = note; $('notes').innerHTML = note.split('|').filter(Boolean).map(t => `<span>${t}</span>`).join(''); }
  const td = tod(); if (td + day() !== lastTod) { lastTod = td + day(); $('dayTxt').textContent = 'Day ' + day(); $('todTxt').textContent = td[0].toUpperCase() + td.slice(1); $('clock').classList.toggle('night', !!G.night); }
  const f = G.foe && !G.foe.dead && !S.swims?.(G.foe) ? G.foe : null; $('foe').hidden = !f || bigMap; if (f) { if (f !== lastFoe) { lastFoe = f; $('foeName').textContent = f.tag === 'male' ? 'Male Tyrannosaurus' : SPECIES[f.sp].name; } $('foeBar').style.transform = `scaleX(${clamp(f.hp / f.maxHp, 0, 1)})`; }
  // the buttons you can press right now
  prompts = G.hatch ? [{ k: 'interact', label: ['Push', 'Push', 'Push harder', 'Push harder', 'Break out'][G.hatch.n] || 'Push', act: hatchPush }] : S.verbs(); const tr = !prompts.length && S.trackAt(), html = prompts.map(v => `<div>${kbd(v.k)}${esc(v.label)}</div>`).join('') + (tr ? `<div class="tr">${esc(tr)}</div>` : ''), show = html && (G.mode === 'play' || G.hatch && G.mode === 'hatch') && !bigMap;
  if (html !== lastPrompt) { lastPrompt = html; $('prompt').innerHTML = html; } $('prompt').hidden = !show;
  $('lookHint').hidden = touch || pad.on || G.mode !== 'play' || bigMap || !!document.pointerLockElement; if (bigMap) fillMap();
  if (showNums) $('nums').textContent = `seed ${G.seed}  fps ${fps}  animals ${G.ents.filter(e => !e.dead && e.sp !== 'carcass').length}  growth ${p.growth.toFixed(1)}  hp ${p.hp.toFixed(0)}  vis ${visibility().toFixed(2)}  nest ${Math.round(dist(p, nestPos()) * M)} m  quiet ${G.quiet | 0}/${G.calmFor | 0}  heat ${G.heat.toFixed(1)}\n${JSON.stringify(F)}`;
  ambience(G.night, raining(), nearWater(p.x, p.y, 3), .5 + Math.sin(G.wind * 3) * .5);
}
function cue(e, vol) { // with sound off, footsteps of things hunting you show as soft marks at the edge of the view
  if (audible() || G.time < (e.cueT || 0)) return; e.cueT = G.time + .8; const ra = relAngle(e), el = document.createElement('i'); el.style.left = (50 + Math.sin(ra) * 42) + '%'; el.style.top = (50 - Math.cos(ra) * 40) + '%'; el.style.opacity = String(clamp(vol * 2, .25, 1)); $('cues').appendChild(el); setTimeout(() => el.remove(), 1200);
}
function hatchPush() { if (!G.hatch) return; G.hatch.n++; G.shake = .12; G.punch = .3; rumble(.3, .5, 110); if (V.pushEgg()) { G.hatch = null; G.mode = 'play'; play('chirp', 0, 1); const m = S.findTag('mother'); if (m) G.later.push([1, () => play('mother', S.panFor(m)[0], .9)]); G.later.push([3, () => toast(`Your goals are on the map. Press ${keyName('map')}.`)]); G.later.push([11, () => toast(`Walk up to something and its buttons appear.`)]); } }

/* =============== chapters and endings =============== */
function showChapter(n) {
  const st = stage(); G.mode = 'chapter'; G.chapEnd = performance.now() + (reduced ? 2600 : 4200); keys = {}; $('chapNum').textContent = ROMAN[n - 1] || n; $('chapName').textContent = STAGE[st].name; $('chapGoal').textContent = STAGE[st].goal;
  const el = $('chap'); el.hidden = false; el.classList.remove('show'); void el.offsetWidth; el.classList.add('show'); if (n === 1) V.startHatch();
}
function endLife(kind) { if (kind === 'full') return showEnd(kind); G.mode = 'dying'; G.dieAt = performance.now() + 2100; if (bigMap) hideOverlays(); $('prompt').hidden = true; play('crunch', 0, 1); rumble(1, 1, 500); }
function showEnd(kind) {
  G.mode = 'end'; if (bigMap) { bigMap = false; hideOverlays(); } if (document.pointerLockElement) document.exitPointerLock(); const p = G.p, full = kind === 'full', st = stage();
  $('endTitle').textContent = full ? 'The land is yours' : 'Your life ended';
  $('endCause').textContent = full ? 'You fed your young, marked your ground and drove off everything that came for them. One day they will walk away from you, too.' : `On day ${day()}, as ${['a baby', 'a juvenile', 'a subadult', 'an adult'][st]}, you ${/^(starved|died|bled)/.test(p.cause || '') ? '' : 'were '}${p.cause || 'lost'}.`;
  const done = Object.values(S.goalsNow()).filter(g => g.done).length; $('endStats').innerHTML = [['Days lived', day()], ['Reached', STAGE[st].name], ['Goals done', `${done} of ${S.goalsNow().length}`], ['Rivals beaten', G.F.malesBeaten || 0]].map(([k, v]) => `<div><small>${k}</small><b>${esc(v)}</b></div>`).join('');
  $('endLog').innerHTML = G.chron.map(c => c.ch ? `<li class="ch">Chapter ${ROMAN[c.ch - 1] || c.ch}: ${STAGE[Math.min(3, c.ch - 1)].name}</li>` : `<li><span>Day ${c.day}</span>${esc(c.t)}</li>`).join('');
  $('endSeed').textContent = G.seed; $('keep').hidden = !full; $('end').hidden = false; $('hud').hidden = true; $('again').focus({ preventScroll: true });
}

/* =============== pause and loop =============== */
function pause() { if (!G || !['play', 'hatch'].includes(G.mode)) return; if (bigMap) toggleMap(); pausedFrom = G.mode; G.mode = 'pause'; buildKeys(); keys = {}; document.body.classList.add('paused'); $('pause').hidden = false; $('resume').focus({ preventScroll: true }); if (document.pointerLockElement) document.exitPointerLock(); }
function resume() { if (!G || G.mode !== 'pause') return; G.mode = pausedFrom; document.body.classList.remove('paused'); $('pause').hidden = true; lockPointer(); }
let last = 0, stop = 0, hitSeen = 0, flashSeen = 0;
function frame(now) {
  const real = (now - last) / 1000 || 0, dt = Math.min(.05, real); last = now; pollPad(Math.min(.12, real), now); // the camera keeps its turn speed even when frames are slow
  fps = Math.round(fps * .9 + (1 / Math.max(dt, .001)) * .1); if (!G) return;
  if (G.mode === 'play' && G.chapQ.length) showChapter(G.chapQ.shift());
  if (G.mode === 'chapter' && now >= G.chapEnd) { $('chap').hidden = true; G.mode = G.hatch ? 'hatch' : 'play'; if (G.hatch) lid.k = .98; }
  if (G.mode === 'play' && !bigMap) {
    input.f = clamp((keys.w || keys.arrowup ? 1 : 0) - (keys.s || keys.arrowdown ? 1 : 0) - pad.my - joy.y, -1, 1); input.s = clamp((keys.d || keys.arrowright ? 1 : 0) - (keys.a || keys.arrowleft ? 1 : 0) + pad.mx + joy.x, -1, 1); input.run = !!(keys.shift || pad.run || runLock);
    if (S.inFight()) fightT = G.time; if (G.p.crouch && input.run && input.f > .5 && G.p.sta > 10) { G.p.crouch = false; $('tHide').classList.remove('on'); } // running stands you up
    stop -= real; if (stop <= 0) for (let i = 0, n = G.timeScale || 1; i < n && G.mode === 'play'; i++) S.tick(dt);
    if (G.lastHit && G.lastHit !== hitSeen) { hitSeen = G.lastHit; if (!reduced) stop = .045; rumble(.25, .6, 90); } if (G.flash > flashSeen + .01) rumble(clamp(G.flash, .4, 1), .5, 160 + G.flash * 160); flashSeen = G.flash;
  }
  if (G.mode === 'dying' && now > G.dieAt) showEnd(null);
  if (G.mode === 'title') G.p.yaw += dt * .05;
  if (G.mode !== 'pause' && G.mode !== 'chapter') V.stepHatch(dt);
  stepBits(G.mode === 'pause' || bigMap ? 0 : dt); if (bigMap) mapKeys(dt);
  $('lidT').style.transform = `translateY(${(lid.k - 1) * 101}%)`; $('lidB').style.transform = `translateY(${(1 - lid.k) * 101}%)`;
  render(now / 1000, dt);
  G.shake = Math.max(0, G.shake - dt * 2); G.roll *= Math.max(0, 1 - dt * 8); G.punch = Math.max(0, G.punch - dt * 5); if (G.flash > 0) { G.flash = Math.max(0, G.flash - dt * 1.5); $('flash').style.opacity = reduced ? 0 : G.flash; }
  G.hudT = (G.hudT || 0) - dt; if (G.hudT <= 0) { G.hudT = .1; hud(); drawMap(); } else if (bigMap) drawMap();
}

/* =============== controls =============== */
// PlayStation names. Every action also has a key, and prompts follow whichever was used last.
const KEY = {
  interact: ['E', '✕', 'cross'], crouch: ['C', '○', 'circle'], dodge: ['Space', '○', 'circle'], sniff: ['Q', '□', 'square'], call: ['V', '△', 'triangle'], food: ['B', 'D-pad ↓'], carry: ['X', 'D-pad →'],
  bite: ['Click', 'R2'], claw: ['Right-click', 'R1'], tail: ['R', 'L1'], map: ['M', 'Touchpad'], run: ['Shift', 'L2']
};
const keyName = a => (KEY[a] || [a, a])[pad.on ? 1 : 0], kbd = a => `<kbd class="${pad.on && KEY[a][2] || ''}">${touch && !pad.on ? { interact: 'Act', bite: 'Bite', carry: 'Act' }[a] || a : keyName(a)}</kbd>`;
const doVerb = k => { const v = prompts.find(q => q.k === k); if (v) { v.act(); G.hudT = 0; } return !!v; };
const playing = () => G && G.mode === 'play' && !bigMap;
function interact() { if (G && G.mode === 'hatch') return hatchPush(); if (playing()) { prompts = S.verbs(); doVerb('interact'); } }
function carry() { if (playing()) { prompts = S.verbs(); doVerb('carry'); } }
function toggleCrouch() { if (playing() && !G.carry) { G.p.crouch = !G.p.crouch; $('tHide').classList.toggle('on', G.p.crouch); } }
// ○ crouches. In a fight it dodges instead; hold it to crouch
var circleT = 0, fightT = -9;
function circle() { if (!playing()) return; if (G.p.crouch ? S.inFight() : S.inFight() || G.time < fightT + 2.5) { G.p.crouch = false; dodge(); circleT = performance.now(); } else toggleCrouch(); }
const PRESS = { cross: interact, circle, square: () => sniff(), triangle: () => call(), r2: () => attack('bite'), r1: () => attack('claw'), l1: () => attack('tail'), down: () => call2(), right: carry, up: toggleMap, touchpad: toggleMap, create: toggleMap };

// the list of controls, in words that fit the stage you are in. On the title it covers the whole life.
function buildKeys() {
  const title = !G || G.mode === 'title', st = title ? -1 : stage(), k = (a, b) => `<kbd class="${b && KEY[a][2] || ''}">${KEY[a][b ? 1 : 0]}</kbd>`;
  const rows = b => [
    [b ? '<kbd>Sticks</kbd>' : '<kbd>WASD</kbd>', b ? 'Left stick walks, right stick looks' : 'Walk. Move the mouse to look'],
    [k('run', b), b ? 'Hold to run (or click the left stick)' : 'Run'],
    [k('interact', b), 'Do what the prompt says: eat, drink, play, sleep, stare something down'],
    [k('bite', b), 'Bite'],
    title ? [`${k('claw', b)} ${k('tail', b)}`, 'Claw (learned as a juvenile), tail swipe (subadult)'] : st >= 1 && [k('claw', b), G.F.claw ? 'Claw' : 'Claw (you have not learned it yet)'],
    !title && st >= 2 && [k('tail', b), 'Tail swipe, hits what is behind you'],
    b ? [k('crouch', b), 'Crouch to hide, keep still to heal. In a fight: dodge (hold it to crouch)'] : [`${k('crouch', b)} ${k('dodge', b)}`, 'Crouch to hide, keep still to heal. Space dodges'],
    [k('sniff', b), st >= 2 ? 'Sniff: pink is a female, yellow food, blue water, red hunts you' : 'Sniff: yellow is food, blue water, red hunts you. Footprints show too'],
    title ? [k('call', b), 'Call for help when you are young. Threaten when you are grown'] : [k('call', b), st === 0 ? 'Call for help' : st === 1 ? 'Call for help. Only a sibling nearby can come' : 'Threaten'],
    title ? [k('food', b), 'Call others to food as a baby. Call for a mate when you are grown'] : st === 0 ? [k('food', b), 'Call your family to food'] : st >= 2 && [k('food', b), 'Attract a mate'],
    !title && st === 3 && [k('carry', b), 'Pick up meat for your young'],
    [k('map', b), `Map, goals and health${b ? '. <kbd>Options</kbd> pauses' : '. <kbd>P</kbd> pauses'}`]
  ].filter(Boolean).map(([a, t]) => `<span>${a}</span><span>${t}</span>`).join('');
  for (const el of document.querySelectorAll('.padkeys')) el.innerHTML = rows(1); for (const el of document.querySelectorAll('.kbkeys')) el.innerHTML = rows(0);
}
const LOOK = [['Slow', 1.5], ['Normal', 2.4], ['Fast', 3.4], ['Very fast', 4.6]]; // turn rate in radians a second at full stick
const pad = { on: false, seen: false, mx: 0, my: 0, run: false, runTog: false, down: {}, idx: null, sel: null, menu: null, guard: 0, navT: 0, nav: '' }, opts = { speed: 1, invert: false };
try { const o = JSON.parse(localStorage.getItem('yt-pad') || '{}'); if (LOOK[o.speed]) opts.speed = o.speed; opts.invert = !!o.invert; } catch (_) {}
function showOpts() { $('lookSpd').textContent = 'Look speed: ' + LOOK[opts.speed][0].toLowerCase(); $('lookInv').textContent = 'Invert look: ' + (opts.invert ? 'on' : 'off'); }
function saveOpts() { showOpts(); try { localStorage.setItem('yt-pad', JSON.stringify(opts)); } catch (_) {} }
function setPad(on) { if (pad.on === on) return; pad.on = on; document.body.classList.toggle('pad', on); pad.menu = null; if (G) G.hudT = 0; if (!on) { pad.mx = pad.my = 0; pad.run = pad.runTog = false; selectBtn(null); } }
function selectBtn(b) { if (pad.sel && pad.sel !== b) pad.sel.classList.remove('sel'); pad.sel = b; if (b) { b.classList.add('sel'); b.focus({ preventScroll: true }); b.scrollIntoView({ block: 'nearest' }); } }
const openMenu = () => ['pause', 'end', 'title'].map($).find(el => !el.hidden) || null, menuBtns = menu => [...menu.querySelectorAll('button:not([disabled])')].filter(b => b.offsetWidth > 0);
// move to the nearest button in that direction, wrapping round when there is none
function moveSel(btns, dir) {
  const i = btns.indexOf(pad.sel); if (i < 0) return selectBtn(btns[0]);
  const mid = b => { const r = b.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; }, [x, y] = mid(pad.sel), v = dir === 'up' || dir === 'down', sg = dir === 'down' || dir === 'right' ? 1 : -1;
  let best = null, bd = 1e9; for (const b of btns) { if (b === pad.sel) continue; const [X, Y] = mid(b), along = (v ? Y - y : X - x) * sg, off = Math.abs(v ? X - x : Y - y); if (along < 8 || !v && off > 30) continue; const d = along + off * .6; if (d < bd) { bd = d; best = b; } }
  selectBtn(best || btns[(i + sg + btns.length) % btns.length]);
}
function padMenu(menu, st, hit, dt, now) {
  const btns = menuBtns(menu); if (!btns.length) return; if (pad.menu !== menu.id) { pad.menu = menu.id; pad.guard = now + (menu.id === 'end' ? 900 : 200); selectBtn(null); } // a button mashed in a fight must not choose for you
  if (!btns.includes(pad.sel)) selectBtn(btns.find(b => b.classList.contains('go')) || btns[0]);
  const d = st.down, lx = st.left.x, ly = st.left.y, dir = d.down || ly > .5 ? 'down' : d.up || ly < -.5 ? 'up' : d.right || lx > .6 ? 'right' : d.left || lx < -.6 ? 'left' : '';
  if (dir !== pad.nav || dir && now > pad.navT) { pad.navT = now + (dir !== pad.nav ? 380 : 170); pad.nav = dir; if (dir) moveSel(btns, dir); }
  const c = menu.querySelector('.card'); if (c && st.right.y) c.scrollTop += st.right.y * 900 * dt; if (now < pad.guard) return;
  if (hit('cross')) { const b = pad.sel; b.click(); if (['begin', 'again', 'same'].includes(b.id)) soundHint(); } else if (hit('circle') && menu.id === 'pause') resume();
}
// browsers only let sound start after a click or key press, and a controller button does not count
function soundHint() { setTimeout(() => { if (pad.on && !soundOff && !audible()) toast('To turn the sound on, press any key on the keyboard once.'); }, 7000); }
for (const ev of ['pointerdown', 'keydown']) addEventListener(ev, () => { if (G && G.mode !== 'title' && !soundOff && !audible()) initAudio(); });
function padLook(st, dt) { if (!st.right.x && !st.right.y) return; const p = G.p, rate = LOOK[opts.speed][1]; p.yaw += st.right.x * rate * dt; p.pitch = clamp(p.pitch - st.right.y * rate * .65 * dt * (opts.invert ? -1 : 1), -1.1, 1.1); }
function pollPad(dt, now) {
  pad.mx = pad.my = 0; pad.run = false; const { blocked, pads } = listPads();
  if (G && G.mode === 'title') $('padMsg').textContent = blocked ? 'This page is not allowed to see controllers, so keyboard and mouse only here.' : pad.seen ? 'Controller connected.' : 'PS5 controller: connect it by Bluetooth or USB, then press any button on it.';
  if (pad.idx != null && !pads.some(g => g.index === pad.idx)) { pad.idx = null; pad.down = {}; pad.seen = false; if (pad.on) { setPad(false); pause(); } } // unplugged, asleep or out of battery
  for (const g of pads) if (g.index !== pad.idx && (pad.idx == null || Object.values(readPad(g).down).some(Boolean))) { pad.idx = g.index; pad.down = {}; pad.seen = true; } // the pad that was touched last is the one in use
  const gp = pads.find(g => g.index === pad.idx); if (!gp || !G || document.hidden) return; const was = pad.down, st = readPad(gp, was); pad.down = st.down; const hit = n => st.down[n] && !was[n];
  if (Object.keys(st.down).some(hit) || Math.hypot(st.left.x, st.left.y) > .3 || Math.hypot(st.right.x, st.right.y) > .3) setPad(true); if (!pad.on) return;
  if (hit('options')) { if (G.mode === 'pause') return resume(); if (G.mode === 'play' || G.mode === 'hatch') return pause(); }
  const menu = openMenu(); if (menu) return padMenu(menu, st, hit, dt, now); if (pad.sel) selectBtn(null); pad.menu = null;
  if (G.mode === 'hatch') { padLook(st, dt); if (hit('cross') || hit('r2')) hatchPush(); return; } if (G.mode !== 'play') return;
  if (bigMap) {
    if (['circle', 'up', 'touchpad', 'create'].some(hit)) return toggleMap(); const z = (st.down.r2 || st.down.r1 ? 1 : 0) - (st.down.l2 || st.down.l1 ? 1 : 0); if (z) zoomMap(Math.exp(z * 1.6 * dt)); if (hit('r3') || hit('cross')) mapView.c = null;
    return panMap(clamp(st.left.x + st.right.x, -1, 1), clamp(st.left.y + st.right.y, -1, 1), dt);
  }
  pad.mx = st.left.x; pad.my = st.left.y; input.f = -pad.my; input.s = pad.mx; padLook(st, dt); if (hit('l3')) pad.runTog = !pad.runTog; if (!pad.mx && !pad.my) pad.runTog = false; pad.run = !!st.down.l2 || pad.runTog;
  if (circleT && st.down.circle && now - circleT > 420) { circleT = 0; G.p.crouch = true; } if (!st.down.circle) circleT = 0;
  for (const n in PRESS) if (hit(n)) { PRESS[n](); if (G.mode !== 'play') break; }
}
let runLock = false, drag = null; const joy = { active: false, x: 0, y: 0, id: null, ox: 0, oy: 0 };
addEventListener('keydown', e => {
  setPad(false); const k = e.key.toLowerCase(); if (e.metaKey || e.ctrlKey || e.altKey || e.target.tagName === 'INPUT' || !G) return;
  if (k === 'escape' || k === 'p') { if (G.mode === 'pause') { e.preventDefault(); return resume(); } if (bigMap) { e.preventDefault(); return toggleMap(); } if (G.mode === 'play' || G.mode === 'hatch') { e.preventDefault(); return pause(); } }
  if (G.mode === 'hatch') { if ((k === 'e' || k === ' ') && !e.repeat) { e.preventDefault(); hatchPush(); } return; } if (G.mode !== 'play') return;
  keys[k] = true; if (k.startsWith('arrow') || k === ' ') e.preventDefault(); if (e.repeat) return;
  if (bigMap) { if (k === 'm') toggleMap(); if (k === 'c') mapView.c = null; return; }
  const on = { e: interact, x: carry, ' ': dodge, c: toggleCrouch, f: () => attack('bite'), g: () => attack('claw'), r: () => attack('tail'), q: sniff, v: call, b: call2, m: toggleMap, n: () => { showNums = !showNums; $('nums').hidden = !showNums; } }[k]; if (on) on();
});
addEventListener('keyup', e => { keys[e.key.toLowerCase()] = false; });
addEventListener('blur', () => { keys = {}; pause(); });
document.addEventListener('pointerlockchange', () => { if (!document.pointerLockElement && G && (G.mode === 'play' || G.mode === 'hatch') && !bigMap && !pad.on) pause(); });
// looking: pointer lock on desktop, or drag when lock is refused; touch: left half moves, right half looks
const look = (dx, dy) => { if (!G || !['play', 'hatch'].includes(G.mode) || bigMap) return; G.p.yaw += dx * .0025; G.p.pitch = clamp(G.p.pitch - dy * .0025, -1.1, 1.1); };
function lockPointer() { if (touch || pad.on || !G || !['play', 'hatch', 'chapter'].includes(G.mode)) return; try { cv.requestPointerLock?.()?.catch?.(() => {}); } catch (_) {} }
cv.addEventListener('click', () => { if (!document.pointerLockElement && !bigMap) lockPointer(); }); cv.addEventListener('contextmenu', e => e.preventDefault());
addEventListener('mousemove', e => { if (document.pointerLockElement === cv) look(e.movementX, e.movementY); else if (drag && drag.mouse) { look(e.clientX - drag.x, e.clientY - drag.y); drag.x = e.clientX; drag.y = e.clientY; } });
cv.addEventListener('mousedown', e => { if (document.pointerLockElement === cv) { if (G.mode === 'hatch') return hatchPush(); if (e.button === 0) attack('bite'); if (e.button === 2) attack('claw'); return; } drag = { mouse: 1, x: e.clientX, y: e.clientY }; });
addEventListener('mouseup', () => { drag = null; }); addEventListener('mousedown', () => setPad(false), true);
cv.addEventListener('touchstart', e => { for (const t of e.changedTouches) { if (t.clientX < innerWidth / 2 && joy.id == null) Object.assign(joy, { active: true, id: t.identifier, ox: t.clientX, oy: t.clientY, x: 0, y: 0 }); else drag = { id: t.identifier, x: t.clientX, y: t.clientY }; } e.preventDefault(); }, { passive: false });
cv.addEventListener('touchmove', e => { for (const t of e.changedTouches) { if (t.identifier === joy.id) { joy.x = clamp((t.clientX - joy.ox) / 50, -1, 1); joy.y = clamp((t.clientY - joy.oy) / 50, -1, 1); } else if (drag && t.identifier === drag.id) { look((t.clientX - drag.x) * 1.6, (t.clientY - drag.y) * 1.6); drag.x = t.clientX; drag.y = t.clientY; } } e.preventDefault(); }, { passive: false });
cv.addEventListener('touchend', e => { for (const t of e.changedTouches) { if (t.identifier === joy.id) Object.assign(joy, { active: false, id: null, x: 0, y: 0 }); else drag = null; } });
const setSound = off => { soundOff = off; setMuted(off); for (const b of document.querySelectorAll('.sndBtn')) b.textContent = off ? 'Sound: off' : 'Sound: on'; };
function hideOverlays() { for (const id of ['title', 'end', 'pause', 'chap', 'mapBar', 'mapTop', 'mapSide']) $(id).hidden = true; $('hud').hidden = false; bigMap = false; $('mini').classList.remove('big'); document.body.classList.remove('mapOpen', 'paused'); }
const begin = seed => { initAudio(); setMuted(soundOff); S.newLife(seed); lockPointer(); }, any = () => Math.floor(Math.random() * 1e9);
const hashStr = s => { let h = 2166136261; for (const ch of s) h = Math.imul(h ^ ch.charCodeAt(0), 16777619); return h >>> 0; };
document.addEventListener('click', ev => {
  const b = ev.target.closest('button'); if (!b) return;
  const on = {
    zIn: () => zoomMap(1.6), zOut: () => zoomMap(1 / 1.6), zX: toggleMap, begin: () => { const v = $('seedIn').value.trim(); begin(v ? (/^\d+$/.test(v) ? +v : hashStr(v)) : G.seed); }, again: () => begin(any()), same: () => begin(G.seed), resume,
    keep: () => { $('end').hidden = true; $('hud').hidden = false; G.mode = 'play'; lockPointer(); }, restart: () => { if (confirmRestart(b)) begin(any()); }, lookSpd: () => { opts.speed = (opts.speed + 1) % LOOK.length; saveOpts(); }, lookInv: () => { opts.invert = !opts.invert; saveOpts(); },
    pauseBtn: () => G && G.mode === 'pause' ? resume() : pause(), tInteract: interact, tBite: () => attack('bite'), tClaw: () => attack('claw'), tTail: () => attack('tail'), tSniff: sniff, tCall: call, tFood: call2, tHide: toggleCrouch, tDodge: dodge, tRun: () => { runLock = !runLock; b.classList.toggle('on', runLock); }, tMap: toggleMap
  }[b.id]; if (on) return on(); if (b.classList.contains('sndBtn')) { initAudio(); setSound(!soundOff); }
});
function confirmRestart(b) { if (b.dataset.sure) return true; b.dataset.sure = 1; b.textContent = 'Press again to give up this life'; setTimeout(() => { delete b.dataset.sure; b.textContent = 'Start a new life'; }, 3000); return false; }
// the map: wheel or buttons zoom, dragging moves it, a click on the small one opens it
let mapDrag = null; const mini = $('mini');
mini.addEventListener('pointerdown', e => { mapDrag = { x: e.clientX, y: e.clientY, far: 0 }; if (bigMap) mini.setPointerCapture(e.pointerId); });
mini.addEventListener('pointermove', e => { if (!mapDrag || !bigMap) return; const dx = e.clientX - mapDrag.x, dy = e.clientY - mapDrag.y; mapDrag.x = e.clientX; mapDrag.y = e.clientY; mapDrag.far += Math.hypot(dx, dy); const k = 1 / mini.clientWidth / .7; panMap(-dx * k, -dy * k, 1); });
mini.addEventListener('click', () => { if (!mapDrag || mapDrag.far < 6) toggleMap(); mapDrag = null; });
addEventListener('wheel', e => { if (bigMap) { e.preventDefault(); zoomMap(Math.exp(-e.deltaY * .0025)); } }, { passive: false });
addEventListener('resize', resize); resize(); buildHud(); showOpts();
window.__yt = { get G() { return G; }, get fps() { return fps; }, get prompts() { return prompts; }, get bigMap() { return bigMap; }, S, V, pad, keys, hud, drawMap }; // debug hook for play-testing

const hot = window.claude?.hot;
hot?.snapshot?.(() => G && ['play', 'pause'].includes(G.mode) ? { seed: G.seed, time: G.time, p: { ...G.p, eating: null, busy: null, push: null }, F: G.F, chron: G.chron, seen: G.seen, spots: G.spots, marks: G.marks } : {});
const start = d => {
  $('loading').hidden = true;
  if (d && d.seed != null && d.p) { S.newLife(d.seed); Object.assign(G, { time: d.time, F: d.F, chron: d.chron, seen: d.seen, spots: d.spots || [], marks: d.marks || [], lastDay: Math.floor(d.time / S.DAY) + 1, chapQ: [] }); Object.assign(G.p, d.p); for (const e of G.ents) V.dropView(e); G.ents = []; S.populate(); V.buildPlaces(); reveal(G.p.x, G.p.y, 8); }
  else { S.newLife(any()); G.mode = 'title'; G.chron = []; G.chapQ = []; toasts = []; renderToasts(); $('title').hidden = false; $('hud').hidden = true; $('seedIn').placeholder = 'This world: ' + G.seed; buildKeys(); }
  V.renderer.setAnimationLoop(frame);
};
hot?.ready ? hot.ready(start) : start(hot?.data ?? {});
