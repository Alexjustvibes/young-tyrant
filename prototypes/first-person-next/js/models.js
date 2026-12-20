// Low-poly 3D animals built from primitives, in metres. Forward is +X, up is +Y.
// Each model returns { root, legs: [pivot...], tail: [pivot...], head } for animation.
import * as THREE from 'three';

const geo = {
  sphere: new THREE.SphereGeometry(1, 12, 9),
  cone: new THREE.ConeGeometry(1, 1, 8),
  cyl: new THREE.CylinderGeometry(1, 1, 1, 7),
  box: new THREE.BoxGeometry(1, 1, 1)
};
geo.cone.rotateZ(Math.PI / 2); geo.cone.translate(-.5, 0, 0); // a cone pointing -X, base at x=0
geo.cyl.translate(0, -.5, 0);                                    // hangs down from its top
const mats = new Map();
export function mat(color, opts = {}) {
  const k = color + JSON.stringify(opts);
  if (!mats.has(k)) mats.set(k, new THREE.MeshStandardMaterial({ color, roughness: .88, metalness: 0, flatShading: true, ...opts }));
  return mats.get(k);
}
function part(g, m, sx, sy, sz, x = 0, y = 0, z = 0, parent) {
  const mesh = new THREE.Mesh(g, m); mesh.scale.set(sx, sy, sz); mesh.position.set(x, y, z);
  mesh.castShadow = true; if (parent) parent.add(mesh); return mesh;
}
const shade = (hex, f) => { const c = new THREE.Color(hex); return f > 0 ? c.lerp(new THREE.Color('#ffffff'), f) : c.multiplyScalar(1 + f); };

// L: body length in metres. o: { col, milky, notch }
export function buildAnimal(shape, L, o = {}) {
  if (shape === 'fish') return buildFish(L, o);
  const root = new THREE.Group(), body = new THREE.Group(); root.add(body);
  const col = o.col, skin = mat(col), dark = mat('#' + shade(col, -.35).getHexString()), belly = mat('#' + shade(col, .22).getHexString()), pat = mat(o.pat || col);
  const legs = [], tail = [];
  const P = {
    rex:    { hip: .27, bl: .2, bh: .1, bw: .085, tl: .52, tr: .06, neck: .2, hl: .13, hh: .07, hw: .055, leg: .24, legw: .035, quad: 0 },
    raptor: { hip: .2, bl: .16, bh: .07, bw: .06, tl: .6, tr: .04, neck: .14, hl: .09, hh: .04, hw: .03, leg: .22, legw: .025, quad: 0 },
    small:  { hip: .2, bl: .15, bh: .08, bw: .06, tl: .58, tr: .045, neck: .12, hl: .07, hh: .045, hw: .035, leg: .2, legw: .025, quad: 0 },
    pachy:  { hip: .22, bl: .17, bh: .09, bw: .07, tl: .5, tr: .05, neck: .12, hl: .08, hh: .07, hw: .06, leg: .22, legw: .03, quad: 0 },
    hadro:  { hip: .2, bl: .24, bh: .11, bw: .09, tl: .45, tr: .06, neck: .2, hl: .1, hh: .05, hw: .04, leg: .2, legw: .035, quad: 1 },
    cera:   { hip: .16, bl: .24, bh: .13, bw: .12, tl: .35, tr: .07, neck: .1, hl: .14, hh: .08, hw: .07, leg: .14, legw: .045, quad: 1 },
    ankylo: { hip: .12, bl: .26, bh: .1, bw: .16, tl: .4, tr: .06, neck: .08, hl: .09, hh: .06, hw: .07, leg: .1, legw: .045, quad: 1 },
    croc:   { hip: .05, bl: .26, bh: .05, bw: .08, tl: .5, tr: .05, neck: .1, hl: .2, hh: .03, hw: .04, leg: .05, legw: .025, quad: 1 },
    mammal: { hip: .12, bl: .25, bh: .14, bw: .14, tl: .45, tr: .03, neck: .08, hl: .16, hh: .1, hw: .1, leg: .1, legw: .05, quad: 1 }
  }[shape];
  const H = P.hip * L;
  body.position.y = H;
  // body
  part(geo.sphere, skin, P.bl * L, P.bh * L, P.bw * L, 0, 0, 0, body);
  part(geo.sphere, belly, P.bl * L * .9, P.bh * L * .7, P.bw * L * .85, .01 * L, -P.bh * L * .3, 0, body);
  if (shape === 'ankylo') {
    part(geo.sphere, pat, P.bl * L * 1.02, P.bh * L * .9, P.bw * L * 1.02, 0, P.bh * L * .2, 0, body);
    for (let i = -2; i <= 2; i++) for (const s of [-1, 1]) { const sp = part(geo.cone, dark, .06 * L, .025 * L, .025 * L, i * .08 * L, 0, s * P.bw * L * .95, body); sp.rotation.y = s * Math.PI / 2; }
  }
  if (shape === 'croc') for (let i = -3; i <= 3; i++) part(geo.box, pat, .025 * L, .02 * L, .1 * L, i * .06 * L, P.bh * L * .8, 0, body);
  // tail, two segments that sway
  let parent = body, x = -P.bl * L * .8, r = P.tr * L;
  for (let k = 0; k < 2; k++) {
    const piv = new THREE.Group(); piv.position.set(x, k ? 0 : P.bh * L * .1, 0); parent.add(piv); tail.push(piv);
    const len = P.tl * L * (k ? .55 : .45);
    part(geo.cone, k && shape === 'raptor' ? pat : skin, len, r * (k ? .7 : 1), r * (k ? .7 : 1), 0, 0, 0, piv);
    parent = piv; x = -len * .92; r *= .55;
  }
  if (shape === 'ankylo') part(geo.sphere, dark, .07 * L, .045 * L, .08 * L, x - .03 * L, 0, 0, parent);
  // neck and head
  const neck = new THREE.Group(); neck.position.set(P.bl * L * .75, P.bh * L * .3, 0); body.add(neck);
  const nl = P.neck * L, up = shape === 'hadro' ? .35 : shape === 'croc' || shape === 'ankylo' || shape === 'mammal' ? -.05 : .25;
  const nk = part(geo.cone, skin, nl, P.hw * L * .9, P.hw * L * .8, 0, 0, 0, neck); nk.rotation.z = Math.PI + up; // cone points +X now
  const head = new THREE.Group(); head.position.set(Math.cos(up) * nl, Math.sin(up) * nl, 0); neck.add(head);
  const hl = P.hl * L, hh = P.hh * L, hw = P.hw * L;
  part(geo.sphere, skin, hl * .6, hh * .55, hw * .55, hl * .4, 0, 0, head);
  let mouth = null;
  if (shape === 'rex' || shape === 'raptor' || shape === 'croc') { // lower jaw on its own hinge, so mouths open
    mouth = new THREE.Group(); mouth.position.set(hl * .12, -hh * .3, 0); head.add(mouth);
    part(geo.box, belly, hl * .75, hh * .25, hw * .7, hl * .38, -hh * .08, 0, mouth);
    part(geo.box, mat('#7a2a26'), hl * .7, hh * .04, hw * .55, hl * .36, hh * .05, 0, mouth);
    part(geo.box, mat('#5a1c1a'), hl * .7, hh * .06, hw * .6, hl * .45, -hh * .3, 0, head);
    if (shape === 'rex') for (let i = 0; i < 5; i++) for (const s of [-1, 1]) {
      const up = part(geo.cone, mat('#e8dcc0'), hh * .3, hh * .06, hh * .06, hl * (.32 + i * .12), -hh * .3, s * hw * .3, head); up.rotation.z = Math.PI / 2;
      const lo = part(geo.cone, mat('#e8dcc0'), hh * .2, hh * .05, hh * .05, hl * (.2 + i * .12), hh * .04, s * hw * .27, mouth); lo.rotation.z = -Math.PI / 2;
    }
  }
  if (shape === 'hadro') part(geo.box, belly, hl * .45, hh * .3, hw * 1.4, hl * .95, -hh * .15, 0, head);    // duck bill
  if (shape === 'pachy') part(geo.sphere, pat, hl * .32, hh * .5, hw * .5, hl * .15, hh * .35, 0, head);   // dome
  if (shape === 'cera') {
    const fr = part(new THREE.CylinderGeometry(1, 1, 1, 12), pat, hh * 1.7, .045 * L, hh * 1.5, -hl * .35, hh * .9, 0, head); fr.rotation.z = -.65; // rises back over the neck
    const horn = (x, y, z, len) => { const h = part(geo.cone, mat('#e8dcc0'), len, .012 * L, .012 * L, x, y, z, head); h.rotation.z = Math.PI + .7; };
    horn(hl * .4, hh * .5, -hw * .4, .09 * L); horn(hl * .4, hh * .5, hw * .4, .09 * L); horn(hl * .95, hh * .2, 0, .04 * L);
  }
  const eyeM = mat('#14100c', { flatShading: false, roughness: .3 });
  for (const s of [-1, 1]) part(geo.sphere, s > 0 && o.milky ? mat('#e4e8e2', { roughness: .3 }) : eyeM, hl * .06 + .01, hl * .06 + .01, hl * .06 + .01, hl * .5, hh * .22, s * hw * .45, head);
  if (o.notch) part(geo.box, dark, hl * .15, hh * .2, hw * .2, hl * .7, hh * .3, -hw * .45, head);
  if (shape === 'raptor') for (const s of [-1, 1]) part(geo.box, pat, .08 * L, .01 * L, .02 * L, P.bl * L * .5, -P.bh * L * .2, s * P.bw * L * 1.1, body); // feathered arms
  if (shape === 'rex') for (const s of [-1, 1]) part(geo.cyl, dark, .012 * L, .06 * L, .012 * L, P.bl * L * .6, -P.bh * L * .2, s * P.bw * L * .9, body);    // tiny arms
  // legs: pivots at the hip; rotate around Z to swing
  const legAt = (x, z, len, w) => {
    const piv = new THREE.Group(); piv.position.set(x, 0, z); body.add(piv);
    part(geo.cyl, skin, w * 1.6, len * .55, w * 1.6, 0, 0, 0, piv);
    part(geo.cyl, dark, w, len * .55, w, 0, -len * .5, 0, piv);
    part(geo.box, dark, w * 3, w * .6, w * 2, w, -H + w * .3, 0, piv);
    legs.push(piv); return piv;
  };
  if (P.quad) { for (const fx of [.6, -.55]) for (const s of [-1, 1]) legAt(fx * P.bl * L, s * P.bw * L * .7, H, P.legw * L * (fx > 0 ? .8 : 1)); }
  else for (const s of [-1, 1]) legAt(-.1 * P.bl * L, s * P.bw * L * .75, H, P.legw * L);
  root.userData = { legs, tail, body, head: neck, jaw: head, mouth, H, L, hl, hh, nb: P.bl * L * .75, nby: P.bh * L * .3, nl, up };
  return root;
}

// A gar: long body, needle snout, tail fin. Swims at the surface.
function buildFish(L, o) {
  const root = new THREE.Group(), body = new THREE.Group(); root.add(body);
  const skin = mat(o.col), pat = mat(o.pat), belly = mat('#' + shade(o.col, .3).getHexString());
  part(geo.sphere, skin, L * .32, L * .07, L * .06, 0, 0, 0, body);
  part(geo.sphere, belly, L * .3, L * .045, L * .05, 0, -L * .03, 0, body);
  const sn = part(geo.cone, pat, L * .25, L * .025, L * .02, L * .28, 0, 0, body); sn.rotation.y = Math.PI;
  part(geo.box, pat, L * .1, L * .06, L * .01, -L * .1, L * .07, 0, body);
  const tp = new THREE.Group(); tp.position.x = -L * .3; body.add(tp);
  part(geo.box, pat, L * .12, L * .13, L * .012, -L * .06, 0, 0, tp);
  root.userData = { legs: [], tail: [tp], head: new THREE.Group(), jaw: null, H: 0, L, fish: 1 };
  return root;
}

// A small limp body held crosswise in a mother's jaws.
export function buildPrey(L) {
  const g = new THREE.Group();
  part(geo.sphere, mat('#7c6c4a'), L * .5, L * .14, L * .16, 0, 0, 0, g);
  const t = part(geo.cone, mat('#6a5a3e'), L * .6, L * .08, L * .08, -L * .4, 0, 0, g); t.rotation.z = -.3;
  part(geo.sphere, mat('#6a2a22'), L * .2, L * .1, L * .12, L * .1, -L * .06, 0, g);
  g.rotation.y = Math.PI / 2;
  return g;
}

// The nest: a trampled ring of earth and fern litter, shell fragments, and the eggs that have not hatched.
export function buildNest() {
  const g = new THREE.Group();
  const rim = new THREE.Mesh(new THREE.TorusGeometry(1.35, .3, 7, 20), mat('#7a6444'));
  rim.rotation.x = Math.PI / 2; rim.scale.z = .75; rim.position.y = .06; rim.receiveShadow = rim.castShadow = true; g.add(rim);
  const floor = new THREE.Mesh(new THREE.CircleGeometry(1.25, 18), mat('#6e5a3c', { roughness: 1 })); floor.rotation.x = -Math.PI / 2; floor.position.y = .03; floor.receiveShadow = true; g.add(floor);
  for (let i = 0; i < 22; i++) { const a = i / 22 * 6.28 + Math.sin(i * 7) * .2, r = 1.35 + Math.sin(i * 3.7) * .18;
    const f = part(geo.cone, mat(i % 3 ? '#5c6a34' : '#7a6a3a'), .5 + (i % 4) * .12, .05, .12, Math.cos(a) * r, .22, Math.sin(a) * r, g); f.rotation.set(Math.sin(i) * .6, -a + 1.2, .7 + (i % 3) * .3); }
  const shell = mat('#e8dfca');
  for (let i = 0; i < 9; i++) { const a = i * 2.4, r = .25 + (i % 4) * .2;
    const s = new THREE.Mesh(new THREE.SphereGeometry(.09, 6, 4, 0, Math.PI * 2, 0, Math.PI / 2.2), shell); s.position.set(Math.cos(a) * r, .05, Math.sin(a) * r); s.rotation.set(i % 2 ? Math.PI : .3, i, .4 * i); g.add(s); }
  const eggs = [];
  for (let i = 0; i < 3; i++) { const e = part(geo.sphere, mat('#e6dcc4', { roughness: .6 }), .15, .22, .15, -.35 + i * .32, .2, .2 - i * .18, g); e.rotation.z = .5 - i * .4; eggs.push(e); }
  g.userData.eggs = eggs;
  return g;
}

// Moves the limbs. t: seconds, speed: 0 idle, 1 walk, 2 run.
export function animate(model, t, speed, id) {
  const { legs, tail, head, fish } = model.userData;
  if (fish) { tail[0].rotation.y = Math.sin(t * (speed ? 10 : 3) + id) * (speed ? .6 : .25); return; }
  const ph = t * (speed > 1.5 ? 9 : 5) + id;
  const amp = speed ? (speed > 1.5 ? .7 : .4) : 0;
  legs.forEach((l, i) => { l.rotation.z = Math.sin(ph + (i % 2 ? Math.PI : 0) + (i > 1 ? Math.PI / 2 : 0)) * amp; });
  tail.forEach((p, i) => { p.rotation.y = Math.sin(t * 1.6 + id + i) * (.12 + amp * .15); p.rotation.z = -.05; });
  head.rotation.z = speed ? Math.sin(ph * 2) * .05 : Math.sin(t * .6 + id * 3) * .12 - .08;
  head.rotation.y = speed ? 0 : Math.sin(t * .4 + id) * .3;
}

// A pose on top of the walk cycle. y: how far the hips drop (fraction of their height), pitch: whole body nose up,
// roll: onto its side, neck/neckY/nod: neck and head angles, mouth: 0 to 1, tail: sideways swing, lift: front foot raised.
export const REST = { y: 0, pitch: 0, roll: 0, neck: 0, neckY: 0, nod: 0, mouth: 0, tail: 0, lift: 0 };
export function applyPose(model, o = REST) {
  const u = model.userData; if (u.fish || !u.body) return;
  const k = 1 + o.y;
  u.body.position.y = u.H * k; u.body.rotation.z = o.pitch;
  u.legs.forEach((l, i) => { l.rotation.z = l.rotation.z * Math.max(0, 1 + o.y) - o.pitch + (i === 0 ? o.lift : 0); l.scale.y = Math.max(.12, k); });
  if (o.neck || o.neckY || o.nod) { u.head.rotation.z = u.head.rotation.z * .3 + o.neck; u.head.rotation.y = u.head.rotation.y * .3 + o.neckY; }
  u.jaw.rotation.z = o.nod;
  if (u.mouth) u.mouth.rotation.z = -o.mouth * .75;
  u.tail.forEach(t => { t.rotation.y += o.tail; });
}
// The pose that brings the mouth to height h (metres, before the animal's own scale), and how far in front of the hips it ends up.
export function reachPose(u, h) {
  const at = k => {
    const o = { ...REST, y: -.3 * Math.max(0, k), pitch: -.35 * k, neck: -1.15 * k }, b = -.5 * k; o.nod = b - o.pitch - o.neck;
    const a = o.pitch, n = a + o.neck + u.up;
    const x = Math.cos(a) * u.nb - Math.sin(a) * u.nby + Math.cos(n) * u.nl + Math.cos(b) * u.hl * .7;
    const y = u.H * (1 + o.y) + Math.sin(a) * u.nb + Math.cos(a) * u.nby + Math.sin(n) * u.nl + Math.sin(b) * u.hl * .7 - u.hh * .25;
    return { o, x, y };
  };
  let lo = -.35, hi = 1.15; for (let i = 0; i < 14; i++) { const m = (lo + hi) / 2; if (at(m).y > h) lo = m; else hi = m; }
  const r = at(hi); return { pose: r.o, fwd: r.x };
}

// The egg you hatch from, seen from inside: shards that can be pushed, cracked and lifted away one at a time.
export function buildShell(r, inside) {
  const g = new THREE.Group(), ico = new THREE.IcosahedronGeometry(1, 2).toNonIndexed(), P = ico.attributes.position, seeds = [];
  const base = new THREE.IcosahedronGeometry(1, 0).toNonIndexed().attributes.position, v = new THREE.Vector3();
  for (let i = 0; i < base.count; i++) { v.fromBufferAttribute(base, i); if (!seeds.some(s => s.distanceTo(v) < .1)) seeds.push(v.clone()); }
  const tris = seeds.map(() => []), c = new THREE.Vector3(), a = new THREE.Vector3(), b = new THREE.Vector3(), d = new THREE.Vector3();
  for (let i = 0; i < P.count; i += 3) { a.fromBufferAttribute(P, i); b.fromBufferAttribute(P, i + 1); d.fromBufferAttribute(P, i + 2); c.copy(a).add(b).add(d).normalize();
    let best = 0, bd = 9; seeds.forEach((s, j) => { const q = s.distanceTo(c) + Math.sin(i * 12.9 + j) * .08; if (q < bd) { bd = q; best = j; } }); tris[best].push(a.clone(), b.clone(), d.clone()); }
  const out = new THREE.MeshStandardMaterial({ color: '#e6dcc4', roughness: .7, flatShading: true, side: THREE.FrontSide });
  g.userData.shards = [];
  seeds.forEach((s, j) => { if (!tris[j].length) return;
    const mid = tris[j].reduce((m, q) => m.add(q), new THREE.Vector3()).divideScalar(tris[j].length), pts = [];
    for (const q of tris[j]) pts.push((q.x - mid.x) * r, (q.y - mid.y) * r * 1.3, (q.z - mid.z) * r);
    const uv = []; for (let k = 0; k < tris[j].length; k += 3) { const us = [0, 1, 2].map(n => Math.atan2(tris[j][k + n].z, tris[j][k + n].x) / 6.2832 + .5); if (Math.max(...us) - Math.min(...us) > .5) for (let n = 0; n < 3; n++) if (us[n] < .5) us[n]++; for (let n = 0; n < 3; n++) uv.push(us[n] * 2, tris[j][k + n].y * .5 + .5); }
    const ge = new THREE.BufferGeometry(); ge.setAttribute('position', new THREE.Float32BufferAttribute(pts, 3)); ge.computeVertexNormals(); ge.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    const sh = new THREE.Group(); sh.add(new THREE.Mesh(ge, out), new THREE.Mesh(ge, inside)); sh.position.set(mid.x * r, mid.y * r * 1.3, mid.z * r);
    sh.userData = { dir: mid.clone().normalize(), home: sh.position.clone() }; g.add(sh); g.userData.shards.push(sh); });
  g.userData.shards.sort((p, q) => q.userData.dir.y - p.userData.dir.y); // top shards first
  return g;
}

// Set dressing for the event animations.
export function buildProp(kind) {
  const g = new THREE.Group(), bone = mat('#e2d8c0'), shell = mat('#e6dcc4', { roughness: .6 });
  if (kind === 'egg') { const e = part(geo.sphere, shell, .15, .22, .15, 0, .2, 0, g); e.rotation.z = .3; }
  if (kind === 'bones') { for (let i = -3; i <= 3; i++) { const rib = new THREE.Mesh(new THREE.TorusGeometry(.75 - Math.abs(i) * .08, .05, 4, 8, Math.PI), bone); rib.position.set(i * .35, 0, 0); rib.rotation.y = Math.PI / 2; rib.castShadow = true; g.add(rib); }
    part(geo.cyl, bone, .08, 2.6, .08, 1.3, .75, 0, g).rotation.z = -Math.PI / 2; part(geo.sphere, bone, .45, .3, .28, 1.9, .3, .2, g); part(geo.cyl, bone, .09, 1, .09, -1.5, .12, .8, g).rotation.z = 1.5; }
  if (kind === 'ammonite') for (let i = 0; i < 9; i++) { const a = i * .75, r = .3 - i * .03; part(geo.sphere, mat(i % 2 ? '#b8a488' : '#8a7860'), .1 - i * .008, .07, .1 - i * .008, Math.cos(a) * r, .07, Math.sin(a) * r, g); }
  if (kind === 'meat') { part(geo.sphere, mat('#7a2c24'), .16, .07, .1, 0, .05, 0, g); part(geo.sphere, mat('#b8563e'), .1, .05, .07, .08, .07, .02, g); }
  if (kind === 'skull') { part(geo.sphere, bone, .7, .42, .4, 0, .38, 0, g); part(geo.cone, bone, .5, .22, .22, .6, .25, 0, g).rotation.z = -.2; const fr = part(geo.sphere, bone, .16, .62, .62, -.5, .62, 0, g); fr.rotation.z = .5; for (const z of [-1, 1]) { const h = part(geo.cone, mat('#b8a888'), .95, .1, .1, .35, .85, z * .26, g); h.rotation.z = .7; part(geo.sphere, mat('#1c1612'), .12, .1, .06, .22, .45, z * .36, g); } part(geo.cone, mat('#b8a888'), .35, .09, .09, .72, .55, 0, g).rotation.z = .9; }
  if (kind === 'feather') { part(geo.cyl, mat('#d8ccb0'), .012, .9, .012, -.45, .1, 0, g).rotation.z = 1.4; for (let i = 0; i < 9; i++) for (const z of [-1, 1]) { const b = part(geo.box, mat(i % 3 ? '#5a4636' : '#c8b898'), .12, .012, .16 - i * .012, -.35 + i * .09, .1 + i * .015, z * .07, g); b.rotation.y = z * .5; } }
  if (kind === 'stump') { part(geo.cyl, mat('#4a3424'), .55, 1.5, .55, 0, 1.5, 0, g); part(geo.cyl, mat('#8a6a48'), .5, .06, .5, 0, 1.53, 0, g); for (let i = 0; i < 5; i++) { const r = part(geo.cone, mat('#3e2c1e'), .9, .18, .18, Math.cos(i * 1.26) * .7, .12, Math.sin(i * 1.26) * .7, g); r.rotation.y = -i * 1.26; } }
  if (kind === 'beetle') { part(geo.cyl, mat('#4c3826'), .2, 1.9, .2, -.95, .18, .25, g).rotation.z = 1.57; for (let i = 0; i < 5; i++) part(geo.sphere, mat('#20242c'), .06, .03, .045, -.6 + i * .28, .03 + (i % 2) * .34, i % 2 ? .25 : -.1, g); part(geo.sphere, mat('#20242c'), .05, .025, .035, 0, .02, 0, g); part(geo.sphere, mat('#3a4a3a'), .02, .015, .02, .05, .02, 0, g); }
  if (kind === 'shoot') { for (let i = 0; i < 4; i++) { const f = part(geo.cone, mat('#7aa83e'), .35, .03, .03, 0, 0, 0, g); f.rotation.set(0, i * 1.6, -1.2); } }
  if (kind === 'eyes') for (const z of [-1, 1]) { const e = new THREE.Mesh(geo.sphere, new THREE.MeshBasicMaterial({ color: '#ffe08a', fog: false })); e.scale.setScalar(.045); e.position.z = z * .1; g.add(e); }
  return g;
}

export function buildCarcass(meat) {
  const g = new THREE.Group(), r = Math.min(4, .6 + Math.sqrt(meat) * .12);
  const flesh = part(geo.sphere, mat('#6a2a22'), r, r * .32, r * .55, 0, r * .12, 0, g); flesh.userData.flesh = true;
  for (let i = -2; i <= 2; i++) { const rib = new THREE.Mesh(new THREE.TorusGeometry(r * .42, r * .03, 4, 8, Math.PI), mat('#e2d4ba')); rib.position.set(i * r * .3, r * .2, 0); rib.rotation.y = Math.PI / 2; rib.castShadow = true; g.add(rib); }
  part(geo.sphere, mat('#3a1210', { transparent: true, opacity: .5 }), r * 1.3, .02, r * .9, 0, .02, 0, g);
  return g;
}

