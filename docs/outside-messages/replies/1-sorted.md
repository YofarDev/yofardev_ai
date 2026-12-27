# Reply to message 1 (moods), sorted

Facts of 2026-12-26. Sorted the same day. **In the app since 2026-12-27: ideas 1, 2, 3, 4 and 6** (contract v26, [docs/avatar.md](../../avatar.md)). The rest is not.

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
- In the picture above the controls were baked into the drawing, one mood at a time. The mouth bend has since been proven live (below); the other five have not.
- Costumes were checked in angry only. Frame cost was not measured.

## If it is yes

1. ~~Prove that the mouth bend works live on top of speech.~~ Done, see below.
2. ~~Add mouth bend and brow tilt to the Rive file, with the wider gaze.~~ Done.
3. ~~Write the mood table in the app: silent mouth, eyelids, gaze, head. Filter the idle gestures.~~ Done: `MoodFace` in `stage_life/mood_life.dart`.
4. Show the seven faces to a few people.
5. Add the sideways shift, then blush if you like it. Smiling eyes and tilted eyelids only if a mood still fails.
6. Fading over time, then costumes and reduced motion.

## The mouth bend, live (2026-12-26)

**It works.** Tried in a copy of the generator, played by the real Rive runtime (7.2, the app's).

![Rows 1 to 4: no bend, sad, happy, lopsided, on the 15 speech shapes. Then a mood arriving mid-word, frame by frame, and the costumes](1-mouth-bend.png)

| Check | Result |
| --- | --- |
| No bend, against today's file, 15 shapes | Same picture (at most 2 levels out of 255 apart) |
| Sad, happy, lopsided on 15 shapes | All read; teeth and tongue stay inside |
| Turning sad in the middle of a word, 48 frames | Smooth, and the lips still close on "p" |
| Batman, RoboCop, Singularity, head turned and lowered (sad only) | The bend follows |
| File size | Under 1 KB more, on 4.3 MB (measured on the first version, which has two fewer groups) |

Not measured: frame time on a phone.

## In the app (2026-12-27)

One spoken reply per mood, in the macOS app with its real voice, filmed: the seven faces show, the corners stay bent while he speaks, and the face settles again after the last word.

| Check | Result |
| --- | --- |
| Neutral, old file against new, 7 poses | Identical, pixel for pixel |
| Smile with the hoodie, Batman, RoboCop, Singularity | Reads on all four |
| Time per frame, profile build, busy Mac (95th percentile) | 1.6 to 2.1 ms, moods and neutral alike; 60 images a second leave 16.7 |

**Recipe**, for `rive/ghibli/gen.py`:

- View model: two new numbers, `bendL` and `bendR`, -1 to 1, default 0.
- Inside `fs_mouth`, before the mouth: bone `m_mid` at `(MX-99, MY-2)`, length 198. Groups `m_l_t` and `m_r_t` at `(MX, MY-14)`, rotation bound to `bendL` as [-.41, .41] and to `bendR` as [.41, -.41]. Each holds a bone of length 2 (`m_l`, `m_r`) at `(-200, -22)` and `(200, -22)`.
- `mouth`, `mouth_line` and Singularity's `esp_bouche` get `skin: {bones: [m_mid, m_l, m_r], weights: auto}`.
- Keep the automatic weights and these bone places: they let the curve handles near the corners follow only partly, which makes a clean arch. With one hand-written weight per point, the ends of the sad mouth go wavy.
- The corners move by about 80 at either end. For the reply's happy (+45), write about .56.

For later tests: every copy of `rive/ghibli` writes to `../../../assets/rive`. Give each its own `<folder>/rive/ghibli`, or they overwrite one another.
