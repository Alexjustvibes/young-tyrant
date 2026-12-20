// Everything you see: the land, the light, the animals and the small stuff that flies. It reads the simulation and never changes it.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { buildAnimal, animate, applyPose, reachPose, REST, buildCarcass, buildNest, buildPrey, buildProp, mat } from './models.js';
import { G, DAY, clamp, lerp, tIdx, biomeAt, inWater, dist, pScale, pSize, sizeOf, nestPos, stage, scentOf, raining, relAngle } from './sim.js';
import { Egg } from './hatch.js';

const { T, W, H, B, BIOME } = WORLD;
export const SCENT = { food: [1, .78, .12], water: [.1, .42, 1], hunter: [1, .2, .12], kin: [.4, 1, .45], big: [.75, .75, .68], mate: [1, .38, .72] };
export const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
const cv = document.getElementById('cv');
let places, mouthful, egg = null;
const M = 0.25; // metres per game unit
export const renderer = new THREE.WebGLRenderer({ canvas: cv, antialias: true, powerPreference: 'high-performance' });
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.25));
renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
export const camera = new THREE.PerspectiveCamera(75, 1, .05, 700);
export let scene;
let hemi, sun, moon, moonDisc, sky, water, terrain, Hgrid, chunks = [], rain, stars, nestView, sniffPts, bits, prints;
export const lid = { k: 0 };   // eyelids: 0 open, 1 shut

export function heightAt(x, y) {
  const fx = clamp(x / T - .5, 0, W - 1.001), fy = clamp(y / T - .5, 0, H - 1.001), ix = fx | 0, iy = fy | 0, ax = fx - ix, ay = fy - iy, i = iy * W + ix;
  return lerp(lerp(Hgrid[i], Hgrid[i + 1], ax), lerp(Hgrid[i + W], Hgrid[i + W + 1], ax), ay);
}
const waterLevel = () => 0;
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

export function buildScene() {
  if (scene) disposeScene(); camera.clear(); egg = null;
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
  buildBits(); buildPrints(); places = new THREE.Group(); scene.add(places); buildPlaces();
  mouthful = buildProp('meat'); mouthful.visible = false; camera.add(mouthful);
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
export const burst = (x, y, h, o) => burstM(x * M, Math.max(heightAt(x, y), inWater(x, y) ? waterLevel() : -99) + h, y * M, o);
export function ripple(x, y, r) { const q = rings.reduce((a, b) => a.userData.t > b.userData.t ? a : b); q.userData = { t: 0, r }; q.position.set(x * M, Math.max(waterLevel(), heightAt(x, y)) + .04, y * M); }
const bitM = new THREE.Matrix4(), bitQ = new THREE.Quaternion(), bitE = new THREE.Euler(), bitP = new THREE.Vector3(), bitS = new THREE.Vector3(); let bitsLive = false;
export function stepBits(dt) {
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
export function showPrints() {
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
export function dropView(e) { if (e.view) { scene.remove(e.view); e.view = null; } return false; }

export function resize() {
  const w = innerWidth, h = innerHeight;
  renderer.setSize(w, h, false); cv.style.width = w + 'px'; cv.style.height = h + 'px';
  camera.aspect = w / h; camera.updateProjectionMatrix();
}

/* =============== places: your own nest, things to sniff, ground to mark =============== */
const placed = [];
export function buildPlaces() {
  if (!places) return; places.clear(); placed.length = 0; const F = G.F, put = (m, o, up = 0) => { m.position.set(o.x * M, heightAt(o.x, o.y) + up, o.y * M); places.add(m); return m; };
  if (stage() === 0) for (const s of G.spots) { const m = put(buildProp(s.kind), s); m.rotation.y = s.x; }
  const dirt = r => { const g = new THREE.Group(), d = new THREE.Mesh(new THREE.CircleGeometry(r, 22), mat('#5a4530', { roughness: 1 })); d.rotation.x = -Math.PI / 2; d.position.y = .06; d.receiveShadow = true; g.add(d); for (let i = 0; i < 16; i++) { const a = i / 16 * 6.28, c = new THREE.Mesh(new THREE.DodecahedronGeometry(r * .13, 0), mat('#4a3826')); c.position.set(Math.cos(a) * r, .08, Math.sin(a) * r); c.rotation.set(i, i * 2, 0); g.add(c); } return g; };
  if (F.scrape) put(dirt(1.1 + F.scrape.n * .5), F.scrape);
  if (F.home) { const m = put(buildNest(), F.home); m.scale.setScalar(2.1); m.userData.eggs.forEach((e, i) => { e.visible = i < (F.clutch || 0); }); }
  if (stage() === 3) for (const s of G.marks) { const m = put(buildProp('stump'), s); if (s.done) { const d = dirt(2.4); d.position.y = -.02; m.add(d); for (let i = 0; i < 3; i++) { const c = new THREE.Mesh(new THREE.BoxGeometry(.9, .04, .1), mat('#2c1f14')); c.position.set(1.4, .1, -.35 + i * .35); m.add(c); } } }
}

/* =============== scent: coloured motes that hang where an animal has been =============== */
export function showScent(found, way) {
  const p = G.p, pos = sniffPts.geometry.attributes.position.array, col = sniffPts.geometry.attributes.color.array, MAX = pos.length / 3; let n = 0; const tall = .3 + pScale() * 2.2;
  const put = (x, y, c, h, k, spread = 1) => { if (n >= MAX) return; const q = 3 * spread, X = x + (Math.random() - .5) * q, Y = y + (Math.random() - .5) * q; pos.set([X * M, Math.max(heightAt(X, Y), 0) + h, Y * M], n * 3); col.set([c[0] * k, c[1] * k, c[2] * k], n * 3); n++; };
  if (way && way.length > 1) { const pts = [[p.x, p.y], ...way.slice(0, 46)]; for (let i = 1; i < pts.length; i++) for (let k = 0; k < (i < 14 ? 44 : 16); k++) { const t = i === 1 ? .3 + Math.random() * .7 : Math.random(); put(lerp(pts[i - 1][0], pts[i][0], t), lerp(pts[i - 1][1], pts[i][1], t), SCENT.water, .1 + Math.random() * tall, 1 - i / 60, 1.2); } }
  for (const [e, d, kind] of found) {
    const c = SCENT[kind], far = e.sp === 'carcass' || kind === 'mate', pts = [...(e.steps || []).slice(-34), { x: e.x, y: e.y }], L = pts.length;
    for (let i = 1; i < L; i++) for (let k = 0; k < 4; k++) { const t = Math.random(); put(lerp(pts[i - 1].x, pts[i].x, t), lerp(pts[i - 1].y, pts[i].y, t), c, .08 + Math.random() * tall * .7, .25 + .7 * i / L); }
    for (let k = 0; k < (far ? 46 : 10); k++) put(e.x + (Math.random() - .5) * 10, e.y + (Math.random() - .5) * 10, c, Math.random() * (far ? 5 : 1.5), 1);
    if (far && d > 40) for (let k = 0; k < 110; k++) { const t = Math.random() * Math.min(1, 280 / d); put(lerp(p.x, e.x, .04 * Math.min(1, 100 / d) + t), lerp(p.y, e.y, .04 * Math.min(1, 100 / d) + t), c, .1 + Math.random() * tall, .85 - t * .4, 1.4); } // a ribbon on the wind
  }
  if (p.cond.bleeding) for (let i = 1; i < G.trail.length; i++) for (let k = 0; k < 4; k++) put(lerp(G.trail[i - 1].x, G.trail[i].x, k / 4), lerp(G.trail[i - 1].y, G.trail[i].y, k / 4), [.8, .05, .05], .05, .8);
  sniffPts.geometry.setDrawRange(0, n); sniffPts.geometry.attributes.position.needsUpdate = true; sniffPts.geometry.attributes.color.needsUpdate = true; showPrints();
}

/* =============== hatching: you break the egg yourself, push by push =============== */
export function startHatch() {
  camera.position.set(G.p.x * M, 0, G.p.y * M); egg = new Egg({ x: G.p.x, y: G.p.y, yaw: G.p.yaw, M, eyeH: SPECIES.trex.sz * pScale() * M * .3, ground: heightAt(G.p.x, G.p.y) }); scene.add(egg.group); lid.k = 1; cam.dip = -.38; G.hatch = { n: 0 };
  const m = G.ents.find(e => e.tag === 'mother'); if (m) { m.x = G.p.x + Math.cos(G.p.yaw + .1) * 40; m.y = G.p.y + Math.sin(G.p.yaw + .1) * 40; m.dir = G.p.yaw + Math.PI; m.headT = G.time + 20; }
}
export const pushEgg = () => egg && egg.push((x, y, z) => burstM(x, y, z, { n: 5, color: '#e6dcc4', spread: .25, up: .5, size: .012 }));
export function stepHatch(dt) { if (!egg) return; egg.step(dt); if (egg.n >= 5) cam.dip *= Math.max(0, 1 - dt * 4); if (egg.gone) { scene.remove(egg.group); egg = null; } }

/* =============== light =============== */
const tmpV = new THREE.Vector3(), cA = new THREE.Color(), cB = new THREE.Color(); let wetK = 0, strikeFlash = 0;
function sceneLight(dt) {
  const f = (G.time % DAY) / DAY, el = Math.sin((f - .25) / .5 * Math.PI), day01 = clamp(el * 2.2 + .25, 0, 1), warm = clamp(1 - Math.abs(el) * 3.5, 0, 1);
  wetK += ((raining() ? 1 : 0) - wetK) * Math.min(1, dt * .8); const storm = wetK;
  const top = cA.set('#0d1830').lerp(cB.set('#4f8ec0'), day01).lerp(cB.set('#3a2c48'), warm * .5).lerp(cB.set('#4a5560'), storm * .7 * day01);
  const hor = new THREE.Color('#22324a').lerp(cB.set('#d6e2d6'), day01).lerp(cB.set('#e48a52'), warm * .75).lerp(cB.set('#7a848a'), storm * .7 * day01);
  sky.material.uniforms.top.value.copy(top); sky.material.uniforms.hor.value.copy(hor); scene.fog.color.copy(hor);
  scene.fog.density = lerp(.0105, .0055, day01) + storm * .006 + (G.p.crouch ? .001 : 0);
  const az = f * 6.28 - Math.PI / 2, sd = tmpV.set(Math.cos(az) * Math.cos(Math.asin(clamp(el, -1, 1))), el, .35).normalize();
  sky.material.uniforms.sunDir.value.copy(sd); sky.material.uniforms.sunCol.value.set(el > -.05 ? (warm > .3 ? '#ffb070' : '#fff3d8') : '#000000').multiplyScalar(1 - storm * .8);
  const P = camera.position;
  sun.position.set(P.x + sd.x * 120, P.y + Math.max(.1, sd.y) * 120, P.z + sd.z * 120); sun.target.position.copy(P); sun.intensity = Math.max(0, el) * 2.8 * (1 - storm * .65); sun.color.set(warm > .3 ? '#ffc890' : '#fff1d6');
  const night = 1 - day01; // moonlight: a cool key light opposite the sun, a visible disc, and a bluish sky fill
  moon.position.set(P.x - sd.x * 100, P.y + 80, P.z - sd.z * 100); moon.target.position.copy(P); moon.intensity = night * .95 * (1 - storm * .6);
  moonDisc.position.set(P.x - sd.x * 480, P.y + Math.max(60, -sd.y * 480), P.z - sd.z * 480); moonDisc.lookAt(P); moonDisc.material.opacity = night * (1 - storm);
  hemi.intensity = .46 + day01 * .68; hemi.color.copy(hor).lerp(cB.set(night > .5 ? '#8ea6d8' : '#ffffff'), .35); hemi.groundColor.set(night > .5 ? '#2a2e38' : '#4a4030');
  stars.material.opacity = night * (1 - storm); stars.position.copy(P); sky.position.copy(P); renderer.toneMappingExposure = lerp(1.75, 1.05, day01);
}

/* =============== body language: what an animal is about to do shows before it does it =============== */
const WIND = { // the warning: learn these and you can get out of the way
  bite: { neck: .35, pitch: .14, mouth: .9 }, tail: { tail: .55, pitch: -.06, neckY: .5 }, club: { tail: .6, y: -.12 }, charge: { pitch: -.16, neck: -.42, nod: .12, y: -.1 }, gore: { pitch: -.2, neck: -.5, y: -.08 },
  stamp: { pitch: .42, neck: .2, mouth: .6, lift: .7 }, butt: { pitch: -.1, neck: -.5 }, leap: { y: -.4, neck: .2, mouth: .8 }, slash: { pitch: .22, neck: .2, mouth: .7 }, snap: { neck: .12, mouth: 1 }, kick: { pitch: -.25 }
}, HIT = { bite: { neck: -.45, pitch: -.12 }, tail: { tail: -.6 }, club: { tail: -.7 }, charge: { pitch: -.1, neck: -.5, nod: .2 }, gore: { pitch: .16, neck: .5 }, stamp: { pitch: -.12, neck: -.1 }, butt: { pitch: -.15, neck: -.7 }, leap: { pitch: .3, lift: .9, mouth: 1 }, slash: { pitch: -.1, lift: .9 }, snap: { mouth: 0 }, kick: { pitch: -.4 } };
function autoPose(e, v, t, dt) {
  const u = v.userData; if (!u.body) return REST;
  const S = SPECIES[e.sp], o = e.ap ||= { ...REST }; let g = REST, rate = 7; const toMe = () => clamp(Math.atan2(Math.sin(e.dir - Math.atan2(G.p.y - e.y, G.p.x - e.x)), Math.cos(e.dir - Math.atan2(G.p.y - e.y, G.p.x - e.x))), -1, 1);
  const mv = e.mv, beat = (w, a = 1) => Math.sin(t * w + e.id) * a;
  if (mv) { if (mv.ph === 0) { g = { ...REST, ...WIND[mv.m.k] }; rate = 9; } else if (mv.ph === 1) { g = { ...REST, ...HIT[mv.m.k] }; rate = 24; } else { g = { ...REST, y: -.1, neck: -.15, mouth: .3 }; rate = 6; } }
  else if (e.nip) { g = e.nip.t < .5 ? { ...REST, y: -.35, neck: .1, roll: beat(22, .08), mouth: .3 } : { ...REST, pitch: .15, mouth: .8 }; rate = 12; }
  else if (e.stun > G.time) { g = { ...REST, y: -.3, roll: .35, neck: -.3, mouth: .5 }; rate = 14; }
  else if (e.hurtT > G.time - .22) { g = { ...REST, roll: .12, neck: -.2, mouth: .7 }; rate = 18; }
  else if (!e.moving && (e.state === 'eat' || e.job === 'eat')) g = { ...reachPose(u, .3 / e.scale).pose, mouth: Math.max(0, beat(7)) * .6, neckY: beat(3, .25) };
  else if (e.state === 'confront') g = { ...REST, y: -.12, neck: -.1 + beat(1.6, .06), mouth: .35 + Math.max(0, beat(2.3)) * .4, pitch: .04 };
  else if (e.state === 'fight') g = { ...REST, y: -.08, neck: -.15, mouth: .45 };
  else if (e.mood > 1) g = S.diet === 'plants' ? { ...REST, neck: -.2 + beat(5, .18), neckY: beat(3.1, .35), tail: e.sp === 'ankylo' || e.sp === 'edmonto' ? beat(4, .5) : 0, lift: Math.max(0, beat(3.4)) * .5 } : { ...REST, y: -.1, mouth: .5 + beat(3, .3), neck: beat(1.7, .1) };
  else if (e.headT > G.time || e.mood > 0) g = { ...REST, neck: .28, pitch: .05, neckY: e.headT > G.time ? toMe() : toMe() * .6 };
  else if (!e.moving && e.act) { const low = reachPose(u, .3 / e.scale).pose; g = e.act === 'rest' ? { ...REST, y: -.42, neck: -.32, pitch: .06, mouth: Math.max(0, beat(.6)) * .08 } : e.act === 'watch' ? { ...REST, neck: .3, pitch: -.02, neckY: beat(.45, .7) } : e.act === 'dig' ? { ...low, neckY: beat(9, .3), mouth: .2 } : e.act === 'drink' ? { ...low, mouth: Math.max(0, beat(5)) * .4 } : { ...low, neckY: beat(2.2, .4) }; rate = e.act === 'rest' ? 2.5 : 5; }
  else if (e.creep || e.state === 'stalk') g = { ...REST, y: -.22, neck: -.25 };
  else if (!e.moving && S.diet === 'plants' && S.sz > 6 && Math.sin(t * .23 + e.id * 2.1) > -.1 && !(e.alertT > G.time)) g = reachPose(u, .3 / e.scale).pose;
  if (e.hp < e.maxHp * .45 && !mv) g = { ...g, y: g.y - .08, neck: g.neck - .08 };
  const k = Math.min(1, dt * rate); for (const q in o) o[q] += ((g[q] || 0) - o[q]) * k; return o;
}
function drawEnt(e, t, dt, wl) {
  if (e.dead) { dropView(e); return; } const d = dist(e, G.p), S = SPECIES[e.sp]; if (d > (S && S.view || 900)) { dropView(e); return; }
  if (e.sp === 'carcass') {
    if (e.view && e.view.userData.whole && e.meat <= e.max * .45) dropView(e); const v = viewFor(e), y = heightAt(e.x, e.y); v.visible = true; v.position.set(e.x * M, Math.max(y, inWater(e.x, e.y) ? wl - .3 : y), e.y * M); v.rotation.y = -e.dir;
    if (v.userData.whole) { e.fallT = Math.min(1, (e.fallT ?? (G.time - e.born < .3 ? 0 : 1)) + dt * 2.2); v.rotation.x = 1.35 * e.fallT * e.fallT; } else v.children[0].scale.y = Math.max(.05, clamp(e.meat / e.max, .2, 1)); return;
  }
  const v = viewFor(e), y = heightAt(e.x, e.y); v.visible = true; let vy = y, pitch = 0;
  if (e.sp === 'croc') { e.depth = lerp(e.depth ?? -.75, e.mv && e.mv.ph > 0 ? .15 : e.state === 'fight' ? -.22 : -.55, Math.min(1, dt * 5)); vy = Math.max(y, wl + e.depth); }
  if (S.shape === 'fish') { vy = Math.max(y + .12, wl - (e.sp === 'gar' ? .07 : .06) - (e.running ? .1 : 0) + Math.sin(t * .7 + e.id * 1.7) * .03); if (e.jump) pitch = .75 * Math.cos(Math.PI * Math.min(1, e.jump.t / .8)); }
  v.position.set(e.x * M, vy + (e.hop || 0), e.y * M); const o = autoPose(e, v, t, dt); v.rotation.y = -e.dir; v.rotation.x = o.roll; v.rotation.z = pitch; v.scale.setScalar(e.scale);
  if (v.userData.prey) v.userData.prey.visible = !!e.carrying;
  animate(v, t, e.moving && G.mode === 'play' ? (e.running ? 2 : 1) : 0, e.id); applyPose(v, o);
}
export const cam = { dip: 0 };
export function render(t, dt = .016) {
  const p = G.p, s = pScale(), Lm = SPECIES.trex.sz * s * M, eye0 = Lm * .3;
  if (G.mode === 'title' || G.mode === 'chapter' && G.hatch && G.hatch.n < 1) { if (G.mode === 'chapter') lid.k = 1; } else if (G.mode === 'dying' || G.mode === 'end' && p.hp <= 0) { lid.k += ((G.mode === 'end' ? .5 : 1) - lid.k) * Math.min(1, dt * 1.6); cam.dip += (-.82 - cam.dip) * Math.min(1, dt * 3); G.roll += (1.1 - G.roll) * Math.min(1, dt * 9); }
  else lid.k += ((p.asleep ? .86 : 0) - lid.k) * Math.min(1, dt * (p.asleep ? 1.5 : 3));
  const dipTo = p.busy ? -.3 : p.eating ? -.45 : p.drinking ? -.6 : p.asleep ? -.7 : 0; if (!egg && p.hp > 0) cam.dip += (dipTo - cam.dip) * Math.min(1, dt * 5);
  const chew = p.eating || p.drinking ? Math.sin(t * 9) * .03 : 0;
  const eye = Math.max(.09, eye0 * (p.crouch ? .55 : 1) * (1 + cam.dip)) + (p.moving && !reduced ? Math.sin(p.bob) * Lm * .012 : 0) - (p.sniffing > G.time ? Lm * .08 : 0), gy = heightAt(p.x, p.y), wl = waterLevel();
  camera.position.set(p.x * M, gy + eye + (inWater(p.x, p.y) ? Math.max(0, wl - gy) * .6 : 0), p.y * M);
  const held = G.carry && G.carry.by; G.heldK = held ? Math.min(1, (G.heldK || 0) + dt * 9) : 0;
  if (held && held.view) { const v = held.view; v.updateMatrixWorld(true); v.userData.jaw.localToWorld(tmpV.set(v.userData.hl * .8, -v.userData.hh * .55, 0)); tmpV.y -= Lm * .12; camera.position.lerp(tmpV, G.heldK); }
  if (G.shake > 0 && !reduced) { camera.position.x += (Math.random() - .5) * G.shake * .06; camera.position.y += (Math.random() - .5) * G.shake * .06; }
  const pt = clamp(p.pitch + chew, -1.45, 1.45), cp = Math.cos(pt);
  camera.lookAt(camera.position.x + Math.cos(p.yaw) * cp, camera.position.y + Math.sin(pt), camera.position.z + Math.sin(p.yaw) * cp);
  const sway = p.winded && !reduced ? Math.sin(t * 5) * .012 : 0; if ((G.roll || sway) && !reduced) camera.rotateZ(G.roll + sway);
  const fov = 75 + (p.sprint && !reduced ? 4 : 0) - G.punch * 6, nf = camera.fov + (fov - camera.fov) * Math.min(1, dt * 14); if (Math.abs(camera.fov - nf) > .02) { camera.fov = nf; camera.updateProjectionMatrix(); }
  for (const c of chunks) c.visible = Math.hypot(c.userData.c[0] - camera.position.x, c.userData.c[1] - camera.position.z) < 230;
  const ev = nestView.userData.eggs; for (let i = 0; i < ev.length; i++) ev[i].visible = i < (G.F.eggs || 0);
  mouthful.visible = !!p.meat; if (p.meat) { mouthful.position.set(0, -.3, -.62); mouthful.scale.setScalar(.62); mouthful.rotation.y = .3 + (p.moving ? Math.sin(p.bob) * .06 : 0); }
  for (const e of G.ents) drawEnt(e, t, dt, wl);
  sceneLight(dt);
  sniffPts.material.opacity = clamp((G.sniffT - G.time) / 3, 0, 1) * .95; sniffPts.position.y = Math.max(0, 9 - (G.sniffT - G.time)) * .03;
  rain.visible = wetK > .05; if (rain.visible) { rain.material.opacity = wetK * .6; rain.position.set(camera.position.x, camera.position.y - ((t * 25) % 10), camera.position.z); }
  for (const m of prints.list) { m.material.opacity = sniffPts.material.opacity; m.visible = m.count > 0 && m.material.opacity > .01; }
  renderer.render(scene, camera);
}
