// The egg you hatch from, seen from the inside. Each push opens it a little more; the last one breaks it.
import * as THREE from 'three';
import { buildShell } from './models.js';
import { play } from './audio.js';

export class Egg {
  constructor(o) { this.me = { x: o.x, y: o.y }; this.yaw0 = o.yaw; this.M = o.M; this.eyeH = () => o.eyeH; this.group = null; this.props = []; this.X = { heightAt: () => o.ground, add: g => { this.group = g; } }; this.n = 0; this.t = 0; this.fly = []; this.glow = .2; this.gone = false; this.beat = 0; this.shell(); }
  push(chips) { // returns true when you are out
    if (this.n >= 5) return false; this.n++; play('snap', 0, .5 + this.n * .1); this.glow = .3 + this.n * .1; this.crackTo(Math.min(1, this.n / 3));
    const sh = this.egg.userData.shards, p = new THREE.Vector3(); for (let j = 0; j < this.n + 1; j++) { const q = sh[(this.n * 2 + j) % Math.min(sh.length, 9)]; if (q.userData.off) continue; q.getWorldPosition(p); chips(p.x, p.y, p.z); if (this.n > 2) this.pop(q, 1); else q.position.addScaledVector(q.userData.dir, .012); }
    if (this.n < 5) return false; this.crack.visible = false; for (const q of sh) if (!q.userData.off) this.pop(q, 1.4); play('rustle', 0, .6); return true;
  }
  pop(q, k) { q.userData.off = 1; const d = q.userData.dir; this.fly.push({ q, vx: d.x * 1.1 * k, vy: (Math.max(0, d.y) * 1.2 + .5) * k, vz: d.z * 1.1 * k, r: Math.random() * 6 - 3, t: 0 }); }
  step(dt) {
    this.t += dt; this.beat += dt; if (this.beat > 1.15 && this.n < 5) { this.beat = 0; play('heart', 0, 1); this.glow = Math.max(this.glow, .42); } this.glow += ((.16 + this.n * .08) - this.glow) * Math.min(1, dt * 3); this.inside.emissiveIntensity = this.glow;
    for (const f of this.fly) { f.t += dt; f.vy -= 5 * dt; f.q.position.x += f.vx * dt; f.q.position.y += f.vy * dt; f.q.position.z += f.vz * dt; f.q.rotation.x += f.r * dt; f.q.rotation.z += f.r * dt; if (f.t > 1) f.q.visible = false; }
    if (this.n >= 5 && (this.fly.length === 0 || this.fly.every(f => f.t > 1.1))) this.gone = true;
  }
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
