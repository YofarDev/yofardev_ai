# Messages for an outside model

Four self-contained questions to paste into the web page of a strong AI model. It sees nothing else and answers once.

Facts read on **2026-12-26**, on the commit that adds this folder. If the code named in the last column has changed since, update `src/`, rebuild, then send.

| Send | Message | Why ask | What the reply can change | Facts come from |
| --- | --- | --- | --- | --- |
| 1st | [2, break the voice](2-break-the-voice.md) | Reading the pipeline turned up several holes in one day | Tests, then small fixes | `reply_session.dart`, `tts_queue_service.dart`, `chat_tts_cubit.dart` |
| 2nd | [1, moods](1-moods.md) | Five of seven moods look alike on the painted face | New numbers in `stage.riv` and a mood table | `rive/ghibli/gen.py`, `mood_presets.dart`, `rive_stage_view.dart` |
| 3rd | [3, idle life](3-idle-life.md) | He looks around a campfire in all ten places | `avatar_life.dart`, one sheet per place | `stage_life/` |
| 4th | [4, LLM instructions](4-llm-instructions.md) | The prompt never says the reply is spoken | `assets/txt/system_prompt_*.txt` | `assets/txt/`, `prompt_datasource.dart`, `reply_plan.dart` |

**Message 1 is answered**: [the reply, sorted](replies/1-sorted.md). Nothing from it is decided yet.

**Message 4 is answered**: [the reply, sorted](replies/4-sorted.md). Nothing from it is decided yet.

**Message 2 is answered**: [the reply, sorted](replies/2-sorted.md). Its nine real holes were fixed on 2026-12-27, so the facts in the message are out of date.

**Message 3 is answered**: [the reply, sorted](replies/3-sorted.md). The calm rhythm is chosen (unlabelled films, 2026-12-27) and built for the library only; the reactions are not.

## Bringing a reply back

Copy the whole answer from the web page, then save it (replace `model` with the model's name):

```bash
mkdir -p docs/outside-messages/replies && pbpaste > docs/outside-messages/replies/1-model.md
```

```bash
mkdir -p docs/outside-messages/replies && pbpaste > docs/outside-messages/replies/2-model.md
```

```bash
mkdir -p docs/outside-messages/replies && pbpaste > docs/outside-messages/replies/3-model.md
```

```bash
mkdir -p docs/outside-messages/replies && pbpaste > docs/outside-messages/replies/4-model.md
```

Then ask a session to sort that file. Each claim is checked against the code, or by a measure, before anything enters the plan.

## Rebuilding

Edit `src/`, never the numbered files here.

```bash
uv run ~/.claude/skills/ask-outside-model/scripts/build_messages.py docs/outside-messages
```

`forbidden.txt`, the list of words that must not leave, is kept out of the repository.
