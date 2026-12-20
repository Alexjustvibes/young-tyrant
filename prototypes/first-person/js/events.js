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
const noRun = c => c.broken ? 'Your leg is broken' : c.p.sta < 20 ? 'Too tired' : null;
const momNeed = c => c.momClose ? null : 'She is too far away to hear';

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
E({ id: 'mother_follow', trig: 'approach', tag: 'mother', when: c => !c.nest, prompt: () => 'Follow your mother',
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

E({ id: 'mother_leaves', trig: 'state', once: 1, prio: 5, when: c => c.mom && c.tod === 'dawn' && c.F.motherFate === 'leave',
  text: c => ['At dawn your mother stands, stretches, and walks away. ' + (c.mbond >= 4 ? 'At the treeline she stops and looks back at you, longer than she needs to. Then she goes on.' : 'She does not look back.'), 'You follow a few strides. She turns and snaps at the air in front of your face.'],
  choices: [
    { t: 'Follow her anyway', run: (c, a) => { a.hurt(6, 'bitten by your own mother'); a.leave(c.mom); a.momGone('leave'); a.log('Your mother left on day ' + c.day + '. You followed until she bit you.'); return { text: ['She bites you this time. Not hard. Hard enough. You stop, and watch her go.'], note: 'You are on your own now.' }; } },
    { t: 'Call after her', d: 'High and thin',
      run: (c, a) => { a.trait('bold'); c.F.momAnswered = a.roll(.45 + c.mbond * .08) ? 1 : 0; a.leave(c.mom); a.momGone('leave'); a.log('Your mother left on day ' + c.day + '. You called after her' + (c.F.momAnswered ? ', and once, she answered.' : '. She did not answer.'));
        return { text: c.F.momAnswered ? ['You call after her until the ferns stop moving. Far off, once, a deep boom answers. Then nothing.'] : ['You call after her until your throat aches. She does not answer.'], note: 'You are on your own now.' }; } },
    { t: 'Stay where you are', run: (c, a) => { a.leave(c.mom); a.momGone('leave'); a.log('Your mother left on day ' + c.day + ' and did not come back.'); return { text: ['You stay. The ferns close behind her, and the sound of her steps fades into insects and wind.'], note: 'You are on your own now.' }; } }
  ] });

E({ id: 'mother_stranger', trig: 'state', once: 1, prio: 6, timer: 6, when: c => c.mom && c.tod === 'dusk' && c.F.motherFate === 'stranger',
  setup: (c, a) => { const m = c.mom; const s = c.near('stranger', 99999); if (s) { s.x = m.x - 260; s.y = m.y; a.calm(s, 150); } },
  text: () => ['A stranger walks out of the trees: a full-grown tyrannosaur, heavier than your mother, one eye milky from an old bite.', 'It does not roar. It walks toward your mother with its head low, and she turns to face it.'],
  choices: [
    { t: 'Run for the trees', run: (c, a) => { a.trait('wary'); a.momGone('stranger'); a.leave(c.mom); a.log('The milky-eyed stranger drove your mother away on day ' + c.day + '. You ran.'); return { text: ['You run. Behind you there is a crack of jaws and a scream that is not a roar. When you creep back at dawn, she is gone.'], note: 'You are on your own now.' }; } },
    { t: 'Stay close behind her', d: 'Stand with her', run: (c, a) => { a.trait('bold'); a.momGone('stranger'); a.hurt(18, 'caught in a fight between giants', 'flank'); a.leave(c.mom); c.F.strangerKnows = 1; a.log('You stood with your mother against the milky-eyed stranger on day ' + c.day + '. She lost, and left.'); return { text: ['She fights, and she loses. The stranger\'s tail catches you as she staggers away into the dark.', 'The stranger looks at you for a long moment with its good eye. Then it goes back to her kill.'], note: 'The stranger has seen you.' }; } },
    { t: 'Flatten yourself in the ferns', run: (c, a) => { a.trait('wary'); a.momGone('stranger'); a.leave(c.mom); a.log('You hid while the milky-eyed stranger drove your mother away on day ' + c.day + '.'); return { text: ['You lie flat and watch through the fronds. The fight is short. Your mother limps into the dark, bleeding, and does not come back.'], note: 'You are on your own now.' }; } }
  ],
  timeout: (c, a) => { a.momGone('stranger'); a.leave(c.mom); a.log('The milky-eyed stranger drove your mother away on day ' + c.day + '.'); return { text: ['You freeze in the open. The giants ignore you. The fight is short, and your mother is driven off into the dark.'], note: 'You are on your own now.' }; } });

E({ id: 'night_alone', trig: 'state', once: 1, prio: 3, when: c => c.F.motherGone && c.night,
  text: c => ['Your first night without your mother. Every sound in the dark is something that eats things your size.' + (c.sib ? ' Your sibling presses against you.' : '')],
  choices: [
    { t: 'Curl up deep in cover', need: c => c.cover >= .5 ? null : 'Needs cover nearby', run: (c, a) => { a.trait('wary'); a.heal(8); return { text: ['You fold yourself into the densest ferns you can find and do not move until the sky greys.'] }; } },
    { t: 'Call out for her', d: 'A low, closed-mouth boom', run: (c, a) => { a.trait('bold'); if (a.roll(.45)) { a.spawn('raptor', { near: 300, hunt: 1 }); return { text: ['You call. No answer comes. But something in the dark heard you.'], note: 'Something is coming.' }; } return { text: ['You call, and call. No answer comes.'] }; } },
    { t: 'Keep moving', run: () => ({ text: ['You walk through the night, because stopping feels worse.'] }) }
  ] });

E({ id: 'sibling_lost', trig: 'state', once: 1, prio: 4, when: c => c.F.sibAlive && c.sibFar,
  text: () => ['You realise you have not heard your sibling for a long time. You turn back. The ferns are empty.'],
  choices: [{ t: 'Call for it', run: (c, a) => { a.lose('sibling'); a.log('You lost your sibling on day ' + c.day + '. It never answered.'); return { text: ['You call until your throat aches. Nothing answers.'], note: 'You went too far, too fast.' }; } }] });

/* ---------------- forced encounters ---------------- */
const loseSibling = (c, a, how) => { if (c.sib && a.roll(.45 + (c.F.sibShoved ? .15 : 0) - ((c.F.bond || 0) >= 2 ? .1 : 0))) { c.F.sibAlive = Math.max(0, c.F.sibAlive - 1); a.remove(c.sib); a.log('Your sibling was taken by ' + how + ' on day ' + c.day + '.'); return ' In the chaos, your sibling is dragged into the dark.'; } return ''; };

E({ id: 'raptors', trig: 'noticed', sp: ['raptor'], timer: 6, prio: 5, when: c => !c.e.ambush,
  text: c => [c.night ? 'Eyes in the dark, low to the ground, three pairs, then four. Acheroraptors.' : 'Feathered shapes flicker between the trunks: an Acheroraptor pack, fanning out around you.',
    c.e.scented ? 'You never saw them coming. They followed your scent down the wind.' : c.p.hidden ? 'You are in deep cover. They are casting about for your scent.' : 'You are in the open.',
    ...(c.sib ? ['Your sibling is beside you, rigid.'] : [])],
  choices: [
    { t: 'Freeze', d: 'Become part of the ferns',
      run: (c, a) => { a.trait('wary'); if (a.roll(c.e.scented ? .1 : c.p.hidden ? .75 : .2)) { a.calm(c.e, 60); a.scare(c.e, 30); return { text: ['They pass close enough that you smell them. Then they are gone.'] }; }
        a.hurt([38, 22, 10, 4][c.stage], 'killed by Acheroraptors', 'flank'); a.scare(c.e, 30); return { note: c.e.scented ? 'Hiding cannot help once they have your scent.' : null, text: ['They find you anyway. Hooked claws, snapping jaws, and then they melt away as suddenly as they came.' + loseSibling(c, a, 'raptors')] }; } },
    { t: 'Run', d: 'Costs stamina', need: noRun,
      run: (c, a) => { a.tire(45); if (a.roll(.3 + c.p.sta / 200 + c.stage * .1 - (c.limp ? .25 : 0))) { a.calm(c.e, 60); return { text: ['You run flat out, crashing through the undergrowth, and they let you go.'] }; }
        a.hurt([32, 18, 10, 4][c.stage], 'run down by Acheroraptors', 'limp'); a.calm(c.e, 60); return { text: ['They are faster. One hits your leg, and you go down rolling before you shake it off.' + loseSibling(c, a, 'raptors')] }; } },
    { t: 'Turn and fight', d: 'Bite, claw, tail: it is up to you now',
      run: (c, a) => { a.trait('bold'); a.fight(c.e); return { text: ['You spin to face them, jaws open.' + (c.sib ? ' Your sibling squeals and stands beside you.' : '')], note: 'Fight them off.' }; } },
    { t: 'Cry for your mother', need: momNeed,
      run: (c, a) => { a.mbond(.5); a.momDefend(c.e); a.momHurt(6 + a.rand() * 16); return { text: ['You scream. She comes through the ferns like a landslide, and the pack scatters before her.'], note: c.momHp < 55 ? 'One of them caught her as it ran. She has been hurt before, for you.' : null }; } },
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
    { t: 'Run', need: noRun, run: (c, a) => { a.tire(40); a.calm(c.e, 60); if (a.roll(.55)) return { text: ['It chases you twenty strides, then stops, satisfied.'] }; a.hurt(22, 'gored by a Triceratops'); return { text: ['It is faster over short ground than you ever imagined.'] }; } }
  ],
  timeout: (c, a) => { a.hurt(34, 'gored by a Triceratops', 'flank'); a.calm(c.e, 60); return { text: ['You freeze. It does not.'] }; } });

E({ id: 'stranger_notice', trig: 'noticed', tag: 'stranger', timer: 5, prio: 6, cool: 120, when: c => c.stage < 3,
  text: c => ['The milky-eyed stranger has seen you. ' + (c.F.strangerKnows ? 'It knows you.' : 'It has never seen you before.') + ' It turns its good eye toward you and walks closer.'],
  choices: [
    { t: 'Lower your head and back away', run: (c, a) => { a.trait('wary'); a.calm(c.e, 120); if (!c.F.metStranger) a.log('Met the milky-eyed stranger on day ' + c.day + ' and backed away.'); c.F.metStranger = 1; return { text: ['You lower yourself and edge away. It watches you go. You are not worth the trouble, yet.'] }; } },
    { t: 'Run', need: noRun, run: (c, a) => { a.tire(40); a.calm(c.e, 120); c.F.metStranger = 1; return { text: ['You run. It does not bother to follow.'] }; } },
    { t: 'Hold your ground', run: (c, a) => { a.trait('bold'); c.F.strangerKnows = 1; a.calm(c.e, 120); a.hurt([70, 45, 24, 10][c.stage], 'killed by the milky-eyed stranger', 'flank'); a.log('Stood up to the milky-eyed stranger on day ' + c.day + ', and paid for it.'); return { text: ['It barely seems to try. One swing of that head and you are in the dirt, bleeding.'], note: 'The stranger will remember you.' }; } }
  ],
  timeout: (c, a) => { a.calm(c.e, 120); c.F.metStranger = 1; return { text: ['You freeze. It looms over you, sniffs once, and moves on.'] }; } });

E({ id: 'rival_ambush', trig: 'noticed', tag: 'rival', timer: 5, prio: 5, when: c => (c.F.rival || 0) < 0 && c.p.hp < 55,
  text: () => ['The notched-jaw rival has been following you. It smells the blood on you, and it is not here to share.'],
  choices: [
    { t: 'Fight', run: (c, a) => { a.trait('bold'); if (a.roll(.35 + (c.size > c.len(c.e) ? .25 : 0) + (c.sib ? .1 : 0))) { a.kill(c.e); c.F.rivalDead = 1; a.log('Killed the notched-jaw rival when it came for you on day ' + c.day + '.'); return { text: ['Weak as you are, you are fiercer. When it is over, only one of you walks away.'] }; } a.hurt(26, 'killed by the notched-jaw rival', 'jaw'); a.scare(c.e, 1); a.calm(c.e, 90); return { text: ['It tears at your face and drives you off.'] }; } },
    { t: 'Flee', need: noRun, run: (c, a) => { a.tire(40); a.calm(c.e, 90); return { text: ['You run, and it lets you go. For now.'] }; } }
  ],
  timeout: (c, a) => { a.hurt(30, 'killed by the notched-jaw rival'); a.calm(c.e, 90); return { text: ['It hits you before you decide.'] }; } });


/* ---------------- straying, thieves, water and herds ---------------- */
// Wander too far from the nest while young and your mother is still near it: you can lose her for good.
E({ id: 'lost', trig: 'state', cool: 240, prio: 7, when: c => c.strayed && c.stage <= 1 && !c.F.motherGone && !c.F.lost && (!c.nest || c.F.nightWander),
  text: c => ['Nothing smells like the nest any more. Every fern looks like every other fern, and the light is ' + (c.night ? 'gone.' : 'moving.'),
    'Somewhere behind you is your mother. You are no longer sure which way behind is.'],
  choices: [
    { t: 'Turn back and follow your own trail', d: 'Nose to the ground, slowly',
      run: (c, a) => { a.trait('wary'); a.advance(60);
        if (a.roll(.55 + c.p.wary * .04 - (c.night ? .2 : 0) - (c.wet ? .1 : 0))) { a.summon(c.near('mother', 99999)); return { text: ['Your own smell is faint, but it is there: bruised ferns, a scuff in the mud. You follow it back step by step, and then, ahead, a smell you know better than anything.'], note: 'She is coming toward you.' }; }
        c.F.lost = 1; a.lose('mother'); a.forget('nest'); a.log('Strayed too far from the nest on day ' + c.day + ' and never found your way back.');
        return { text: ['The trail goes into water and does not come out. You cast back and forth until you are not even sure where you started.'], note: 'You are lost. You will not see your mother again.' }; } },
    { t: 'Call for your mother', d: 'Loud. Everything will hear it',
      run: (c, a) => { a.trait('bold');
        if (a.roll(.5)) { a.summon(c.near('mother', 99999)); return { text: ['You call, high and thin, again and again. After a long time a deep boom answers, close, and the ferns part.'], note: 'She is coming toward you.' }; }
        c.F.lost = 1; a.lose('mother'); a.forget('nest'); a.spawn('raptor', { near: 220, hunt: 1 }); a.log('Got lost far from the nest on day ' + c.day + '. Your mother never answered your calls.');
        return { text: ['You call until your throat is raw. Your mother does not answer. Something else does: a dry clicking, getting closer.'], note: 'You are lost, and something heard you.' }; } },
    { t: 'Keep going', d: 'You can look after yourself',
      run: (c, a) => { a.trait('bold'); c.F.lost = 1; a.lose('mother'); a.forget('nest'); a.log('Walked away from the nest on day ' + c.day + ' and never went back.'); return { text: ['You turn your back on the way you came. Your mother will look for you for a while, and then she will stop.'], note: 'You are on your own now, much too soon.' }; } }
  ] });

// A bigger tyrannosaur comes for the meat you are eating.
E({ id: 'thief_rex', trig: 'noticed', tag: 'thief', timer: 6, prio: 7,
  text: c => ['A grown tyrannosaur steps out of the trees, nostrils flared. It followed the smell of blood straight to your kill.',
    'It is ' + (c.size > c.len(c.e) * .9 ? 'barely bigger than you.' : 'many times your size.') + ' It does not hurry.'],
  choices: [
    { t: 'Back away from the carcass', d: 'Let it have the meat', run: (c, a) => { a.trait('wary'); a.claim(c.e.meal, c.e); a.calm(c.e, 120); return { text: ['You back off, head low. It steps over the carcass as if you were never there and starts to feed.'], note: 'Your meal is gone.' }; } },
    { t: 'Tear off one last mouthful and run', need: noRun,
      run: (c, a) => { a.tire(30); a.claim(c.e.meal, c.e); a.calm(c.e, 120);
        if (a.roll(.55 + c.stage * .1 - (c.limp ? .2 : 0))) { a.eat(12); if (a.roll(.6)) { a.grudge(c.e); return { text: ['You rip away a strip of meat and bolt. Its jaws snap shut on air behind you.'], note: 'It has your smell now. It will remember.' }; } return { text: ['You rip away a strip of meat and bolt. Its jaws snap shut on air behind you.'] }; }
        a.hurt([50, 30, 18, 8][c.stage], 'killed by a bigger tyrannosaur over a carcass', 'flank'); return { text: ['You were greedy by one bite. Its head swings into you like a falling tree.'] }; } },
    { t: 'Stand over your kill', d: 'It is yours',
      run: (c, a) => { a.trait('bold'); const odds = c.size > c.len(c.e) * .9 ? .55 : [.0, .03, .2, .55][c.stage];
        if (a.roll(odds)) { a.scare(c.e, 60); if (a.roll(.4)) a.grudge(c.e); else a.leave(c.e); a.log('Stood over your kill and drove off a bigger tyrannosaur on day ' + c.day + '.'); return { text: ['You spread yourself over the carcass and rumble until the ground hums. It weighs you up, and decides you are not worth it.'], note: 'The meat is still yours.' }; }
        a.claim(c.e.meal, c.e); a.calm(c.e, 120); a.hurt([90, 55, 32, 18][c.stage], 'killed by a bigger tyrannosaur over a carcass', 'jaw'); a.log('Tried to keep a carcass from a bigger tyrannosaur on day ' + c.day + '.');
        return { text: ['It does not even roar. It just bites, once, and throws you off the carcass.'], note: 'Your meal is gone, and so is some of your face.' }; } }
  ],
  timeout: (c, a) => { a.claim(c.e.meal, c.e); a.calm(c.e, 120); a.hurt([30, 18, 10, 4][c.stage], 'killed by a bigger tyrannosaur over a carcass'); return { text: ['You hesitate. It shoulders you off the carcass and takes it.'], note: 'Your meal is gone.' }; } });

// A raptor pack mobs you off your meat.
E({ id: 'thief_raptors', trig: 'noticed', sp: ['raptor'], timer: 6, prio: 7, when: c => c.e.state === 'thief',
  text: () => ['Acheroraptors come out of the ferns in ones and twos, heads low, eyes on the meat and then on you. There are more of them every second.'],
  choices: [
    { t: 'Give up the carcass', run: (c, a) => { a.trait('wary'); a.claim(c.e.meal, c.e); a.calm(c.e, 120); return { text: ['You back away. They pour over the carcass, shrieking at each other.'], note: 'Your meal is gone.' }; } },
    { t: 'Snap at them, keep eating', d: 'They are smaller than you, one at a time',
      run: (c, a) => { a.trait('bold');
        if (a.roll([.12, .4, .8, .95][c.stage])) { a.scare(c.e, 40); a.eat(10); return { text: ['You lunge at the boldest. It skips back, and the rest flinch with it. You keep your head down and your jaws working.'], note: 'The meat is still yours.' }; }
        a.claim(c.e.meal, c.e); a.calm(c.e, 120); a.hurt([45, 24, 10, 4][c.stage], 'mobbed by Acheroraptors over a carcass', 'flank');
        return { text: ['While you snap at one, two more hit you from behind. You run with claws still in your hide.'], note: 'Your meal is gone.' }; } }
  ],
  timeout: (c, a) => { a.claim(c.e.meal, c.e); a.calm(c.e, 120); a.hurt([20, 12, 6, 2][c.stage], 'mobbed by Acheroraptors over a carcass'); return { text: ['They do not wait for you to decide.'], note: 'Your meal is gone.' }; } });

// Something under the water comes for you while you wade.
E({ id: 'croc_water', trig: 'noticed', sp: ['croc'], timer: 4, prio: 7,
  text: c => [c.inWater ? 'The water around your legs bulges. A long armoured back rises beside you, and the eyes on top of it are looking at you.' : 'At the edge of the water, the mud lunges at you. It is not mud.'],
  choices: [
    { t: 'Lunge for the bank', d: 'Get out of the water', need: c => c.p.sta < 10 ? 'Too tired' : null,
      run: (c, a) => { a.tire(25); if (a.roll(.6 + c.stage * .1 - (c.limp ? .2 : 0))) { a.calm(c.e, 60); return { text: ['You throw yourself at the bank and claw your way up. Jaws slam shut on your tail tip.'], note: 'Rivers are not safe to wade.' }; }
        a.hurt([80, 45, 26, 14][c.stage], 'dragged under by a crocodilian', 'limp'); a.calm(c.e, 60); return { text: ['It has your leg. It rolls, and the world turns brown. Somehow you come up on the bank, coughing water.'] }; } },
    { t: 'Go still and hope it passes', d: 'Like a log',
      run: (c, a) => { a.trait('wary'); if (a.roll(.15)) { a.calm(c.e, 60); return { text: ['It nudges you once and loses interest.'] }; }
        a.hurt([90, 50, 30, 16][c.stage], 'dragged under by a crocodilian', 'limp'); a.calm(c.e, 60); return { text: ['In the water, standing still is what prey does. It takes you by the leg and rolls.'], note: 'That was the wrong thing to do here.' }; } },
    { t: 'Bite its head', need: atLeast(2), run: (c, a) => { a.trait('bold'); if (a.roll(.55 + (c.stage - 2) * .25)) { a.scare(c.e, 60); a.log('Fought off a crocodilian in the river on day ' + c.day + '.'); return { text: ['You bite down on its skull. It lets go and slides away into the deep.'] }; } a.hurt(26, 'drowned fighting a crocodilian', 'jaw'); a.calm(c.e, 60); return { text: ['It is stronger in the water than anything you have fought on land.'] }; } }
  ],
  timeout: (c, a) => { a.hurt([90, 50, 30, 16][c.stage], 'dragged under by a crocodilian', 'limp'); a.calm(c.e, 60); return { text: ['It decides for you.'] }; } });

// Herds with calves do not run from a young predator. They come at it.
E({ id: 'herd_defend', trig: 'noticed', sp: ['edmonto'], timer: 5, prio: 6,
  text: c => ['A big Edmontosaurus wheels out of the herd, honking, and comes straight at you. Behind it the calves bunch together.', c.stage <= 1 ? 'It is ten times your weight.' : 'It is still bigger than you.'],
  choices: [
    { t: 'Back away slowly', d: 'Show it you are leaving', run: (c, a) => { a.trait('wary'); a.calm(c.e, 120); if (a.roll(.8)) return { text: ['You back off, step by step. It stamps and bellows, then trots back to the calves.'], note: 'Stay clear of herds with young.' }; a.hurt(12, 'trampled by an Edmontosaurus'); return { text: ['Not slowly enough. It shoulders you into the mud before it turns back.'] }; } },
    { t: 'Run', need: noRun, run: (c, a) => { a.tire(35); a.calm(c.e, 120); if (a.roll(.7 - (c.limp ? .3 : 0))) return { text: ['You run, and it chases you just far enough to make the point.'] }; a.hurt(20, 'trampled by an Edmontosaurus', 'limp'); return { text: ['It is faster than you expected for something so big.'] }; } },
    { t: 'Stand your ground', d: 'Make it think twice',
      run: (c, a) => { a.trait('bold'); a.calm(c.e, 120); if (a.roll([.05, .2, .6, .9][c.stage])) return { text: ['You lower your head and hold. At the last moment it swerves.'] };
        a.hurt([70, 40, 22, 10][c.stage], 'trampled by an Edmontosaurus defending its calves', 'limp'); return { text: ['It does not swerve. It goes straight over you, and the rest of the herd follows.'], note: 'A mother defending her young will not back down.' }; } }
  ],
  timeout: (c, a) => { a.hurt([60, 34, 18, 8][c.stage], 'trampled by an Edmontosaurus defending its calves', 'limp'); a.calm(c.e, 120); return { text: ['You freeze, and it hits you at full speed.'] }; } });

E({ id: 'pachy_charge', trig: 'noticed', sp: ['pachy'], timer: 4, prio: 5,
  text: () => ['A Pachycephalosaurus drops its domed head and charges, fast and low.'],
  choices: [
    { t: 'Sidestep', run: (c, a) => { a.calm(c.e, 90); if (a.roll(.65 - (c.limp ? .25 : 0))) return { text: ['It thunders past and pulls up, glaring.'] }; a.hurt(18, 'butted by a Pachycephalosaurus'); return { text: ['The dome hits you in the ribs and lifts you off your feet.'] }; } },
    { t: 'Meet it head on', run: (c, a) => { a.trait('bold'); a.calm(c.e, 90); if (a.roll(c.stage * .3)) { a.kill(c.e); a.log('Turned a charging Pachycephalosaurus into a meal.'); return { text: ['You twist aside at the last moment and bite down on its neck as it passes.'] }; } a.hurt([40, 22, 12, 6][c.stage], 'butted by a Pachycephalosaurus'); return { text: ['Its skull is built for exactly this. Yours is not.'] }; } }
  ],
  timeout: (c, a) => { a.hurt([34, 20, 10, 5][c.stage], 'butted by a Pachycephalosaurus'); a.calm(c.e, 90); return { text: ['It hits you square.'] }; } });

E({ id: 'ankylo_swing', trig: 'noticed', sp: ['ankylo'], timer: 3, prio: 5,
  text: () => ['You are too close. The Ankylosaurus pivots on its stumpy legs, and its tail club starts to swing.'],
  choices: [
    { t: 'Jump back', run: (c, a) => { a.calm(c.e, 90); if (a.roll(.6)) return { text: ['The club whistles past your shins.'] }; a.hurt([45, 30, 20, 12][c.stage], 'clubbed by an Ankylosaurus', 'limp'); return { text: ['Not far enough. Something in your leg cracks.'], note: 'You are limping now.' }; } },
    { t: 'Duck in close', d: 'Inside the swing', run: (c, a) => { a.calm(c.e, 90); if (a.roll(.35)) return { text: ['You get inside the arc of the tail, then scramble clear while it turns.'] }; a.hurt([55, 34, 22, 12][c.stage], 'clubbed by an Ankylosaurus', 'limp'); return { text: ['The club comes round low and takes your legs.'] }; } }
  ],
  timeout: (c, a) => { a.hurt([55, 34, 22, 12][c.stage], 'clubbed by an Ankylosaurus', 'limp'); a.calm(c.e, 90); return { text: ['The club connects.'], note: 'You are limping now.' }; } });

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

/* ---------------- chapter one: the nest ---------------- */
E({ id: 'hatch', trig: 'state', once: 1, prio: 10, when: c => c.nest && !c.F.hatched,
  text: c => ['Darkness, and the drum of something enormous breathing on the other side of the shell.', 'A crack of light.' + (c.F.sibAlive ? ' Beside you, something else is already scrabbling free.' : '')],
  choices: [
    { t: 'Push toward the light', d: 'Break out on your own',
      run: (c, a) => { a.trait('bold'); c.F.hatched = 1; return { text: ['You shove with your snout until the shell gives way all at once. Light, noise, cold air. Above you is a head bigger than the world, and it is looking at you.', 'Your mother.'], note: c.eggs ? 'Not every egg in the clutch has hatched yet.' : null }; } },
    { t: 'Wait', d: 'Let her open it',
      run: (c, a) => { a.trait('wary'); a.mbond(1); c.F.hatched = 1; return { text: ['You are too tired to push. The shell is lifted away above you, one piece at a time, by teeth as long as you are. She does it gently.', 'Then she lowers her head and breathes you in.'], note: c.eggs ? 'Not every egg in the clutch has hatched yet.' : null }; } }
  ] });

E({ id: 'mom_nuzzle', trig: 'approach', tag: 'mother', cool: 45, when: c => c.nest, prompt: () => 'Go to your mother',
  text: () => ['Your mother stands over the nest, head swinging slowly from side to side, listening. Up close she smells of mud, old blood, and something warm that is only hers.'],
  choices: [
    { t: 'Press against her leg', run: (c, a) => { a.mbond(1); a.heal(6); return { text: ['You lean into her shin. She does not move, but she stops listening to the forest and looks down at you.'] }; } },
    { t: 'Beg for food', d: 'Squeak and snap at her jaw', need: c => c.p.food > 75 ? 'You are not hungry' : null,
      run: (c, a) => { a.momFetch(); return { text: ['You squeak and snap at the corner of her mouth, the way your body tells you to. She huffs, and turns toward the trees.'], note: 'She will hunt for you.' }; } },
    { t: 'Climb onto her foot', run: (c, a) => { a.trait('bold'); a.mbond(.5); return { text: ['You scramble up onto her foot and sit there, claws hooked into her scales. She lets you.'] }; } }
  ] });

E({ id: 'mom_feed', trig: 'state', once: 1, prio: 7, when: c => c.F.momDropped && c.mom,
  text: c => ['Your mother comes back through the ferns with a Thescelosaurus hanging from her jaws, and drops it at the edge of the nest.', 'She pins it with one foot and tears it open, so the meat is where you can reach it. Then she waits.'],
  choices: [
    { t: 'Eat first', run: (c, a) => { a.trait('bold'); a.eat(18); if (c.sib) c.F.sibShoved = 1; return { text: ['You push in and tear at it before anyone else can.' + (c.sib ? ' Your sibling squeals and waits its turn.' : '')] }; } },
    { t: 'Let your sibling eat first', need: c => c.sib ? null : 'You have no sibling here',
      run: (c, a) => { a.trait('wary'); a.eat(8); c.F.bond = (c.F.bond || 0) + 1; return { text: ['You hang back while your sibling feeds. It glances at you between mouthfuls. Your mother watches you both.'], note: 'Your sibling will remember that.' }; } },
    { t: 'Wait for her to tear it smaller', run: (c, a) => { a.mbond(1); a.eat(22); return { text: ['She tears strips small enough for your mouth and drops them in front of you, one at a time.'] }; } }
  ] });

E({ id: 'mom_carry', trig: 'state', once: 1, prio: 6, when: c => c.nest && c.momClose && c.p.water < 52 && !c.night,
  text: () => ['Your mouth is dry. Your mother seems to know before you do.', 'She lowers her head over you. Before you can move, her jaws close around your body: teeth like fence posts on either side, and not one of them touching you.'],
  choices: [
    { t: 'Go limp', run: (c, a) => { a.mbond(1); a.carry('water'); return { text: ['You hang there, legs dangling, while the ferns swing past far below. She carries you toward the smell of water.'] }; } },
    { t: 'Squirm and squeak', run: (c, a) => { a.trait('bold'); a.carry('water'); return { text: ['You kick and squeal. She only lifts her head higher, and walks.'] }; } }
  ] });

E({ id: 'egg_thief', trig: 'noticed', sp: ['trood'], timer: 6, prio: 8, when: c => c.nest,
  text: c => ['A slender, big-eyed hunter slips over the rim of the nest, low and silent: a Pectinodon. Its eyes go to the ' + (c.eggs > 1 ? 'eggs' : 'egg') + ', and then to you.', c.momClose ? 'Your mother is close.' : 'Your mother is nowhere near.'],
  choices: [
    { t: 'Cry for your mother', need: momNeed,
      run: (c, a) => { a.mbond(1);
        if (a.roll(.55)) { a.kill(c.e); a.momDefend(null); a.log('Your mother killed a Pectinodon that came for the eggs on day ' + c.day + '.'); return { text: ['You shriek. Your mother comes over the rim of the nest like a falling tree, and the Pectinodon is in her jaws before it can turn.'], note: 'The eggs are safe. And now there is meat.' }; }
        a.momDefend(c.e); return { text: ['You shriek, and the ground shakes as she comes back. The Pectinodon is over the rim and gone before she reaches it.'], note: 'The eggs are safe.' }; } },
    { t: 'Stand over the eggs and hiss', d: 'You are smaller than it is',
      run: (c, a) => { a.trait('bold');
        if (a.roll(.25 + c.stage * .2 + (c.sib ? .15 : 0))) { a.scare(c.e, 30); a.calm(c.e, 300); return { text: ['You spread your tiny arms, open your mouth wide and hiss. It hesitates. That is enough: it flickers back over the rim and away.'], note: 'The eggs are safe.' }; }
        a.hurt(14, 'killed by a Pectinodon at the nest', 'flank'); a.eggLost(); a.leave(c.e); a.log('A Pectinodon knocked you aside and took an egg on day ' + c.day + '.');
        return { text: ['It does not hesitate. It knocks you into the shells, snatches an egg, and is gone.'], note: 'One of the clutch will never hatch.' }; } },
    { t: 'Bite it', d: 'Fight it yourself', run: (c, a) => { a.trait('bold'); a.fight(c.e); return { text: ['You lunge for its leg. It skips back, and turns on you.'], note: 'Fight it off.' }; } },
    { t: 'Hide in the ferns', run: (c, a) => { a.trait('wary'); a.eggLost(); a.leave(c.e); a.log('You hid while a Pectinodon stole an egg from the nest on day ' + c.day + '.'); return { text: ['You flatten yourself in the litter and watch it pick up an egg, delicately, the way you would pick up a beetle. Then it is gone.'], note: 'One of the clutch will never hatch.' }; } }
  ],
  timeout: (c, a) => { a.hurt(8, 'killed by a Pectinodon at the nest', 'flank'); a.eggLost(); a.leave(c.e); return { text: ['It takes an egg while you hesitate, and rakes you on its way out.'], note: 'One of the clutch will never hatch.' }; } });

E({ id: 'nest_night', trig: 'state', once: 1, prio: 6, when: c => c.nest && c.night && c.momClose && c.F.hatched,
  text: () => ['Night comes down over the nest. Your mother folds herself onto the ground around it, a wall of warm hide between you and the dark.', 'Out in the forest, things are moving.'],
  choices: [
    { t: 'Curl up against her', d: 'Sleep until morning',
      run: (c, a) => { a.mbond(1); const stolen = c.eggs > 0 && !c.F.eggStolen && a.roll(.35); if (stolen) { a.eggLost(); a.log('Something took an egg from the nest while you slept, on night ' + c.day + '.'); } a.sleep();
        return { text: ['You press into the hollow of her belly and sleep the way you will never sleep again: completely.', stolen ? 'When you wake, the nest smells of something strange, and one of the eggs is gone.' : 'When you wake, the sky is grey and she is already standing.'], note: stolen ? 'She slept too.' : null }; } },
    { t: 'Stay awake and watch the dark', run: (c, a) => { a.trait('wary');
        if (c.eggs > 0) { a.spawn('trood', { near: 320, raid: 1 }); return { text: ['You keep your eyes on the black wall of ferns. After a long time, something out there clicks, softly. Then a rustle. It is coming closer.'], note: 'Listen for it.' }; }
        a.heal(10); return { text: ['You watch the dark until your eyes close on their own.'] }; } },
    { t: 'Slip away while she sleeps', d: 'Alone, for the first time', run: (c, a) => { a.trait('bold'); c.F.nightWander = 1; return { text: ['Her breathing is slow and deep. You climb over her tail and out into the dark, alone for the first time.'], note: 'She will not come after you until dawn.' }; } }
  ] });

E({ id: 'egg_hatch', trig: 'state', once: 1, prio: 7, when: c => c.nest && c.eggs > 0 && c.day >= 2 && (c.tod === 'dawn' || c.tod === 'day') && c.nestDist < 200,
  text: c => ['In the early light, ' + (c.eggs > 1 ? 'one of the last eggs' : 'the last egg') + ' rocks. Something inside is pushing.'],
  choices: [
    { t: 'Help break the shell', run: (c, a) => { a.hatch(); c.F.bond = (c.F.bond || 0) + 1; a.log('A late sibling hatched on day ' + c.day + '. You helped it out of the shell.'); return { text: ['You peck at the shell until it cracks. A wet, furious little head pushes out, smaller than you were.'], note: 'You have a new sibling.' }; } },
    { t: 'Watch', run: (c, a) => { if (a.roll(.6)) { a.hatch(); a.log('A late sibling hatched on day ' + c.day + '.'); return { text: ['It takes a long time. Then a small, wet head pushes through, and screams at the world.'], note: 'You have a new sibling.' }; }
        c.F.eggs = 0; a.log('The last egg never hatched.'); return { text: ['It pushes, and pushes, and then it stops.'], note: 'Not every egg hatches.' }; } }
  ] });

E({ id: 'nest_leave', trig: 'state', once: 1, prio: 5, when: c => c.nest && c.F.hatched && c.day >= 2 && c.tod === 'day' && c.mom,
  text: c => ['Your mother stands at the rim of the nest and rumbles, low, a sound you feel through your feet. She walks a few strides into the ferns, stops, and looks back.', c.eggs ? 'Behind you, ' + (c.eggs > 1 ? 'the last eggs lie' : 'the last egg lies') + ' still and cold.' : 'The nest is only trampled ferns and broken shell now.'],
  choices: [
    { t: 'Follow her', run: (c, a) => { a.mbond(.5); c.F.eggs = 0; a.nestLeave(); a.log('Left the nest behind your mother on day ' + c.day + '.'); return { text: ['You scramble over the rim after her.' + (c.sib ? ' Your sibling tumbles after you.' : ''), 'The nest is behind you now.'] }; } },
    { t: 'Look back once', run: (c, a) => { const left = c.eggs; c.F.eggs = 0; a.nestLeave(); a.log('Left the nest on day ' + c.day + '.'); return { text: [left ? 'You go back and nose the egg that never hatched. It is cold, and it smells of nothing. Then you follow her.' : 'You look back at the hollow where you hatched. Then you follow her.'] }; } },
    { t: 'Stay in the nest', run: (c, a) => { a.trait('wary'); a.mbond(-1); c.F.eggs = 0; a.nestLeave(); return { text: ['You do not move. She waits. Then she comes back, picks you up in her jaws, carries you out, and puts you down in the ferns facing the way she wants to go.'] }; } }
  ] });

/* ---------------- how you lose your mother ---------------- */
E({ id: 'mom_gored', trig: 'state', once: 1, prio: 9, timer: 6, when: c => c.F.motherFate === 'gored' && c.F.momStruck && c.mom,
  text: () => ['Your mother hits the Triceratops from the side, jaws open, and for a moment it staggers.', 'Then it pivots. The frill swings round, and a horn goes in under her ribs, deep.'],
  choices: [
    { t: 'Run to her', run: (c, a) => { a.trait('bold'); const t = c.near('trike', 500), hit = !!t && a.roll(.4);
        if (hit) a.hurt([40, 25, 14, 6][c.stage], 'gored by a Triceratops', 'flank');
        a.momGone('gored'); a.momDies(); if (t) a.calm(t, 200); a.log('A Triceratops gored your mother on day ' + c.day + '. You were with her when she died.');
        return { text: ['You run to her. ' + (hit ? 'The Triceratops swings at you too, and you go down hard. When you get up, it is walking away.' : 'The Triceratops stamps and snorts, and walks away.'), 'She lies on her side in the ferns. Her breathing is slow, then slower. You press against her until it stops.'], note: 'She is gone.' }; } },
    { t: 'Stay back in the ferns', run: (c, a) => { a.trait('wary'); a.momGone('gored'); a.momDies(); a.log('A Triceratops gored your mother on day ' + c.day + '. You watched from the ferns.'); return { text: ['You stay where you are. She gets up once, and falls, and does not get up again. The Triceratops goes back to grazing as if nothing has happened.'], note: 'She is gone.' }; } },
    { t: 'Charge the Triceratops', d: 'Draw it off her',
      run: (c, a) => { a.trait('bold'); const t = c.near('trike', 500); a.hurt([55, 34, 18, 8][c.stage], 'gored by a Triceratops', 'flank');
        if (c.p.hp > 0 && a.roll(.35 + c.stage * .1)) { a.momHurt(60); c.F.motherFate = 'sick'; a.summon(c.mom); if (t) a.scare(t, 30); a.log('You drew a Triceratops off your mother on day ' + c.day + '. She lived, badly hurt.');
          return { text: ['You run at it, squealing, absurdly small. It turns its horns on you, and that is all she needs: she gets to her feet and limps clear.', 'She is bleeding badly. But she is alive.'], note: 'She is hurt. Stay close to her.' }; }
        a.momGone('gored'); a.momDies(); a.log('A Triceratops gored your mother on day ' + c.day + '. You tried to save her.'); return { text: ['It flicks you aside like a branch. By the time you can stand, your mother has stopped moving.'], note: 'She is gone.' }; } }
  ],
  timeout: (c, a) => { a.momGone('gored'); a.momDies(); a.log('A Triceratops gored your mother on day ' + c.day + '.'); return { text: ['You cannot move. She gets up once, and falls, and does not get up again.'], note: 'She is gone.' }; } });

E({ id: 'mom_croc', trig: 'state', once: 1, prio: 9, timer: 5, when: c => c.F.motherFate === 'croc' && c.F.momInWater && c.mom,
  text: () => ['Your mother wades into the channel, chest-deep, and turns to see that you are following.', 'Behind her the water bulges. A long armoured back rises, then jaws, and they close on her leg.'],
  choices: [
    { t: 'Bellow at the water', run: (c, a) => { a.trait('bold');
        if (a.roll(.3 + c.stage * .1)) { a.momHurt(55); c.F.motherFate = 'sick'; c.F.momInWater = 0; a.summon(c.mom); a.log('A crocodilian seized your mother at the river on day ' + c.day + '. She tore free, badly hurt.'); return { text: ['You scream at the water, again and again. Maybe it is that, maybe it is her teeth in its skull, but the jaws open, and she drags herself up the bank, bleeding into the mud.'], note: 'She is alive, but badly hurt.' }; }
        a.remove(c.mom); a.momGone('croc'); a.log('A crocodilian dragged your mother under at the river on day ' + c.day + '.'); return { text: ['You scream at the water. It does not care. She thrashes, and rolls, and the river closes over her.'], note: 'She is gone.' }; } },
    { t: 'Run in after her', run: (c, a) => { a.trait('bold'); a.hurt([60, 38, 22, 10][c.stage], 'drowned trying to save your mother', 'limp');
        a.remove(c.mom); a.momGone('croc'); a.log('A crocodilian dragged your mother under at the river on day ' + c.day + '. You went in after her.'); return { text: ['You plunge in. The water is thrashing, brown and red. Something hits you and you are pushed back into the shallows, and when you can see again the river is flat.'], note: 'She is gone.' }; } },
    { t: 'Stay on the bank', run: (c, a) => { a.trait('wary'); a.remove(c.mom); a.momGone('croc'); a.log('A crocodilian dragged your mother under at the river on day ' + c.day + '.'); return { text: ['You stay on the bank. It is over quickly. The water goes flat and brown, and there is nothing to show she was ever there.'], note: 'She is gone.' }; } }
  ],
  timeout: (c, a) => { a.remove(c.mom); a.momGone('croc'); a.log('A crocodilian dragged your mother under at the river on day ' + c.day + '.'); return { text: ['You freeze on the bank. The river closes over her.'], note: 'She is gone.' }; } });

E({ id: 'mom_weak', trig: 'state', once: 1, prio: 6, when: c => c.F.motherFate === 'sick' && c.mom && !c.mom.down,
  text: c => ['Your mother is slow today. She stops often, head low, breathing hard. ' + (c.momHp < 50 ? 'The wounds she took for you have gone hot and wet, and flies follow her.' : 'Something inside her is wrong.')],
  choices: [
    { t: 'Stay close to her', run: (c, a) => { a.mbond(1); return { text: ['You walk under her chin all day, and she lets you.'] }; } },
    { t: 'Drag meat to her', need: c => c.near('carcass', 250) ? null : 'There is no meat nearby',
      run: (c, a) => { a.mbond(1); if (a.roll(.3)) { a.momHurt(-40); c.F.motherFate = 'leave'; c.F.momDownT = 0; a.log('Your mother sickened on day ' + c.day + ', and recovered.'); return { text: ['You tear off what you can carry and drop it in front of her. She eats a little. Over the next days, the smell of sickness fades.'], note: 'She is getting better.' }; }
        return { text: ['You drop the meat in front of her. She sniffs it, and turns her head away.'] }; } },
    { t: 'Go hunting alone', run: (c, a) => { a.trait('bold'); return { text: ['You leave her resting in the shade and go to find your own food.'] }; } }
  ] });

E({ id: 'mom_dies', trig: 'state', once: 1, prio: 8, when: c => c.F.motherFate === 'sick' && c.mom && c.mom.down,
  text: () => ['Your mother lies on her side in the ferns. Her breathing is slow and rough. When you press against her, her eye opens, finds you, and closes again.'],
  choices: [
    { t: 'Lie against her through the night', run: (c, a) => { a.mbond(1); a.momGone('sick'); a.momDies(); a.sleep(); const smelled = a.roll(.4); if (smelled) a.spawn('raptor', { near: 500, stalk: 1 }); a.log('Your mother died on day ' + c.day + '. You lay against her through the night.');
        return { text: ['You lie against her, the way you did in the nest. Some time in the night her breathing stops. You stay until the sky goes grey.'], note: smelled ? 'She is gone, and something has smelled her.' : 'She is gone.' }; } },
    { t: 'Stay beside her', run: (c, a) => { a.momGone('sick'); a.momDies(); a.log('Your mother died on day ' + c.day + '.'); return { text: ['You watch her until her breathing stops. It does not take long.'], note: 'She is gone.' }; } },
    { t: 'Walk away', run: (c, a) => { a.trait('wary'); a.momGone('sick'); a.momDies(); a.log('Your mother died on day ' + c.day + '. You did not stay.'); return { text: ['You walk away. Behind you, her breathing slows, and stops.'], note: 'She is gone.' }; } }
  ] });

E({ id: 'mom_body', trig: 'approach', sp: ['carcass'], prio: 6, cool: 60, when: c => !!c.e.mom, prompt: () => 'Go to your mother',
  text: c => ['Your mother\'s body lies where she fell. ' + (c.e.meat < c.e.max * .8 ? 'Something has already been feeding.' : 'The flies have found her.'), 'She still smells like the nest.'],
  choices: [
    { t: 'Lie down beside her', run: (c, a) => { a.heal(10); a.advance(60); const smelled = a.roll(.35); if (smelled) a.spawn('raptor', { near: 450, stalk: 1 }); return { text: ['You lie in her shadow one last time.'], note: smelled ? 'Something else has smelled her.' : null }; } },
    { t: 'Eat', need: c => c.p.food > 55 ? 'You are not that hungry' : null,
      run: (c, a) => { a.trait('bold'); a.eat(30); if (!c.F.ateMom) { c.F.ateMom = 1; a.log('You fed on your mother\'s body on day ' + c.day + '.'); } return { text: ['You were hungry, and she was meat. Your body knew that before you did.'] }; } },
    { t: 'Leave her', run: () => ({ text: ['You turn and walk away, and do not come back.'] }) }
  ] });

E({ id: 'sib_mourn', trig: 'state', once: 1, prio: 5, when: c => c.sib && c.momBody && c.F.momDead,
  text: () => ['Your sibling will not leave her body. It lies against her side, and squeals at you when you walk away.'],
  choices: [
    { t: 'Stay with it a while', run: (c, a) => { a.advance(90); c.F.bond = (c.F.bond || 0) + 1; const smelled = a.roll(.4); if (smelled) a.spawn('raptor', { near: 450, stalk: 1 }); return { text: ['You lie down on her other side. Late in the day your sibling gets up on its own, and comes to you.'], note: smelled ? 'Something has been circling.' : null }; } },
    { t: 'Nudge it to follow you', run: (c, a) => { if (a.roll(.5 + (c.F.bond || 0) * .1)) { a.sibFollow(); return { text: ['You shove it with your snout until it gets up. It follows you, looking back the whole way.'] }; }
        a.sibStay(); return { text: ['You shove it. It shoves back, and lies down again.'], note: 'If you go, it stays.' }; } },
    { t: 'Leave it', run: (c, a) => { a.sibStay(); return { text: ['You walk away. It does not follow.'], note: 'If you go, it stays.' }; } }
  ] });

/* ---------------- she comes back into the story ---------------- */
E({ id: 'mom_return', trig: 'state', once: 1, prio: 4, when: c => c.F.twist === 'return' && c.stage >= 1 && c.day >= (c.F.momGoneDay || 0) + 2 && c.rand() < .03,
  setup: (c, a) => { a.oldMom('feeding'); },
  text: () => ['A big female tyrannosaur is feeding at the edge of the trees. The wind shifts, and you know the smell before you know anything else.', 'Your mother.'],
  choices: [
    { t: 'Go to her, head low', run: (c, a) => { if (a.roll(.45 + c.mbond * .06)) { a.eat(25); a.log('Met your mother again on day ' + c.day + '. She let you feed beside her.'); return { text: ['You walk in slowly, head low. She lifts her bloody face and looks at you for a long time. Then she goes back to feeding, and makes room.'], note: 'She remembered you.' }; }
        a.hurt(10, 'bitten by your mother', 'flank'); a.log('Met your mother again on day ' + c.day + '. She did not know you.'); return { text: ['She lifts her head, and her lips peel back from her teeth. She does not know you any more. You are just another young tyrannosaur, too close to her meat.'], note: 'She did not know you.' }; } },
    { t: 'Watch from the ferns', run: (c, a) => { a.log('Saw your mother one last time on day ' + c.day + ', from a distance.'); return { text: ['You watch her feed until she has had enough and walks off into the trees. You do not follow.'] }; } }
  ] });

E({ id: 'mom_remains', trig: 'state', once: 1, prio: 4, when: c => c.F.twist === 'remains' && c.day >= (c.F.momGoneDay || 0) + 1 && c.wet && c.rand() < .05,
  setup: (c, a) => { a.oldMom('body'); },
  text: () => ['On the mud by the water lies a big female tyrannosaur, long dead, half eaten, the bones of her face showing through.', 'Under the rot, the smell is your mother\'s. She never got far from that fight.'],
  choices: [
    { t: 'Lie down beside her', run: (c, a) => { a.heal(6); a.log('Found your mother\'s body by the water on day ' + c.day + '.'); return { text: ['You lie down in the mud next to what is left of her, until the light goes.'] }; } },
    { t: 'Walk on', run: (c, a) => { a.log('Found your mother\'s body by the water on day ' + c.day + ', and walked on.'); return { text: ['You walk on. There is nothing of her here any more.'] }; } }
  ] });

E({ id: 'mom_seen', trig: 'state', once: 1, prio: 4, when: c => c.F.twist === 'seen' && c.day >= (c.F.momGoneDay || 0) + 1 && c.rand() < .03,
  setup: (c, a) => { a.oldMom('limping'); },
  text: () => ['Across the clearing a big female tyrannosaur limps out of the trees. A long scar runs down her flank, and one leg drags.', 'It is your mother. She looks straight at you, and walks on.'],
  choices: [
    { t: 'Call to her', run: (c, a) => { a.trait('bold'); a.log('Saw your mother alive on day ' + c.day + ', scarred by the stranger. She walked on.'); return { text: ['You call. She stops, and turns her head. Then she goes on into the trees.'] }; } },
    { t: 'Let her go', run: (c, a) => { a.log('Saw your mother alive on day ' + c.day + ', scarred by the stranger.'); return { text: ['You let her go.'] }; } }
  ] });

/* ---------------- stalked ---------------- */
E({ id: 'ambush', trig: 'noticed', sp: ['raptor', 'trood'], timer: 4, prio: 8, cool: 20, when: c => !!c.e.ambush,
  text: c => [c.e.fromBlind ? 'It comes from your blind side, where there is nothing but dark.' : c.resting ? 'You were resting out in the open. You never heard it until it was on you.' : 'A rustle behind you, a single dry click, and you turn far too late.',
    c.e.sp === 'trood' ? 'A Pectinodon: huge eyes, hooked claws, and it is already in the air.' : 'Acheroraptors, low and fast, fanning out to cut you off.' + (c.e.scented ? ' They tracked you down the wind.' : '')],
  choices: [
    { t: 'Spin and bite', d: 'Then fight',
      run: (c, a) => { a.trait('bold');
        if (a.roll(.15 + c.stage * .22 - (c.blind ? .1 : 0))) { a.kill(c.e); const rest = c.near('raptor', 220); if (rest && c.e.sp === 'raptor') { a.fight(rest); return { text: ['You twist round and your jaws close on the first one in mid-leap. The others pull up short, and then come on.'], note: 'Fight them off.' }; } return { text: ['You twist round and your jaws close on it in mid-leap. It is over before it began.'] }; }
        a.hurt([18, 10, 5, 2][c.stage], c.e.sp === 'trood' ? 'killed by a Pectinodon' : 'killed by Acheroraptors', 'flank'); a.fight(c.e); return { text: ['Its claws find you first. Then you are fighting.'], note: 'Fight: bite, claw, tail.' }; } },
    { t: 'Run', need: noRun,
      run: (c, a) => { a.tire(40); if (a.roll(.3 + c.p.sta / 250 + c.stage * .1 - (c.limp ? .3 : 0))) { a.calm(c.e, 60); return { text: ['You bolt, crashing through everything, and somehow you are faster. When you stop, there is nothing behind you.'] }; }
        a.hurt([30, 18, 9, 3][c.stage], c.e.sp === 'trood' ? 'run down by a Pectinodon' : 'run down by Acheroraptors', 'limp'); a.fight(c.e); return { text: ['It runs you down. Claws hit your leg and you go down, rolling, and come up fighting.'], note: 'Fight: bite, claw, tail.' }; } },
    { t: 'Cry for your mother', need: momNeed,
      run: (c, a) => { a.mbond(.5); a.momDefend(c.e); a.momHurt(c.e.sp === 'raptor' ? 8 + a.rand() * 16 : 3); return { text: ['You scream. She is there almost before the sound ends, and they scatter like leaves.'], note: c.momHp < 55 ? 'She is hurt. She has been hurt before, for you.' : null }; } },
    { t: 'Into the water', need: c => c.wet ? null : 'No water close by',
      run: (c, a) => { a.calm(c.e, 60); if (a.roll(.18)) { a.hurt(20, 'taken by a crocodilian', 'limp'); return { text: ['They will not follow you into the river. Something else in the river does not mind at all.'] }; } return { text: ['You plunge in chest-deep. They pace the bank, then lose interest.'] }; } }
  ],
  timeout: (c, a) => { a.hurt([30, 18, 9, 3][c.stage], c.e.sp === 'trood' ? 'killed by a Pectinodon' : 'killed by Acheroraptors', 'flank'); a.fight(c.e); return { text: ['You freeze, and it hits you.'], note: 'Fight: bite, claw, tail.' }; } });

const bigName = c => c.e.tag === 'grudge' ? 'the big tyrannosaur from the carcass' : c.e.tag === 'rival' ? 'the notched-jaw rival' : 'the milky-eyed stranger';
E({ id: 'stalked_rex', trig: 'noticed', sp: ['trex'], timer: 5, prio: 8, cool: 60, when: c => !!c.e.ambush,
  text: c => [c.e.tag === 'grudge' ? 'The big tyrannosaur from the carcass. It has been following the smell of you for a long time, and now it is here.' : c.e.tag === 'rival' ? 'The notched-jaw rival steps out of the ferns behind you. It has been following your blood.' : 'The ground shudders. The milky-eyed stranger is right behind you, and it has been for a while.'],
  choices: [
    { t: 'Run', need: noRun, run: (c, a) => { a.tire(40); a.calm(c.e, 150); if (a.roll(.4 + c.stage * .1 - (c.limp ? .3 : 0))) return { text: ['You run until your lungs burn. It does not keep up. It does not need to: it knows your smell.'] };
        a.hurt([70, 42, 24, 10][c.stage], 'killed by ' + bigName(c), 'flank'); return { text: ['It catches you in three strides. One bite, and it lets you go, as if that was all it wanted.'] }; } },
    { t: 'Turn and face it', d: 'Roar into its face', run: (c, a) => { a.trait('bold'); a.calm(c.e, 150);
        if (c.stage >= 2 && a.roll(c.size > c.len(c.e) ? .6 : .25)) { a.scare(c.e, 30); a.log('Turned and faced ' + bigName(c) + ' on day ' + c.day + '. It backed down.'); return { text: ['You turn and roar into its face. It stops. For a long moment neither of you moves. Then it swings away.'], note: 'It will not forget.' }; }
        a.hurt([85, 52, 30, 14][c.stage], 'killed by ' + bigName(c), 'jaw'); return { text: ['It does not even slow down.'] }; } },
    { t: 'Drop flat in cover', need: c => c.cover >= .5 ? null : 'No cover here', run: (c, a) => { a.trait('wary'); a.calm(c.e, 150);
        if (a.roll(.5)) return { text: ['You press yourself into the ferns. Its feet come down either side of you. Then it moves on.'] };
        a.hurt([60, 36, 20, 8][c.stage], 'killed by ' + bigName(c), 'flank'); return { text: ['It noses through the ferns and finds you.'] }; } }
  ],
  timeout: (c, a) => { a.calm(c.e, 150); a.hurt([70, 42, 24, 10][c.stage], 'killed by ' + bigName(c), 'flank'); return { text: ['You hesitate. It does not.'] }; } });

E({ id: 'grudge_notice', trig: 'noticed', tag: 'grudge', timer: 5, prio: 6, cool: 90, when: c => !c.e.ambush,
  text: () => ['The big tyrannosaur from the carcass is in front of you. It knows you. It has been tracking you.'],
  choices: [
    { t: 'Back away, head low', run: (c, a) => { a.trait('wary'); a.calm(c.e, 150); return { text: ['You back away. It watches you go, and does not follow. Not today.'] }; } },
    { t: 'Run', need: noRun, run: (c, a) => { a.tire(40); a.calm(c.e, 150); return { text: ['You run. It lets you.'] }; } }
  ],
  timeout: (c, a) => { a.calm(c.e, 150); a.hurt([40, 24, 12, 5][c.stage], 'killed by the big tyrannosaur from the carcass', 'flank'); return { text: ['It closes the distance before you decide.'] }; } });

E({ id: 'bleeding', trig: 'state', cool: 240, prio: 3, when: c => c.bleeding && c.p.hp < 50,
  text: () => ['You are leaving a trail of blood. You can smell it yourself, and so can everything downwind.'],
  choices: [
    { t: 'Find deep cover and lie still', need: c => c.cover >= .5 ? null : 'No cover here',
      run: (c, a) => { a.trait('wary'); a.advance(40); a.cure('bleed'); a.heal(8); const followed = a.roll(.25); if (followed) a.spawn('raptor', { near: 420, stalk: 1 }); return { text: ['You crawl into the thickest cover you can find and lie still until it stops.'], note: followed ? 'Something followed the blood.' : null }; } },
    { t: 'Wash it in the water', need: c => c.wet ? null : 'No water close by',
      run: (c, a) => { a.cure('bleed'); if (a.roll(.2)) { a.hurt(20, 'taken by a crocodilian', 'limp'); return { text: ['You wade in and let the river take the smell. Something in the river tastes it.'] }; } return { text: ['You wade in and let the river carry the smell away.'] }; } },
    { t: 'Keep moving', run: () => ({ text: ['You keep going. So does the blood.'] }) }
  ] });

const ENDINGS = {
  territory: { title: 'The land is yours', text: 'You lived to see yourself the largest thing on the floodplain.' },
  wanderer: { title: 'Wanderer', text: 'You grew up, and you walked on. Somewhere beyond the hills, a land of your own is waiting.' },
  inheritor: { title: 'Inheritor', text: 'You outlived the old giant. This land is yours, and one day, so will be its young.' }
};

if (typeof module !== 'undefined') module.exports = { EVENTS, ENDINGS };
