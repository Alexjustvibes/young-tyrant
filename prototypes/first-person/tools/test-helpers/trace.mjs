import { createRequire } from 'node:module';
const D=new URL('../../',import.meta.url).pathname.replace(/%20/g,' '); const req = createRequire(D+'tools/x.mjs'); globalThis.WORLD = req('../js/world.js'); globalThis.SPECIES = req('../js/species.js').SPECIES;
const S = await import(D+'js/sim.js'); const DT=1/20;
S.newLife(500); const arenaSpot = () => S.findSpot(S.G.p.x,S.G.p.y,(X,Y)=>{for(let y=-6;y<=6;y++)for(let x=-6;x<=6;x++){const k=WORLD.BIOME[S.G.w.t[(Y+y)*288+X+x]];if(!k||k.k!=='fern')return false;}return S.landT(X,Y);},140);
for (const [st,sp,gr,n] of [[1,'thesc',35,1],[2,'thesc',60,1],[2,'edmonto',65,3],[2,'pachy',65,2],[3,'thesc',92,1],[3,'edmonto',92,4],[3,'pachy',92,3]]) for (const back of [0,1]) {
  let win=0, amb=0, secs=0, reachd=0, dead=0, trace='';
  for (let k=0;k<8;k++) { S.newLife(500); for(let i=0;i<st;i++)S.nextStage(); S.G.F.claw=1; const G=S.G,p=G.p; G.chapQ=[]; const s=arenaSpot(); [p.x,p.y]=s; p.growth=p.growTo=gr; p.hp=100; G.ents=G.ents.filter(e=>S.kin(e)&&e.state!=='leave'); G.calmFor=G.heatT=G.raidT=G.nextRain=1e9; G.later.length=0;
    const E=[]; for(let i=0;i<n;i++) E.push(S.ent(sp,p.x+100+i*14,p.y+(i%2)*16,{g:777,leader:!i,dir:back?0:Math.PI})); let t=0,first=true,tgt=E[0],min=999,ev=[];
    for(;t<90&&G.mode==='play';t+=DT){ tgt=E.filter(e=>!e.dead).sort((a,b)=>S.dist(a,p)-S.dist(b,p))[0]; if(E.some(e=>e.dead)) {win++;secs+=t;break;} const a=tgt,d=S.dist(a,p),r=S.reach(a); min=Math.min(min,d-r); p.yaw=Math.atan2(a.y-p.y,a.x-p.x); const sp2=a.state==='flee'||a.state==='fight'; p.crouch=!sp2; S.input.run=!p.crouch&&d>r&&!p.winded; S.input.f=d>r*.85&&!(p.crouch&&a.mood)?1:0; S.input.s=0; if(a.mv&&a.mv.ph===0&&a.mv.t>a.mv.m.wind-.06&&Math.random()<.5){S.input.s=1;S.dodge();} if(d<r&&p.sta>12&&G.time>=p.atkT)S.attack(Math.random()<.4?'claw':'bite');
      if(k===0){const q=a.state+(a.mood||0)+(p.winded?'W':'');if(ev[ev.length-1]?.[0]!==q)ev.push([q,t|0,d|0,r|0,(a.hp/a.maxHp*100)|0]);} S.tick(DT);} if(min<0)reachd++; if(G.mode!=='play')dead++; if(G.F.goals.stalk||G.F.toldAmbush)amb++; if(k===0)trace=JSON.stringify(ev.slice(0,12)); }
  console.log(['','Juv','Sub','Adult'][st],sp,'x'+n,back?'from behind':'in front  ',`caught ${win}/8 (${(secs/(win||1))|0}s) reached ${reachd} ambush ${amb} died ${dead}`,trace);
}
