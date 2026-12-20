// Can you feed yourself? A player who sneaks up on prey, and one who simply runs at it, at each stage of life.
// Run: node tools/hunt.mjs [lives] [seconds]
import { createRequire } from 'node:module';
const req = createRequire(import.meta.url); globalThis.WORLD = req('../js/world.js'); globalThis.SPECIES = req('../js/species.js').SPECIES;
const made = new Map(), make = WORLD.make; WORLD.make = k => { if (!made.has(k)) made.set(k, make(k)); return made.get(k); };
const S = await import('../js/sim.js'), R = await import('../js/rules.js'); const lives = +(process.argv[2] ?? 6), secs = +(process.argv[3] ?? 240), DT = 1 / 20;
const prey = [['didel', 'mesodma', 'thesc', 'bowfin', 'gar'], ['thesc', 'didel', 'trood', 'pachy', 'bowfin', 'gar'], ['thesc', 'pachy', 'edmonto', 'trood'], ['edmonto', 'pachy', 'thesc', 'trike']];
for (let st = 0; st < 4; st++) for (const sneak of [1, 0]) {
  let kills = 0, tries = 0, died = 0, drain = 0, t2 = 0; const what = {}, causes = {};
  for (let n = 0; n < lives; n++) {
    S.newLife(500 + n * 31); for (let i = 0; i < st; i++) S.nextStage(); if (st) S.G.F.claw = 1; const G = S.G, p = G.p; S.ui.toast = () => {}; let tgt = null, since = 0, roam = 0, f0 = p.food; G.chapQ = [];
    for (let t = 0; t < secs; t += DT, t2 += DT) {
      if (G.mode !== 'play') { died++; causes[p.cause] = (causes[p.cause] || 0) + 1; break; } p.water = 80; p.food = 60;
      if (tgt && (tgt.dead || S.dist(tgt, p) > 420 || t - since > 75)) { if (tgt.dead) { kills++; what[tgt.sp] = (what[tgt.sp] || 0) + 1; } tgt = null; }
      const foe = G.ents.filter(e => !e.dead && e.state === 'fight' && e.target === 'player' && S.dist(e, p) < 70).sort((a, b) => S.dist(a, p) - S.dist(b, p))[0];
      if (!tgt) { tgt = G.ents.filter(e => !e.dead && prey[st].includes(e.sp) && S.dist(e, p) < 300 && !e.hidden).sort((a, b) => S.dist(a, p) - S.dist(b, p))[0]; if (tgt) { tries++; since = t; } }
      const a = foe || tgt; if (!a) { if ((roam -= DT) < 0) { roam = 5; p.yaw += (Math.random() - .5) * 2.5; } p.crouch = false; S.input.run = false; S.input.f = 1; S.input.s = 0; S.tick(DT); continue; }
      const d = S.dist(a, p), r = S.reach(a); p.yaw = Math.atan2(a.y - p.y, a.x - p.x); const spooked = a.state === 'flee' || a.state === 'fight';
      p.crouch = !!sneak && !spooked; S.input.run = !p.crouch && d > r; S.input.f = d > r * .8 && !(p.crouch && a.mood) ? 1 : 0; S.input.s = 0;
      if (a.mv && a.mv.ph === 0 && a.mv.t > a.mv.m.wind - .06 && Math.random() < .5) { S.input.s = 1; S.dodge(); } if (d < r && p.sta > 12 && G.time >= p.atkT) S.attack(st && Math.random() < .4 ? 'claw' : 'bite');
      S.tick(DT);
    }
  }
  console.log(`${R.STAGE[st].name.padEnd(9)} ${sneak ? 'sneaks' : 'runs  '}  kills per 5 min ${(kills / t2 * 300).toFixed(1)}  (${kills} of ${tries} hunts)  died ${died}/${lives}  ${JSON.stringify(what)} ${JSON.stringify(causes)}`);
}
