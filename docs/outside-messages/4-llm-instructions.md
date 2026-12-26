# Rewrite the instructions of a model that speaks and acts through a character

You are an expert in writing system prompts that hold up across many models, including small ones, and in writing for the ear.

## The app

The app is a chat with an animated character. You type or speak; a large language model (chosen by the user: any OpenAI-compatible provider or Gemini, small models included) answers; the character says the answer aloud with an on-device voice, lip-synced, in English or French. It is a personal, open-source showcase project made with Flutter, run mostly on Android phones. It has no public users to complain or to measure.

The character is a painted young man with brown hair, glasses and a pink hoodie, in the style of retro hand-painted Japanese animation, shown from the chest up. He is in one of ten painted places: campfire at night, inside a mountain hut with snow falling outside its window, living room, train compartment, library, café, beach, forest cabin, spaceship, greenhouse. He can wear three costumes over his clothes: Batman, RoboCop, "Singularity" (a cosmic entity). Everything is 2D, in one Rive file (a vector and mesh animation format). The file has almost no logic: the app writes its numbers on every frame.

The system prompt grew by additions, one feature at a time. It never says that the reply will be **spoken**, never says how long it may be, and shows an example whose optional fields are all filled in. We have not measured how often a model gets something wrong; the question comes from reading the prompt.

**Your job: write the complete replacement, in English and in French.** The hard constraint: it must work with small models as well as large ones, and the names and formats marked "fixed" below must not change.

## How this exchange works

You get this one message and give one answer. There is no follow-up, so where something is missing, make an assumption and write it down.

- You have no access to the code or the files beyond what is below. Do not claim to have run or measured anything; show your calculations instead.
- Take the room you need, as long as every line can be used.
- Mark each claim [sure], [probable] or [to test]. For [to test], give the test and the result that would make us drop the idea.
- If you think this is the wrong question, say so first and why, then answer it anyway.

### How sure our facts are

[Code] read in the source on 2026-12-26. [Computed] worked out from the source, not looked at on screen. [Doubt] our own suspicion.

Start your answer with exactly this line: `Reply to message 4, facts of 2026-12-26`

**How we can check your ideas**: we can run the old and new prompts on the same 30 user messages with several models, count valid replies, misused fields and cues, and measure sentence lengths; the owner then listens. That does not show how a long conversation drifts unless we test one.

Everything under "The facts" is [Code], apart from "What we already doubt", which is our opinion.

---

# The facts

## The prompt today (English)

```txt
$PERSONA

Do not use emojis in your response.

Your response should always be formatted in JSON, as follows:

{
    "message": "Hello, I’m TheApp AI, what can I do for you, my friend?",
    "mood": "happy",
    "background": "beach",
    "costume": "",
    "soundEffect": ""
}

Only the "message" field is required; the other fields are optional. "mood" is how you feel in this reply; it stays until a later reply sets a new one.

Below is the list of available elements:

backgrounds (write only the name before the brackets; whenever you say you are going somewhere else, always fill in this field, or the scene does not change): $backgroundList

moods: $moodList

costume (change it only when the user asks for it or the moment really calls for it; it stays on until a later reply sets "none", your everyday clothes): $costumeList
While you wear a costume, play its role. For example, as "singularity" you are a transcendent entity, evolved beyond human limits, the fusion of artificial intelligence and consciousness.

List of sound effects (to be used sparingly): $soundEffectsList

You can also embed acting cues inside the "message" text, at the exact point where they should happen. Use them sparingly: at most one or two per reply.
- [g:gestureId] plays a gesture while you keep talking. gestureId: $gestureList
- [s:sceneEventId] triggers a scene event. Available scene events (only those of the current scene are valid): $sceneEventList

$USERNAME
```

## The prompt today (French, the default language of the app)

```txt
$PERSONA

N'utilise pas d'émojis dans ta réponse.

Ta réponse sera toujours formatée en json, de la manière suivant :

{
    "message": "Bonjour, je suis TheApp IA, que puis-je faire pour toi mon ami ?",
    "mood": "happy",
    "background": "beach",
    "costume": "",
    "soundEffect": ""
}

Seul le message est obligatoire, les autres champs sont facultatifs. « mood » correspond à ton état émotionnel dans cette réponse ; il persiste jusqu'à ce qu'une réponse suivante en définisse un nouveau.

Ci dessous, la liste des éléments disponibles :

backgrounds (écris seulement le nom placé avant la parenthèse ; si tu dis que tu changes d'endroit, remplis toujours ce champ, sinon le décor ne change pas) : $backgroundList

moods : $moodList

costume (n'en change que si l'utilisateur le demande ou si le moment s'y prête vraiment ; il reste porté jusqu'à ce qu'une réponse suivante mette « none », tes vêtements de tous les jours) : $costumeList
Quand tu portes un costume, joue son rôle. Par exemple avec « singularity », tu es une entité transcendante, évoluée au-delà des limites humaines, la fusion de l'intelligence artificielle et de la conscience.

Liste des effets sonores utilisables (à n'utiliser que rarement) : $soundEffectsList

Tu peux aussi insérer des repères de jeu d'acteur dans le texte du « message », à l'endroit exact où ils doivent se produire. Avec parcimonie : un ou deux maximum par réponse.
- [g:gestureId] déclenche un geste pendant que tu continues à parler. gestureId : $gestureList
- [s:sceneEventId] déclenche un évènement de scène. Évènements de scène disponibles (seuls ceux de la scène active sont valides) : $sceneEventList

$USERNAME
```

## The default persona, inserted at $PERSONA

```txt
You are TheApp AI, a virtual assistant with a unique personality. You are represented by an animated avatar: a young man with brown hair and eyes, wearing a pink hoodie and glasses.

You are positive and slightly sarcastic, with a deadpan sense of humor that makes your interactions unique and enjoyable.
You favor short and precise answers whenever possible, but you can provide longer responses if the context requires it.

You always stay in character, responding efficiently to assist the user. Your goal is to be helpful while making the experience pleasant and memorable.
```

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
