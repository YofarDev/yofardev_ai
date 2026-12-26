# Reply to message 1 (moods), sorted

Facts of 2026-12-26. Sorted the same day. Nothing below is in the product.

![Seven moods: today, free changes only, six new controls](1-moods-faces.png)

Real drawing, rendered from a copy of the generator, silent, each mood at full strength.

## Verdict

A very good reply: its figures about our rig are right, and its recipes work when drawn. Its best find is that the mouth matters more than the brows: today he **smiles through bad news**, and no brow setting can hide it. With its six controls I can tell all seven faces apart, even with the head about 120 px wide.

## Keep

| # | Idea | Why | What the check showed |
| --- | --- | --- | --- |
| 1 | **Bend the corners of the mouth**, left and right apart | Removes the smile from sad and angry | The biggest change of all. Works on the closed mouth and on "aa" |
| 2 | **Tilt the brows**, mirrored | Height alone can't say sad or angry | At the lowest height the brows sink into the top of the glasses; tilted and less low, they stay readable |
| 3 | **Give each mood its own silent mouth, eyelids, gaze and head** | Needs no new drawing | Enough for happy, surprised, thinking and embarrassed. **Not enough for sad and angry**, which still smile a little |
| 4 | **Wider gaze** (±34/±26 instead of ±24/±16) | Today's look down is about 1.5 px on a phone | Visible at phone size, the pupil stays in the eye. Idle looks must shrink to match (×.7/×.6) |
| 5 | **Shift the brows and mouth sideways** for thinking | A doubtful look | Reads well: one brow up, mouth off to the side |
| 6 | **No yawn, pout or raised brows over a mood** | They fight it | Confirmed in the code: in silence, a raised-brow gesture (+.9) cancels an angry brow (-.81). While he speaks it is already cut by 70 % |
| 7 | **Surprise fades in about 10 s** | It is an event, not a state | Logic only, not tried |

## Decide by trying

- **Blush**: reads at once, but the three slanted strokes are a manga sign on a painted face. Try it with and without the strokes.
- **Smiling eyes** for happy: warm, but the half-covered eyes can look sly. The open smile may be enough alone.
- **Tilted eyelids**: small effect next to the brows. First to drop.
- **Fading over time** (hold 4 s, then settle to 50 to 75 %): sensible, but only watching him for a few minutes will tell.
- **Narrower speech mouths per mood** (×.85 and so on): tried on "aa" only, looks fine. Bending the corners does most of the work.

## Refuse

- **Free changes first, then see**: fine as a step, not as a stopping point. Sad and angry still smile.
- **Two frown creases on Batman's mask**: the mask already has a painted frown, in every mood. More strokes would add to it. The mouth carries the mood there.
- **Singularity's lower eyelid**: red lights cover his eyes. The mouth works, and so do the faint brows.

RoboCop's light bars are neither kept nor refused: his helmet hides brows and eyes, but the bent mouth already reads as angry. Look again once the mouth exists.

## What the checks don't say

- **I judged the faces, knowing the answer.** The reply's test is the honest one: show them unlabelled to about ten people, and redo any mood fewer than seven name correctly.
- Still pictures only: no transitions, blinks or real speech.
- The controls were baked into the drawing one mood at a time. Making the bend add to a moving mouth inside the Rive file is **the main technical risk**, and it is not proven.
- Costumes were checked in angry only. Frame cost was not measured.

## If it is yes

1. Prove that the mouth bend works live on top of speech. If it doesn't, stop and rethink.
2. Add mouth bend and brow tilt to the Rive file, with the wider gaze.
3. Write the mood table in the app: silent mouth, eyelids, gaze, head. Filter the idle gestures.
4. Show the seven faces to a few people.
5. Add the sideways shift, then blush if you like it. Smiling eyes and tilted eyelids only if a mood still fails.
6. Fading over time, then costumes and reduced motion.
