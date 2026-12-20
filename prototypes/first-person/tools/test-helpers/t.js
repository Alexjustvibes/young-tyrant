// test helper: fake DualSense + steady frame timer
(() => {
  window.__errs = []; addEventListener('error', e => __errs.push(e.message)); const ce = console.error; console.error = (...a) => { __errs.push(a.map(String).join(' ')); ce(...a); };
  window.requestAnimationFrame = f => setTimeout(() => f(performance.now()), 16); window.cancelAnimationFrame = clearTimeout;
  const ae = window.addEventListener; window.addEventListener = function (t, ...r) { if (t === 'blur') return; return ae.call(window, t, ...r); };
  Object.defineProperty(document, 'hidden', { get: () => false });
  const N = { cross: 0, circle: 1, square: 2, triangle: 3, l1: 4, r1: 5, l2: 6, r2: 7, create: 8, options: 9, l3: 10, r3: 11, up: 12, down: 13, left: 14, right: 15, ps: 16, touchpad: 17 };
  window.N = N; window.fp = { id: 'DualSense Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)', index: 0, connected: true, mapping: 'standard', axes: [0, 0, 0, 0], buttons: Array.from({ length: 18 }, () => ({ pressed: false, value: 0, touched: false })) };
  window.fpOn = true; navigator.getGamepads = () => fpOn ? [fp, null, null, null] : [null, null, null, null];
  window.w = ms => new Promise(r => setTimeout(r, ms));
  window.set = (k, v) => { fp.buttons[N[k]] = { pressed: !!v, value: +v, touched: !!v }; };
  window.tap = async k => { set(k, 1); await w(60); set(k, 0); await w(60); };
  window.stick = (a, b, c, d) => { fp.axes = [a, b, c, d]; };
  window.until = async (f, ms = 8000) => { const t = performance.now(); while (!f()) { if (performance.now() - t > ms) return false; await w(30); } return true; };
})();

window.J = o => JSON.stringify(o);
window.reload = () => Promise.all(['t.js', 'index.html', ...['main','view','sim','rules','hatch','models','icons','audio','gamepad','species','world'].map(f => 'js/' + f + '.js')].map(u => fetch(u, { cache: 'reload' }))).then(() => 1);
window.born = async (seed, st = 0) => { await until(() => window.__yt && __yt.G && !document.getElementById('title').hidden, 20000); await w(400); document.getElementById('seedIn').value = seed; await tap('square'); await w(300); await tap('cross'); await until(() => __yt.G.mode === 'hatch', 9000);
  for (let i = 0; i < 5; i++) { await tap('cross'); await w(120); } await w(300); if (st) await toStage(st); return __yt.G.mode; };
window.toStage = async st => { const S = __yt.S, G = __yt.G; while (S.stage() < st) { if (S.stage() === 2 && !G.F.home) G.F.home = { x: G.p.x + 40, y: G.p.y }; if (S.stage() >= 1) G.F.claw = 1; S.nextStage(); G.chapQ = []; } return S.stage(); };
// face something; put something in front
window.face = e => { const p = __yt.G.p; p.yaw = Math.atan2(e.y - p.y, e.x - p.x); p.pitch = -.05; };
window.put = (sp, d, o = {}, a = 0) => { const p = __yt.G.p; return __yt.S.ent(sp, p.x + Math.cos(p.yaw + a) * d, p.y + Math.sin(p.yaw + a) * d, { dir: p.yaw + Math.PI + a, g: 70000, leader: true, ...o }); };
window.quietly = () => { const G = __yt.G; G.calmFor = 1e9; G.heatT = 1e9; G.raidT = 1e9; G.nextRain = 1e9; for (const e of G.ents) if (!__yt.S.kin(e) && __yt.S.dist(e, G.p) < 900) { e.dead = 1; } };
window.pr = () => [...document.querySelectorAll('#prompt > div')].map(d => d.textContent).join(' | ');
window.ts = () => [...document.querySelectorAll('#toasts div')].map(d => d.textContent);

window.arena = (st, growth) => { const G = __yt.G, S = __yt.S, p = G.p; toStage(st); const F = G.F; if (growth) p.growth = p.growTo = growth; const s = S.findSpot(p.x, p.y, (X, Y) => { for (let y = -5; y <= 5; y++) for (let x = -5; x <= 5; x++) { const k = WORLD.BIOME[G.w.t[(Y + y) * 288 + X + x]]; if (!k || k.k !== 'flats') return false; } return S.landT(X, Y); }, 140); [p.x, p.y] = s; p.hp = 100; p.food = p.water = 90; p.cond = {}; G.later.length = 0; for (const e of G.ents) if (!S.kin(e) && S.dist(e, p) < 900 || e.state === 'leave') e.dead = 1; G.calmFor = G.heatT = G.raidT = G.nextRain = 1e9; return s.map(Math.round); };
window.watch = async (e, ms, fn) => { const out = [], t0 = performance.now(); let last = ''; while (performance.now() - t0 < ms) { fn && fn(performance.now() - t0); const s = e.state + (e.mv ? ':' + e.mv.m.k + e.mv.ph : '') + (e.mood ? ' m' + e.mood : ''); if (s !== last) { last = s; out.push([s, ((performance.now() - t0) / 100 | 0) / 10, __yt.S.dist(e, __yt.G.p) | 0]); } await w(40); } return out; };

// plays like a decent person: keep facing it, step in, bite, and dodge most wind-ups
window.duel = async (e, ms, skill = .75) => { const G = __yt.G, S = __yt.S, p = G.p; let hits = 0; const hp0 = e.hp, t0 = performance.now(); let dec = null;
  while (performance.now() - t0 < ms && !e.dead && e.state !== 'leave' && e.state !== 'flee' && G.mode === 'play') { face(e); const d = S.dist(e, p), r = S.reach(e); stick(0, d > r * .85 ? -1 : 0, 0, 0);
    if (e.mv && e.mv.ph === 0) { if (dec !== e.mv) { dec = e.mv; e.dz = Math.random() < skill; } if (e.dz && e.mv.t > e.mv.m.wind - .12) { e.dz = false; stick(1, 0, 0, 0); await w(30); await tap('circle'); } }
    else if (d < r && p.sta > 15) { await tap(S.knows('claw') && Math.random() < .4 ? 'r1' : 'r2'); hits++; } await w(60); }
  stick(0, 0, 0, 0); return { secs: ((performance.now() - t0) / 1000) | 0, presses: hits, state: e.state, dead: !!e.dead, hp: p.hp | 0, foe: (e.hp | 0) + '/' + (hp0 | 0), cond: Object.keys(p.cond), mode: G.mode }; };
window.goTo=async (t,stopAt,ms=20000,run)=>{const Y=__yt,S=Y.S,p=Y.G.p,t0=performance.now(); if(run) set('l2',1); while(S.dist(t,p)>stopAt&&performance.now()-t0<ms&&Y.G.mode==='play'){ p.yaw=Math.atan2(t.y-p.y,t.x-p.x); stick(0,-1,0,0); await w(50);} stick(0,0,0,0); if(run) set('l2',0); await w(150); return S.dist(t,p)|0;};
window.defendRun = async ms => { const Y=__yt,S=Y.S,G=Y.G,p=G.p; const log=[]; const t0=performance.now(); let last=''; while(performance.now()-t0<ms && G.mode!=='end'){ const r=G.ents.filter(e=>!e.dead&&(e.state==='raid'||e.state==='fight')&&!S.kin(e)&&S.dist(e,p)<450).sort((a,b)=>S.dist(a,p)-S.dist(b,p))[0]; const s=r?r.sp+' '+r.state:'calm'; if(s!==last){last=s;log.push([((performance.now()-t0)/1000)|0,s,r?S.dist(r,p)|0:0,'eggs '+G.F.clutch,'chicks '+S.allTag('chick').length,p.hp|0]);} if(r) await duel(r,2500); else { stick(0,0,0,0); await w(200);} if(G.mode==='chapter') await until(()=>G.mode!=='chapter',6000);} stick(0,0,0,0); return log; };
window.grown = async () => { await born(77,0); window.Y=__yt; window.S=Y.S; const G=Y.G,p=G.p; arena(2,84); G.F.home={x:p.x+30,y:p.y}; const m=put('trex',50,{tag:'mate',scale:.95,g:undefined,col:'#6b5640'}); G.F.hasMate=1; G.F.clutch=3; await toStage(3); G.F.hatchT=G.time+1; Y.V.buildPlaces(); G.raidT=1e9; await w(1500); return J({st:S.stage(),chicks:S.allTag('chick').length,mate:!!S.findTag('mate')}); };
// wander the living world like a curious player and note what happens to you
window.soak2 = async (ms) => { const Y=__yt,S=Y.S,G=Y.G,p=G.p,log={},t0=performance.now(); let turn=0,fpsMin=99,fight=0,n=0,quiet=0,longest=0,since=performance.now(),last=performance.now(),slow=0;
  while(performance.now()-t0<ms&&G.mode!=='end'&&G.mode!=='dying'){ if(G.mode!=='play'){await w(200);continue;} const nw=performance.now(); if(nw-last>140) slow++; last=nw; n++; fpsMin=Math.min(fpsMin,Y.fps);
    const foe=G.ents.filter(e=>!e.dead&&(e.state==='fight'||e.state==='confront')&&e.target==='player'&&S.dist(e,p)<160).sort((a,b)=>S.dist(a,p)-S.dist(b,p))[0];
    const near=G.ents.some(e=>!e.dead&&(e.mood>0||e.state==='stalk'||e.state==='raid')&&S.dist(e,p)<260&&!S.kin(e)); if(foe||near){fight++; longest=Math.max(longest,performance.now()-since); since=performance.now();}
    for(const t of ts()) log[t]=(log[t]||0)||1; if(foe){ await duel(foe,900,.7); continue; }
    if(nw>turn){turn=nw+2500+Math.random()*3000; p.yaw+=(Math.random()-.5)*2; if(Math.random()<.2) await tap('square');} stick(0,Math.random()<.95?-1:0,0,0); const q=pr(); if(q.includes('\u2715')&&Math.random()<.08) await tap('cross'); p.food=Math.max(p.food,40); p.water=Math.max(p.water,40); await w(70);} stick(0,0,0,0);
  return J({stage:S.stage(),mode:G.mode,cause:p.cause,hp:p.hp|0,fpsMin,slow,busyShare:+(fight/n).toFixed(2),longestQuiet:Math.max(longest,performance.now()-since)/1000|0,goals:G.F.goals,log:Object.keys(log),errs:__errs}); };
