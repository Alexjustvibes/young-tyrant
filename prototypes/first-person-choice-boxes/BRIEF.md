# Young tyrant, first-person prototype

QUESTION:   Does seeing the world through the dinosaur's own eyes, with choices that can be wrong
            or permanent, make one life feel like a real, fragile life rather than a menu?
BUILT FROM: prototypes/open-world (same seeded world, simulation and event deck), now in
            three.js r187 with a first-person camera at the dinosaur's eye height. The eye height
            and walking speed grow with you, so a hatchling looks up at ferns and an adult over them.
THROWAWAY:  yes. A keep means rebuilding in a real engine with proper models and animation.
TIMEBOX:    one sitting to build; two lives on different seeds to judge.
KEEP IF:    a player stops to check the wind before approaching, hesitates before wading a river,
            and can name the one choice that ruined (or saved) a life.
KILL IF:    the first-person view makes it harder to read what is around you than the top-down map
            did, or the irreversible outcomes feel like unfair dice rather than consequences.
RESULT:     2026-12-19 provisional: 61 events fuzzed over 313k choice runs with 0 errors and all
            three endings reachable; world sweep 200/200 seeds valid. In the browser, scripted lives
            (random choices, random walking and attacks, 13 lives) ran with no runtime errors; the
            nest chapter, all mother fates tried so far (leave, gored, croc), stalking packs, ambushes,
            bite/claw/tail, sniffing and the icon HUD were seen working. Still needs an uncoached
            playtest with a real player, and a check that the game holds 50 fps with the new animals.

## Round 2 (from the first playtest notes)

- Chapters: a full-screen numeral at hatching, leaving the nest, losing your mother, subadult, adult.
- Chapter one is the nest: your mother brings back prey and tears it open, carries you to water in her
  jaws, picks you up and brings you back if you stray, sleeps around the nest, and fights off a
  Pectinodon egg thief if you cry for her. Late eggs can hatch into a second sibling, or never hatch.
- How you lose her is rolled per life and pushed by what happened: she leaves (and may answer your
  call), is driven off by the stranger, is gored hunting a Triceratops, is taken by a crocodilian at
  a crossing, or sickens from wounds she took defending you and dies. Some can be survived if you
  intervene. She can come back later: feeding (and may or may not know you), dead by the water, or
  scarred and limping.
- Butterfly effects: wounds (bleeding, broken leg, limp, cracked ribs, infection, lost eye, damaged
  jaw, tail) slow you, raise your scent and change later odds. A lost eye darkens one side of the
  view and stalkers favour that side. A tyrannosaur you robbed may hold a grudge and track you.
- Stalkers: a director sends predators along your scent trail. You hear their footsteps, rustling
  and clicks positionally; they circle to your blind side and ambush if you do not spot them first.
  Healing happens only while resting (crouched, still), and resting in the open draws them.
- Controls: bite (click/F), claw (right-click/G), tail (R), sniff (Q) shows scent trails, call (V, and B for food),
  pause (Esc/P). New prey: Mesodma (small mammals) and gar in the rivers.
- HUD: icons that fill (heart, stomach, water, egg for age) and injury/condition icons; moonlit nights.

## PS5 controller (2026-12-19)

- `js/gamepad.js` reads the pad (deadzone, triggers, unmapped Sony layouts); `pollPad` in main.js maps
  it. Sticks walk and look, L2 or L3 runs, R2 bite, R1 claw, L1 tail, Cross act, Circle crouch, Square
  sniff, Triangle call for help, D-pad down call to food, touchpad or D-pad up map, Options pause. Menus: D-pad or left stick, Cross.
- Prompts follow the last device used. Choice cards ignore Cross for 0.45 s so a mashed button cannot
  choose. Unplugging pauses. Look speed and invert are in the pause menu and are remembered.
- Tested with a simulated DualSense in the browser, not yet with a physical one. Not known: whether the
  claude.ai artifact frame lets pages see controllers; the title screen says so if it does not, and
  `play.command` (double-click) runs the game locally instead.

## Round 3: events you watch (2026-12-19)

- Every event now plays out in the world. `js/stage.js` is the toolkit (lunge, flee, charge, nuzzle,
  rescue...), `js/scenes.js` has one intro per event and one outcome per choice, plus timeouts. The
  camera direction always stays with the player; a script may suggest a direction until they look away.
  Timed choices appear over the action. Skip jumps to the end. The red note text is gone (the unused
  `note:` fields are still in events.js).
- The outcome is decided when you choose; the scene shows it. Health, food and wounds on the HUD change
  when the blow or the meal lands.
- Sniff: yellow food, blue water (along a walkable route), red hunters, green family, pale = too big for
  you. Food and water also mark a rough area on the map that fades. Footprints show only while sniffing,
  never on the map, and each trail ends at the animal that made it.
- Map: zoom and pan, meat icon for carcasses you have seen or smelled.
- Two calls: help (Triangle / V) and food here (D-pad down / B). The nearest of mother or siblings
  answers. They come to food only when their own hunger is below 60.
- Red screen bug: the bite effect was switched on with the class `go`, which is also the orange button
  style, so a full-screen layer turned orange. Claw and the hit marker shared it. Effects now use
  `fx-on`; only buttons use `go`.
- Checked in the browser: 318 scene runs without errors, 3 random lives, simulated DualSense, keyboard.
  Not checked: a physical controller, sound by ear, frame rate on the player's laptop.

## Wrong and irreversible choices (new here)

- Straying: after the nest chapter (or slipping out of the nest at night), wander far while young
  and you can lose your mother for good. The nest is wiped from your map until you find it again.
- Meal thieves: while you eat, a bigger tyrannosaur or a raptor pack may follow the blood. Fight
  for the carcass and you can die over it; give it up and it is gone.
- Scent: the wind (the pale arrow on the map rim) carries your smell. A predator downwind tracks you even
  when you are hidden, from twice as far if you are bleeding or have just eaten; hiding from a pack
  that has your scent is the wrong answer.
- Water: crocodilians hunt anything wading or drinking. Going still in the water is the wrong answer.
- Defensive herbivores: Edmontosaurus herds with calves, Triceratops, Pachycephalosaurus and
  Ankylosaurus come at a young predator that gets too close instead of running.

## Checks

    node tools/sweep.mjs     # 200 seeds: every world valid, reachable and different
    node tools/events.mjs    # every event, choice and timeout against random states
    node tools/pad.mjs       # controller buttons, triggers, deadzone

The journal is gone; the story of the life is shown only on the end screen.
