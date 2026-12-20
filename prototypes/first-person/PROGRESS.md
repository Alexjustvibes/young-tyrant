# Round 4: where this stands

This is the current version. The round 3 version, with choice boxes, is kept in `../first-person-choice-boxes`.

## Built
- rules.js (numbers), sim.js (the living world), view.js (3D), hatch.js (egg), main.js (screen, map, controls). events.js, scenes.js and stage.js are gone.
- Goals per stage on the map, growth only through goals, stage-based attacks and calls, live button prompts, herds and packs that fight back, rivals, mate, nest, raids, young, territory, seven named conditions, rain note, fish.

## Checked in the browser with a simulated PS5 controller
- Hatching, play fights, exploring, night in the nest, learning the claw, a sibling answering a help call.
- Sniffing out a female, winning her, nest, eggs, two raids, growing into an adult.
- Stalking and killing an Edmontosaurus, feeding the young, marking ground, a last defence, the ending, Keep living, death and rebirth. Some steps were set up or fast-forwarded by the test, not played from start to finish.
- tools/hunt.mjs: sneaking feeds you at every stage, running at prey mostly gets you killed.

## Checked since (2026-12-20)
- Unattended play at all four stages in the browser: no errors, frame rate 54 or above at 1280x720.
- Claw hits count toward the juvenile goal; walking close past a herd makes it warn, then charge.
- Exhausted shows after about seven seconds of sprinting.
- Map, conditions panel and a fight fit at 1024x600; the title fits a phone.
- Fixes: shorter calm gaps for the baby, raptor packs only come for an adult's young, no repeated lines in the life story.

## Not checked
- A physical PS5 controller, sound by ear, frame rate on the player's own laptop.
- A whole life played from hatching to the ending in one go.

## What round 4 asked for
1. **Stages.** Baby: help and food calls, bite only. Juvenile: learns the claw by playing with siblings; help comes only if a sibling is near; no food call. Subadult: tail attack; the calls become Threaten and Attract mate; sniff finds females; rival males compete. Adult: prey is harder to find, hunger drains slower, you move slower.
2. **Goals** listed at the top of the map in simple words. Each goal met grows you, and that is the only way to grow.
   - Baby, "Eat, grow, and learn": explore, play fight with siblings, stay in the nest at night.
   - Juvenile, "Fend for yourself" (mother leaves, siblings drift off): hunt and stalk prey, learn the new attack.
   - Subadult, "Compete with other males and find a mate": reproduce, make a nest, protect your mate.
   - Adult, "Feed and protect your young": mark territory, defend your family.
3. **Fish** in the water.
4. **Rain** is not an event. It just rains, with a note that your scent cannot be detected.
5. **Only seven conditions:** exhausted, food poisoning, infection, broken bone, bleeding, starving, dehydrated. Names show on hover, and on the map view for the controller.
6. **No choice boxes.** Button prompts when you are close, as in Red Dead Redemption 2. Walk away, run or attack; predators chase. Time never stops. Unprovoked attacks have consequences: herds attack, other predators come. Fights are balanced and hard-earned, enemies relentless, dinosaurs react to being walked past. Rarely a moment of peace.
7. **It has to feel like there are real stakes.**

## How to test
- `node tools/fights.mjs [lives] [seconds]`: long random lives, then a table of fight balance.
- `node tools/hunt.mjs [lives] [seconds]`: can you feed yourself at each stage?
- `bash tools/test-helpers/sync.sh <scratch folder>` makes a copy with a simulated PS5 controller; serve that folder and drive it from the browser console with the helpers in `t.js` (`born`, `arena`, `duel`, `soak2`).
