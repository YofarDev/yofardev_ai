# Make seven moods readable on a painted face that has one eyebrow number

You are a character animator who also rigs 2D faces for real-time use.

@include overview.md#The app

The model picks a mood with each reply. Five of the seven moods look almost the same on the current face. Nobody has complained: we found this by reading the code, and the character was redrawn recently, so the older face that did show moods is gone.

**Your job: design the smallest set of changes that makes each mood recognisable on this face, silent and while speaking.** The hard constraint: no new painted drawing. New simple vector shapes (a curve, an ellipse, a soft blush) are allowed.

@include overview.md#How this exchange works

Start your answer with exactly this line: `Reply to message 1, facts of 2026-12-26`

**How we can check your ideas**: we can render still images and short clips of any mood, and ask people to name the mood. That says whether a mood is recognised, not whether it is pleasant over a long conversation.

---

# The facts

## Moods

`neutral, happy, sad, angry, surprised, thinking, embarrassed`. The mood holds until a later reply sets another, so a mood can stay for minutes, mostly in silence. [Code]

Behind each mood there is already a full description, in the terms of facial action units (0 to 1). The old face used all of it; the new one mostly ignores it. The comments in it speak of the old face. `left` and `right` are the viewer's. [Code]

@code ../../../lib/core/models/performance/mood_presets.dart ::: EmotionVector emotionForMood

## What reaches the painted face

Only these numbers reach the drawing: head turn, head nod, head tilt, gaze x and y, **one brow number**, eyelid level, one of 15 mouth shapes, breath. Of the mood itself, only the brow number survives. Lids, cheeks, lip corners, jaw and left/right differences are dropped. [Code]

brow = ((inner brow up + outer brow up) / 2 − brow lower) × 0.9, on a scale of -1 to 1. [Code] The largest value a mood can give is therefore .9. Before the × 0.9 the moods give: [Computed]

| neutral | happy | sad | angry | surprised | thinking | embarrassed |
| --- | --- | --- | --- | --- | --- | --- |
| 0 | .15 | .175 | -.9 | 1 | .05 | .075 |

So angry and surprised move the brows; the other five sit within .175 of each other.

The mood also colours some of the head motion during speech, through valence and arousal. We have not described how here; assume the effect is subtle. [Doubt]

## The parts of the face

The whole picture is 832 × 1248 units. The head spans about x 323 to 521 and y 535 to 802; the mouth is centred at (423, 752). A phone shows the picture filling the screen, cropped at the sides, so the head is about a third of the screen's width: about 120 logical pixels on a phone 360 wide, or 0.6 logical pixel per unit and 0.1 per fp. Sizes below are in "face pixels" (fp); 1 fp ≈ 0.16 unit, so 100 fp ≈ 16 units.

| Part | How it is made | What it can do today |
| --- | --- | --- |
| Head | painted layers bent as if on a rounded volume | turn ±.36 rad, nod ±.22 rad, tilt ±.244 rad |
| Brows | two painted images | one shared number: from 7 units lower at -1 to 11 units higher at +1; at -1 each rotates .12 rad (mirrored, inner ends down), at +1 .07 rad the other way |
| Eyes | vector: white shape, iris ellipse 80 × 107 fp, glint, shade, upper lash line | iris moves ±24 fp sideways, ±16 fp up and down; one lid number for both eyes, from -1 (open) to +1 (shut), 0 being half closed; gaze goes from -1 to 1 on each axis; there is no "wider than open" and no lower lid |
| Mouth | one closed vector outline plus a line, teeth and tongue clipped inside | blends in 75 ms between 15 speech shapes |
| Lower lip | a short vector line | fixed |
| Glasses | painted, in front of the eyes | follow the head |
| Cheeks | part of the painted face | nothing |

Positions of the vector and painted parts, in fp (x to the right, y down, the face's axis at x 1021):

- brows: left x 638 to 916, y 849 to 931; right x 1111 to 1390, y 842 to 922. The fringe is drawn in front of them and may hide part of them [Doubt];
- glasses: x 522 to 1523, y 914 to 1252, so their top edge just meets the brows;
- an open eye: x 722 to 878, y 975 to 1110 (the other one mirrored); the upper lash line is about 10 fp thick;
- mouth centre: (1030, 1480).

The mouth is a closed curve defined by (half-width, height of the corners, top, bottom), in fp from its centre, negative being up. The outline is a 9 fp dark line, so a gap of a few fp reads as a closed mouth.

| Shape | | Shape | | Shape | |
| --- | --- | --- | --- | --- | --- |
| rest | 200, -36, 0, 3 | p b m | 158, -14, 2, 6 | f v | 150, -14, -8, 26 |
| th | 165, -20, -14, 44 | t d | 168, -20, -16, 52 | k g | 160, -18, -18, 64 |
| ch sh | 112, -4, -26, 52 | s z | 182, -26, -14, 30 | n l | 165, -20, -14, 46 |
| r | 124, -8, -22, 56 | aa | 166, -26, -34, 136 | e | 192, -32, -24, 82 |
| ih | 186, -32, -20, 56 | oh | 104, 0, -40, 104 | ou | 66, 4, -26, 52 |

The rest shape has its corners 36 fp above the centre: a slight smile. **Every silent mood wears that smile, sad and angry included.** [Code]

There is no blush, no sweat drop, no tear, no anger mark. The old face had blush, sweat and an anger mark.

## What else moves the same numbers

- **When silent**, an idle life runs: breathing (3.5 to 5.2 s per cycle), blinks every 2 to 6 s, small looks around, a head tilt from time to time, and every 20 to 45 s a small face gesture (yawn, long exhale, raised brows, pout). It writes the same numbers as the mood. Its brow is 0 except during those face gestures (between -.45 and +.9). The mood's brow is added to it, then the sum is clamped to -1..1.
- **When speaking**, the speech engine moves the head and picks the mouth shapes from the sound; the idle brow is reduced to 30 %, the mood's brow stays.
- **Gestures** (wave, nod, shake, think, laugh) are short offsets of 0.9 to 2.1 s added on top.
- **Costumes**: Batman's mask hides the brows and has a painted frown that never changes; eyes and mouth stay visible. RoboCop's helmet and red visor hide the brows and the eyes; only the mouth stays, and he never tilts his head. Singularity recolours him and covers his eyes with two red lights that follow the gaze and flatten with the eyelids; brows (faint) and mouth stay.
- **Reduced motion** is a user setting that cuts idle head movement to 30 %. Moods must still read with it on.

## Already refused

- 3D or a new character: the owner chose 2D and validated this face by eye.
- Going back to the previous face, which was fully vector and had complete expressions: its look was rejected.
- Making the whole place move with the head: tried, the owner found it strange.

## What we already doubt

Do not just repeat these; go further or go elsewhere.

- The rest mouth needs at least a flat and a downturned version.
- The two brows need separate angle and height.
- A mood held for minutes may become a mask; perhaps it should be strong at first and then settle.
- Seven moods may be too many for this face.

@include overview.md#What it costs us

---

# What we want from you

1. **Verdict on the list of moods** (one paragraph): which pairs will stay confusable whatever we do on this face, and whether to merge or drop any.
2. **The new controls**, six at most, in order of value: name, range, which part it moves, by how much in fp or radians at each end, and what it breaks if combined with a speaking mouth or a blink. For each: how to check it, and the result that would make us drop it.
3. **A recipe table**: one row per mood, one column per control (existing and new), with exact values, plus head tilt, nod, gaze and lid biases. The rows must differ enough to be told apart on a head about 120 logical pixels wide on a small phone; say which difference does the work for each pair that is close.
4. **Behaviour in time**: how a mood arrives, holds for minutes and leaves; how it mixes with idle life, blinks, speech mouth shapes and gestures. Exact durations and formulas, short enough to code.
5. **Speaking mouths**: how to carry a mood on the 15 speech shapes without drawing 15 × 7 mouths. Give the formula on (half-width, corner height, top, bottom) and a worked example for "aa" and for the rest shape in *sad*, *angry* and *happy*. Lip closures (p, b, m) must still close.
6. **Costumes**: what carries the mood when the mask or the helmet hides the brows (three lines per costume at most).
7. **What to remove**: anything we have today that hurts the reading of moods.
8. **The order of checks**: the cheapest test that could prove most of this wrong goes first.

Each control and each rule must stand alone, so that we can keep one and leave the rest. In the recipe table, mark the values that lose their meaning if a new control is refused.

# What would make the answer useless

- General facial animation theory without values for this rig.
- Solutions that need new paintings, 3D or a neural model.
- Values that ignore the smile built into the rest mouth or the glasses in front of the eyes.
- "Make it subtle" or "tune to taste" in place of a number.
