// Seeded world generation: plain data, no DOM, so tools/sweep.mjs can test it in Node.
(function (root) {
  const T = 16, W = 288, H = 288;
  const B = { SEA: 0, DEEP: 1, SHALLOW: 2, MUD: 3, SWAMP: 4, FOREST: 5, FERN: 6, FLATS: 7, UPLAND: 8, BEACH: 9, CLIFF: 10, BURNED: 11 };
  // speed multiplier, cover (0..1, how well it hides you when crouched), passable, drinkable
  const BIOME = [
    { k: 'sea',     name: 'The seaway',      c: [30, 66, 88],   speed: 0,   cover: 0,   pass: 0, drink: 0 },
    { k: 'deep',    name: 'Deep water',      c: [34, 80, 94],   speed: 0,   cover: 0,   pass: 0, drink: 1 },
    { k: 'shallow', name: 'Shallows',        c: [74, 128, 128], speed: .5,  cover: 0,   pass: 1, drink: 1 },
    { k: 'mud',     name: 'Mud bank',        c: [120, 104, 76], speed: .8,  cover: 0,   pass: 1, drink: 0 },
    { k: 'swamp',   name: 'Swamp',           c: [66, 92, 62],   speed: .6,  cover: .6,  pass: 1, drink: 1 },
    { k: 'forest',  name: 'Conifer forest',  c: [52, 78, 48],   speed: .85, cover: .8,  pass: 1, drink: 0 },
    { k: 'fern',    name: 'Fern meadow',     c: [98, 124, 64],  speed: 1,   cover: .55, pass: 1, drink: 0 },
    { k: 'flats',   name: 'Open flats',      c: [160, 146, 96], speed: 1,   cover: 0,   pass: 1, drink: 0 },
    { k: 'upland',  name: 'Uplands',         c: [140, 124, 102],speed: .9,  cover: .1,  pass: 1, drink: 0 },
    { k: 'beach',   name: 'Shore',           c: [206, 188, 140],speed: .9,  cover: 0,   pass: 1, drink: 0 },
    { k: 'cliff',   name: 'Cliffs',          c: [98, 86, 74],   speed: 0,   cover: 0,   pass: 0, drink: 0 },
    { k: 'burned',  name: 'Burned stand',    c: [74, 66, 58],   speed: 1,   cover: .15, pass: 1, drink: 0 }
  ];

  function mulberry(a) { return function () { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
  function hash(x, y, s) { let h = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(s | 0, 2246822519) | 0; h = Math.imul(h ^ h >>> 13, 1274126177); return ((h ^ h >>> 16) >>> 0) / 4294967296; }
  function vnoise(x, y, s) {
    const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
    const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
    const a = hash(xi, yi, s), b = hash(xi + 1, yi, s), c = hash(xi, yi + 1, s), d = hash(xi + 1, yi + 1, s);
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
  }
  function fbm(x, y, s, oct) { let t = 0, amp = 1, sum = 0, f = 1; for (let i = 0; i < oct; i++) { t += vnoise(x * f, y * f, s + i * 101) * amp; sum += amp; amp *= .5; f *= 2; } return t / sum; }

  function generate(seed) {
    const R = mulberry(seed >>> 0);
    const sE = seed * 7 + 1 | 0, sM = seed * 13 + 5 | 0, sC = seed * 31 + 9 | 0, sD = seed * 43 + 3 | 0;
    const t = new Uint8Array(W * H), elev = new Float32Array(W * H), depth = new Float32Array(W * H);
    const coast = W - 34 - Math.floor(R() * 16);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const i = y * W + x;
      const e = fbm(x / 70, y / 70, sE, 5) * .72 + (1 - x / W) * .42;
      const m = fbm(x / 52 + 40, y / 52, sM, 4);
      elev[i] = e;
      const cx = coast + (fbm(3.3, y / 38, sC, 3) - .5) * 34;
      let b;
      if (x > cx) b = B.SEA;
      else if (x > cx - 3.5) b = B.BEACH;
      else if (e > .8) b = fbm(x / 9, y / 9, sD, 2) > .63 ? B.CLIFF : B.UPLAND;
      else if (e > .71) b = B.UPLAND;
      else if (e < .4 && m > .58) { b = e < .37 ? B.DEEP : B.SHALLOW; depth[i] = .5 + (.4 - e) * 6; }
      else if (m > .6 && e < .5) { b = B.SWAMP; depth[i] = .25; }
      else if (m > .5) b = B.FOREST;
      else if (m > .37) b = B.FERN;
      else b = B.FLATS;
      if (x < 2 || y < 2 || y > H - 3) b = B.CLIFF;
      t[i] = b;
    }
    // Rivers run downhill from the uplands to the seaway, meandering on noise.
    const rivers = 2 + Math.floor(R() * 2);
    for (let r = 0; r < rivers; r++) {
      let x = 6, y = 30 + R() * (H - 60), ang = (R() - .5) * .6;
      for (let step = 0; step < W * 3; step++) {
        ang += (vnoise(step / 18, r * 9.7, sD) - .5) * .35;
        ang = Math.max(-1.1, Math.min(1.1, ang * .97));
        x += Math.cos(ang) * .7; y += Math.sin(ang) * .7;
        if (y < 8 || y > H - 8) { ang = -ang; y = Math.max(8, Math.min(H - 8, y)); }
        const w = 1.2 + (x / W) * 2.6;
        let hitSea = false;
        for (let dy = -6; dy <= 6; dy++) for (let dx = -6; dx <= 6; dx++) {
          const tx = Math.round(x + dx), ty = Math.round(y + dy);
          if (tx < 2 || ty < 2 || tx >= W - 1 || ty >= H - 2) continue;
          const i = ty * W + tx, d = Math.hypot(dx, dy);
          if (t[i] === B.SEA) { if (d < 1) hitSea = true; continue; }
          if (d <= w) { if (t[i] !== B.DEEP) { t[i] = B.SHALLOW; depth[i] = Math.max(depth[i], .35 + (1 - d / w) * .55); } }
          else if (d <= w + 1.6 && t[i] !== B.SHALLOW && t[i] !== B.DEEP && t[i] !== B.BEACH) t[i] = B.MUD;
        }
        if (hitSea || x >= W - 2) break;
      }
    }
    // Lakes get a shallow rim so animals can drink from them.
    for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
      const i = y * W + x;
      if (t[i] !== B.DEEP) continue;
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const j = i + dx + dy * W; if (t[j] > B.MUD && t[j] !== B.CLIFF) { t[j] = B.SHALLOW; depth[j] = .7; } }
    }

    const at = (x, y) => t[y * W + x];
    const pick = (test, tries = 4000) => { for (let k = 0; k < tries; k++) { const x = 4 + Math.floor(R() * (W - 8)), y = 4 + Math.floor(R() * (H - 8)); if (test(x, y)) return [x, y]; } return null; };
    const near = (x, y, r, b) => { for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) { const tx = x + dx, ty = y + dy; if (tx >= 0 && ty >= 0 && tx < W && ty < H && t[ty * W + tx] === b) return true; } return false; };
    const far = (p, q, d) => !q || Math.hypot(p[0] - q[0], p[1] - q[1]) > d;

    const L = {};
    L.nest = pick((x, y) => at(x, y) === B.FERN && x > W * .28 && x < W * .62 && near(x, y, 6, B.FOREST) && near(x, y, 22, B.SHALLOW))
      || pick((x, y) => at(x, y) === B.FERN || at(x, y) === B.FOREST);
    const n = L.nest;
    L.pool = pick((x, y) => at(x, y) === B.SHALLOW && near(x, y, 2, B.DEEP) && far([x, y], n, 25));
    L.crossing = pick((x, y) => at(x, y) === B.SHALLOW && depth[y * W + x] < .65 && near(x, y, 3, B.MUD) && far([x, y], n, 20) && !near(x, y, 4, B.DEEP));
    L.bones = pick((x, y) => at(x, y) === B.FLATS && far([x, y], n, 45));
    L.shore = pick((x, y) => at(x, y) === B.BEACH && far([x, y], n, 30));
    L.swamp = pick((x, y) => at(x, y) === B.SWAMP && near(x, y, 3, B.SWAMP) && far([x, y], n, 30));
    L.den = pick((x, y) => at(x, y) === B.FOREST && far([x, y], n, 40));
    // The high ground: the highest walkable upland tile.
    let best = -1;
    for (let y = 4; y < H - 4; y++) for (let x = 4; x < W - 4; x++) { const i = y * W + x; if (t[i] === B.UPLAND && elev[i] > best && far([x, y], n, 40)) { best = elev[i]; L.overlook = [x, y]; } }
    L.burned = pick((x, y) => at(x, y) === B.FOREST && far([x, y], n, 50) && far([x, y], L.den, 30));
    if (L.burned) {
      const [bx, by] = L.burned;
      for (let dy = -9; dy <= 9; dy++) for (let dx = -9; dx <= 9; dx++) {
        const tx = bx + dx, ty = by + dy; if (tx < 0 || ty < 0 || tx >= W || ty >= H) continue;
        const i = ty * W + tx;
        if (Math.hypot(dx, dy) + vnoise(tx / 3, ty / 3, sD) * 4 < 10 && (t[i] === B.FOREST || t[i] === B.FERN)) t[i] = B.BURNED;
      }
    }
    // The stranger's home range: far from the nest.
    L.range = pick((x, y) => BIOME[at(x, y)].pass && far([x, y], n, 80) && !near(x, y, 1, B.CLIFF));

    return { seed, W, H, T, t, elev, depth, L };
  }

  const NAMES = { nest: 'The nest', pool: 'The deep pool', crossing: 'The old crossing', bones: 'The bone flats', shore: 'The seaway shore', swamp: 'The drowned forest', den: 'The raptor thicket', overlook: 'The high ground', burned: 'The burned stand', range: "The stranger's range" };

  function reachable(w, from) {
    const seen = new Uint8Array(w.W * w.H), q = [from[1] * w.W + from[0]];
    seen[q[0]] = 1;
    while (q.length) {
      const i = q.pop(), x = i % w.W, y = (i / w.W) | 0;
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const nx = x + dx, ny = y + dy; if (nx < 0 || ny < 0 || nx >= w.W || ny >= w.H) continue;
        const j = ny * w.W + nx;
        if (!seen[j] && BIOME[w.t[j]].pass) { seen[j] = 1; q.push(j); }
      }
    }
    return seen;
  }
  // Problems with a generated world, or [] if it is fine to play.
  function validate(w) {
    const bad = [];
    for (const k of Object.keys(NAMES)) if (!w.L[k]) bad.push('missing ' + k);
    if (!w.L.nest || !BIOME[w.t[w.L.nest[1] * w.W + w.L.nest[0]]].pass) { bad.push('nest not walkable'); return bad; }
    const seen = reachable(w, w.L.nest);
    for (const [k, p] of Object.entries(w.L)) if (p && !seen[p[1] * w.W + p[0]] && w.t[p[1] * w.W + p[0]] !== 2) bad.push(k + ' unreachable');
    let land = 0, got = 0;
    for (let i = 0; i < w.t.length; i++) if (BIOME[w.t[i]].pass) { land++; if (seen[i]) got++; }
    if (got / land < .9) bad.push('only ' + Math.round(got / land * 100) + '% of land reachable');
    return bad;
  }
  // Retry with derived seeds until a world validates.
  function make(seed) { for (let k = 0; k < 20; k++) { const w = generate((seed + k * 7919) >>> 0); if (!validate(w).length) { w.tries = k + 1; return w; } } return generate(seed); }

  const api = { T, W, H, B, BIOME, NAMES, mulberry, hash, vnoise, fbm, generate, validate, make, reachable };
  if (typeof module !== 'undefined') module.exports = api; else root.WORLD = api;
})(this);
