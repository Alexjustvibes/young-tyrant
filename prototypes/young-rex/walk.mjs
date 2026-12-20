// Walks every branch of chapter one (each choice plus each timeout) and checks that
// every planned ending is reachable. Run: node walk.mjs
import { createRequire } from 'node:module';
const STORY = createRequire(import.meta.url)('./story.js');

const planned = ['The long walk', 'Two together', 'Alone', 'death:lost', 'death:river', 'death:stranger'];
const seen = new Map();
let paths = 0, errors = 0;

function walk(id, s, trail) {
  const n = STORY.nodes[id];
  if (n.hunger) s.fed = Math.max(0, s.fed - n.hunger);
  try { n.text(s); n.scene(s); } catch (e) { errors++; console.error('text/scene error at', id, e.message); }
  const opts = n.choices.map((c, i) => [c.t, c.run]);
  if (n.timeout) opts.push(['(timeout)', n.timeout]);
  for (const [label, run] of opts) {
    const c = JSON.parse(JSON.stringify(s));
    const out = run(c);
    const t = [...trail, `${id}:${label}`];
    if (out.go.startsWith('death:') || out.go === 'end') {
      paths++;
      const key = out.go === 'end' ? STORY.ending(c).title : out.go;
      if (!seen.has(key)) seen.set(key, { count: 0, example: t });
      seen.get(key).count++;
    } else if (!STORY.nodes[out.go]) { errors++; console.error('missing node', out.go, 'from', id); }
    else walk(out.go, c, t);
  }
}

walk(STORY.start, STORY.S0(), []);
console.log(`${paths} complete paths\n`);
for (const k of planned) {
  const v = seen.get(k);
  console.log(v ? `ok   ${k.padEnd(16)} ${String(v.count).padStart(4)} paths  e.g. ${v.example.join(' > ')}` : `MISSING ${k}`);
  if (!v) errors++;
}
for (const k of seen.keys()) if (!planned.includes(k)) console.log('unplanned ending:', k);
process.exit(errors ? 1 : 0);
