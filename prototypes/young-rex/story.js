// Chapter one of the young tyrannosaur path. Story data only: no DOM code here,
// so walk.mjs can explore every branch in Node.
const STORY = (() => {
  const S0 = () => ({ fed: 0, sense: 0, bond: 0, wound: 0, runt: 1, big: 1, grudge: 0,
    near: 0, saved: 0, first: 0, withMother: 0, log: [] });
  const hurt = s => { s.wound = Math.min(2, s.wound + 1); };
  const nodes = {};

  nodes.hatch = {
    when: 'Before dawn', where: 'Inside the egg',
    scene: () => ({ time: 'predawn', props: ['nest', 'eggs', 'mother'] }),
    text: () => [
      'Dark. Warm. The world is a curve of shell pressed against your snout.',
      'Beyond it, something enormous breathes, and the ground shifts with every breath. Around you, muffled scratching. The others are waking.'
    ],
    field: 'Fossil tyrannosaur embryos suggest a hatchling was roughly a metre long, and much of that was tail.',
    choices: [
      { t: 'Break through', d: 'Push with your egg tooth until the shell gives',
        run: s => { s.first = 1; return { text: ['The shell cracks, then splits. Cold air floods in. You are the first one out, slick and shaking, into a world that smells of rotting fern.'], note: 'First into the world.', go: 'meal' }; } },
      { t: 'Wait and listen', d: 'Stay still and learn the sounds outside',
        run: s => { s.sense++; return { text: ['You lie still. A deep, closed-mouth boom rolls through the shell: your mother. Insects. Wind in the conifers. Something small and quick, far off in the ferns.', 'When you finally break free, you already know the sounds of the world.'], note: 'You notice what the others miss.', go: 'meal' }; } }
    ]
  };

  nodes.meal = {
    when: 'Dawn', where: 'The nest',
    scene: () => ({ time: 'dawn', props: ['nest', 'hatch', 'mother'] }),
    text: s => [
      s.first
        ? 'Two more hatchlings tumble out beside you. One is already larger than you, and already shoving. The other is the smallest of the clutch, the runt.'
        : 'Two siblings are already squirming in the nest litter. The larger one has claimed the warmest hollow. The smallest, the runt, keeps getting pushed out of it.',
      'A shadow falls across the nest. Your mother lowers her vast head and drops a strip of torn meat among you. Every hatchling lunges.'
    ],
    field: 'No one knows whether tyrannosaurs cared for their young. Their closest living relatives, birds and crocodilians, often do.',
    timer: 7,
    choices: [
      { t: 'Fight for the biggest piece', d: 'Bite whoever is in the way',
        run: s => { s.fed += 2; s.grudge = 1; return { text: ['You clamp onto the meat, and onto your larger sibling\'s snout with it. It squeals and lets go. You gulp down the biggest share until your belly is tight.'], note: 'Your larger sibling will remember that bite.', go: 'raid' }; } },
      { t: 'Grab a scrap from the edge', d: 'Take whatever falls loose',
        run: s => { s.fed += 1; return { text: ['A shred of meat tumbles free in the scramble. You snatch it and swallow it whole. Not much, but something.'], go: 'raid' }; } },
      { t: 'Hang back with the runt', d: 'It is being trampled',
        run: s => { s.bond++; return { text: ['You stay at the edge of the nest beside the runt. You eat almost nothing. When the scramble is over, the runt folds itself against your side to sleep.'], note: 'The runt will remember you stayed.', go: 'raid' }; } }
    ],
    timeout: () => ({ text: ['You hesitate, and the moment is gone. The meat disappears into the others. You sleep with an empty belly.'], note: 'Hesitation has a cost.', go: 'raid' })
  };

  const freeze = s => {
    s.runt = 0;
    return { text: ['You press flat into the litter and do not breathe. The raptor crosses the nest in three quick steps. A thin squeal, then nothing.', 'When you dare to look, the runt is gone.' + (s.bond ? ' The place against your side is already cold.' : '')], note: 'The nest is smaller now.', go: 'morning' };
  };

  nodes.raid = {
    when: 'Night, eleven days later', where: 'The nest',
    scene: () => ({ time: 'night', props: ['nest', 'hatch', 'eyes'] }),
    text: s => [
      'Your mother is gone. Hunting. The nest is quiet except for breathing' + (s.bond ? ', and the runt is warm against your side.' : '.'),
      'A fern frond moves that the wind did not touch. At the edge of the clearing, two points of starlight blink. Eyes.',
      ...(s.sense ? ['You heard it before you saw it: the soft click of a hooked claw on dry wood.'] : []),
      ...(s.fed === 0 ? ['You are weak with hunger. Your legs feel far away.'] : [])
    ],
    field: 'Acheroraptor, a feathered dromaeosaur roughly the size of a wolf, hunted in the same forests. A nest of hatchlings would be an easy meal.',
    timer: 6,
    choices: [
      { t: 'Freeze in the litter', d: 'Make yourself nothing', run: freeze },
      { t: 'Bolt into the ferns', d: 'Run, and do not look back',
        run: s => {
          if (s.fed === 0 && !s.sense) return { text: ['You burst from the nest and run blind into the dark. The raptor does not follow you. It does not need to.', 'You run until the nest is gone, until every fern looks the same. Weak with hunger, you curl up among the roots to wait for warmth that does not come.'], go: 'death:lost' };
          s.runt = 0;
          if (!s.sense) hurt(s);
          return { text: ['You burst out of the nest and into the ferns. Behind you, a squeal cut short.',
            s.sense ? 'You knew where the gap in the ferns was. You were through it before the raptor turned its head.' : 'Something tore at your flank as you ran: a long, raking cut.'],
            note: s.sense ? 'Your legs are your best weapon.' : 'That cut will scar.', go: 'morning' };
        } },
      { t: 'Stand over the runt and hiss', d: 'Make yourself big',
        run: s => {
          hurt(s);
          if (s.fed === 0) { s.runt = 0; return { text: ['You rise over the runt, hissing, but hunger has hollowed you out. The raptor kicks you aside like litter. A hooked claw rakes your flank.', 'When you scramble back to the nest, the runt is gone.'], note: 'Hunger made you weak.', go: 'morning' }; }
          s.bond++; s.saved = 1;
          return { text: ['You rise over the runt with your jaws wide, hissing. It is absurd. You are a mouthful.', 'The raptor kicks, and a hooked claw rakes your flank. But the noise carries. A boom shakes the ground, and the raptor is gone before your mother crashes into the clearing.'], note: 'The runt will not leave your side now.', go: 'morning' };
        } }
    ],
    timeout: freeze
  };

  nodes.morning = {
    when: 'Morning', where: 'The nest',
    scene: () => ({ time: 'dawn', props: ['nest', 'hatch', 'mother'] }),
    text: s => s.saved
      ? ['Grey light. Your mother stands over the nest, breathing hard. The ferns still smell of raptor.', 'The runt sleeps folded against your wounded side.']
      : ['In the grey light your mother returns, jaws dark from a kill. She lowers her head to the place where the runt used to sleep, breathes in once, and turns away.', 'There is no mourning here. There is only the next meal.'],
    field: 'Growth rings in tyrannosaur bones suggest many young died early. Those who survived their first years grew astonishingly fast.',
    choices: [{ t: 'Grow', d: 'Six weeks pass', run: () => ({ go: 'hunt' }) }]
  };

  nodes.hunt = {
    when: 'Six weeks later', where: 'The forest edge', hunger: 1,
    scene: s => ({ time: 'day', props: ['roots', 'you', ...(s.runt ? ['runt'] : [])] }),
    text: s => [
      'You have doubled in length, and nearly all of it is leg. Your mother still kills for the family, but her kills come less often now, and you are always hungry.',
      ...(s.wound ? ['The scar along your flank pulls when you run.'] : []),
      ...(s.runt ? ['The runt is never more than a few strides behind you.'] : [])
    ],
    field: 'Young tyrannosaurs were long-legged, light and fast. They probably hunted very different prey from the adults.',
    choices: [
      { t: 'Stalk the burrow', d: 'A Didelphodon dens under the roots. Its bite can crack bone.',
        run: s => {
          s.fed += 2;
          if (s.sense) return { text: ['You wait downwind until your legs ache. At dusk the furry little hunter noses out of its burrow, and you take it in one snap.'], note: 'Patience feeds you.', go: 'river' };
          hurt(s);
          return { text: ['You dig at the burrow, and the burrow bites back. Teeth sink into your leg before you finally pin the animal and kill it.', s.wound === 2 ? 'You eat well. You limp away.' : 'You eat well, and bleed a little.'], note: 'Your leg will remember this.', go: 'river' };
        } },
      { t: 'Chase dragonflies by the water', d: 'Easy to catch, never enough',
        run: s => {
          s.fed += 1;
          if (s.runt) { s.bond++; return { text: ['You spend the day snapping at dragonflies in the reeds, the runt splashing beside you. Small mouthfuls, but you hunt as one.'], note: 'You and the runt move as one now.', go: 'river' }; }
          return { text: ['You spend the day snapping at dragonflies in the reeds. Small mouthfuls, but you do not go to sleep starving.'], go: 'river' };
        } },
      { t: 'Steal from your mother\'s kill', d: 'Push in under her chin',
        run: s => {
          if (s.grudge) { s.fed += 1; hurt(s); return { text: ['Your larger sibling is already there. It has not forgotten the nest. It hits you shoulder-first and bites down on your leg until you let go of the meat.'], note: 'Old grudges, new scars.', go: 'river' }; }
          s.fed += 2;
          return { text: ['You slip in under your mother\'s jaw and tear away a mouthful. She rumbles, but she lets you. Your larger sibling feeds beside you and ignores you.'], go: 'river' };
        } }
    ]
  };

  nodes.river = {
    when: 'The dry season', where: 'The shrinking river', hunger: 1, timer: 6,
    scene: s => ({ time: 'drought', props: ['river', 'croc', 'mother', 'you', ...(s.runt ? ['runt'] : [])] }),
    text: s => [
      'The rains fail. The floodplain cracks into plates of mud. Your family follows the shrinking river, and so does everything else.',
      'An Edmontosaurus herd grazes on the far bank. Your mother wades in. The water is brown and slow, and on the sandbar lies a log that is not a log.',
      ...(s.wound === 2 ? ['Your bad leg aches. You are slower than you were.'] : [])
    ],
    field: 'Large crocodilians hunted the rivers of Hell Creek. At your size, you are exactly what they eat.',
    choices: [
      { t: 'Cross now, close to your mother', d: 'Stay in her shadow',
        run: s => {
          s.near = 1;
          const t = ['You swim tight against your mother\'s flank. The crocodile watches, but it does not come near something her size.'];
          if (s.runt && s.bond < 2) { s.runt = 0; t.push('The runt hesitates on the bank, then follows too late, alone in open water. The log moves.'); return { text: t, note: 'You will not forget the river.', go: 'stranger' }; }
          if (s.runt) t.push('The runt stays pressed against you the whole way.');
          return { text: t, go: 'stranger' };
        } },
      { t: 'Wait for the crocodile to move', d: 'Cross later, alone', run: s => wait(s) },
      { t: 'Run downstream to the shallows', d: 'Longer and safer, away from the family',
        run: s => {
          s.near = 0; s.sense++;
          const t = ['Downstream, the river spreads thin over gravel. You splash across without swimming a stroke. It takes until dusk to find your family again.'];
          if (s.runt) { s.bond++; t.push('The runt followed you, every step.'); }
          return { text: t, note: 'You are learning to read the land.', go: 'stranger' };
        } }
    ],
    timeout: s => wait(s)
  };

  function wait(s) {
    s.near = 0;
    if (s.wound === 2 && s.fed <= 1) return { text: ['You pace the bank until the crocodile slides off the sandbar and sinks out of sight. Then you go.', 'Halfway across, your bad leg will not kick. The water bulges beside you.'], go: 'death:river' };
    const t = ['You pace the bank until the crocodile slides off the sandbar and sinks out of sight. Then you cross fast' + (s.wound === 2 ? ', your bad leg dragging, as something bumps you underwater.' : '.') + ' Your family is far ahead.'];
    if (s.runt) { s.bond++; t.push('The runt waited with you.'); }
    return { text: t, go: 'stranger' };
  }

  const gone = (s, t) => {
    s.big = 0;
    t.push('Your larger sibling never leaves the carcass. The stranger turns on it.');
    if (s.runt) t.push('The runt is with you, panting.');
    t.push('By morning, your mother has not come back.');
    return { text: t, go: 'end' };
  };

  nodes.stranger = {
    when: 'Dusk', where: 'The kill', timer: 5,
    scene: s => ({ time: 'dusk', props: ['carcass', 'stranger', 'mother', 'you', ...(s.runt ? ['runt'] : [])] }),
    text: s => [
      'Your mother has brought down a young edmontosaur. For the first time in weeks there is more meat than mouths.',
      'Then the ground carries a different footstep. A stranger walks out of the trees: a full-grown tyrannosaur, heavier than your mother, one eye milky from an old bite. It does not roar. It walks toward the carcass with its head low.',
      s.near ? 'You are close beside your mother. You feel the rumble building in her chest.' : 'You are across the clearing, still wet from the river.',
      'Your larger sibling keeps eating, as if nothing is happening.'
    ],
    field: 'Many tyrannosaur skulls carry healed bite wounds on the face, most likely from fights with their own kind.',
    choices: [
      { t: 'Run for the trees', d: 'Get away from the giants',
        run: s => gone(s, ['You run. Behind you, the clearing erupts with a crack of jaws and a scream that is not a roar. You do not stop until the noise is far behind.']) },
      { t: 'Stay close behind your mother', d: 'Stand with her',
        run: s => {
          if (!s.near) hurt(s);
          if (s.wound === 2 && s.fed <= 1) return { text: [s.near ? 'You hold your ground behind her legs.' : 'You sprint across the clearing toward her, and the stranger\'s tail sweeps you off your feet.', 'Your bad leg folds as you try to rise. The stranger\'s head swings down toward the movement.'], go: 'death:stranger' };
          s.withMother = 1;
          const t = [s.near ? 'You hold your ground behind her legs.' : 'You sprint across the clearing toward her. The stranger\'s tail clips you as you pass, and something in your side tears.',
            'She fights, and she loses. Torn and bleeding, she gives up the kill and walks into the dusk. You follow her. So does your larger sibling' + (s.grudge ? ', keeping its distance from you.' : '.')];
          if (s.runt) t.push('The runt follows you.');
          return { text: t, note: 'You chose your mother.', go: 'end' };
        } },
      { t: 'Hide in the fallen log', d: 'Watch from the dark',
        run: s => gone(s, ['You squeeze into a hollow log and watch through a crack. The fight is short. Your mother staggers into the dark, bleeding. The stranger begins to eat.']) }
    ],
    timeout: s => gone(s, ['You freeze in the open. The stranger\'s good eye passes over you. It wants the meat, not you. The fight is short, and your mother is driven off into the dark.'])
  };

  const deaths = {
    lost: { title: 'Lost in the dark', time: 'night', text: 'The ferns hold their warmth for an hour after sunset. Then the cold comes.' },
    river: { title: 'Taken by the river', time: 'drought', text: 'The river closes over you without a sound. On the far bank, your family keeps walking.' },
    stranger: { title: 'The stranger', time: 'dusk', text: 'It is over quickly. The stranger goes back to the carcass.' }
  };

  function ending(s) {
    if (s.withMother) return { title: 'The long walk', time: 'night', props: ['mother', 'you', ...(s.big ? ['big'] : []), ...(s.runt ? ['runt'] : [])],
      text: ['Your mother limps north through the night, and you follow the sound of her breathing.' + (s.runt ? ' The runt walks pressed against your side.' : ''), 'She is hurt and so are you. There will be no kill tomorrow, and maybe not the day after.' + (s.grudge ? ' Your larger sibling walks apart from you, and watches.' : ''), 'But you are still a family.'] };
    if (s.runt) return { title: 'Two together', time: 'night', props: ['you', 'runt'],
      text: ['Your mother does not come back. You and the runt sleep under the ferns, pressed together against the cold.', 'Tomorrow you will have to hunt for both of you. Tonight, you are not alone.'] };
    return { title: 'Alone', time: 'night', props: ['you'],
      text: ['Your mother does not come back. Your siblings are gone. You sleep under the ferns alone, small and very awake.', 'Tomorrow you will hunt. There is no one left to hunt for you.'] };
  }

  return { S0, nodes, deaths, ending, start: 'hatch' };
})();
if (typeof module !== 'undefined') module.exports = STORY;
