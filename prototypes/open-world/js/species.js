// Species of Late Cretaceous Hell Creek and how to draw them from above.
// sz: body length in px at scale 1. speed/run: px per second. sense: notice range in px.
// fear: flees from the player when the player's length exceeds fear * its own.
const SPECIES = {
  trex:   { name: 'Tyrannosaurus', a: 'a tyrannosaur', sz: 130, speed: 60, run: 120, sense: 420, diet: 'meat', shape: 'rex', col: '#5a4a3a', pat: '#3e3226', fear: 9 },
  edmonto:{ name: 'Edmontosaurus', a: 'an Edmontosaurus herd', sz: 118, speed: 34, run: 105, sense: 300, diet: 'plants', shape: 'hadro', col: '#7c7258', pat: '#5a5440', fear: .55, group: [5, 9], social: 'herd', biomes: ['fern', 'flats', 'swamp', 'burned'] },
  trike:  { name: 'Triceratops', a: 'a Triceratops', sz: 104, speed: 30, run: 80, sense: 240, diet: 'plants', shape: 'cera', col: '#6e5a46', pat: '#a0663e', fear: 99, group: [1, 2], social: 'defend', biomes: ['fern', 'flats', 'forest'] },
  ankylo: { name: 'Ankylosaurus', a: 'an Ankylosaurus', sz: 86, speed: 22, run: 40, sense: 180, diet: 'plants', shape: 'ankylo', col: '#6a6248', pat: '#4a4434', fear: 99, group: [1, 1], social: 'defend', biomes: ['forest', 'fern', 'swamp'] },
  pachy:  { name: 'Pachycephalosaurus', a: 'a pair of Pachycephalosaurus', sz: 52, speed: 40, run: 120, sense: 260, diet: 'plants', shape: 'pachy', col: '#8a6e4e', pat: '#d2bc8c', fear: .45, group: [2, 3], social: 'herd', biomes: ['upland', 'flats', 'fern'] },
  thesc:  { name: 'Thescelosaurus', a: 'a Thescelosaurus', sz: 36, speed: 42, run: 150, sense: 230, diet: 'plants', shape: 'small', col: '#7c6c4a', pat: '#4a3e2a', fear: .3, group: [1, 1], social: 'solo', biomes: ['fern', 'forest', 'swamp'] },
  didel:  { name: 'Didelphodon', a: 'a Didelphodon', sz: 13, speed: 30, run: 70, sense: 120, diet: 'meat', shape: 'mammal', col: '#4a3a30', pat: '#2e241e', fear: .2, group: [1, 1], social: 'solo', night: 1, biomes: ['forest', 'fern', 'mud'] },
  raptor: { name: 'Acheroraptor', a: 'an Acheroraptor pack', sz: 34, speed: 50, run: 150, sense: 330, diet: 'meat', shape: 'raptor', col: '#5a4a36', pat: '#9a6a40', fear: .9, group: [3, 4], social: 'pack', night: 1, biomes: ['forest', 'fern'] },
  croc:   { name: 'Borealosuchus', a: 'a crocodilian', sz: 92, speed: 20, run: 90, sense: 160, diet: 'meat', shape: 'croc', col: '#3e4430', pat: '#2c3022', fear: 99, group: [1, 1], social: 'water', biomes: ['shallow', 'swamp'] }
};

function shade(hex, f) {
  const n = parseInt(hex.slice(1), 16), c = [n >> 16, n >> 8 & 255, n & 255].map(v => Math.max(0, Math.min(255, Math.round(f > 0 ? v + (255 - v) * f : v * (1 + f)))));
  return '#' + c.map(v => v.toString(16).padStart(2, '0')).join('');
}

// Draws an animal from above, facing +x, centred on its hips. t is time in seconds.
function drawAnimal(c, e, t) {
  const S = SPECIES[e.sp], L = S.sz * (e.scale || 1), shp = S.shape;
  const col = e.col || S.col, dark = shade(col, -.3), light = shade(col, .18);
  const ph = e.moving ? Math.sin(t * (e.running ? 14 : 8) + e.id) : 0;
  const sway = Math.sin(t * 2 + e.id) * (e.moving ? .5 : .25) + ph * .4;
  c.save(); c.translate(e.x, e.y); c.rotate(e.dir);
  const quad = shp === 'hadro' || shp === 'cera' || shp === 'ankylo' || shp === 'croc' || shp === 'mammal';
  const bw = { rex: .17, raptor: .13, hadro: .2, cera: .26, ankylo: .34, pachy: .18, small: .15, mammal: .34, croc: .2 }[shp] * L;
  // legs
  c.fillStyle = dark;
  const leg = (x, y, w, h) => { c.beginPath(); c.ellipse(x, y, w, h, 0, 0, 7); c.fill(); };
  if (quad) { const s = shp === 'croc' ? .5 : 1; leg(.14 * L + ph * .05 * L, -bw * .55 * s - 2, .06 * L, .03 * L); leg(.14 * L - ph * .05 * L, bw * .55 * s + 2, .06 * L, .03 * L); leg(-.12 * L - ph * .05 * L, -bw * .6 * s - 2, .07 * L, .035 * L); leg(-.12 * L + ph * .05 * L, bw * .6 * s + 2, .07 * L, .035 * L); }
  else { leg(.02 * L + ph * .08 * L, -bw * .62, .09 * L, .035 * L); leg(.02 * L - ph * .08 * L, bw * .62, .09 * L, .035 * L); }
  // tail
  const tl = { rex: .62, raptor: .7, hadro: .55, cera: .45, ankylo: .5, pachy: .6, small: .66, mammal: .5, croc: .62 }[shp] * L;
  const tw = shp === 'mammal' ? bw * .2 : bw * .55;
  c.fillStyle = col;
  c.beginPath(); c.moveTo(-.1 * L, -tw); c.quadraticCurveTo(-tl * .6, sway * .1 * L - tw * .4, -tl, sway * .18 * L); c.quadraticCurveTo(-tl * .6, sway * .1 * L + tw * .4, -.1 * L, tw); c.closePath(); c.fill();
  if (shp === 'raptor') { c.strokeStyle = S.pat; c.lineWidth = 2; for (let k = 0; k < 5; k++) { const x = -tl * (.5 + k * .1), y = sway * .14 * L * (.5 + k * .1); c.beginPath(); c.moveTo(x, y - 2); c.lineTo(x - 5, y - 7); c.moveTo(x, y + 2); c.lineTo(x - 5, y + 7); c.stroke(); } }
  if (shp === 'ankylo') { c.fillStyle = S.pat; c.beginPath(); c.ellipse(-tl, sway * .18 * L, .07 * L, .055 * L, 0, 0, 7); c.fill(); }
  // body
  const bl = { rex: .3, raptor: .22, hadro: .36, cera: .34, ankylo: .36, pachy: .24, small: .2, mammal: .3, croc: .38 }[shp] * L;
  const grad = c.createLinearGradient(0, -bw, 0, bw); grad.addColorStop(0, light); grad.addColorStop(1, dark);
  c.fillStyle = grad; c.beginPath(); c.ellipse(.03 * L, 0, bl, bw, 0, 0, 7); c.fill();
  // back pattern
  c.strokeStyle = S.pat; c.globalAlpha = .55; c.lineWidth = Math.max(1, L * .018);
  if (shp === 'ankylo') { c.fillStyle = S.pat; for (let i = -3; i <= 3; i++) for (let j = -1; j <= 1; j++) { c.beginPath(); c.arc(i * .08 * L, j * bw * .5, L * .025, 0, 7); c.fill(); } }
  else if (shp === 'croc') { for (let i = -4; i <= 4; i++) { c.beginPath(); c.moveTo(i * .07 * L, -bw * .5); c.lineTo(i * .07 * L, bw * .5); c.stroke(); } }
  else for (let i = -2; i <= 2; i++) { c.beginPath(); c.moveTo(i * .07 * L - .02 * L, -bw * .75); c.quadraticCurveTo(i * .07 * L + .03 * L, 0, i * .07 * L - .02 * L, bw * .75); c.stroke(); }
  c.globalAlpha = 1;
  // neck and head
  const hx = { rex: .36, raptor: .3, hadro: .52, cera: .38, ankylo: .4, pachy: .3, small: .27, mammal: .34, croc: .52 }[shp] * L;
  const hl = { rex: .17, raptor: .1, hadro: .13, cera: .15, ankylo: .1, pachy: .08, small: .08, mammal: .1, croc: .2 }[shp] * L;
  const hw = { rex: .085, raptor: .045, hadro: .06, cera: .09, ankylo: .1, pachy: .07, small: .045, mammal: .09, croc: .05 }[shp] * L;
  const look = Math.sin(t * .7 + e.id * 3) * (e.moving ? .05 : .2);
  c.fillStyle = col;
  c.beginPath(); c.moveTo(.18 * L, -bw * .5); c.lineTo(hx - hl * .3, -hw * .7); c.lineTo(hx - hl * .3, hw * .7); c.lineTo(.18 * L, bw * .5); c.fill();
  c.save(); c.translate(hx, 0); c.rotate(look);
  if (shp === 'cera') { c.fillStyle = S.pat; c.beginPath(); c.ellipse(-hl * .45, 0, hl * .4, hw * 2.1, 0, 0, 7); c.fill(); }
  c.fillStyle = light; c.beginPath(); c.ellipse(0, 0, hl, hw, 0, 0, 7); c.fill();
  if (shp === 'hadro') { c.fillStyle = shade(col, .3); c.beginPath(); c.ellipse(hl * .75, 0, hl * .4, hw * 1.35, 0, 0, 7); c.fill(); }
  if (shp === 'pachy') { c.fillStyle = S.pat; c.beginPath(); c.arc(-hl * .2, 0, hw * .9, 0, 7); c.fill(); }
  if (shp === 'cera') { c.fillStyle = '#e8dcc0'; for (const [x, y] of [[hl * .9, 0], [hl * .1, -hw * .8], [hl * .1, hw * .8]]) { c.beginPath(); c.moveTo(x, y); c.lineTo(x + hl * .55, y * 1.2); c.lineTo(x, y + (y ? 0 : 3)); c.lineTo(x - 2, y - 2); c.fill(); } }
  if (shp === 'raptor') { c.strokeStyle = S.pat; c.lineWidth = 2; c.beginPath(); c.moveTo(-hl, -hw); c.lineTo(-hl - 6, -hw - 4); c.moveTo(-hl, hw); c.lineTo(-hl - 6, hw + 4); c.stroke(); }
  // eyes
  const eye = e.eye || '#1a1410';
  c.fillStyle = eye; c.beginPath(); c.arc(hl * .25, -hw * .65, Math.max(1, L * .012), 0, 7); c.arc(hl * .25, hw * .65, Math.max(1, L * .012), 0, 7); c.fill();
  if (e.milky) { c.fillStyle = '#e4e8e2'; c.beginPath(); c.arc(hl * .25, hw * .65, Math.max(2, L * .02), 0, 7); c.fill(); }
  if (e.notch) { c.fillStyle = '#2a1e18'; c.beginPath(); c.moveTo(hl * .6, -hw); c.lineTo(hl * .45, -hw * .4); c.lineTo(hl * .3, -hw); c.fill(); }
  c.restore();
  // tiny arms
  if (shp === 'rex' || shp === 'raptor' || shp === 'small') { c.strokeStyle = dark; c.lineWidth = Math.max(1.5, L * .02); c.lineCap = 'round'; for (const s of [-1, 1]) { c.beginPath(); c.moveTo(.2 * L, s * bw * .7); c.lineTo(.26 * L, s * bw * (shp === 'raptor' ? 1.4 : .95)); c.stroke(); } }
  c.restore();
}

if (typeof module !== 'undefined') module.exports = { SPECIES, drawAnimal, shade };
