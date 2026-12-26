# Give a silent character a life that belongs to the place he is in

You are an animation director who has designed idle behaviour for characters in games.

@include overview.md#The app

Between two messages the character is alone on screen, often for minutes. He breathes, blinks and looks around, but he looks around **a campfire, in all ten places**: on the beach he still glances at where a fire, a tent and an owl would be, and nothing that happens at the beach makes him react. We found this in the code; nobody has complained. The owner's taste is clear: few places, but very alive ones.

**Your job: design, for each place, what he looks at, what he notices and what he does alone, using only what the rig can do.** The hard constraint: no new painted drawing (a small vector shape is allowed if a sheet really needs it).

@include overview.md#How this exchange works

Start your answer with exactly this line: `Reply to message 3, facts of 2026-12-26`

**How we can check your ideas**: we can simulate an hour of idle life in a second and count what happens and how often, and we can film a few minutes. The owner judges the film by eye. Neither tells what is still pleasant after a week.

The timings and positions below are [Code].

---

# The facts

## What the rig can do

Head turn, nod and tilt; gaze; one brow number (both brows together, down or up); eyelid level (both eyes); 15 mouth shapes, numbered in the code: 0 rest, 1 pressed lips, 7 a small teeth-together opening, 10 wide open, 13 round "oh", 14 small round "oo"; breath depth; wind in the hair and hoodie cords; one drawn arm pose, a wave of 2.1 s (one arm, in any place; the app uses it for greetings, so use it rarely). **Nothing else**: no other arm or hand pose, no object in his hands, no turning or leaning of the body, no walking.

Looks are given as (x, y) from -1 to 1: x to his left or right as seen on screen (positive is the right side of the screen), y positive downwards. (0, 0) is the user. A value of 1 turns the head by about 20° or nods it by about 12°; the code below keeps ordinary idle looks well inside that and only touches go further.

## The picture

Each place is a picture of 832 × 1248 units, with him in the middle: his head is centred near x 422, y 668. Positions below are (left, top, right, bottom). The existing code uses hand-picked looks: a lamp at (608, 515, 765, 815) is looked at with (.75, .05), a bulb at (560, 170, 745, 430) with (.6, -.6). As a starting rule for others, take x = (X − 422) / 360 and y = (Y − 668) / 610 from the centre of the target [Computed from those two].

## The places

| Place | What can be touched | What moves by itself |
| --- | --- | --- |
| Campfire | fire (lower right, around x 656, y 934), owl (upper right) | fire crackles every 6–15 s; owl hoots every 25–60 s, glances every 8–17 s; fireflies; tent on the left |
| Mountain hut (he is indoors, the window is behind him) | nothing | snow outside; a far chalet whose window goes dark and lights again; chimney smoke |
| Living room | lamp (left), cat (right) | the cat's tail (3–8 s), ear (4–11 s), naps; a city window lights up (6–16 s); a moth at the lamp |
| Train | curtains: left (100, 120, 225, 755), right (590, 120, 715, 755) | landscape; a tunnel of about 10 s, first 50–110 s after boarding, then every 150–330 s; birds flying alongside |
| Library | clock (113, 268, 300, 830), lamp (608, 515, 765, 815), storm window (300, 70, 530, 520) | lightning every 13–30 s, thunder .7–1.9 s later; pendulum; the clock shows the real time; a mouse behind the books |
| Café | espresso machine (600, 470, 832, 840), window (273, 137, 551, 530) | a passer-by outside every 22–55 s, for 9 s; the window fogs over 45 s; a cat asleep; a neighbour's window. A served coffee takes about 5 s and is cold after 45 s |
| Beach | gull (625, 720, 725, 840), sea (0, 690, 832, 900) | a wave every 7.5 s; a big wave every 25–60 s; the gull looks around (2.5–7 s), flies off for 7–14 s when touched; a far flock (30–75 s); a sailing boat |
| Forest cabin | squirrel (520, 58, 654, 190), branch (230, 30, 560, 310) | a falling leaf (4–10 s); birds (25–60 s, for 15 s); the squirrel turns (7–18 s), hides for 8–16 s when touched |
| Spaceship | hanging lamp (150, 120, 225, 350), porthole with a planet (226, 130, 645, 530) | a meteor (14–36 s); a shuttle (50–120 s, for 17 s); radio chatter (35–80 s); silent storms and an aurora on the planet |
| Greenhouse | bulb (560, 170, 745, 430), plant (127, 535, 260, 710), basin (615, 760, 832, 900) | a drop falls into the basin (9–20 s); a butterfly every 25–65 s: flies in for 6.5 s, rests 5.5 s at (590, 204), flies out for 5 s; mist; a moth |

The app knows the exact moment of most of these. Exceptions: fireflies, the far chalet, the moths, the mouse, the café's cat and the neighbour's window, the far flock, the sailing boat, and the planet's storms and aurora run on fixed loops inside the Rive file, so the app cannot react to them.

Today he reacts to only two events: the fire's crackle and the owl's hoot. Touches make him look at the fire, the owl, a lamp, the cat or a curtain, nothing else.

The sounds are quiet and follow what is drawn. The tunnel must stay rare and automatic (the owner's decision); he may react to it.

## What he does today

The whole idle life, the same in every place:

@code ../../../lib/features/avatar/domain/services/stage_life/avatar_life.dart

`frame.dt` is the time since the last frame in seconds; `frame.numbers` go to the drawing; `glow` is the fire's brightness, always 1 away from the campfire; `wind` goes from 0 to 1 and blows in every place. `fingerX` and `fingerY` are the look asked by the user's finger; `touches` holds what was just touched; `events` holds what just happened in the place; `lampLook` is where the lamp of the place is. In the code, `share` is how much of a look the head carries, the eyes doing the rest; in your sheets, "share of the time" is something else. `glide` moves a value towards a target at a given speed.

Around it:

- When he speaks, or during a gesture, speech drives the head and only 15 % of the idle head movement remains.
- After 30 s without any activity from the user, a second system also makes him glance away for 1.2 s every 6 to 10 s. It stops when the user touches the screen or sends a message. Its later stages (2 min, 10 min) existed for an older drawing and show nothing now, so you may define your own.
- A mood (happy, sad, angry…) may add an offset to the brows.
- With "reduced motion" on, idle head movement is cut to 30 % and there is no wind.
- **Costumes** have habits: RoboCop's head moves in steps and never tilts; Batman's cape moves by itself; Singularity has a surge of light every 7 to 14 s, drawn on him and not known to the code above.

## Already refused

- Making the place shift with his head: tried, the owner found it strange.
- Props in his hands: an older version had them; they are not drawn any more.
- More places: two were removed to make the others better.
- Catching or following a snowflake, or shivering in a gust, at the hut: he is indoors.
- Small looks with the eyes alone: at .6 the pupil moves 1.6 px on a phone 390 px wide, so they need some head or a wider gaze.
- Longer looks while the cat sleeps: its naps last 1 to 3 s.

## What we already doubt

Do not just repeat these; go further or go elsewhere.

- Each place needs its own list of things to look at.
- Lightning, the tunnel and a big wave should make him react.
- He returns to the user's eyes 76 % of the time, which may feel like staring after a few minutes.
- Purely random timers may be what makes idle life look mechanical.

@include overview.md#What it costs us

Telling the app about an event it does not know (the mouse, the sailing boat) is cheap.

---

# What we want from you

1. **The principle** (ten lines at most): what makes idle life believable for minutes with a head, eyes, brows and breath only, and what in the current code works against it.
2. **One sheet per place**, all ten, each with:
   - 3 to 5 things to look at: name, look (x, y), share of the time, how long;
   - 1 to 3 reactions to events of that place: event, chance, delay, exact movement as a short timeline (time, head, gaze, brow, lids, mouth, breath), rest time before it can happen again;
   - one habit he has only there, seen about once every 2 to 5 minutes, that the owner would want to show to someone.
3. **The shared engine**: the rules that choose between looking, reacting, habits and returning to the user, in at most 40 lines of pseudocode. Say how it avoids repetition and what happens when two events come together.
4. **A quiet arc**: how he changes between 0 and 10 minutes of silence, and what brings him back.
5. **Costumes**: one change per costume to all this, no more.
6. **What to remove** from the current code.
7. **A budget table**: for each place, expected looks, reactions and habits per minute under your rules, with the calculation, so that we can compare it with a simulation.
8. **The order of checks**: which place to try first, and what in its film would make us drop the approach.

Each sheet must work with the shared engine but not depend on another sheet, so that we can keep some and leave others.

# What would make the answer useless

- Actions the rig cannot do (sipping, reading, waving at the gull with the other hand, shrugging).
- The same behaviour in ten places with other nouns.
- Constant activity: he must also be able to do nothing.
- Descriptions of a mood in place of numbers and times.
