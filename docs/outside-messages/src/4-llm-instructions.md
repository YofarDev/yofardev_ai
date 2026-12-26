# Rewrite the instructions of a model that speaks and acts through a character

You are an expert in writing system prompts that hold up across many models, including small ones, and in writing for the ear.

@include overview.md#The app

The system prompt grew by additions, one feature at a time. It never says that the reply will be **spoken**, never says how long it may be, and shows an example whose optional fields are all filled in. We have not measured how often a model gets something wrong; the question comes from reading the prompt.

**Your job: write the complete replacement, in English and in French.** The hard constraint: it must work with small models as well as large ones, and the names and formats marked "fixed" below must not change.

@include overview.md#How this exchange works

Start your answer with exactly this line: `Reply to message 4, facts of 2026-12-26`

**How we can check your ideas**: we can run the old and new prompts on the same 30 user messages with several models, count valid replies, misused fields and cues, and measure sentence lengths; the owner then listens. That does not show how a long conversation drifts unless we test one.

Everything under "The facts" is [Code], apart from "What we already doubt", which is our opinion.

---

# The facts

## The prompt today (English)

@code ../../../assets/txt/system_prompt_en.txt

## The prompt today (French, the default language of the app)

@code ../../../assets/txt/system_prompt_fr.txt

## The default persona, inserted at $PERSONA

@code ../../../assets/txt/persona_normal_en.txt

The user can pick another persona: *assistant* (a single sentence saying who he is), *doomer*, *geek*, *coach*, *philosopher*, *psychologist*, and a brutal political caricature meant as satire. Three of them (philosopher, psychologist, caricature) never say who the character is or what he looks like. "TheApp" stands for the character's real name; keep it as "TheApp".

## What the app puts in place of each $NAME (fixed)

| Placeholder | Becomes |
| --- | --- |
| `$backgroundList` | `campfire (feu de camp, bivouac, campfire at night), mountainHut (refuge, chalet de montagne sous la neige, snowy mountain hut), livingRoom (…), trainCompartment (…), library (…), cafe (…), beach (plage, mer, beach, seaside), forestCabin (…), deepSpace (espace, vaisseau, deep space, spaceship), greenhouse (…)` |
| `$moodList` | `neutral, happy, sad, angry, surprised, thinking, embarrassed, ` |
| `$costumeList` | `none, batman, robocop, singularity, ` |
| `$gestureList` | `wave, nod, headshake, think, laugh, ` |
| `$sceneEventList` | `campfire: flare, owlHoot, ; livingRoom: lightsOff, lightsOn, ; library: lightning, clockChime, lightsOff, lightsOn, ; cafe: espresso, ; beach: bigWave, seagulls, ; forestCabin: gust, lanternFlicker, ; deepSpace: meteor, warp, alienShip, lightsOff, lightsOn, ; greenhouse: lightsOff, lightsOn, ; ` |
| `$soundEffectsList` | 18 names: `spookyTheme, drumsRoll, crowdLaughing, audienceClapping, glassBreak, sadTrombone, magicWand, frenchTheme, batmanTheme, oldPhoneRingtone, policeSiren, hallelujah, doorKnocking, asianTheme, robotWalking, uwu, christmasBells, whoosh` |
| `$USERNAME` | `Username : <name>` and a line break, or nothing if the user gave no name. The label is the same in both languages |

A placeholder may be left out of the prompt or used once. The user can also replace the whole prompt with their own.

## What the model receives with each message

- The system prompt, the same on every turn, so that the provider can reuse it from its cache. **Nothing that changes from one turn to the next may go in it.**
- The history. The model sees its own past replies as **plain text only**: the `message` without its JSON, its mood or its acting cues. So nothing in the history shows it the format it must answer in, nor a cue.
- The current user message, which starts with a `<context>` block: what the app remembers about the user, the date, and the place where the character is now. The costume he is wearing is not given. The block looks like this (the labels are the same in both languages, the date is written in the user's language):

```
<context>
<free text: what the app remembers, absent if nothing>
Date : <long date>
Avatar Config :
{
"background": "campfire"
}
</context>

<the user's message>
```

- Tools, if the provider supports them and the user left them on: change of place or costume (`change_avatar`, two optional parameters: `background` and `costume`, with the same lists as the prompt), web search, reading a web page, weather, news, alarm, calculator, character counter. At most 3 requests per reply, tools included.

## What happens to the reply

- JSON output is requested from the provider. The only field needed is the text: `message` (`text`, `content` and `response` are also accepted). A plain-text reply also works, without mood or place.
- **The text is read while it arrives, and spoken sentence by sentence.** The voice starts when the first sentence is complete, so a long first sentence means a long silence. The text is also shown on screen, and each sentence appears as a caption.
- `mood` stays until a later reply changes it. On the current face, angry and surprised are visible and the others are barely so.
- `background` and `costume` in the JSON take effect **when the reply is complete**. The `change_avatar` tool does the same at once. A scene cue is valid only in the place where he is when the sentence arrives, so a cue for the new place in the same JSON reply is ignored unless the tool was used.
- A costume also changes his voice.
- Cues fire when the sentence that contains them starts to be heard, not at the exact word. After the last sentence, they fire at its end. Unknown cues are removed silently.
- Without any cue from the model, the app adds a gesture by itself: thinking on a question, a nod on a leading "yes", a head shake on a leading "no". A gesture cue in the sentence replaces it.
- There is also a text-only mode, without voice. The model is not told which mode is on, and voice is the normal case: write for the ear.

## Fixed

The JSON format, the field names, every id in the lists, the cue syntax `[g:id]` and `[s:id]`, no emojis, one prompt per language with the persona inserted first or anywhere you choose.

## Already tried

Measured on a 4B model, 30 messages three times each.

- A full rewrite, shorter, with only `message` and `mood` in the example and the other fields described after: refused. Replies became short, but requested actions fell from 19 to 6 out of 27, and the model copied the placeholder `[s:id]` as it was.
- Today's prompt with strict length rules ("one to three short sentences") added: replies became short, but actions fell to 13 out of 27.
- A line forbidding code blocks: useless, the app reads a fenced reply.

## What we already doubt

Do not just repeat these; go further or go elsewhere.

- The example teaches the wrong habit: `"background": "beach"` in a greeting invites a move to the beach.
- `change_avatar` and the `background` and `costume` fields do the same thing at different moments, and nothing tells the model which to use.
- The prompt says a cue acts "at the exact point", which is not true: it acts at the start of its sentence. The new prompt should say what really happens.
- The costume stays until it is changed, but the model is not told which one he wears, so it cannot know when to take it off.
- Nothing is said about markdown, lists, links, numbers, symbols or abbreviations, which sound bad when read aloud.
- Because past replies show no cues, a model may stop using them after a few turns.

## What it costs us

- **Free**: any change to the prompts, the personas' wording, or what the `<context>` block says.
- **Cheap**: keeping the cues in the history, adding the costume to the context, removing a field or a tool.
- **Expensive**: a second model call per reply (it doubles the wait), or anything that needs one particular provider.

The user chooses the model and the provider: it can be a large hosted model or a small one of a few billion parameters. JSON output is asked for, but not every provider guarantees it.

The prompt should not grow much: small models follow short prompts better. Aim for no more than the current length before the lists are inserted, and justify each line above that.

---

# What we want from you

1. **The complete English prompt**, ready to paste, with the placeholders.
2. **The complete French prompt**, written as a French speaker would write it, not translated. It addresses the model as "tu", as today.
3. **The reason for each choice**: one line per paragraph or rule of the new prompt, with the failure it prevents. A rule without a failure behind it should not be there.
4. **What you removed** from the old prompt, and why.
5. **Three example replies** in each language, usable as they are: a short everyday answer; an answer to a question that calls for a list, made for the ear; a change of place with one gesture cue. Say whether any example should be in the prompt itself, and which.
6. **Changes outside the prompt**, five at most, most useful first; they may touch the context block, the history, the JSON fields or the tools: exact change, why, how to check, the result that would make us drop it.
7. **A test set**: 30 user messages (15 in each language) that would show the differences between the old and the new prompt, each with what to look for, most of it countable by a script.
8. **The order of checks**: what to run first, and the result that would make us keep the old prompt.

# What would make the answer useless

- Advice about prompts without the finished prompts.
- Rules that depend on a large model's judgement, or a prompt twice as long.
- Threats, capital letters everywhere, or "you are the best in the world" phrases.
- Renamed fields, ids or cue syntax.
- Fragments that only work if everything else is adopted.
