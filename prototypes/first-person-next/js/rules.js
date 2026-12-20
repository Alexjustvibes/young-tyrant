// The rules of a life, as plain data and small pure functions: stages, goals, conditions, and how every
// animal fights. Nothing here touches the world or the screen, so tools/fights.mjs can test it in Node.

// growth runs from 2 to 100. Only finished goals add to it.
export const STAGE = [
  { name: 'Baby',     from: 2,  to: 20,  goal: 'Eat, grow, and learn',                         run: 2.5, hunger: 1,   seen: .5 },
  { name: 'Juvenile', from: 20, to: 55,  goal: 'Fend for yourself',                            run: 3,   hunger: 1,   seen: .75 },
  { name: 'Subadult', from: 55, to: 85,  goal: 'Compete with other males and find a mate',     run: 2.5, hunger: .9,  seen: 1.05 },
  { name: 'Adult',    from: 85, to: 100, goal: 'Feed and protect your young',                  run: 1.75, hunger: .5, seen: 1.7 }
];
// label can depend on what has happened so far (F: the flags of this life)
export const GOALS = [
  [ { id: 'explore', need: 4, label: () => 'Explore around the nest' },
    { id: 'play',    need: 3, label: F => F.sibs ? 'Play fight with your siblings' : 'Play fight with your mother' },
    { id: 'night',   need: 1, label: () => 'Stay in the nest at night' } ],
  [ { id: 'claw',    need: 6, label: F => F.claw ? 'Use your new claw attack' : F.sibs ? 'Play fight a sibling to learn to claw' : 'Catch small prey to learn to claw' },
    { id: 'stalk',   need: 2, label: () => 'Stalk prey and strike unseen' },
    { id: 'hunt',    need: 4, label: () => 'Hunt your own prey' } ],
  [ { id: 'mate',    need: 1, label: () => 'Win a mate' },
    { id: 'nest',    need: 3, label: () => 'Make a nest with her' },
    { id: 'young',   need: 1, label: () => 'Reproduce' },
    { id: 'protect', need: 2, label: () => 'Protect your mate' } ],
  [ { id: 'feed',    need: 4, label: () => 'Bring food to your young' },
    { id: 'mark',    need: 4, label: () => 'Mark your territory' },
    { id: 'defend',  need: 3, label: () => 'Defend your family' } ]
];
export const shareOf = st => (STAGE[st].to - STAGE[st].from) / GOALS[st].length;   // growth for one goal

// the only conditions there are. secs: how long it lasts if you keep moving; rest: how many times faster it heals at rest
export const COND = {
  exhausted:  { name: 'Exhausted',      tip: 'You cannot run. Slow down to get your breath back.' },
  bleeding:   { name: 'Bleeding',       tip: 'You lose health, and others smell the blood. Rest to stop it.', secs: 45,  rest: 3 },
  broken:     { name: 'Broken bone',    tip: 'You cannot run or dodge. Rest to heal it.',                     secs: 240, rest: 4 },
  infection:  { name: 'Infection',      tip: 'You lose health slowly. Eat, drink and rest to fight it.',      secs: 150, rest: 3 },
  poison:     { name: 'Food poisoning', tip: 'Bad meat. You are losing food and strength. Rest.',             secs: 75,  rest: 2.5 },
  starving:   { name: 'Starving',       tip: 'You lose health until you eat.' },
  dehydrated: { name: 'Dehydrated',     tip: 'You lose health until you drink.' }
};

// ---- strength. s is body scale (1 = a full-grown tyrannosaur). Every animal uses the same yardstick.
export const rexHp = s => Math.max(45, 620 * Math.pow(s, 1.2));
export const rexBite = s => 55 * Math.pow(s, 1.1);
export const ATK = {
  bite: { cd: .8,  sta: 8,  reach: 1,   arc: .55, dmg: 1,   bleed: .25 },
  claw: { cd: .45, sta: 5,  reach: .85, arc: .9,  dmg: .5,  bleed: .7 },
  tail: { cd: 1.3, sta: 13, reach: 1.25, arc: 1.5, dmg: .55, bleed: 0, knock: 1 }
};
// hp: a full-sized one. front: share of damage that gets through from the front (horns, frill, armour), hide: from anywhere.
// brave: below this share of health it gives up. group: how many of its herd or pack turn on an attacker.
export const BODY = {
  trex:    { hp: 620, brave: .3 },
  edmonto: { hp: 820, brave: .2, group: 4 },
  trike:   { hp: 760, front: .3, brave: .12, group: 3 },
  ankylo:  { hp: 560, hide: .5, brave: .1 },
  pachy:   { hp: 170, front: .5, brave: .25, group: 3 },
  thesc:   { hp: 44,  brave: .5 },
  raptor:  { hp: 80,  brave: .35, group: 9 },
  trood:   { hp: 36,  brave: .4 },
  didel:   { hp: 10,  brave: .3 },
  mesodma: { hp: 3,   brave: 1 },
  croc:    { hp: 320, hide: .7, brave: .4 },
  gar:     { hp: 9,   brave: 1 },
  bowfin:  { hp: 4,   brave: 1 }
};
export const bodyHp = (sp, scale) => sp === 'trex' ? rexHp(scale) * 1.6 : BODY[sp].hp * Math.pow(scale, 1.3);
// how much of a blow gets through. off: angle between where the animal faces and where the blow comes from
export const armour = (sp, off) => (BODY[sp].hide || 1) * (Math.abs(off) < .95 ? BODY[sp].front || 1 : 1);

// Natural weapons. wind: the warning before it lands. act: the blow. rec: off balance afterwards (hits then count extra).
// min/max: distance it is used from, beyond touching. r: reach. bone, bleed, rot: chance of a broken bone, bleeding, infection.
export const MOVES = {
  trex: [
    { k: 'bite',   side: 'front', max: 8,   dmg: 55,  wind: .5,  act: .2,  rec: .75, r: 1.05, bleed: .45, w: 4 },
    { k: 'tail',   side: 'rear',  max: 10,  dmg: 34,  wind: .4,  act: .3,  rec: .6,  r: 1.2,  bone: .12, knock: 1.2, w: 5 },
    { k: 'charge', side: 'front', min: 34,  max: 170, dmg: 40, wind: .55, rec: .9, speed: 1.15, bone: .16, knock: 1.2, w: 2 } ],
  edmonto: [
    { k: 'tail',   side: 'any',   max: 12,  dmg: 46,  wind: .6,  act: .35, rec: .8,  r: 1.2,  bone: .14, knock: 1.3, w: 3 },
    { k: 'stamp',  side: 'front', max: 5,   dmg: 62,  wind: .75, act: .2,  rec: .9,  r: .95,  bone: .25, w: 3 },
    { k: 'charge', side: 'front', min: 30,  max: 170, dmg: 46, wind: .6, rec: 1, speed: 1.05, bone: .14, knock: 1, w: 2 } ],
  trike: [
    { k: 'charge', side: 'front', min: 26,  max: 260, dmg: 125, wind: .8, rec: 1.1, speed: 1.3, bone: .3, bleed: .6, knock: 1.6, w: 4 },
    { k: 'gore',   side: 'front', max: 8,   dmg: 95,  wind: .5,  act: .2,  rec: .7,  r: 1.12, bleed: .75, knock: .8, w: 4 } ],
  ankylo: [
    { k: 'club',   side: 'any',   max: 12,  dmg: 120, wind: .7,  act: .3,  rec: .85, r: 1.25, bone: .55, knock: 1.6, w: 1 } ],
  pachy: [
    { k: 'charge', side: 'front', min: 14,  max: 130, dmg: 40, wind: .45, rec: .6, speed: 1.15, bone: .16, knock: 1.2, w: 4 },
    { k: 'butt',   side: 'front', max: 6,   dmg: 24,  wind: .32, act: .16, rec: .5,  r: 1.1,  bone: .06, w: 2 } ],
  thesc: [ { k: 'kick', side: 'any', max: 5, dmg: 9, wind: .25, act: .15, rec: .5, r: 1.1, w: 1 } ],
  raptor: [
    { k: 'leap',   side: 'front', min: 8,   max: 42,  dmg: 17, wind: .45, act: .38, rec: .9, r: 1.1, bleed: .4, w: 3 },
    { k: 'slash',  side: 'front', max: 7,   dmg: 11, wind: .28, act: .15, rec: .6, r: 1.1, bleed: .25, w: 3 } ],
  trood: [ { k: 'bite', side: 'front', max: 6, dmg: 8, wind: .28, act: .15, rec: .7, r: 1.1, bleed: .15, w: 1 } ],
  didel: [ { k: 'bite', side: 'front', max: 5, dmg: 6, wind: .3, act: .15, rec: .8, r: 1.2, rot: .18, w: 1 } ],
  croc: [ { k: 'snap', side: 'front', min: 0, max: 26, dmg: 58, wind: .5, act: .24, rec: 1.1, r: 1.1, lunge: 22, bleed: .6, rot: .15, w: 1 } ]
};
// How close you may come before it minds. see: lifts its head. warn: threatens. hit: attacks at once. fuse: seconds of patience.
export const WARY = {
  edmonto: { see: 190, warn: 72,  hit: 22, fuse: 4 },
  trike:   { see: 210, warn: 120, hit: 46, fuse: 3.2 },
  ankylo:  { see: 130, warn: 62,  hit: 26, fuse: 3 },
  pachy:   { see: 170, warn: 88,  hit: 34, fuse: 2.6 },
  trex:    { see: 330, warn: 190, hit: 70, fuse: 5 }
};
