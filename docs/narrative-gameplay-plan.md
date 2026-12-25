# Narrative-Survival Gameplay Plan

Status: locked in, 2026-12-25 (from Alexis's creative direction session; builds directly on `docs/baby-stage-plan.md`, `opening.gd`, and `thief.gd`).

## Core Vision

**Young Tyrant** is a slow-burn, dialogue-free, first-person narrative survival game in the spirit of *Red Dead Redemption 2*'s camp chapters:
- **Survival creates stakes, story drives pacing.** Growing up is never a 5-minute chore checklist (`0 of 4` errands). Each life stage is a **4–6 day Act (~35–50 minutes)** so players genuinely settle into the nest, bond with their mother and siblings, and feel the weight of irreversible consequences.
- **Zero dialogue, pure sensory storytelling.** No speech, no "she will remember that" popups. You read relationships, trauma, and consequences through body language, scars, limps, empty spaces in the nest, and how family members react to you.
- **Warm haven at the nest, real danger at the edges.** Inside the clearing you can breathe, play, and bond. Wandering out of Mother's earshot, staying out past dusk, or provoking a herd carries real survival peril.
- **Permanent consequences, fair checkpoints.** Sleeping at dusk saves a **Dawn Checkpoint** (`user://save.json`). Dying hurts—you lose that day's progress and wake back at Dawn—while permanent story consequences (a lost egg, a scar, a limping sibling) stay locked in.

---

## Pacing & Survival Rhythm

| Pillar | Old (Arcade Round 4) | New (Narrative Survival) |
|---|---|---|
| Day length (`Sim.DAY`) | 6 min (`360 s`) | **10 min (`600 s`)**, with voluntary sleep at dusk/night |
| Survival drain (`HUNGER` / `THIRST`) | `0.20` / `0.22` per sec | **`0.115` / `0.13` per sec** (calm exploration feels unhurried; sprinting/injury still dangerous) |
| Baby stage growth | Finishes in ~6 min via 3 chores (`explore 4`, `play 3`, `night 1`) | **Act-driven (5 Days):** subtle physical growth each morning; Stage 0 → Stage 1 triggers after Day 5's climax |
| Map & HUD | Always-on bars + floating yellow `?` chore icons | **Dynamic RDR2 HUD:** bars & minimap fade out during calm healthy play and reappear when hungry, hurt, sniffing, threatened, or peeking (`H` / D-pad left); no `?` chore icons |
| Saving & Death | No save; instant full restart | **Dawn Autosave** on every morning wake + **Continue** on title + **Wake at Dawn** on death |

---

## Act I: Baby Stage — The 5-Day Arc

Act I features **3 slow-motion "Big Choice" peaks** (Days 2, 4, and 5) bridged by quiet free-play bonding days.

| Day | Chapter Beat | What Happens | Gameplay & Emotional Focus |
|---|---|---|---|
| **Day 1** | *First Light* | Hatching (`opening.gd`). Mother nuzzles you, leaves on her first hunt, and returns with food. Dusk falls and Mother calls the litter in to sleep. | Learning your clumsy body, meeting the Bold and Gentle siblings, first shared meal, sleeping safe in the nest. **No egg thief yet**—Day 1 belongs to warmth and attachment. |
| **Day 2** | *Alone in the Nest* | Mother ranges farther to hunt. You explore the meadow edge with a sibling. In the afternoon, **Big Choice #1: The Egg Thief (`thief.gd`)** strikes while Mother is away. | Contrast between quiet meadow exploration and sudden, personal stakes: Fight, Run, Call Mother, Freeze, or miss it if you wandered too far. |
| **Day 3** | *Aftermath & New Life* | Immediate butterfly payoff: if you ran, the thief returned in the night; if an egg survived, **a new chick hatches** at the nest (or you wake beside broken shell); if you fought, you bear a wound/scar; if you froze, your sibling limps and stays close. Rain rolls in. | Sitting with the consequences of Day 2. Quiet care, nursing wounds, bonding with the new hatchling (or feeling the absence). |
| **Day 4** | *The River Outing* | Mother calls the whole litter on a **semi-guided outing** down to the river crossing (RDR2 "ride out" feel: full player control while she leads and waits). **Big Choice #2: River Ambush** — a crocodile/predator lunges as a sibling slips near the water (intervene, warn/call Mom, or pull back). | Seeing how vast Hell Creek is outside the clearing; testing trust and courage in open country. |
| **Day 5** | *The Stranger* | The cloudy-eyed rival male encroaches on Mother's range. **Big Choice #3: Act I Climax** — distract him for Mother, shield your siblings, or bolt into the forest. Childhood ends here, bridging into **Act II: Juvenile**. | Everything you learned and every surviving sibling matters. Your choices determine who enters Juvenile stage with you and in what condition. |

---

## Cast & Quiet Gameplay (Between Cutscenes)

### Recognizable Siblings (No Dialogue or Nameplates)
1. **Bold Sibling** (the one who startled you in `opening.gd`): Slightly warmer/darker markings, wanders farthest from the nest, initiates play-fights, chases beetles, mimics calls.
2. **Gentle Sibling**: Slightly lighter/paler coat, stays closer to the nest and unhatched eggs, nuzzles you when hurt, freezes when big shadows pass.
3. **Saved Hatchling (Day 3, conditional)**: Smaller, trails *you* like you're the older sibling—living proof that your Day 2 choice mattered.

### Tactile Non-Combat Verbs (Contextual RDR2 Prompts)
- **Bring a sibling along:** Chirp near a sibling so they trot with you to the treeline, investigate bones/tracks, and react to passing herds together.
- **Food-sharing micro-choices:** When Mother drops a carcass, shove in first or yield to a hungry/limping sibling (quietly shapes `family_bond` and immediate nuzzle/closeness behavior).
- **Play-stalking & clumsy chases:** Crouch in ferns to ambush a sibling, chase beetles/mesodma, with weighty baby inertia and occasional tumbles if you turn too sharply while sprinting.
- **Semi-guided outings with Mother:** Walk beside her, fall behind to sniff something, or sprint to catch up while she rumbles and waits.
- **Huddle to sleep:** At dusk/night, curling up in the nest advances cleanly to Dawn and writes your checkpoint save.

---

## Two-Layer Butterfly Consequence System

Saved inside `Sim.F` and persisted in `user://save.json`:
1. **Big Choice Facts** (permanent cast/world state):
   - `thief` (`choice`, `way`, `egg_lost`, `day`), `scar`, `sib_limp`, `late_one` (whether saved egg hatched), `river_choice` (Day 4), `stranger_choice` (Day 5).
2. **Quiet Habit Spectra** (tracked silently from free play—never shown as numbers):
   - `boldness` (fighting, wandering far, standing ground vs. hiding/calling Mother).
   - `family_bond` (sharing food, exploring with siblings, checking on hurt kin, huddling at dusk).

Every major fact should pay off **at least twice**: once soon (next morning/day in Act I) and once much later (Juvenile help calls, Subadult encounters, or end-of-life chronicle).

---

## Implementation Phases

- **Phase 1 (Now):** `StoryDirector` (`story.gd`), Dawn autosave & Continue / Wake-at-Dawn flow, 10-minute days + calmer drain, Day 2 Thief timing & Day 3 hatching payoff, Baby growth decoupled from chore checklist, floating `?` chore removal, and dynamic RDR2-style fading HUD.
- **Phase 2 (Next):** Clumsy baby inertia/stumbles, distinct sibling markings + personalities, quiet bonding verbs (sibling follow walk, play-stalking, food-sharing micro-choices).
- **Phase 3:** Day 4 Mother's River Outing (semi-guided walk + Big Choice #2) and Day 5 The Stranger Climax (Big Choice #3 → Juvenile transition).
