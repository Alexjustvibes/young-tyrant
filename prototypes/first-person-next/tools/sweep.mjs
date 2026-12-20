// World seed sweep: determinism, landmarks, reachability, distinct maps. Run: node tools/sweep.mjs
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';
const WORLD = createRequire(import.meta.url)('../js/world.js');

const N = 200, digests = new Set(), fails = [], tries = [], mix = [];
for (let seed = 1; seed <= N; seed++) {
  const a = WORLD.make(seed), b = WORLD.make(seed);
  const d = createHash('sha1').update(a.t).digest('hex');
  if (d !== createHash('sha1').update(b.t).digest('hex')) fails.push([seed, 'not deterministic']);
  const bad = WORLD.validate(a);
  if (bad.length) fails.push([seed, bad.join(', ')]);
  digests.add(d); tries.push(a.tries || 99);
  const counts = new Array(WORLD.BIOME.length).fill(0); for (const v of a.t) counts[v]++;
  mix.push(counts.map(c => c / a.t.length));
}
const avg = WORLD.BIOME.map((b, i) => `${b.k} ${(mix.reduce((s, m) => s + m[i], 0) / N * 100).toFixed(1)}%`).join('  ');
console.log({ seeds: N, failures: fails.length, firstFailures: fails.slice(0, 8), distinctMaps: digests.size, maxRetries: Math.max(...tries), meanRetries: +(tries.reduce((s, x) => s + x, 0) / N).toFixed(2) });
console.log('mean biome mix:', avg);
process.exit(fails.length ? 1 : 0);
