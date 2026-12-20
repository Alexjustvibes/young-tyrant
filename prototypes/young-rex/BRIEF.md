# Young tyrant: chapter one prototype

QUESTION:   Can wordless "instinct" choices (timed, physical, no dialogue) carry Telltale-style
            drama and make a player feel they ARE a young tyrannosaur?
CORE VERB:  Choose an instinctive action under pressure, then live with what it did to your
            body and your kin.
THROWAWAY:  yes. A keep means rewriting the chapter in the real engine, not shipping this file.
TIMEBOX:    one sitting to build; a 10-minute playthrough to judge.
KEEP IF:    a fresh player reacts to a loss (the runt, the river, the mother) and replays to
            change it, unprompted.
KILL IF:    choices read as a quiz ("which answer is right?") rather than instinct, or the
            player only cares once the science notes explain it.
RESULT:     2026-12-19 provisional: the branch walk reaches all 6 endings; still needs an
            uncoached playtest.

## Branch map

hatch -> meal (timed) -> raid (timed) -> morning -> hunt -> river (timed) -> stranger (timed) -> end

State carried between scenes:
- fed     belly. Drops by 1 at the six-week skip and in the drought.
- wound   0 unhurt, 1 scarred, 2 lame. Never heals within the chapter.
- sense   from waiting in the egg or reading the river. It turns some dangers into clean escapes.
- runt    alive only if you stand over it at the raid while not starving.
- bond    with the runt. Decides whether it sticks to you at the river.
- grudge  set by biting the largest sibling at the first meal. Paid off at the hunt and the end.
- near    whether you crossed the river beside your mother. Changes the climax.

Endings: The long walk, Two together, Alone, plus deaths: Lost in the dark, Taken by the river,
The stranger.

Run the walk: `node walk.mjs`
