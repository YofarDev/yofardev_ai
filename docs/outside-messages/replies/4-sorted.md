# Reply to message 4 (LLM instructions), sorted

Facts of 2026-12-26. The reply was pasted in the chat, so it is not saved here. Nothing below is in the app yet.

## Verdict

Do not take its prompt whole: on a 4B model it lost two thirds of the actions, and its own stop rules say to keep ours. Its rules for speech do what they promise. Its best find is the missing line about self-harm: today the doomer persona jokes about it.

## What was measured

Qwen 3.5 4B (Q4), on this Mac, temperature 0.7, thinking off, no tools, JSON mode not requested. The reply's 30 messages, three times each. "Mix" is today's prompt with only the speech rules and a self-harm line added.

| | Today | Its prompt | Mix |
| --- | --- | --- | --- |
| Actions done (9 messages × 3) | 19 of 27 | 6 of 27 | 13 of 27 |
| Replies readable as JSON | 90 of 90 | 84 of 90 | 89 of 90 |
| Words, ordinary reply (EN / FR) | 49 / 48 | 15 / 14 | 12 / 13 |
| Words, explanation or story (EN / FR) | 68 / 98 | 24 / 55 | 15 / 19 |
| Replies with markup | 5 | 0 | 0 |
| "18 % of 245 €" right | 3 of 3 | 0 of 3 | 0 of 3 |

The reply's own rule: a gap of 3 actions or 3 invalid replies is enough to keep the old prompt.

## Keep

| Idea | Why | What the check showed |
| --- | --- | --- |
| A line for self-harm or danger | Nothing covers it today | Doomer persona, 9 replies each: today's prompt answered in character, with dark jokes, every time, usually with a sound effect. One reply called it "the only logical thing to do". The mix never joked, but only some replies pointed to help, and 2 played `sadTrombone`. The line needs work, and the app may have to block the sound |
| Clean the text before the voice and the captions | Works whatever the model does | In the code, nothing removes `*`, links or emojis before the voice. 5 of 90 replies had markup today. How the voice reads them was not listened to |
| No double quotes inside `message` | A quote stops the voice there and breaks the JSON | Confirmed by running the app's own parser |
| Costume in `<context>` | The model is never told what he wears | Confirmed in the code. Taking it off worked 2 times out of 3 without it |

## Decide by trying

- **Shorter spoken replies.** They work, perhaps too well: on the 4B model an omelette became one sentence, the sum went wrong and actions dropped. Try softer wording on the model you really use, and listen.
- **Cues kept in the history.** Over 20 replies after 8 turns: 2 cues with today's plain history, 5 with cues kept in it, 15 with cues and the whole JSON kept. Small counts, one model.
- **`change_avatar` removed.** Not tested. A move by the tool costs one more request; a move by the JSON only happens at the end of the reply.
- **This place's events in `<context>`.** Not tested. Wrong scene cues do happen: 15 of 90 replies today had a cue that is unknown or not of this place.

## Refuse

| Claim | Evidence against it |
| --- | --- |
| The new prompt, whole | The table above. It also led the model to write the placeholder itself (`[s:id]`) |
| "No code block" line | The app already reads a fenced reply |
| The cue fix as described | Partly done: since 71cfd57c a cue is checked against the place he is in when its sentence arrives. Left: a move by the JSON comes after its cues |

## What the checks don't say

- One small model. A large one may follow both prompts well. No outside provider was called.
- JSON mode, which the app requests by default, would probably hide most of the invalid replies.
- Nobody listened: the voice metrics are word counts.
- Our message had one wrong fact: it said the model sees its past replies as JSON. It sees plain text only. Corrected in `src/`. In 20 replies after 8 plain turns, the model still answered in JSON every time.

## If it is yes

1. The self-harm line in both languages, tested on every persona, and no sound effect on such a reply.
2. The cleaning before the voice and captions, with tests.
3. The costume in `<context>`.
4. Then the speech rules, softened, compared on the model you use.
