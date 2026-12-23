# Baby stage plan

Status: draft, 2026-12-22. Items marked **(proposal)** are Claude's suggestions and open to change. Everything else comes from Alexis's brief or the current code.

## The goal

A cinematic dinosaur story where small choices come back later. You see it through the hatchling's eyes. Only the baby stage is being worked on; the later stages stay in the code, untouched, until this one is good.

**First thing to finish:** hatching, up to the end of the egg thief scene. About ten minutes of play **(proposal)**.

## Three kinds of play

| | What happens | Who has control |
|---|---|---|
| Cutscene | The story moves forward. Always first person, no cuts to an outside camera **(proposal)** | The game, though you can still turn your head a little **(proposal)** |
| Free play | Explore, play, eat, sleep. Button prompts as now | You |
| Big choice | The action slows, choices appear, a timer bar runs down | You, under pressure |

**This changes an earlier rule.** Round 4 said "no choice boxes" and "time never stops". To keep what that protected, slow-motion choices are saved for the big story moments, about five in the whole baby stage **(proposal)**. Everything else stays as button prompts.

## Opening cutscene: first shot list

**Replaced on 2026-12-22 by Alexis's 14-frame storyboard** (`docs/storyboards/opening/alexis_storyboard.png`). It is one unbroken first-person take: the camera is the player's head, and panning makes the world feel bigger. It ends with a "Press X to leave the nest" tutorial prompt. Rough moving version: `opening_rough.mp4`, made by `godot/tests/story_opening.gd`. The table below is kept for its sound notes.

This is the starting point for the storyboards. Timings are guesses **(proposal)**.

| # | What you see | What you hear | Time |
|---|---|---|---|
| 1 | Darkness, then a warm glow through the shell | Heartbeat, muffled rumbling | 6 s |
| 2 | You push. Cracks spread and light comes in | Shell cracking, your own breathing | player's pace |
| 3 | The shell gives way. Everything is too bright, then settles | Sound opens up: wind, insects | 5 s |
| 4 | You look left and right: siblings, broken shell, eggs that have not hatched | Chirping | 8 s |
| 5 | You look up at the sky through the trees | Wind, a far-off call | 6 s |
| 6 | Your mother's head comes in from the side. Her eye finds you. She nuzzles you and the view rocks | Low rumble, her breath | 12 s |
| 7 | The other chicks run to her, begging | Loud chirping | 6 s |
| 8 | She turns and walks off to hunt. You feel her footsteps fade | Footsteps, getting quieter | 8 s |
| 9 | You look out past the nest: herds in the distance | Herds calling across the valley | 10 s |
| 10 | The view settles at your eye height. You can move | Quiet | - |

**Storyboard method (proposal):** Claude poses each shot in the game and sends rough frames. Alexis draws over them, the same way the rex was made.

## The egg thief

**Species (proposal): Anzu**, a feathered, crested, beaked dinosaur about 3.5 m long. It lived in the same time and place as T. rex, and it would look nothing like the rexes. To a hatchling it would be huge.

The other option is Pectinodon, a small raptor-like hunter. It is already in the game as a simple model, and already sneaks up on the nest in some lives while your mother is hunting.

**It needs these movements:** creep, look around, pick up an egg, run with an egg, threaten, strike, get hurt, flee.

## The first choice

You have had time to learn the controls. Your mother is away. The thief steps into the nest and starts on the eggs. The world slows down.

- **Attack**
- **Run**
- **Let the timer run out:** you freeze, and that counts as a choice **(proposal)**

What you did before the scene changes how it goes, so there is no dice roll **(proposal)**:

| Choice | What came before | What happens | What comes back later |
|---|---|---|---|
| Attack | You played with your sibling | It joins in. Together you drive the thief off. No eggs lost | That sibling sticks by you. The thief is wary of you |
| Attack | You ignored your sibling | You fight alone. It drops the egg, but cuts your snout | A scar you can see for the rest of your life |
| Run | Either | You hide and hear it happen. An egg is gone | One less sibling. The thief comes back, bolder |
| Freeze | Either | Your sibling steps in instead of you, and is hurt | It limps, falls behind, and may need you later |

**The delayed payoff (proposal):** the eggs you saved hatch later in the baby stage. A new sibling, or an empty space in the nest, is the first proof that the choice mattered.

## How consequences are remembered

- Every big choice saves a few plain facts: eggs left, sibling's trust, sibling hurt, scar, thief's boldness.
- Later scenes read those facts. They never just say "she will remember that"; you see it.
- Each fact should show up at least twice: once soon, once much later.
- Branches join back up at the main story scenes, so the work stays manageable.

## Later baby scenes (ideas, not designed)

From the `young-rex` prototype: the first meal, the first hunt, the river crossing, and the stranger who drives your mother away. The stranger is the cloudy-eyed male, who is already in the game.

## What exists and what is missing

| Piece | Now | Needed |
|---|---|---|
| Hatching | You push out of the egg from inside | Join it to the cutscene without a break |
| Mother | Hunts, brings food, defends, carries you | A scripted entrance and a nuzzle movement |
| Siblings | One to three, at random | A fixed cast, so the story can count on them |
| Unhatched eggs | None or one, at random | A fixed number that can be stolen or saved |
| Herds | In the world, still the old simple models | Placed in view for shot 9. Fine at a distance |
| Cutscenes | None in the Godot version | A small system for timed shots |
| Slow-motion choices | None in the Godot version | Slow-down, choice buttons, timer bar, controller support |
| Saving | Only settings are saved | Needed once the baby stage is longer than one sitting |

## Timeline

In order. Each step ends with something to look at or play, and the next waits for approval unless it says otherwise.

| Step | What gets made | Alexis | Claude | Done when |
|---|---|---|---|---|
| 1. Storyboards | Frames for the ten shots | Draws over them | Poses rough frames | Every shot is approved |
| 2. Thief design (alongside 1) | Model, colours, skeleton | References and drawovers | Builds it | It is approved in Blender |
| 3. Rough opening | The whole cutscene, playable, with basic movement | Plays it | Builds it | The pacing feels right |
| 4. Rough choice | Slow motion, timer, both choices and freezing, using the Pectinodon as a stand-in | Plays it | Builds it | The choice feels tense |
| 5. Thief scene | Real thief, its movements, all four outcomes | Picks what to change | Builds it | All four outcomes play through |
| 6. Payoffs | Eggs hatch or do not, the scar, the limp, the thief's return | Plays it at least twice | Builds it | Two different lives feel different |
| 7. Polish | Sound, light, final movement | Final notes | Builds it | A new player gets through it without help |

Then plan the next baby scene the same way.

**Rough before pretty:** steps 3 and 4 use stand-ins on purpose. If the pacing or the choice does not work, it is cheap to change then.

## Decisions still open

1. Thief: Anzu or Pectinodon?
2. Cutscenes: first person all the way through, or some outside shots?
3. How many siblings and eggs? Suggested: two siblings and three eggs.

## Storyboards

Rough frames for the opening: `docs/storyboards/opening/`. Made by `godot/tests/story_shots.gd`, which poses each shot in the game. Waiting for Alexis's drawovers.

Found while making them: the nest in the test world is ringed by trees, so shot 9 has no view of the herds. The frames use a more open spot. The real cutscene needs the nest placed somewhere with a view.

Decided 2026-12-22 (Alexis): the nest and egg models get upgraded after the storyboards and the rough scene are settled, not before. Alexis is drawing their own storyboards from the rough frames.

Second pass on the opening, 2026-12-22, from Alexis's notes (`opening_rough_v2.mp4`): dark veined egg with beams of light and no pulsing; solid shell pieces that stay in the nest; the first sibling startles you; the mother peeks in low, then raises her head, leans in at an angle, and her nostrils flare; the chicks jump and stumble after her; she has a heavier walk ("trudge") and each footfall shakes the view. The egg, shell, nest floor and nostrils are in the real game; the acting is still only in `godot/tests/story_opening.gd`.

Eggs, third pass (2026-12-22): amber membrane with branching vessels, star-shaped breaks and speckled shells, after Alexis's references. Video: `storyboards/opening/opening_rough_v3.mp4`. The nest itself is still the old model.

Nest (2026-12-22): rebuilt after Alexis's references as an earth mound with a leaf bed, twigs and dried fronds. Animals now stand on the nest's own surface; `godot/tests/nest_clip.gd` measures clipping through the whole cutscene. Video: `storyboards/opening/opening_rough_v4.mp4`. Alexis has more egg notes coming as a drawover.
