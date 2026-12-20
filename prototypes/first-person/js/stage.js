// The stage: runs one event as a live, in-engine animation. Animals, props and the player's body are moved
// by short scripts (generators) while the player keeps control of the camera. No cutscene camera, no text.
// A script yields seconds to wait. Game units on the ground (x, y), metres for heights.
import * as THREE from 'three';
import { REST, reachPose, buildShell, buildProp } from './models.js';

export const ease = {
  io: k => k < .5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2,
  out: k => 1 - Math.pow(1 - k, 3), in: k => k * k, lin: k => k
};
const angTo = (a, b) => Math.atan2(b.y - a.y, b.x - a.x);
const wrap = a => Math.atan2(Math.sin(a), Math.cos(a));
const gap = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

export class Stage {
  constructor(X, e) {
    this.X = X; this.e = e; this.me = X.G.p; this.M = X.M;
    this.tw = []; this.runs = []; this.acts = new Set(); this.extras = []; this.props = [];
    this.cam = { dip: 0, dy: 0, dx: 0, dz: 0, roll: 0, pitch: 0 };
    this.attach = null; this.log = []; this.hurtN = 0; this.hurtFrom = null; this.struck = false; this.toasts = []; this.held = [];
    this.hud = null; this.fast = false; this.busy = false; this.yaw0 = e ? angTo(this.me, e) : this.me.yaw; this.speed = 0; this.ended = false;
  }
  /* ---- time ---- */
  play(gen, done) { this.runs = this.runs.filter(r => !r.main); this.runs.push({ gen, wait: 0, main: true, done }); this.busy = true; }
  par(gen) { this.runs.push({ gen, wait: 0 }); }
  update(dt) {
    for (const t of [...this.tw]) { t.t += dt; t.fn(t.ease(Math.min(1, t.t / t.dur)), dt); if (t.t >= t.dur) { this.tw.splice(this.tw.indexOf(t), 1); t.end && t.end(); } }
    for (const r of [...this.runs]) {
      r.wait -= dt; let n = 0;
      while (r.wait <= 0 && n++ < 50) {
        let s; try { s = r.gen.next(); } catch (err) { console.error('stage', err); s = { done: true }; }
        if (s.done) { const i = this.runs.indexOf(r); if (i >= 0) this.runs.splice(i, 1); if (r.main) { this.busy = false; r.done && r.done(); } break; }
        r.wait += s.value || 0;
      }
    }
  }
  // jump to the end of whatever is playing: same steps, no waiting, no sound
  skip() { this.fast = true; for (let i = 0; i < 1200 && this.busy; i++) this.update(.1); for (let i = 0; i < 30 && this.tw.length; i++) this.update(.2); this.fast = false; }
  tween(dur, fn, e = ease.io, end) { if (dur <= 0) { fn(1, 0); end && end(); return 0; } const t = { t: 0, dur, fn, ease: e, end }; this.tw.push(t); return dur; }
  to(o, props, dur = .4, e = ease.io) {
    for (const t of this.tw) if (t.obj === o) for (const k in props) delete t.props[k];
    const p = { ...props }, from = {}; for (const k in p) from[k] = o[k] || 0;
    this.tween(dur, k => { for (const q in p) o[q] = from[q] + (p[q] - from[q]) * k; }, e); const t = this.tw[this.tw.length - 1]; if (dur > 0) { t.obj = o; t.props = p; } return dur;
  }
  /* ---- what the choice did to the world ---- */
  did(k) { return this.log.find(l => l.k === k) || null; }
  get killed() { const l = this.did('kill'); return l && l.args[0]; }
  /* ---- actors ---- */
  take(e) { if (!e) return null; if (!e.puppet) { e.puppet = { speed: 0, h: 0 }; e.pose = { ...REST }; } this.acts.add(e); return e; }
  extra(sp, x, y, o = {}) { const e = this.X.makeEnt(sp, x, y, o); this.extras.push(e); return this.take(e); }
  prop(kind, x, y, h = 0, rot = 0, sc = 1) { const m = buildProp(kind); m.position.set(x * this.M, this.X.heightAt(x, y) + h, y * this.M); m.rotation.y = rot; m.scale.setScalar(sc); this.X.add(m); this.props.push(m); return m; }
  unprop(m) { this.X.drop(m); this.props = this.props.filter(p => p !== m); }
  snout(e) { return this.off(this.me, e, this.size(e) * .1 + 1.5); }   // where her nose stops: just in front of you, not around you
  size(e) { if (e.of) return this.X.SP[e.of.sp].sz * e.of.scale; return this.X.SP[e.sp] ? this.X.SP[e.sp].sz * e.scale : 10; }
  touch(e) { return this.size(e) * .42 + this.X.pSize() * .4 + 1; }        // centre to centre when its jaws meet you
  pack(e = this.e) { const g = this.X.groupOf(e); return (g.includes(e) ? g : [e, ...g]).map(o => this.take(o)); }
  at(d, a = 0, from = this.me) { const y = this.yaw0 + a; return { x: from.x + Math.cos(y) * d, y: from.y + Math.sin(y) * d }; }
  off(a, b, d) { const r = angTo(a, b); return { x: a.x + Math.cos(r) * d, y: a.y + Math.sin(r) * d }; }  // d units from a toward b
  eyeH() { return this.X.eye(); }
  snd(k, e, v = 1) { if (this.fast) return; const [pan, behind] = e ? this.X.panFor(e) : [0, false]; this.X.play(k, pan, v, behind); }
  shake(v) { const G = this.X.G; G.shake = Math.max(G.shake, v); }
  dust(o, n = 14, color = '#8a7a5a', k = 1) { if (!this.fast) this.X.burst(o.x, o.y, .1, { n, color, spread: 1.6 * k, up: 1.4 * k, size: .09 * k }); }
  blood(o, h = .4, n = 10, k = 1) { if (!this.fast) this.X.burst(o.x, o.y, h, { n, color: '#7a1c14', spread: 1.1 * k, up: 1.3 * k, size: .055 * k }); }
  splash(o, n = 40, k = 1) { if (!this.fast) { this.X.burst(o.x, o.y, .1, { n, color: '#cfe4e6', spread: 1.5 * k, up: 3.2 * k, size: .08 * k }); this.X.ripple(o.x, o.y, 2.2 * k); } this.snd('splash', o, .9); }
  leaves(o, n = 12) { if (!this.fast) this.X.burst(o.x, o.y, .4, { n, color: '#5f8a3c', spread: 1.4, up: 1.6, size: .1, grav: 2.5 }); this.snd('rustle', o, .7); }
  turn(e, t, secs = .5) { const a0 = e.dir, want = typeof t === 'number' ? t : angTo(e, t), d = wrap(want - a0); this.tween(secs, k => { e.dir = a0 + d * k; }); return secs; }
  go(e, x, y, o = {}) {
    this.take(e); const S = this.X.SP[e.sp], d = Math.hypot(x - e.x, y - e.y); if (d < .5) return 0;
    const speed = o.speed || (o.run ? S.run * .8 : S.speed * 1.6), secs = o.secs || Math.min(o.max || 6, d / speed), x0 = e.x, y0 = e.y, a = Math.atan2(y - y0, x - x0) + (o.back ? Math.PI : 0);
    this.tw = this.tw.filter(t => t.mover !== e); let st = 0;
    this.tween(secs, (k, dt) => { e.x = x0 + (x - x0) * k; e.y = y0 + (y - y0) * k; if (!o.hold) e.dir += wrap(a - e.dir) * Math.min(1, dt * (o.run ? 9 : 5)); e.puppet.speed = o.run || d / secs > S.speed * 3 ? 2 : 1;
      st -= dt; if (st <= 0) { st = o.run ? .26 : .5; const z = this.size(e); this.snd(z > 30 ? 'stepBig' : z > 8 ? 'stepMid' : 'stepSmall', e, Math.max(.15, 1 - gap(e, this.me) / 260)); if (z > 30 && gap(e, this.me) < 110) this.shake(.1); if (o.run) this.dust(e, 3, '#8a7a5a', z > 20 ? 1 : .5); } },
    o.ease || ease.lin, () => { e.puppet.speed = 0; });
    this.tw[this.tw.length - 1].mover = e; return secs;
  }
  // lower (or lift) the mouth to a height in metres above the ground; returns how far in front of the animal the mouth is, in units
  mouthTo(e, h, secs = .5, extra = {}) { this.take(e); const u = this.X.view(e).userData; if (!u.body) return 0; const r = reachPose(u, h / e.scale); this.to(e.pose, { ...r.pose, ...extra }, secs); return r.fwd * e.scale / this.M; }
  stand(e, secs = .5) { if (e.pose) this.to(e.pose, { ...REST }, secs); return secs; }
  // walk up and bring the mouth to a point
  bring(e, t, h, secs = 1.2, extra) {
    const f = this.mouthTo(e, h, secs, extra), a = angTo(t, e); const x = t.x + Math.cos(a) * f, y = t.y + Math.sin(a) * f;
    this.turn(e, a + Math.PI, Math.min(.5, secs)); const d = Math.hypot(x - e.x, y - e.y); if (d > 1) this.go(e, x, y, { secs, hold: true, ease: ease.io }); return secs;
  }
  /* ---- the player's own body: the camera direction always stays theirs ---- */
  look(t, secs = .7, pitch = null) {
    if (t && t.sp) this.focus = t;
    const p = this.me, t0 = this.X.looked(); this.tween(secs, (k, dt) => { if (this.X.looked() !== t0 || this.fast && !this.busy) return; const o = typeof t === 'number' ? t : angTo(p, t); p.yaw += wrap(o - p.yaw) * Math.min(1, k * .5 + dt * 4); if (pitch != null) p.pitch += (pitch - p.pitch) * Math.min(1, k * .5); }, ease.lin); return secs;
  }
  walk(x, y, secs = 1, o = {}) {
    const p = this.me, x0 = p.x, y0 = p.y, d = Math.hypot(x - x0, y - y0); if (d < .5) return 0; let gone = 0, st = 0;
    this.tw = this.tw.filter(t => t.mover !== p); const ux = (x - x0) / d, uy = (y - y0) / d;
    this.tween(secs, (k, dt) => { const step = k * d - gone; gone += step; if (this.X.pass(p.x + ux * step, p.y)) p.x += ux * step; if (this.X.pass(p.x, p.y + uy * step)) p.y += uy * step; p.moving = true; p.bob += dt * (o.run ? 12 : 6.5); st -= dt; if (st <= 0) { st = o.run ? .22 : .42; this.snd('stepMe', null, .8); if (o.run && this.X.cover() >= .4) this.snd('rustle', null, .3); } },
      o.ease || ease.lin, () => { p.moving = false; }); this.tw[this.tw.length - 1].mover = p; return secs;
  }
  step(o, d, secs = .8, opt) { const t = this.off(this.me, o, d); return this.walk(t.x, t.y, secs, opt); }   // toward (+) or away from (-) something
  body(props, secs = .4, e) { return this.to(this.cam, props, secs, e); }
  up(secs = .5) { return this.to(this.cam, { dip: 0, dy: 0, dx: 0, dz: 0, roll: 0, pitch: 0 }, secs); }
  chomp(v = .7) { if (!this.fast) this.X.fx('jaws'); this.snd('bite', null, v); this.X.G.punch = .6; }
  lids(k, secs = .6) { const L = this.X.lid; this.to(L, { k }, secs); return secs; }
  // the blow lands: now the screen, the body and the health icon react
  hit(from, k = 1) {
    if (!this.struck && this.hurtN > 0) { this.struck = true; this.X.impact(this.hurtN, from || this.hurtFrom); this.hud = null; }
    const side = Math.random() < .5 ? -1 : 1; this.to(this.cam, { roll: .5 * side * k, dip: -.6 * k }, .16, ease.out); this.shake(.5 * k); this.dust(this.me, 14); this.blood(this.me, .25, 8);
    const dead = this.me.hp <= 0; this.par((function* () { yield .55; if (dead) { this.body({ roll: 1.2 * side, dip: -.82 }, .7); this.lids(1, 1.6); } else this.up(.7); }).call(this));
  }
  fed() { this.hud = null; }
  /* ---- shared moves ---- */
  *roar(e, big = 1) { this.take(e); this.to(e.pose, { pitch: .1, neck: .3, nod: .12, mouth: 1 }, .3); yield .22; const z = this.size(e); this.snd(z > 12 ? 'growl' : z > 6 ? 'click' : 'squeak', e, 1); if (z > 30) { this.snd('boom', e, .8); this.shake(.3 * big); } for (let i = 0; i < 4; i++) { this.to(e.pose, { nod: i % 2 ? .18 : .06 }, .14); yield .15; } this.to(e.pose, { mouth: .25, nod: 0, pitch: 0, neck: .05 }, .3); yield .25; }
  *lunge(e, hit = true, at = this.me) {
    this.take(e); const h = at === this.me ? this.eyeH() * .85 : .35 * this.size(at) * this.M; this.turn(e, at, .2);
    this.to(e.pose, { pitch: .14, neck: .25, mouth: .7 }, .24); this.snd(this.size(e) > 14 ? 'growl' : 'click', e, .8); yield .24;
    const f = this.mouthTo(e, h, .24, { mouth: 1 }), a = angTo(at, e), r = hit ? f * .92 : f * 1.08 + this.X.pSize() * .25 + 2; this.snd('whoosh', e, .8);
    this.go(e, at.x + Math.cos(a) * r, at.y + Math.sin(a) * r, { secs: .26, run: 1, hold: 1, ease: ease.in }); yield .25;
    this.to(e.pose, { mouth: 0 }, .06); this.snd('bite', e, 1); if (hit && at === this.me) this.hit(e); else if (hit) { this.blood(at, h, 12); } yield .28; this.to(e.pose, { ...REST, mouth: .3 }, .35); yield .2;
  }
  *fall(e) { // dies where it stands, and stays there as the carcass
    this.take(e); const z = this.size(e); this.to(e.pose, { y: -.35, neck: -.3, mouth: .6 }, .3); this.snd(z > 12 ? 'growl' : 'squeak', e, .7); yield .25; this.to(e.pose, { roll: 1.35, y: 0, neck: -.1, nod: -.2 }, .45, ease.in); yield .42; this.snd('stepBig', e, Math.min(1, z / 25)); this.dust(e, 18, '#8a7a5a', Math.min(2.2, .4 + z / 20)); this.shake(Math.min(.5, z / 80)); e.pose.mouth = .4; yield .35;
  }
  *bite(e, killed) { // you run in and bite
    this.look(e, .4); const d = gap(e, this.me), r = this.touch(e) * .75; if (d > r) { this.step(e, d - r, Math.min(.7, .2 + d / 90), { run: 1 }); yield Math.min(.65, .15 + d / 90); }
    this.body({ pitch: -.12 }, .1); this.chomp(1); yield .12; this.snd('hit', e, .9); this.blood(e, Math.min(1.2, this.size(e) * .05), 14); this.shake(.3); this.body({ pitch: 0 }, .25); yield .18; if (killed) yield* this.fall(e);
  }
  *flee(list, from = this.me, secs = 1.4) { for (const e of [].concat(list)) { if (!e) continue; this.take(e); this.stand(e, .2); const a = angTo(from, e) + (Math.random() - .5) * .9, d = this.X.SP[e.sp].run * secs * 1.1; this.go(e, e.x + Math.cos(a) * d, e.y + Math.sin(a) * d, { secs, run: 1 }); this.leaves(e, 5); } yield secs * .8; }
  *off_(e, d = 70, secs = 3) { this.take(e); this.stand(e, .5); const a = angTo(this.me, e) + .35; yield this.turn(e, a, .5) * .6; this.go(e, e.x + Math.cos(a) * d, e.y + Math.sin(a) * d, { secs }); yield secs * .7; }  // turns and walks away
  *backAway(e, secs = 1.8) { const d = 14 + this.X.pSize() * .8; this.body({ dip: -.25 }, .4); this.step(e, -d, secs); if (e && this.X.SP[e.sp]) { this.take(e); this.turn(e, this.me, .4); } yield secs * .85; this.up(.5); }
  *run(e, caught, secs = 2.3) { // you run; it comes after you. Look back if you dare.
    const a = angTo(e || this.at(10), this.me), d = Math.min(150, 45 + this.X.pSize() * 1.6), x = this.me.x + Math.cos(a) * d, y = this.me.y + Math.sin(a) * d; this.look(a, .45); this.walk(x, y, secs, { run: 1 });
    if (!e) { yield secs; return; } const g = this.pack(e).slice(0, 4); let i = 0;
    for (const o of g) { const r = caught && o === e ? this.touch(o) * 1.25 : d * .45 + i * 8; this.stand(o, .2); this.to(o.pose, { mouth: .5 }, .3); this.go(o, x - Math.cos(a) * r + (i ? (i % 2 ? 12 : -12) : 0), y - Math.sin(a) * r + (i ? (i % 2 ? -12 : 12) : 0), { secs: secs * (caught ? 1 : .95), run: 1 }); i++; }
    yield secs; if (caught) yield* this.lunge(e, true); else { for (const o of g) this.turn(o, this.me, .3); yield .5; }
  }
  *circle(list, r, secs) { let i = 0; const g = [].concat(list); for (const e of g) { this.take(e); const s = i % 2 ? 1 : -1, a = s * (.35 + (i >> 1) * .55), p = this.at(r * (1 + (i % 3) * .12), a); this.go(e, p.x, p.y, { secs: secs * (.8 + i * .08), run: secs < 1.4 }); i++; } yield secs; for (const e of g) { this.turn(e, this.me, .25); this.to(e.pose, { y: -.15, mouth: .4, neck: -.15 }, .3); } }
  *charge(e, hit, dodge = 1) { // head down, straight through where you are
    this.take(e); this.turn(e, this.me, .2); this.to(e.pose, { pitch: -.12, neck: -.35, nod: .1 }, .25); const a = angTo(e, this.me), far = gap(e, this.me) + this.size(e) * .9 + 16, side = { x: this.me.x - Math.sin(a) * (this.size(e) * .22 + 9) * dodge, y: this.me.y + Math.cos(a) * (this.size(e) * .22 + 9) * dodge };
    const secs = Math.max(.75, far / (this.X.SP[e.sp].run * 1.2)); this.go(e, e.x + Math.cos(a) * far, e.y + Math.sin(a) * far, { secs, run: 1, hold: 1 }); this.shake(.2); yield secs * .3;
    if (!hit) { this.body({ roll: -.18 * dodge }, .18); this.walk(side.x, side.y, .32, { run: 1 }); yield secs * .25; this.snd('whoosh', e, 1); } else { yield secs * .12; this.snd('hit', e, 1); this.hit(e, 1.2); this.walk(side.x, side.y, .4); }
    yield secs * .45; this.body({ roll: 0 }, .3); this.stand(e, .4); this.turn(e, this.me, .6); this.look(e, .6); yield .5;
  }
  *eat(n = 3, o = null) { // head down, tearing at meat
    if (o) { const d = gap(o, this.me) - (6 + this.X.pSize() * .3); if (d > 2) { this.step(o, d, Math.min(1, d / 24)); yield Math.min(1, d / 24); } this.look(o, .4); }
    this.body({ dip: -.5, pitch: -.35 }, .35); yield .35; const t = o || this.at(5); for (let i = 0; i < n; i++) { this.chomp(.5); this.blood(this.off(this.me, t, 4), .12, 7, .7); this.body({ pitch: -.45, roll: i % 2 ? .1 : -.1 }, .14); yield .2; this.body({ pitch: -.25, roll: 0, dip: -.4 }, .25); yield .34; } this.fed(); this.up(.4); yield .3;
  }
  *drink(n = 3) { const w = this.X.water(); if (w && gap(w, this.me) > 8) { this.look(w, .5); yield this.step(w, Math.min(70, gap(w, this.me) - 4), Math.min(1.6, gap(w, this.me) / 30)); } this.body({ dip: -.65, pitch: -.4 }, .4); yield .4; for (let i = 0; i < n; i++) { const o = this.off(this.me, w || this.at(5), 4); if (!this.fast) this.X.ripple(o.x, o.y, .7); this.snd('splash', null, .2); yield .4; } this.fed(); this.up(.5); yield .4; }
  *rest(secs = 1) { this.body({ dip: -.72, pitch: -.05 }, .8); yield .7; this.lids(.75, .6); yield .7; yield* this.lapse(2.2 * secs); this.lids(0, .7); this.fed(); this.up(.9); yield .7; }
  *sleep() { this.body({ dip: -.78, roll: .12 }, 1); yield .8; this.lids(1, .8); yield .9; yield* this.lapse(1.2); this.lids(.55, .5); yield .6; this.lids(.8, .3); yield .35; this.lids(0, .7); this.fed(); this.up(.8); yield .7; }
  *lapse(secs = 2.6) { const G = this.X.G; if (G.timeShow == null) { yield .3; return; } this.to(G, { timeShow: G.time }, secs, ease.io); yield secs; G.timeShow = null; }  // the sun crosses the sky
  *call(n = 1) { const st = this.X.stage(); for (let i = 0; i < n; i++) { this.body({ pitch: .18, dip: .05 }, .2); this.snd(st <= 1 ? 'chirp' : 'boom', null, 1); if (st > 1) this.shake(.35); this.X.G.punch = .4; yield .55; this.body({ pitch: 0, dip: 0 }, .35); yield .5; } }
  *answer(o, v = .7) { this.snd('mother', o || this.at(200, 2.4), v); yield .9; }
  *threat() { this.body({ pitch: .1, dip: .06 }, .2); this.snd(this.X.stage() <= 1 ? 'chirp' : 'boom', null, 1); this.snd('growl', null, .5); this.X.G.punch = .8; this.shake(.35); if (!this.fast) this.X.fx('jaws'); yield .6; this.up(.3); }
  *hide() { const n = this.X.nestPos(), inNest = gap(this.me, n) < 22; this.body({ dip: inNest ? -.25 : -.62 }, .35);   // in the nest you peer over the rim
    this.leaves(this.me, 14); yield .4; }
  *dig(o, n = 4) { this.look(o, .3); const d = gap(o, this.me) - this.X.pSize() * .5 - 5; if (d > 1) yield this.step(o, d, .5); this.body({ dip: -.45, pitch: -.35 }, .25); for (let i = 0; i < n; i++) { if (!this.fast) this.X.fx('claws'); this.dust(this.off(this.me, o, 5), 12, '#5c4630'); this.snd('rustle', null, .6); this.body({ roll: i % 2 ? .09 : -.09 }, .12); yield .28; } this.up(.3); }
  // she comes through the ferns and goes for them
  *rescue(m, e, kill) {
    if (!m) { yield .5; return; } this.take(m); const a = angTo(this.me, m); if (gap(m, this.me) > 120 || gap(m, this.me) < 50) { m.x = this.me.x + Math.cos(a) * 110; m.y = this.me.y + Math.sin(a) * 110; }
    const g = e ? this.pack(e) : []; this.look(m, .6); this.to(m.pose, { mouth: .9, neck: -.1 }, .4); this.snd('mother', m, 1); const t = e || this.at(20), d = gap(m, t), stop = this.off(t, m, this.size(m) * .42); this.go(m, stop.x, stop.y, { secs: 1.3, run: 1 }); this.shake(.4); yield .6;
    if (!kill) this.par(this.flee(g, m, 1.8)); yield .65; if (e) this.look(e, .4); this.mouthTo(m, e ? this.size(e) * .05 : .8, .22, { mouth: 1 }); yield .22; this.snd('bite', m, 1); this.to(m.pose, { mouth: kill ? .35 : 0 }, .08); this.shake(.5); this.dust(t, 22, '#8a7a5a', 2);
    if (kill && e) { this.blood(e, .4, 16); yield .2; yield* this.fall(e); } else yield .4; yield* this.roar(m); this.stand(m, .5); yield .3;
  }
  *water_(e, croc) { // out into the river; they stop at the edge
    const w = this.X.water(); const g = e ? this.pack(e) : []; if (w) { this.look(w, .4); const d = Math.min(120, gap(w, this.me) + 10); this.step(w, d, 1.4, { run: 1 }); let i = 0; for (const o of g) { const q = this.off(this.me, w, Math.max(0, gap(w, this.me) - 14)); this.go(o, q.x + (i % 2 ? 14 : -14) * (1 + (i >> 1)), q.y + (i++ - 1) * 9, { secs: 1.5, run: 1 }); } yield 1.2; this.splash(this.me, 46, 1.3); yield .5; }
    if (croc) { const b = this.at(34, .7), k = this.extra('croc', b.x, b.y, { scale: .9 }); k.puppet.h = -.6; this.splash(k, 30); this.to(k.puppet, { h: 0 }, .3); yield* this.lunge(k, true); yield* this.roll_(); this.go(k, b.x, b.y, { secs: 1 }); this.to(k.puppet, { h: -1.2 }, 1); this.splash(k, 30); yield .8; }
    else { if (g.length) this.look(g[0], .6); for (const o of g) this.turn(o, this.me, .3); yield .8; for (const o of g) this.par(this.off_(o, 60, 2.2)); yield 1.4; }
  }
  *roll_() { this.splash(this.me, 40, 1.4); this.to(this.cam, { roll: 6.283 }, .9, ease.io); this.body({ dip: -.75 }, .3); yield .9; this.cam.roll = 0; this.splash(this.me, 30); this.up(.6); yield .5; }   // the death roll
  hideC(c) { if (c) c.hidden = 1; }
  show(c) { if (!c) return; c.hidden = 0; c.known = 1; this.held = this.held.filter(h => h[1] !== c); }
  sink(e) { this.take(e); this.to(e.pose, { mouth: 0, roll: 0 }, .4); this.to(e.puppet, { h: -1.4 }, .9); this.splash(e, 22, .9); this.X.ripple(e.x, e.y, 3); }
  // she sets you down: you are on the ground again, under her jaws
  letGo(m) { const u = this.X.view(m).userData, f = this.mouthReach || 0, d = f || reachPose(u, .5 / m.scale).fwd * m.scale / this.M, x = m.x + Math.cos(m.dir) * d, y = m.y + Math.sin(m.dir) * d; if (this.X.pass(x, y)) { this.me.x = x; this.me.y = y; } this.attach = null; this.snd('stepMe', null, .8); this.body({ dip: -.4 }, .12); this.par((function* () { yield .2; this.up(.4); }).call(this)); }
  *dragOff(v, by) { if (!v) return; this.take(v); this.snd('squeak', v, 1); yield* this.lunge(by, true, v); this.to(v.pose, { roll: 1.2 }, .2); this.snd('chirp', v, 1); const a = angTo(this.me, by), d = 110; this.go(by, by.x + Math.cos(a) * d, by.y + Math.sin(a) * d, { secs: 2.2, back: 1 }); this.go(v, v.x + Math.cos(a) * d, v.y + Math.sin(a) * d, { secs: 2.2, hold: 1 }); yield 1.8; }
  // sniffs at you: nose right up, two breaths
  *sniffMe(e) { yield this.bring(e, this.snout(e), this.eyeH() * 1.15, 1.1); for (let i = 0; i < 2; i++) { this.snd('sniff', e, .8); this.to(e.pose, { mouth: .12 }, .2); if (!this.fast) this.X.burst(this.me.x, this.me.y, this.eyeH(), { n: 6, color: '#d8d2c0', spread: .5, up: .4, size: .05, grav: -.2 }); yield .4; this.to(e.pose, { mouth: 0 }, .2); yield .3; } }
  *nuzzle(e) { yield this.bring(e, this.snout(e), this.eyeH() * 1.05, 1.1); this.snd('mother', e, .4); this.body({ roll: .12, dx: .02 }, .4); yield .5; this.body({ roll: -.06 }, .5); yield .5; this.body({ roll: 0, dx: 0 }, .4); this.snd('sniff', e, .5); yield .4; }
  *lieDown(e, secs = .9) { this.take(e); this.to(e.pose, { ...REST, y: -.72, neck: -.35, nod: .1 }, secs); this.snd('stepBig', e, .5); yield secs; }
  *clash(a, b) { const mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2, r = this.size(a) * .46, d = angTo(a, b), bk = r + 14; this.turn(a, b, .2); this.turn(b, a, .2); for (const o of [a, b]) this.to(o.pose, { pitch: -.15, neck: -.5 }, .3); this.go(a, mx - Math.cos(d) * bk, my - Math.sin(d) * bk, { secs: .5, hold: 1 }); this.go(b, mx + Math.cos(d) * bk, my + Math.sin(d) * bk, { secs: .5, hold: 1 }); yield .55; this.go(a, mx - Math.cos(d) * r, my - Math.sin(d) * r, { secs: .25, hold: 1, run: 1 }); this.go(b, mx + Math.cos(d) * r, my + Math.sin(d) * r, { secs: .25, hold: 1, run: 1 }); yield .25; this.snd('snap', a, 1); this.snd('hit', a, 1); this.shake(.2); this.dust({ x: mx, y: my }, 16); yield .25; }
  // two big animals fight; the loser staggers off
  *duel(win, lose, rounds = 2) { this.take(win); this.take(lose); for (let i = 0; i < rounds; i++) { yield* this.lunge(i % 2 ? win : lose, i % 2, i % 2 ? lose : win); this.shake(.3); } yield* this.lunge(win, true, lose); this.to(lose.pose, { y: -.3, roll: .3, neck: -.4 }, .25); this.snd('growl', lose, 1); this.dust(lose, 24, '#8a7a5a', 2); yield .6; this.to(lose.pose, { y: -.12, roll: 0, neck: -.35 }, .6); yield .4; }
  *leaves_(e, d = 240, secs = 4.5) { this.take(e); this.stand(e, .6); const a = angTo(this.me, e); yield this.turn(e, a, .9) * .8; this.go(e, e.x + Math.cos(a) * d, e.y + Math.sin(a) * d, { secs }); yield secs * .8; }
  *tear(o, n = 3) { yield this.bring(this.take(o.by), o.at, .25, .7); for (let i = 0; i < n; i++) { this.to(o.by.pose, { mouth: .8 }, .12); yield .14; this.to(o.by.pose, { mouth: 0 }, .06); this.snd('bite', o.by, .5); this.blood(o.at, .3, 8); yield .12; const p = o.by.pose.neck; this.to(o.by.pose, { neck: p + .3, neckY: i % 2 ? .25 : -.25 }, .2); yield .25; this.to(o.by.pose, { neck: p, neckY: 0 }, .2); yield .22; } }
  *flies(secs = 2.5) { for (let i = 0; i < secs * 4; i++) { if (!this.fast) this.X.burst(this.me.x + Math.cos(this.me.yaw) * 2, this.me.y + Math.sin(this.me.yaw) * 2, this.eyeH(), { n: 4, color: '#14120e', spread: .5, up: .3, size: .018, grav: 0 }); yield .25; } }
  // the egg from the inside: warm, veined, light coming through the top
  shell() {
    const r = Math.max(.16, this.eyeH() * .62); this.inside = new THREE.MeshStandardMaterial({ color: '#241408', emissive: '#ffffff', emissiveMap: shellTexture(), emissiveIntensity: .2, roughness: 1, side: THREE.BackSide, fog: false });
    const g = buildShell(r, this.inside); g.position.set(this.me.x * this.M, this.X.heightAt(this.me.x, this.me.y) + this.eyeH() * .62, this.me.y * this.M); this.X.add(g); this.props.push(g); this.egg = g; this.shellR = r;
    // cracks of daylight ahead of you; crackTo(0..1) opens them
    const pts = [], strip = (az, el, dz, n, w) => { let a = az, e = el; const L = []; for (let i = 0; i <= n; i++) { L.push([a, e, w * Math.sin(Math.PI * Math.min(.97, (i + .25) / (n + .4)))]); a += dz * (.6 + Math.random() * .8); e += (Math.random() < .3 ? -1 : 1) * (i % 2 ? 1 : -1) * (.015 + Math.random() * .075); }
      const at = (az, el) => { const y = this.yaw0 + az, c = Math.cos(el) * r * .86; return [Math.cos(y) * c, Math.sin(el) * r * 1.1, Math.sin(y) * c]; };
      for (let i = 0; i < n; i++) { const [a0, e0, w0] = L[i], [a1, e1, w1] = L[i + 1], p = at(a0, e0 - w0), q = at(a0, e0 + w0), s = at(a1, e1 - w1), t = at(a1, e1 + w1); pts.push(...p, ...q, ...s, ...s, ...q, ...t); } };
    strip(-.55, .14, .085, 14, .011); strip(.05, .2, .05, 6, .006); strip(-.12, .06, -.05, 6, .005);
    const ge = new THREE.BufferGeometry(); ge.setAttribute('position', new THREE.Float32BufferAttribute(pts, 3)); ge.setDrawRange(0, 0);
    this.crack = new THREE.Mesh(ge, new THREE.MeshBasicMaterial({ color: '#fff3d0', side: THREE.DoubleSide, fog: false })); this.crack.frustumCulled = false; g.add(this.crack); return g;
  }
  crackTo(k) { this.crack.geometry.setDrawRange(0, Math.round(this.crack.geometry.attributes.position.count / 6 * k) * 6); }
  get stillBusy() { return this.busy; }
}

let shellTx = null;
function shellTexture() {
  if (shellTx) return shellTx; const c = document.createElement('canvas'), W = 512, H = 512; c.width = W; c.height = H; const g = c.getContext('2d');
  const sky = g.createLinearGradient(0, 0, 0, H); sky.addColorStop(0, '#f0b878'); sky.addColorStop(.35, '#c98448'); sky.addColorStop(.7, '#7a4420'); sky.addColorStop(1, '#341a0c'); g.fillStyle = sky; g.fillRect(0, 0, W, H);
  for (let i = 0; i < 260; i++) { g.fillStyle = `rgba(${i % 2 ? '255,214,150' : '70,30,10'},.06)`; g.beginPath(); g.arc(Math.random() * W, Math.random() * H, 6 + Math.random() * 34, 0, 7); g.fill(); }
  g.lineCap = 'round'; const vein = (x, y, a, w, n) => { for (let i = 0; i < n && w > .5; i++) { const X = x + Math.cos(a) * 15, Y = y + Math.sin(a) * 15; g.strokeStyle = `rgba(110,26,14,${Math.min(.75, .25 + w * .1)})`; g.lineWidth = w; for (const o of [-W, 0, W]) { g.beginPath(); g.moveTo(x + o, y); g.lineTo(X + o, Y); g.stroke(); } x = X; y = Y; a += (Math.random() - .5) * .6; w *= .955; if (Math.random() < .16) vein(x, y, a + (Math.random() < .5 ? -.7 : .7), w * .6, n - i); } };
  for (let i = 0; i < 9; i++) vein(i / 9 * W + Math.random() * 30, H, -Math.PI / 2 + (Math.random() - .5) * .5, 6, 34);
  shellTx = new THREE.CanvasTexture(c); shellTx.colorSpace = THREE.SRGBColorSpace; shellTx.wrapS = THREE.RepeatWrapping; return shellTx;
}
