# Young tyrant: open-world prototype

QUESTION:   Does a free-roaming 2D world, where the story choices are triggered by what you
            do, where you go and the state of your body, feel expansive and different on every
            life, even with the same species?
CORE VERB:  Roam, then decide: approach or hide. Contact with the world (an animal, a place,
            hunger, nightfall, a wound) raises a wordless instinct choice, and its outcome
            changes your body, your kin and the world.
THROWAWAY:  yes. A keep means rebuilding in a real engine (2D or 3D), not shipping this code.
TIMEBOX:    one sitting to build; two 15-minute lives on different seeds to judge.
KEEP IF:    a player on a second life meets a different chain of events (different mother's
            fate, different rival, different place they die) and can tell you the story of each
            life unprompted.
KILL IF:    roaming feels like dead time between menus, or the events feel like a random deck
            rather than a consequence of where you went and what state you were in.
RESULT:     2026-12-19 provisional: world sweep 200/200 seeds valid and distinct; event fuzz 0 errors
            over 208k choice runs; played in browser (herd, mother leaving, first night, raptor
            ambush, death screen, phone layout) at about 46 fps. Still needs an uncoached playtest.

## What makes each life differ

- World: seeded terrain (uplands to the west, the seaway coast to the east, rivers, lakes,
  swamps, forest, fern meadow, open flats) and seeded landmark positions.
- Threads chosen per seed: whether you have a sibling, whether your mother leaves at dawn or
  is driven off by the stranger, the stranger's home range, when storms come.
- Emergent: predators make their own kills, herds flee and regroup, carcasses rot, the
  drought dries the shallows from day 4.
- Event deck: each event has a trigger (approach, being noticed, a place, your state), a
  condition on the world and your body, and stage-gated choices.

## Body state carried through a life

health, hunger, thirst, stamina, growth (hatchling, juvenile, subadult, adult), lasting wounds
(scarred flank, limp, bitten jaw, infection), temperament (bold or wary), kin and relationships.

## Checks

- `node tools/sweep.mjs`  world sweep over 200 seeds: determinism, landmark placement,
  reachability from the nest, distinct maps.
- `node tools/events.mjs` fuzzes every event and choice against random bodies and worlds.
