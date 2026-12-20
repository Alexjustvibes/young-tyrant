// Synthesised sound: footsteps, rustling, clicks, bites, calls and an ambient bed. Nothing is loaded.
// The caller works out where a sound is: pan -1 (left) to 1 (right), vol 0 to 1, behind muffles it.
let ac = null, master = null, noiseBuf = null, muted = false, amb = null;

export function initAudio() {
  if (ac) { ac.resume(); return ac; }
  try { ac = new (window.AudioContext || window.webkitAudioContext)(); } catch (_) { return null; }
  master = ac.createGain(); master.gain.value = muted ? 0 : .8; master.connect(ac.destination);
  noiseBuf = ac.createBuffer(1, ac.sampleRate * 2, ac.sampleRate);
  const d = noiseBuf.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  startAmbience();
  return ac;
}
export const setMuted = m => { muted = m; if (master) master.gain.value = m ? 0 : .8; };
export const audible = () => !!ac && !muted && ac.state === 'running';

function out(pan, behind) {
  const p = ac.createStereoPanner(); p.pan.value = Math.max(-1, Math.min(1, pan)); p.connect(master);
  if (!behind) return p;
  const f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 1200; f.connect(p); return f;
}
function noise(dest, t, dur, freq, q, vol, type = 'bandpass') {
  const s = ac.createBufferSource(); s.buffer = noiseBuf; s.playbackRate.value = .8 + Math.random() * .4;
  const f = ac.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
  const g = ac.createGain(); g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(Math.max(.0002, vol), t + Math.min(.02, dur * .2)); g.gain.exponentialRampToValueAtTime(.0001, t + dur);
  s.connect(f).connect(g).connect(dest); s.start(t, Math.random() * 1.5); s.stop(t + dur + .05);
}
function tone(dest, t, f0, f1, dur, vol, type = 'sine', lp = 0) {
  const o = ac.createOscillator(), g = ac.createGain(); o.type = type;
  o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(Math.max(1, f1), t + dur);
  g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(Math.max(.0002, vol), t + Math.min(.03, dur * .2)); g.gain.exponentialRampToValueAtTime(.0001, t + dur);
  let n = o; if (lp) { const f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = lp; o.connect(f); n = f; }
  n.connect(g).connect(dest); o.start(t); o.stop(t + dur + .05);
}

export function play(kind, pan = 0, vol = 1, behind = false) {
  if (!ac || muted || vol < .01) return;
  const t = ac.currentTime, o = out(pan, behind), r = Math.random;
  switch (kind) {
    case 'stepBig': tone(o, t, 58, 28, .35, .55 * vol); noise(o, t, .2, 160, 1, .3 * vol, 'lowpass'); break;
    case 'stepMid': tone(o, t, 95, 50, .14, .28 * vol); noise(o, t, .1, 500, 1, .18 * vol); break;
    case 'stepSmall': noise(o, t, .05, 1800 + r() * 800, 1.5, .2 * vol); break;
    case 'stepMe': noise(o, t, .07, 700 + r() * 300, 1, .07 * vol); break;
    case 'rustle': for (let i = 0; i < 3; i++) noise(o, t + i * .05 + r() * .05, .16 + r() * .1, 2400 + r() * 1800, .8, .2 * vol); break;
    case 'snap': noise(o, t, .03, 3200, 2, .5 * vol, 'highpass'); tone(o, t, 1100, 300, .035, .12 * vol, 'square'); break;
    case 'click': for (let i = 0; i < 3 + (r() * 3 | 0); i++) tone(o, t + i * .065, 2300, 1500, .02, .1 * vol, 'square'); break;
    case 'growl': tone(o, t, 52, 40, 1.2, .4 * vol, 'sawtooth', 220); noise(o, t, 1, 140, 1, .15 * vol, 'lowpass'); break;
    case 'honk': tone(o, t, 190, 150, .55, .18 * vol, 'sawtooth', 900); tone(o, t + .02, 285, 220, .5, .06 * vol, 'sawtooth', 900); break;
    case 'squeak': tone(o, t, 3200, 4300, .05, .08 * vol, 'triangle'); break;
    case 'splash': noise(o, t, .45, 900, .5, .35 * vol); noise(o, t + .05, .3, 2500, .6, .15 * vol); break;
    case 'chirp': tone(o, t, 1300, 2300, .1, .2 * vol, 'triangle'); tone(o, t + .16, 1500, 2600, .12, .18 * vol, 'triangle'); break;
    case 'boom': tone(o, t, 62, 36, 1.6, .7 * vol, 'sine'); tone(o, t, 124, 70, 1.2, .15 * vol, 'triangle', 300); break;
    case 'mother': tone(o, t, 46, 34, 1.4, .5 * vol, 'sine'); tone(o, t, 92, 60, 1, .08 * vol, 'sawtooth', 240); break;
    case 'bite': noise(o, t, .12, 1600, .7, .5 * vol); tone(o, t, 140, 60, .12, .4 * vol, 'triangle'); noise(o, t + .06, .08, 4000, 1, .2 * vol, 'highpass'); break;
    case 'whoosh': noise(o, t, .28, 700, .5, .3 * vol); break;
    case 'hit': tone(o, t, 110, 45, .18, .5 * vol, 'triangle'); noise(o, t, .1, 900, .8, .3 * vol); break;
    case 'hurt': tone(o, t, 900, 500, .18, .15 * vol, 'sawtooth', 1800); break;
    case 'sniff': for (let i = 0; i < 3; i++) noise(o, t + i * .22, .16, 1900, .7, .22 * vol, 'bandpass'); break;
    case 'grow': for (const [d, f] of [[0, 98], [.16, 147], [.34, 196]]) tone(o, t + d, f, f * 1.01, 1.1, .16 * vol, 'triangle', 900); break;
    case 'pant': for (let i = 0; i < 4; i++) noise(o, t + i * .36, .22, 900 - (i % 2) * 300, .8, .2 * vol); break;
    case 'snort': noise(o, t, .22, 420, .8, .5 * vol); noise(o, t + .26, .16, 520, .8, .3 * vol); tone(o, t, 90, 60, .25, .2 * vol, 'sawtooth', 300); break;
    case 'stamp': tone(o, t, 70, 30, .22, .45 * vol); noise(o, t, .12, 300, 1, .3 * vol, 'lowpass'); break;
    case 'roar': tone(o, t, 74, 38, 1.7, .6 * vol, 'sawtooth', 320); tone(o, t + .05, 110, 52, 1.4, .3 * vol, 'sawtooth', 480); noise(o, t, 1.5, 260, .8, .4 * vol, 'lowpass'); break;
    case 'croon': tone(o, t, 88, 122, .7, .4 * vol, 'sine'); tone(o, t + .75, 122, 78, 1.1, .4 * vol, 'sine'); tone(o, t, 176, 244, .7, .05 * vol, 'triangle', 500); break;
    case 'cry': tone(o, t, 900, 1500, .16, .22 * vol, 'triangle'); tone(o, t + .16, 1500, 700, .3, .22 * vol, 'sawtooth', 2200); break;
    case 'crunch': for (let i = 0; i < 3; i++) noise(o, t + i * .04, .05, 1500 + r() * 1500, 1.5, .4 * vol); tone(o, t, 120, 45, .2, .4 * vol, 'triangle'); break;
    case 'hiss': noise(o, t, .7, 3800, .7, .35 * vol, 'highpass'); tone(o, t, 420, 260, .4, .08 * vol, 'sawtooth', 1200); break;
    case 'heart': for (const [d, v] of [[0, .5], [.17, .3]]) tone(o, t + d, 62, 32, .2, v * vol); break;
  }
}

// a soft bed so footsteps read: wind always, insects by day, frogs at night near water, rain in storms
function startAmbience() {
  const s = ac.createBufferSource(); s.buffer = noiseBuf; s.loop = true;
  const f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 380;
  const g = ac.createGain(); g.gain.value = .05;
  const rf = ac.createBiquadFilter(); rf.type = 'highpass'; rf.frequency.value = 2500;
  const rg = ac.createGain(); rg.gain.value = 0;
  s.connect(f).connect(g).connect(master); s.connect(rf).connect(rg).connect(master); s.start();
  amb = { g, rg, f, night: 0, wet: 0, nextBug: 0 };
}
export function ambience(night, storm, wet, wind) {
  if (!amb || !ac) return;
  const t = ac.currentTime;
  amb.g.gain.setTargetAtTime((.035 + wind * .03) * (storm ? 2.5 : 1), t, .5);
  amb.f.frequency.setTargetAtTime(storm ? 700 : 380, t, .5);
  amb.rg.gain.setTargetAtTime(storm ? .09 : 0, t, .8);
  if (muted || t < amb.nextBug) return;
  amb.nextBug = t + 1.5 + Math.random() * 3;
  const o = out((Math.random() - .5) * 1.6, false);
  if (night && wet) for (let i = 0; i < 3; i++) tone(o, t + i * .18, 420, 380, .12, .03, 'square', 900);
  else if (night) for (let i = 0; i < 6; i++) tone(o, t + i * .09, 4200, 4100, .05, .015, 'sine');
  else for (let i = 0; i < 4; i++) noise(o, t + i * .11, .08, 6000, 4, .025);
}
