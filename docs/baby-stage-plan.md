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

You have had time to learn the controls. Your mother is away. The thief steps into the nest and starts on the eggs. The world slows down. Outcomes below are Alexis's, 2026-12-25, except where marked.

| Choice | What happens | What comes back later |
|---|---|---|
| Fight | You bite it and it injures you. Your siblings attack too and are knocked off. It gets away. It drops the egg, which survives **(proposal: Alexis did not say)** | The scar **(proposal)** |
| Run | It gets away with an egg | It comes back the next night |
| Call for mother | She comes and kills it, but only after it has picked up an egg, and the egg is smashed in the fight | It never comes back |
| Freeze (the timer runs out) | Your sibling steps in for you and is hurt **(proposal)** | It limps, and may need you later **(proposal)** |
| You were not there | No scene, no choice and no words. When you return there are only clues: one egg gone, the egg beside it broken with its membrane spilled, and footprints leading off into the plants | One less sibling |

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
| Hatching | You push out of the egg and the cutscene follows without a break | - |
| Mother | Comes in, nuzzles you and leaves to hunt; then hunts, brings food, defends, carries you | - |
| Siblings | Always two at the start | - |
| Unhatched eggs | Always three. For now one hatches on the second day | A way to steal or save them |
| Herds | Placed in view of the nest, still the old simple models | Fine at a distance |
| Cutscenes | The opening (`godot/scripts/opening.gd`) | The same for the thief scene |
| Slow-motion choices | A rough one, with the egg thief (`godot/scripts/thief.gd`) | Alexis's verdict on whether it is tense |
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
3. How many siblings and eggs? The game now uses the suggested two siblings and three eggs, as in the storyboard.

## Storyboards

Rough frames for the opening: `docs/storyboards/opening/`. Made by `godot/tests/story_shots.gd`, which poses each shot in the game. Waiting for Alexis's drawovers.

Found while making them: the nest in the test world is ringed by trees, so shot 9 has no view of the herds. The frames use a more open spot. The real cutscene needs the nest placed somewhere with a view.

Decided 2026-12-22 (Alexis): the nest and egg models get upgraded after the storyboards and the rough scene are settled, not before. Alexis is drawing their own storyboards from the rough frames.

Second pass on the opening, 2026-12-22, from Alexis's notes (`opening_rough_v2.mp4`): dark veined egg with beams of light and no pulsing; solid shell pieces that stay in the nest; the first sibling startles you; the mother peeks in low, then raises her head, leans in at an angle, and her nostrils flare; the chicks jump and stumble after her; she has a heavier walk ("trudge") and each footfall shakes the view. The egg, shell, nest floor and nostrils are in the real game; the acting is still only in `godot/tests/story_opening.gd`.

Eggs, third pass (2026-12-22): amber membrane with branching vessels, star-shaped breaks and speckled shells, after Alexis's references. Video: `storyboards/opening/opening_rough_v3.mp4`. The nest itself is still the old model.

Nest (2026-12-22): rebuilt after Alexis's references as an earth mound with a leaf bed, twigs and dried fronds. Animals now stand on the nest's own surface; `godot/tests/nest_clip.gd` measures clipping through the whole cutscene. Video: `storyboards/opening/opening_rough_v4.mp4`. Alexis has more egg notes coming as a drawover.

The opening is in the game (2026-12-24): `godot/scripts/opening.gd` holds the acting and the timing. You push out of the egg yourself, can turn your head a little, can hold the button to skip once you are out, and leave the nest with ✕ or E. The game picks the nest's place in every new world: open ground with a view, water near, herds in sight, branches at the edges of the first look at the sky, and not next to the raptor den. `godot/tests/story_opening.gd` plays it and saves pictures, `opening_check.gd` tries pausing, skipping and restarting, and `nest_clip.gd` still measures clipping.

Notes on the opening from Alexis, 2026-12-24: a turn of the rex's head is now shared from chest to skull and each feather hangs from its root, so the neck no longer stretches; the herds graze 70 to 150 m off and scattered; the mother's muzzle pushes the broken shell aside (`godot/tests/snout_clip.gd` measures it); the last look round is about twice as fast. Still to do: the sound, which Alexis finds weird.

Notes on the rex herself, 2026-12-24: the line round the face became a dark brown stripe that swallows the eye and fades to a point on the jaw; the throat melts into the jaw; the feet and shins take the back's dark brown. She has proper eyelids and a clear, faintly misty third eyelid that blinks from the front corner and is out of sight otherwise (`eyelids()` in `blender/scripts/export_rex_game.py`, `blink()` in `godot/scripts/rex.gd`). `blender/scripts/repaint_rex.py` repaints a finished model.

Then, same day: the upper lid follows the foot of her brow, whose bone is unchanged, and the face below fills out to meet the lower lid; nostrils are teardrops. The egg's membrane has vessels at four depths, softer and fainter the further back (`inside.png`, `depths.png`). When it breaks it seeps clear goo (`goo.png`, drawn in `inside.gdshader`): it wells up on the broken edges, runs down in fine trails and strings across the holes. A few strands let themselves down in front of the camera at different depths and lengths (`STRINGS` in `godot/scripts/hatch.gd`).

Forward-facing eyes and new feet, 2026-12-24, after Alexis's references:

- **Face** (`blender/scripts/rex_face.py`, used by the exporter for all three ages): the eyes face forward, with a narrower snout and wider cheeks; the nostrils are real hollows; the teeth curve out of gum ridges and are stained in the adult, only faintly in the youngster, not at all in the chick.
- **Feet** (`blender/scripts/build_rex_feet.py`): three thick, spread, weight-bearing toes with curved claws and a raised dewclaw. Every toe has its own two bones, so it spreads under weight and gathers in the air. Run it before `build_rex_anims.py`, which uses those bones. It prints how wide any gap in the skin is.
- **Movement**: the walk was reworked with weight and rolling feet. It is our own; the reference walk is copyrighted, so nothing was traced from it, least of all the head.

Next round, same day, after Alexis's notes (the bird-like jerks and the last great cracks were tried and dropped):

- **Babies** (`blender/scripts/rework_rex_baby.py`): reshaped from the grown rex, less cartoonish: slimmer body, longer legs, boxy snout, brow, amber eyes set wide and high and a touch cross-eyed (`cross` in `godot/scripts/rex.gd`). Order for a rebuild: rework_rex_baby, build_rex_feet, build_rex_anims, export_rex_game.
- **Legs**: a half-way bone at the ankle (`hock_l/r`) keeps the leg round when it folds, and the foot's skin moves with exactly the same weights as the shin, so no line shows.
- **Mouths** (`mouth()`, `lip()` in `blender/scripts/rex_face.py`): the lips hang over the gums like a shelf and the teeth come out from under them. The babies' stay small and hidden.
- **The mother's head** (`bust()` in `rex_face.py`), after Alexis's front view: narrow for its depth, a boxy snout with a straight lip, a deep chin set back behind an even row of stained teeth, a flat forehead, and bare brows that slant down to the nose in a glare. Her eyes and lids face dead ahead (`turn`, `lids`; `look` and `cross` in `rex.gd` must agree with them). The youngster still has the older head shape.
- **Heads**: smooth, never jerky, no glancing from side to side. Chicks and mother face the player straight on (`face()` in `godot/scripts/opening.gd`), except when sniffing, nuzzling, or when the chicks beg up at her. In play, family turns to you too (`drive()` in `rex.gd`).
- **The begging**: she comes up from the nuzzle and meets your eyes; the babies' begging draws her face down to them (`AT_THEM`, `DOWN`), she tilts her head at them once, only slightly (`MUM_HEAD`), and then she leaves.
- **First chick**: its whole face, straight on and close, is there as you look down from the sky (`MEET` and `PINS`).
- **Egg**: three breaks, each a blow, cracks running out, then pieces dropping, and then you break out. Few crumbs.
- **Goo** (`godot/scripts/goo.gd`, `goo.json`): clear and heavy like egg white. Ropes pour from the top edge of a hole, thin, part, draw back into a drop and fall. Every strand hangs from an edge.

## The rough choice

In the game since 2026-12-24 and reworked on 2026-12-25 after Alexis played it: `godot/scripts/thief.gd`. A Pectinodon, scaled up to about 4 m, stands in for the thief. Its walk and the outcomes are rough on purpose.

- **When:** about 75 seconds after you leave the nest, in daylight, while your mother is hunting. If you are more than 7 m from the nest it happens without you, but never while you are looking at the nest. To go straight to the choice, type `thief` as the world seed on the title screen.
- **The choice:** as its jaws reach the egg the world slows to 7% of its speed for six seconds. Run is Shift or L2, Fight is click or R2, Call mother is V or Triangle: the same buttons as in play.
- **The next night:** after you run, your mother goes hunting deep in the night and it comes again (`BACK_AT`). If you run again it comes the night after, while there are eggs.
- **The clues:** `Egg.smashed()` in `hatch.gd` is the broken egg; `show_wrecks()` in `view.gd` draws it and the tracks, which stay.
- **To tune the tension:** `LIMIT` (seconds to choose), `SLOW` (how slow) and `WAITS`, at the top of the file.
- **Checks:** `godot/tests/thief_check.gd` (what a player might try) and `godot/tests/thief_shots.gd` (pictures and film).

## Pacing of a baby's day

From Alexis's notes after playing, 2026-12-25. Everything is in `godot/scripts/sim.gd`.

- **Other dinosaurs** start and stay much farther from the nest: `KEEP_OFF`, 150 m and more for the big ones. The herds in the opening graze 125 to 190 m off (`GRAZE` in `opening.gd`).
- **Pectinodons** slip away from you by day unless you come within 8 m or are badly hurt. Trouble comes every 3 to 6 minutes by day, not every 30 to 60 seconds, and never close to the nest.
- **Your mother** hunts for real (`hunt()`): she picks an animal, stalks it, runs it down, eats a little and carries the rest home, about two and a half minutes in all. Then she stays a while and goes again.
- **Calling her** (V or Triangle) works within 140 m (`EARSHOT`). In range she drops what she is doing, comes and fights. Out of range nobody comes.
- **The opening** can be skipped from its first second once it has been seen; the game remembers that between sessions.
- **Checks:** `godot/tests/baby_days.gd` measures two days in numbers; `godot/tests/restart_check.gd` covers the title view, skipping and distances.
