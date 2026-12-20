// The event deck. Each event is raised by the world, not by a script:
//   approach  you press E near an animal or carcass   (sp: species list, or tag)
//   noticed   an animal notices you and closes in      (forced, usually timed)
//   drink     you drink with a crocodilian nearby      (forced)
//   place     you reach a landmark                     (place: landmark key)
//   state     your body, the time or your kin match    (checked every second)
// when(c) must also pass. Choices may carry need(c) -> a reason they are closed, or null.
// run(c, a) changes the world through `a` and returns { text: [...], note }.
const EVENTS = [];
const E = ev => EVENTS.push(Object.assign({ prio: 1, cool: 30 }, ev));
const pick = (a, arr) => arr[Math.floor(a.rand() * arr.length)];
const STAGE_NEED = ['', 'Needs you to be a juvenile', 'Needs you to be a subadult', 'Needs you to be fully grown'];
const atLeast = s => c => c.stage >= s ? null : STAGE_NEED[s];

/* ---------------- hunting ---------------- */
E({ id: 'stalk_small', trig: 'approach', sp: ['thesc'], prompt: () => 'Stalk the Thescelosaurus',
  text: c => ['A Thescelosaurus browses low ferns, tail flicking. It is quick, and it knows it.',
    c.p.hidden ? 'You are low in cover. It has not seen you yet.' : 'You are out in the open, and it keeps lifting its head.'],
  choices: [
    { t: 'Creep closer through cover', d: 'Slow and patient',
      run: (c, a) => { a.trait('wary');
        if (a.roll(.3 + (c.p.hidden ? .3 : 0) + (c.F.watchedHunt ? .12 : 0) + c.p.wary * .03 + c.stage * .08 - (c.limp ? .15 : 0))) { a.kill(c.e); a.log('Stalked a Thescelosaurus through the ferns and took it.'); return { text: ['You move only when the wind moves the ferns. One stride, then the next. When you finally lunge it never turns its head.'], note: 'Patience feeds you.' }; }
        a.scare(c.e, 20); return { text: ['A frond snaps under your foot. The Thescelosaurus is gone before you can blink, a flicker of tail in the green.'] }; } },
    { t: 'Burst out and run it down', d: 'Fast, and it costs stamina', need: c => c.p.sta < 30 ? 'Too tired' : null,
      run: (c, a) => { a.trait('bold'); a.tire(40);
        if (a.roll(.18 + c.stage * .18 + c.p.sta / 400 - (c.limp ? .2 : 0))) { a.kill(c.e); a.log('Ran down a Thescelosaurus in the open.'); return { text: ['It jinks left, right, left again. You match every turn on legs built for exactly this, and close your jaws on its tail, then its neck.'] }; }
        a.scare(c.e, 25); return { text: ['It is faster than you over the first ten strides, and it only needs ten. You pull up, chest heaving.'], note: 'Speed alone was not enough.' }; } },
    { t: 'Let it go', d: 'Not this one', run: (c, a) => { a.calm(c.e, 30); return { text: ['You watch it feed until it wanders out of sight.'] }; } }
  ] });

E({ id: 'burrow', trig: 'approach', sp: ['didel'], prompt: () => 'Dig at the Didelphodon\'s burrow',
  text: c => ['A Didelphodon, a stocky little mammal, has backed into a hole under the roots. It hisses at you. Its bite can crack snail shells, and bone.'],
  choices: [
    { t: 'Dig it out', d: 'Quick, but it will fight',
      run: (c, a) => { a.trait('bold');
        if (a.roll(.6 + c.stage * .1)) { a.remove(c.e); a.eat(16); if (a.roll(.35 - c.stage * .1)) { a.hurt(7, 'bitten by a Didelphodon', 'jaw'); return { text: ['You claw the roots apart. It bites your snout to the bone before you shake it dead.'], note: 'Your jaw will remember this.' }; } return { text: ['You claw the roots apart and snap it up before it can bite.'] }; }
        a.hurt(5, 'bitten by a Didelphodon'); a.calm(c.e, 40); return { text: ['It bites you, hard, and wedges itself deeper than you can reach.'] }; } },
    { t: 'Wait for it to come out', d: 'It will, eventually',
      run: (c, a) => { a.trait('wary'); a.advance(60);
        if (a.roll(.55 + c.p.wary * .04)) { a.remove(c.e); a.eat(16); return { text: ['You lie still until the light changes. When it noses out, you take it in one snap.'], note: 'Patience feeds you.' }; }
        a.calm(c.e, 40); return { text: ['You wait a long time. It waits longer.'] }; } },
    { t: 'Leave it', run: (c, a) => { a.calm(c.e, 60); return { text: ['Not worth the bite.'] }; } }
  ] });

E({ id: 'herd', trig: 'approach', sp: ['edmonto'], prompt: () => 'Watch the Edmontosaurus herd',
  text: c => ['The herd moves through the ' + c.biomeName.toLowerCase() + ' in a slow, honking mass, heads down, cropping everything. Their calves keep to the middle.',
    c.stage === 0 ? 'To them you are barely worth stepping around.' : c.stage >= 2 ? 'Heads come up as you get closer. They know what you are now.' : 'A few heads lift to watch you.'],
  choices: [
    { t: 'Look for a weak one at the edge', d: 'A straggler, a calf, a limp', need: atLeast(1),
      run: (c, a) => { a.trait('bold'); a.tire(35);
        const p = [0, .22, .5, .75][c.stage] + (c.F.knowsHerd ? .15 : 0) - (c.limp ? .15 : 0);
        if (a.roll(p)) { a.kill(c.e, c.stage < 2 ? .4 : 1); a.scare(c.e, 40); const first = !c.F.firstBig; c.F.firstBig = 1; a.log(first ? 'Brought down an Edmontosaurus at the edge of the herd. Your first big kill.' : 'Took an Edmontosaurus from the herd.'); return { text: ['You pick the one that lags. The herd bellows and surges away, and for a moment it is only you and it.', c.stage < 2 ? 'It is a calf, and it is enough.' : 'It goes down hard in a spray of mud.'], note: first ? 'Your first big kill.' : null }; }
        a.scare(c.e, 40);
        if (a.roll(.45)) { a.hurt(c.stage < 2 ? 22 : 14, 'trampled by an Edmontosaurus herd', a.roll(.4) ? 'limp' : null); return { text: ['The herd turns as one. A wall of legs and bellowing comes down on you, and you are kicked, rolled and stepped on.'], note: 'Herds are not prey. Single animals are.' }; }
        return { text: ['They close ranks before you get close. The calves vanish behind a wall of adults.'] }; } },
    { t: 'Follow them at a distance', d: 'Learn their habits',
      run: (c, a) => { a.trait('wary'); a.calm(c.e, 60); a.advance(45); if (!c.F.knowsHerd) a.log('Shadowed an Edmontosaurus herd and learned its habits.'); c.F.knowsHerd = 1; return { text: ['You trail them for hours. You learn which ones lag, where they drink at dusk, and which old female sounds the alarm.'], note: 'You know this herd now.' }; } },
    { t: 'Leave them', run: (c, a) => { a.calm(c.e, 40); return { text: ['You let the herd go by.'] }; } }
  ] });

E({ id: 'trike', trig: 'approach', sp: ['trike'], prompt: () => 'Circle the Triceratops',
  text: c => ['The Triceratops swings its head to keep its horns pointed at you. Its frill flushes. It does not run. It has never needed to.'],
  choices: [
    { t: 'Test it from the side', d: 'Look for an opening behind the horns', need: atLeast(2),
      run: (c, a) => { a.trait('bold');
        if (a.roll(c.stage === 3 ? .38 : .12)) { a.kill(c.e); a.log('Killed a Triceratops.'); return { text: ['You feint, and feint again, until it turns too far. You bite down behind the frill with everything you have.'], note: 'Few tyrannosaurs ever do that.' }; }
        a.hurt(c.stage === 3 ? 28 : 45, 'gored by a Triceratops', 'flank'); a.scare(c.e, 1); a.calm(c.e, 90); return { text: ['It pivots faster than anything that size should. A horn opens your side.'], note: 'That wound will scar.' }; } },
    { t: 'Watch it from a distance', run: (c, a) => { a.trait('wary'); a.calm(c.e, 60); return { text: ['You watch it graze, horns always toward you, until it loses interest in you.'] }; } },
    { t: 'Leave it', run: (c, a) => { a.calm(c.e, 60); return { text: ['You leave it alone.'] }; } }
  ] });

E({ id: 'ankylo', trig: 'approach', sp: ['ankylo'], prompt: () => 'Test the Ankylosaurus',
  text: () => ['An Ankylosaurus crops ferns, low and wide, armoured like a riverbank of stones. Its tail club sways gently. Gently, for now.'],
  choices: [
    { t: 'Bite at its flank', d: 'Somewhere under the armour',
      run: (c, a) => { a.trait('bold');
        if (a.roll(c.stage === 3 ? .2 : .06)) { a.kill(c.e); a.log('Flipped and killed an Ankylosaurus.'); return { text: ['You get your jaws under its edge and heave. It rolls, and its soft belly is open to the sky.'] }; }
        a.hurt(c.stage >= 2 ? 22 : 30, 'clubbed by an Ankylosaurus', 'limp'); a.calm(c.e, 90); return { text: ['Your teeth skid off bone plates. Then the club comes round and takes your leg out from under you.'], note: 'You are limping now.' }; } },
    { t: 'Leave it', run: (c, a) => { a.calm(c.e, 90); return { text: ['Some animals are not food.'] }; } }
  ] });

E({ id: 'pachy', trig: 'approach', sp: ['pachy'], prompt: () => 'Watch the Pachycephalosaurus',
  text: () => ['Two Pachycephalosaurus face each other on the slope. They lower their domed heads and slam together with a crack you feel in your teeth.'],
  choices: [
    { t: 'Rush them while they are distracted', need: atLeast(1),
      run: (c, a) => { a.trait('bold'); a.tire(30);
        if (a.roll(.25 + c.stage * .15)) { a.kill(c.e); a.log('Caught a Pachycephalosaurus mid-fight.'); return { text: ['Neither sees you until it is too late for one of them.'] }; }
        a.scare(c.e, 30); if (a.roll(.4)) { a.hurt(9, 'butted by a Pachycephalosaurus'); return { text: ['One turns that dome on you instead. It is like being hit by a falling stone.'] }; }
        return { text: ['They scatter up the slope.'] }; } },
    { t: 'Watch them', run: (c, a) => { a.trait('wary'); a.calm(c.e, 60); return { text: ['They clash again and again until one gives way and trots off, shaking its head.'] }; } }
  ] });

/* ---------------- carcasses and scavenging ---------------- */
E({ id: 'carcass_raptors', trig: 'approach', sp: ['carcass'], prio: 3, when: c => !!c.near('raptor', 170) && c.e.meat > 20,
  prompt: () => 'Push in on the raptors\' carcass',
  text: c => ['Acheroraptors are tearing at the ' + c.e.label.toLowerCase() + '. They lift bloody snouts and watch you, feathers raised.'],
  choices: [
    { t: 'Roar them off', d: 'Make yourself the biggest thing here', need: atLeast(2),
      run: (c, a) => { a.trait('bold'); a.scare(c.near('raptor', 200), 40); return { text: ['You lower your head and let the sound out. They scatter like birds.'], note: 'They will think twice about you now.' }; } },
    { t: 'Shoulder in and grab a share', need: c => c.stage >= 2 ? 'No need to fight for it' : null,
      run: (c, a) => { a.trait('bold');
        if (a.roll(.3 + c.stage * .2)) { a.eat(18); a.scare(c.near('raptor', 200), 20); return { text: ['You barge in, snapping. They give way just long enough for you to tear away a mouthful.'] }; }
        a.hurt(16, 'raked by raptors', 'flank'); return { text: ['They do not give way. Hooked claws open your flank and you retreat with nothing.'], note: 'That wound will scar.' }; } },
    { t: 'Wait for scraps', run: (c, a) => { a.trait('wary'); a.advance(60); a.eat(8); return { text: ['You wait at the edge until they are gorged and gone, then pick at what is left.'] }; } },
    { t: 'Leave it', run: () => ({ text: ['Not worth the claws.'] }) }
  ] });

E({ id: 'rival_carcass', trig: 'approach', sp: ['carcass'], prio: 4, cool: 60, when: c => !!c.near('rival', 220) && c.e.meat > 20,
  prompt: () => 'Face the rival at the carcass',
  text: c => ['The young tyrannosaur with the notched jaw is already feeding. It stops and stares at you over the ' + c.e.label.toLowerCase() + '.',
    c.F.rival > 0 ? 'It has shared with you before.' : c.F.rival < 0 ? 'It remembers you, and not kindly.' : 'You have seen it before, always at the edge of things.'],
  choices: [
    { t: 'Stand tall and rumble', d: 'This is yours',
      run: (c, a) => { a.trait('bold'); const r = c.near('rival', 400); if (!r) return { text: ['The rival has already slipped away.'] };
        if (a.roll(c.size > c.len(r) * .95 ? .7 : .35)) { c.F.rival = (c.F.rival || 0) - 1; a.scare(r, 60); a.log('Drove the notched-jaw rival off a carcass.'); return { text: ['You puff up and let the rumble build until the ground hums. The rival backs off, head low.'], note: 'The rival will remember that.' }; }
        c.F.rival = (c.F.rival || 0) - 1; a.hurt(14, 'bitten by the rival', 'jaw'); return { text: ['It does not back down. Jaws lock, heads twist, and you come away bleeding from the face.'], note: 'The rival will remember that.' }; } },
    { t: 'Lower your head and feed beside it', d: 'Share',
      run: (c, a) => { a.trait('wary'); c.F.rival = (c.F.rival || 0) + 1; a.eat(14); a.log('Shared a carcass with the notched-jaw rival.'); return { text: ['You approach slowly, head low, and begin to feed at the far end. After a long stare, so does it.'], note: 'The rival will remember that.' }; } },
    { t: 'Back away', run: () => ({ text: ['You leave it to the rival.'] }) }
  ] });

/* ---------------- kin ---------------- */
E({ id: 'mother_follow', trig: 'approach', tag: 'mother', prompt: () => 'Follow your mother',
  text: () => ['Your mother stands in the ferns, head high, nostrils working. She is listening to something you cannot hear yet.'],
  choices: [
    { t: 'Follow her hunt', d: 'Watch how she does it', need: c => c.F.watchedHunt ? 'You have already learned this' : null,
      run: (c, a) => { c.F.watchedHunt = 1; a.advance(90); const m = c.e; a.carcass(m.x + 40, m.y + 30, 140, 'Thescelosaurus carcass'); a.log('Watched your mother hunt, and learned to wait for the wind.'); return { text: ['She moves only when the wind moves the ferns. You copy her. When she strikes, she strikes once.', 'She leaves the kill for you to tear at.'], note: 'You learned to stalk.' }; } },
    { t: 'Rest in her shadow', run: (c, a) => { a.heal(12); a.advance(60); return { text: ['You sleep in the shade of her body. Nothing comes near.'] }; } }
  ] });

E({ id: 'sibling', trig: 'approach', tag: 'sibling', cool: 90, prompt: () => 'Go to your sibling',
  text: c => ['Your sibling ' + (c.F.bond >= 3 ? 'is never more than a few strides from you now.' : 'watches you, then looks away.')],
  choices: [
    { t: 'Rest together', run: (c, a) => { a.heal(10); c.F.bond = (c.F.bond || 0) + 1; a.advance(40); return { text: ['You lie down side by side in the ferns. Its breathing slows to match yours.'] }; } },
    { t: 'Play-fight', d: 'Practice for real fights', run: (c, a) => { a.trait('bold'); a.tire(25); c.F.bond = (c.F.bond || 0) + 1; c.F.sparred = (c.F.sparred || 0) + 1; return { text: ['You lunge, it dodges. Jaws clack on air. You both come away panting and a little better at this.'] }; } }
  ] });

E({ id: 'mother_leaves', trig: 'state', once: 1, prio: 5, when: c => c.mom && c.day >= 2 && c.tod === 'dawn' && c.F.motherFate === 'leave',
  text: () => ['At dawn your mother stands, stretches, and walks away. She does not look back.', 'You follow a few strides. She turns and snaps at the air in front of your face.'],
  choices: [
    { t: 'Follow her anyway', run: (c, a) => { a.hurt(6, 'bitten by your own mother'); a.leave(c.mom); a.log('Your mother left on day ' + c.day + '. You followed until she bit you.'); c.F.motherGone = 1; return { text: ['She bites you this time. Not hard. Hard enough. You stop, and watch her go.'], note: 'You are on your own now.' }; } },
    { t: 'Stay where you are', run: (c, a) => { a.leave(c.mom); a.log('Your mother left on day ' + c.day + ' and did not come back.'); c.F.motherGone = 1; return { text: ['You stay. The ferns close behind her, and the sound of her steps fades into insects and wind.'], note: 'You are on your own now.' }; } }
  ] });

E({ id: 'mother_stranger', trig: 'state', once: 1, prio: 6, timer: 6, when: c => c.mom && c.day >= 2 && c.tod === 'dusk' && c.F.motherFate === 'stranger',
  setup: (c, a) => { const m = c.mom; const s = c.near('stranger', 99999); if (s) { s.x = m.x - 260; s.y = m.y; a.calm(s, 150); } },
  text: () => ['A stranger walks out of the trees: a full-grown tyrannosaur, heavier than your mother, one eye milky from an old bite.', 'It does not roar. It walks toward your mother with its head low, and she turns to face it.'],
  choices: [
    { t: 'Run for the trees', run: (c, a) => { a.trait('wary'); c.F.motherGone = 1; a.leave(c.mom); a.log('The milky-eyed stranger drove your mother away on day ' + c.day + '. You ran.'); return { text: ['You run. Behind you there is a crack of jaws and a scream that is not a roar. When you creep back at dawn, she is gone.'], note: 'You are on your own now.' }; } },
    { t: 'Stay close behind her', d: 'Stand with her', run: (c, a) => { a.trait('bold'); c.F.motherGone = 1; a.hurt(18, 'caught in a fight between giants', 'flank'); a.leave(c.mom); c.F.strangerKnows = 1; a.log('You stood with your mother against the milky-eyed stranger on day ' + c.day + '. She lost, and left.'); return { text: ['She fights, and she loses. The stranger\'s tail catches you as she staggers away into the dark.', 'The stranger looks at you for a long moment with its good eye. Then it goes back to her kill.'], note: 'The stranger has seen you.' }; } },
    { t: 'Flatten yourself in the ferns', run: (c, a) => { a.trait('wary'); c.F.motherGone = 1; a.leave(c.mom); a.log('You hid while the milky-eyed stranger drove your mother away on day ' + c.day + '.'); return { text: ['You lie flat and watch through the fronds. The fight is short. Your mother limps into the dark, bleeding, and does not come back.'], note: 'You are on your own now.' }; } }
  ],
  timeout: (c, a) => { c.F.motherGone = 1; a.leave(c.mom); a.log('The milky-eyed stranger drove your mother away on day ' + c.day + '.'); return { text: ['You freeze in the open. The giants ignore you. The fight is short, and your mother is driven off into the dark.'], note: 'You are on your own now.' }; } });

E({ id: 'night_alone', trig: 'state', once: 1, prio: 3, when: c => c.F.motherGone && c.night,
  text: c => ['Your first night without your mother. Every sound in the dark is something that eats things your size.' + (c.sib ? ' Your sibling presses against you.' : '')],
  choices: [
    { t: 'Curl up deep in cover', need: c => c.cover >= .5 ? null : 'Needs cover nearby', run: (c, a) => { a.trait('wary'); a.heal(8); return { text: ['You fold yourself into the densest ferns you can find and do not move until the sky greys.'] }; } },
    { t: 'Call out for her', d: 'A low, closed-mouth boom', run: (c, a) => { a.trait('bold'); if (a.roll(.45)) { a.spawn('raptor', { near: 300, hunt: 1 }); return { text: ['You call. No answer comes. But something in the dark heard you.'], note: 'Something is coming.' }; } return { text: ['You call, and call. No answer comes.'] }; } },
    { t: 'Keep moving', run: () => ({ text: ['You walk through the night, because stopping feels worse.'] }) }
  ] });

E({ id: 'sibling_lost', trig: 'state', once: 1, prio: 4, when: c => c.F.sibAlive && c.sibFar,
  text: () => ['You realise you have not heard your sibling for a long time. You turn back. The ferns are empty.'],
  choices: [{ t: 'Call for it', run: (c, a) => { c.F.sibAlive = 0; a.remove(c.near('sibling', 99999)); a.log('You lost your sibling on day ' + c.day + '. It never answered.'); return { text: ['You call until your throat aches. Nothing answers.'], note: 'You went too far, too fast.' }; } }] });

/* ---------------- forced encounters ---------------- */
const loseSibling = (c, a, how) => { if (c.sib && a.roll(.45)) { c.F.sibAlive = 0; a.remove(c.sib); a.log('Your sibling was taken by ' + how + ' on day ' + c.day + '.'); return ' In the chaos, your sibling is dragged into the dark.'; } return ''; };

E({ id: 'raptors', trig: 'noticed', sp: ['raptor'], timer: 6, prio: 5,
  text: c => [c.night ? 'Eyes in the dark, low to the ground, three pairs, then four. Acheroraptors.' : 'Feathered shapes flicker between the trunks: an Acheroraptor pack, fanning out around you.',
    c.p.hidden ? 'You are in deep cover. They are casting about for your scent.' : 'You are in the open.',
    ...(c.sib ? ['Your sibling is beside you, rigid.'] : [])],
  choices: [
    { t: 'Freeze', d: 'Become part of the ferns',
      run: (c, a) => { a.trait('wary'); if (a.roll(c.p.hidden ? .75 : .2)) { a.calm(c.e, 60); a.scare(c.e, 30); return { text: ['They pass close enough that you smell them. Then they are gone.'] }; }
        a.hurt([38, 22, 10, 4][c.stage], 'killed by Acheroraptors', 'flank'); a.scare(c.e, 30); return { text: ['They find you anyway. Hooked claws, snapping jaws, and then they melt away as suddenly as they came.' + loseSibling(c, a, 'raptors')] }; } },
    { t: 'Run', d: 'Costs stamina', need: c => c.p.sta < 20 ? 'Too tired' : null,
      run: (c, a) => { a.tire(45); if (a.roll(.3 + c.p.sta / 200 + c.stage * .1 - (c.limp ? .25 : 0))) { a.calm(c.e, 60); return { text: ['You run flat out, crashing through the undergrowth, and they let you go.'] }; }
        a.hurt([32, 18, 10, 4][c.stage], 'run down by Acheroraptors', 'limp'); a.calm(c.e, 60); return { text: ['They are faster. One hits your leg, and you go down rolling before you shake it off.' + loseSibling(c, a, 'raptors')] }; } },
    { t: 'Turn and fight', d: 'Make them pay for it',
      run: (c, a) => { a.trait('bold'); const odds = [.08, .38, .75, .95][c.stage] + (c.sib ? .15 : 0) + (c.F.sparred ? .05 : 0);
        if (a.roll(odds)) { a.kill(c.e); a.scare(c.near('raptor', 300), 60); a.log('Killed an Acheroraptor that came for you' + (c.sib ? ', side by side with your sibling.' : '.')); return { text: ['You spin and bite. One of them does not get back up. The rest scatter.'], note: 'They will think twice about you now.' }; }
        a.hurt([45, 26, 14, 6][c.stage], 'killed by Acheroraptors', 'flank'); a.scare(c.e, 40); return { text: ['There are too many of them. You give as good as you can, and it is not enough.' + loseSibling(c, a, 'raptors')] }; } },
    { t: 'Back into the water', need: c => c.wet ? null : 'No water close by',
      run: (c, a) => { a.calm(c.e, 60); if (a.roll(.18)) { a.hurt(20, 'taken by a crocodilian'); return { text: ['The raptors will not follow you into the river. Something else in the river does not mind at all.'] }; } return { text: ['You wade out chest-deep. The pack paces the bank, then gives up.'] }; } }
  ],
  timeout: (c, a) => { a.hurt([40, 24, 12, 5][c.stage], 'killed by Acheroraptors', 'flank'); a.scare(c.e, 30); return { text: ['You hesitate, and they decide for you.' + loseSibling(c, a, 'raptors')] }; } });

E({ id: 'croc', trig: 'drink', timer: 4, prio: 6,
  text: () => ['You lower your head to drink. The water is brown and still. Too still. A shape like a log is a log no longer.'],
  choices: [
    { t: 'Throw yourself backwards', run: (c, a) => { if (a.roll(.72 - (c.limp ? .2 : 0) + c.stage * .05)) { a.calm(c.e, 40); return { text: ['Jaws close on the place your head just was. You scramble up the bank, heart hammering.'], note: 'Drink where the water is clear.' }; }
      a.hurt([60, 38, 24, 14][c.stage], 'taken by a crocodilian at the water\'s edge', 'limp'); a.calm(c.e, 60); return { text: ['It gets your leg. It rolls. You thrash free somehow, and drag yourself out of the water.'] }; } },
    { t: 'Snap at its snout', need: atLeast(2), run: (c, a) => { a.trait('bold'); a.scare(c.e, 60); if (a.roll(.6)) return { text: ['You bite first. It sinks away and does not come back.'] }; a.hurt(20, 'taken by a crocodilian', 'jaw'); return { text: ['You bite. It bites back harder.'] }; } }
  ],
  timeout: (c, a) => { a.hurt([60, 38, 24, 14][c.stage], 'taken by a crocodilian at the water\'s edge', 'limp'); a.calm(c.e, 60); return { text: ['You freeze. The water explodes.'] }; } });

E({ id: 'trike_charge', trig: 'noticed', sp: ['trike'], timer: 4, prio: 5,
  text: () => ['The Triceratops lowers its head. Then it charges.'],
  choices: [
    { t: 'Dodge sideways', run: (c, a) => { if (a.roll(.65 - (c.limp ? .25 : 0))) { a.calm(c.e, 60); return { text: ['It thunders past close enough to feel the wind of it.'] }; } a.hurt(30, 'gored by a Triceratops', 'flank'); a.calm(c.e, 60); return { text: ['A horn catches you and throws you.'] }; } },
    { t: 'Run', need: c => c.p.sta < 20 ? 'Too tired' : null, run: (c, a) => { a.tire(40); a.calm(c.e, 60); if (a.roll(.55)) return { text: ['It chases you twenty strides, then stops, satisfied.'] }; a.hurt(22, 'gored by a Triceratops'); return { text: ['It is faster over short ground than you ever imagined.'] }; } }
  ],
  timeout: (c, a) => { a.hurt(34, 'gored by a Triceratops', 'flank'); a.calm(c.e, 60); return { text: ['You freeze. It does not.'] }; } });

E({ id: 'stranger_notice', trig: 'noticed', tag: 'stranger', timer: 5, prio: 6, cool: 120, when: c => c.stage < 3,
  text: c => ['The milky-eyed stranger has seen you. ' + (c.F.strangerKnows ? 'It knows you.' : 'It has never seen you before.') + ' It turns its good eye toward you and walks closer.'],
  choices: [
    { t: 'Lower your head and back away', run: (c, a) => { a.trait('wary'); a.calm(c.e, 120); if (!c.F.metStranger) a.log('Met the milky-eyed stranger on day ' + c.day + ' and backed away.'); c.F.metStranger = 1; return { text: ['You lower yourself and edge away. It watches you go. You are not worth the trouble, yet.'] }; } },
    { t: 'Run', need: c => c.p.sta < 20 ? 'Too tired' : null, run: (c, a) => { a.tire(40); a.calm(c.e, 120); c.F.metStranger = 1; return { text: ['You run. It does not bother to follow.'] }; } },
    { t: 'Hold your ground', run: (c, a) => { a.trait('bold'); c.F.strangerKnows = 1; a.calm(c.e, 120); a.hurt([70, 45, 24, 10][c.stage], 'killed by the milky-eyed stranger', 'flank'); a.log('Stood up to the milky-eyed stranger on day ' + c.day + ', and paid for it.'); return { text: ['It barely seems to try. One swing of that head and you are in the dirt, bleeding.'], note: 'The stranger will remember you.' }; } }
  ],
  timeout: (c, a) => { a.calm(c.e, 120); c.F.metStranger = 1; return { text: ['You freeze. It looms over you, sniffs once, and moves on.'] }; } });

E({ id: 'rival_ambush', trig: 'noticed', tag: 'rival', timer: 5, prio: 5, when: c => (c.F.rival || 0) < 0 && c.p.hp < 55,
  text: () => ['The notched-jaw rival has been following you. It smells the blood on you, and it is not here to share.'],
  choices: [
    { t: 'Fight', run: (c, a) => { a.trait('bold'); if (a.roll(.35 + (c.size > c.len(c.e) ? .25 : 0) + (c.sib ? .1 : 0))) { a.kill(c.e); c.F.rivalDead = 1; a.log('Killed the notched-jaw rival when it came for you on day ' + c.day + '.'); return { text: ['Weak as you are, you are fiercer. When it is over, only one of you walks away.'] }; } a.hurt(26, 'killed by the notched-jaw rival', 'jaw'); a.scare(c.e, 1); a.calm(c.e, 90); return { text: ['It tears at your face and drives you off.'] }; } },
    { t: 'Flee', need: c => c.p.sta < 20 ? 'Too tired' : null, run: (c, a) => { a.tire(40); a.calm(c.e, 90); return { text: ['You run, and it lets you go. For now.'] }; } }
  ],
  timeout: (c, a) => { a.hurt(30, 'killed by the notched-jaw rival'); a.calm(c.e, 90); return { text: ['It hits you before you decide.'] }; } });

/* ---------------- places ---------------- */
E({ id: 'place_overlook', trig: 'place', place: 'overlook', once: 1,
  text: () => ['You climb onto the high ground. The whole floodplain opens below you: forest, rivers like dropped vines, and far to the east, a silver line that never ends. The seaway.'],
  choices: [{ t: 'Look out over the land', run: (c, a) => { a.reveal(70); a.log('Climbed the high ground and saw the whole land.'); return { text: ['You stand there until the wind changes. You will remember the shape of it.'], note: 'Your map has grown.' }; } }] });

E({ id: 'place_bones', trig: 'place', place: 'bones', once: 1,
  text: () => ['The flats here are white with old bones: a herd that died together, in a drought or a flood, years ago. Things still come here to gnaw.'],
  choices: [
    { t: 'Crack bones for marrow', run: (c, a) => { a.eat(18); if (a.roll(.3)) { a.hurt(4, 'a splintered bone', 'jaw'); return { text: ['There is marrow in the bigger bones. A splinter jams into your gum.'] }; } return { text: ['There is still marrow in the bigger bones.'] }; } },
    { t: 'Move on', run: () => ({ text: ['It smells of death and nothing else.'] }) }
  ] });

E({ id: 'place_shore', trig: 'place', place: 'shore', once: 1,
  text: () => ['The land ends. Grey water stretches to the edge of the sky, heaving and hissing on the sand. Dead ammonites roll in the surf, coiled shells big as your head.'],
  choices: [{ t: 'Pick through the tideline', run: (c, a) => { a.eat(10); a.reveal(25); a.log('Reached the edge of the seaway.'); return { text: ['Most of it is shell. Some of it is food.'], note: 'You have walked to the edge of the world.' }; } }] });

E({ id: 'place_burned', trig: 'place', place: 'burned', once: 1,
  text: () => ['Lightning burned this stand of conifers. The trunks are black spikes. Green shoots push up through the ash, and the herbivores have found them.'],
  choices: [{ t: 'Walk through the ash', run: (c, a) => { a.log('Crossed the burned stand.'); a.spawn('edmonto', { near: 260 }); return { text: ['Ash puffs around your feet. Somewhere ahead, a herd is honking.'] }; } }] });

E({ id: 'place_den', trig: 'place', place: 'den', once: 1, timer: 6,
  text: c => ['The thicket stinks of raptor: droppings, feathers, a gnawed skull. This is where the pack sleeps.' + (c.night ? ' And they are awake.' : '')],
  choices: [
    { t: 'Back out quietly', run: (c, a) => { a.trait('wary'); return { text: ['You retreat the way you came, placing every foot with care.'] }; } },
    { t: 'Mark it as yours', d: 'Scent and a low call', need: atLeast(2), run: (c, a) => { a.trait('bold'); c.F.denClaimed = 1; a.scare(c.near('raptor', 900), 60); a.log('Claimed the raptor thicket. The pack moved on.'); return { text: ['You rub your flank on the trunks and let a long boom roll out. By morning the pack has gone.'] }; } },
    { t: 'Push through it', run: (c, a) => { a.trait('bold'); a.spawn('raptor', { near: 200, hunt: 1 }); return { text: ['You crash on through. Behind you, the thicket starts to rustle.'], note: 'Something is coming.' }; } }
  ] });

E({ id: 'place_nest', trig: 'place', place: 'nest', once: 1, when: c => c.day >= 3,
  text: c => ['You come back to the place you hatched. The nest is a ring of trampled ferns now, a few shell fragments bleached white.' + (c.F.motherGone ? ' Nothing of your mother remains, not even her smell.' : '')],
  choices: [{ t: 'Sleep here one more time', run: (c, a) => { a.heal(14); a.advance(60); a.log('Went back to the nest on day ' + c.day + '.'); return { text: ['You sleep in the hollow. It is far too small for you now.'] }; } }, { t: 'Move on', run: () => ({ text: ['You do not stay.'] }) }] });

E({ id: 'place_swamp', trig: 'place', place: 'swamp', once: 1,
  text: () => ['Dead trees stand knee-deep in black water. Insects whine. Something big moves under the duckweed.'],
  choices: [{ t: 'Wade through', run: (c, a) => { a.drink(30); if (a.roll(.3)) { a.hurt(15, 'taken by a crocodilian in the swamp'); return { text: ['Halfway across, something bumps your leg, hard. You do not stop to find out what.'] }; } return { text: ['You wade through, drinking as you go.'] }; } }, { t: 'Go around', run: () => ({ text: ['You skirt the edge.'] }) }] });

/* ---------------- the body and the world ---------------- */
E({ id: 'starving', trig: 'state', cool: 120, prio: 3, when: c => c.p.food < 12,
  text: () => ['Hunger has become a sound in your head. Everything smells like food. Most of it is not.'],
  choices: [
    { t: 'Eat whatever you can find', d: 'Old carrion, insects, anything', run: (c, a) => { a.eat(14); if (a.roll(.35)) { a.hurt(6, 'sickened by rotten meat', 'infection'); return { text: ['You eat something long dead. Your gut cramps all night.'] }; } return { text: ['Beetles, a dead lizard, the scraps of something else\'s kill. It is enough to keep going.'] }; } },
    { t: 'Search for a nest of eggs', run: (c, a) => { a.advance(60); if (a.roll(.45)) { a.eat(26); a.log('Raided a nest of eggs when you were starving.'); return { text: ['You find a scraped hollow with a clutch of eggs, the parent nowhere near.'] }; } return { text: ['You search for hours and find nothing.'] }; } },
    { t: 'Keep hunting', run: () => ({ text: ['You keep moving. Something will turn up. It has to.'] }) }
  ] });

E({ id: 'infection', trig: 'state', once: 1, prio: 3, when: c => c.p.wounds.length > 0 && !c.p.wounds.includes('infection') && c.day >= 2 && c.rand() < .02,
  text: () => ['One of your wounds has started to smell wrong. It is hot to the touch and flies follow you.'],
  choices: [
    { t: 'Rest by water and lick it clean', need: c => c.wet ? null : 'Needs water close by', run: (c, a) => { a.advance(120); a.heal(10); return { text: ['You lie by the water for a day, licking the wound clean. The heat goes out of it.'], note: 'It will scar, but it will close.' }; } },
    { t: 'Ignore it', run: (c, a) => { a.wound('infection'); a.log('A wound turned bad on day ' + c.day + '.'); return { text: ['You keep moving. It keeps getting worse.'], note: 'The infection is draining you.' }; } }
  ] });

E({ id: 'infection_cure', trig: 'state', cool: 60, prio: 2, when: c => c.p.wounds.includes('infection') && c.wet && c.p.food > 30,
  text: () => ['You are by water, and your belly is full enough to rest. The infected wound throbs.'],
  choices: [{ t: 'Rest and tend it', run: (c, a) => { a.advance(120); a.cure('infection'); a.log('Rested by water until the infection broke.'); return { text: ['A long day of lying still. The fever breaks.'], note: 'The infection is gone.' }; } }, { t: 'Not now', run: () => ({ text: ['Later.'] }) }] });

E({ id: 'storm', trig: 'state', cool: 400, prio: 2, when: c => c.F.stormDay === c.day && c.tod === 'day' && !c.F['storm' + c.day],
  text: () => ['The sky goes green-black. Thunder walks across the floodplain, then rain comes down so hard you cannot see your own tail.'],
  choices: [
    { t: 'Shelter under the conifers', need: c => c.biome === 'forest' || c.cover >= .5 ? null : 'Needs cover nearby', run: (c, a) => { c.F['storm' + c.day] = 1; a.storm(70); a.heal(6); a.drink(40); return { text: ['You wait it out under the dripping canopy.'] }; } },
    { t: 'Hunt under cover of the rain', d: 'It hides your scent and your steps', run: (c, a) => { c.F['storm' + c.day] = 1; a.trait('bold'); a.storm(70); a.drink(40); c.F.stormHunt = 1; return { text: ['The rain hides everything: your smell, your footsteps, your shape. Prey will not see you coming.'], note: 'For a while, you are nearly invisible.' }; } }
  ] });

E({ id: 'drought', trig: 'state', once: 1, prio: 4, when: c => c.day >= 4,
  text: () => ['The rains have stopped. Day by day the rivers shrink back from their banks, leaving cracked mud. The herds begin to drift toward the deepest water.'],
  choices: [
    { t: 'Follow the herds to deep water', run: (c, a) => { c.F.drought = 1; a.reveal(0, 'pool'); a.log('The drought began on day ' + c.day + '.'); return { text: ['Where the herds go, the water is. And where the water is, so is everything that hunts.'], note: 'The deep pool is marked on your map.' }; } },
    { t: 'Stay in your own range', run: (c, a) => { c.F.drought = 1; a.log('The drought began on day ' + c.day + '.'); return { text: ['You know this land. You will find water.'] }; } }
  ] });

E({ id: 'subadult', trig: 'state', once: 1, prio: 4, when: c => c.stage >= 2,
  text: () => ['Something has changed. You are heavier now, your legs thicker, your skull deep. When you breathe out, the ferns tremble. Raptors watch you from further off.'],
  choices: [
    { t: 'Let out your first real call', d: 'Everything will hear it', run: (c, a) => { a.trait('bold'); c.F.strangerKnows = 1; a.log('Called out as a subadult for the first time on day ' + c.day + '.'); return { text: ['A boom rolls out of you, deep enough to feel in the ground. Far away, something answers.'], note: 'The stranger has heard you.' }; } },
    { t: 'Stay quiet', run: (c, a) => { a.trait('wary'); a.log('Became a subadult on day ' + c.day + '.'); return { text: ['You keep it in. No need to tell the land yet.'] }; } }
  ] });

E({ id: 'grown', trig: 'state', once: 1, prio: 9, when: c => c.stage >= 3,
  text: c => ['You are fully grown. Nothing on this floodplain hunts you now.', c.F.strangerDead ? 'The old stranger is gone. This land has no master.' : 'Nothing except the milky-eyed stranger, whose range overlaps yours. One of you will have to give way.'],
  choices: [
    { t: 'Challenge the stranger', need: c => c.F.strangerDead ? 'The stranger is gone' : null,
      run: (c, a) => { a.trait('bold'); const odds = .35 + (c.p.hp / 300) + c.p.bold * .02 - c.p.wounds.length * .06 + (c.F.strangerOld ? .2 : 0);
        if (a.roll(odds)) { c.F.strangerDead = 1; a.log('Fought the milky-eyed stranger and won.'); a.end('territory'); return { text: ['It is the hardest fight of your life. When it ends, the old stranger lies in the ferns, and the land is yours.'] }; }
        a.hurt(60, 'killed by the milky-eyed stranger'); if (c.p.hp > 0) { a.log('Fought the milky-eyed stranger and lost. You left its range forever.'); a.end('wanderer'); return { text: ['It is older, and it knows tricks you have never seen. You limp away, beaten.'] }; } return { text: ['It is older, and it knows tricks you have never seen.'] }; } },
    { t: 'Leave this land', d: 'Walk until you find your own', need: c => c.F.strangerDead ? 'No need' : null, run: (c, a) => { a.log('Walked away to find a land of your own.'); a.end('wanderer'); return { text: ['You turn your back on the only land you have ever known, and walk.'] }; } },
    { t: 'Claim the empty land', need: c => c.F.strangerDead ? null : 'The stranger still rules here', run: (c, a) => { a.end('inheritor'); return { text: ['You walk the land that was the stranger\'s, booming at dawn. No one answers.'] }; } }
  ] });

const ENDINGS = {
  territory: { title: 'The land is yours', text: 'You lived to see yourself the largest thing on the floodplain.' },
  wanderer: { title: 'Wanderer', text: 'You grew up, and you walked on. Somewhere beyond the hills, a land of your own is waiting.' },
  inheritor: { title: 'Inheritor', text: 'You outlived the old giant. This land is yours, and one day, so will be its young.' }
};

if (typeof module !== 'undefined') module.exports = { EVENTS, ENDINGS };
