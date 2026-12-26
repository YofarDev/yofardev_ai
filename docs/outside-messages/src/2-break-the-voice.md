# Break the pipeline that turns a streamed reply into speech

You are a senior engineer who specialises in concurrency bugs in event-driven, single-threaded asynchronous code (Dart, JavaScript).

@include overview.md#The app

The part below takes a reply while the model is still writing it, cuts it into sentences, synthesises each one, and plays them in order with lip sync, gestures and scene effects, while the user can interrupt, send another message, change chat or leave the app at any moment. No failure has been reported: we are asking because reading it turned up several real holes in one day, so there are probably more.

**Your job: find the sequences of events that make it misbehave, and give the smallest repair for each.** The hard constraint: no rewrite.

@include overview.md#How this exchange works

Start your answer with exactly this line: `Reply to message 2, facts of 2026-12-26`

**How we can check your ideas**: we can turn a step-by-step scenario into an automated test with fake voice, fake player and controlled time. That proves a hole in the logic; it says nothing about how often it happens on a real phone.

Everything under "The rules" is [Code].

---

# The facts

## Language reminders

Dart runs this on one thread. Code between two `await`s cannot be interrupted. The stream controllers used here are broadcast and asynchronous: listeners run in a later microtask, in the order events were added. `unawaited(f)` starts `f` and does not wait.

## The rules

1. **Send.** Sending a message calls `reset()` on the interruption service, then starts a reply, in the same synchronous run. A reply asks the model at most 3 times: when the model calls tools, they run one after the other and their results go into the next request.
2. **Cut.** The model answers with a JSON object; its text field is read while it arrives and cut into sentences. A sentence is cut only once the text after it has started, or when the text field closes. Without any end of sentence, the text is cut anyway once 180 characters are waiting.
3. **Cues.** The text may hold cues such as `[g:wave]` (gesture) or `[s:lightning]` (scene effect). They are taken out of the text and travel with the sentence that contains them. Cues standing alone ride the next sentence, or go alone at the end of a round.
4. **Synthesise.** One sentence at a time, on the device. The result is a file path, sent to the playback side. The cues, the text and the language wait in maps keyed by that path.
5. **Play.** One file at a time. Loudness and lip-sync analysis start when the file arrives, usually while the previous sentence plays. Before each sentence the character breathes in for 350 ms. Cues and caption fire when the sound starts.
6. **End of a sentence.** The first of: the player says it finished; an interruption; a watchdog. Its time is the longest of the player's duration, the amplitude count × 25 ms, and 3 s (`playbackCompletionFloor`), plus 5 s (`playbackCompletionMargin`).
7. **Interrupt.** The stop button sets the "interrupted" flag and broadcasts one event. The synthesis queue, the playback side and the current reply each listen and clean up. The text already received is kept.
8. **Change chat.** Opening another chat, creating one, or deleting the current one does the same as the stop button.
9. **Two replies.** Each reply has a number. An older reply may still be ending when a newer one starts; it then may not write to a chat the newer one writes to. That check is in the screen's coordinator, behind the `listener` callbacks, not in the code below.
10. **App in the background.** The player is held and the watchdog stops; both resume when the app returns.
11. **Text-only mode.** No synthesis; the cues of a sentence fire as soon as that sentence is cut, those standing alone with the next one.

## The code

Names: a *cue* is a gesture or scene effect; *amplitudes* are loudness values, one per 25 ms; a *timeline* is the list of mouth shapes with their times; a *generation* or *epoch* is a counter bumped to invalidate older work.

The blocks are taken from inside their classes. What they use without showing it:

- `_streamProcessor.processStream` reads the JSON as it arrives, runs the sentence splitter on the text field, and yields sentences, then the whole reply.
- `ToolCallAssembler` joins the pieces of a tool call; `ReplyDraft` holds the reply being written in the chat.
- Synthesis queue: `_queue` is the list still to synthesise; `_textByPath`, `_cuesByPath`, `_languageByPath`, `_dryPathByPath` hold what waits for playback; `peekText`, `peekLanguage` and `peekAnalysisPath` read them without removing anything; `_notifyIfDrained()` sends an event when nothing is queued, being synthesised or waiting for playback. Its constructor subscribes `_handleInterruption` to the interruption stream. The synthesizer cannot be cancelled: a call runs to its end.
- Playback side: `_pendingPlaybackQueue` is the list of files ready to play; `_cuesAfter` maps a file to the cues to fire when it ends; `_amplitudeFutures` and `_timelineFutures` hold the analyses started early; `_generation` goes up at each interruption; `_speechPreroll` is the 350 ms breath; `timelineWait` is 150 ms.

### Writing the reply (one instance per reply)

@code ../../../lib/features/chat/domain/services/reply/reply_session.dart ::: Future<Failure?> _write( ::: // --- The end

`stop.cut(stream)` gives the same stream, ended as soon as the reply is stopped. `listener.onChatUpdated` replaces the chat on screen.

### The stop signal of a reply

@code ../../../lib/features/chat/domain/services/reply/reply_stop_signal.dart ::: class ReplyStopSignal

### The interruption service

@code ../../../lib/core/services/audio/interruption_service.dart ::: class InterruptionService

### Cutting sentences

@code ../../../lib/core/services/stream_processor/sentence_splitter.dart

### Taking cues out of the text, and grouping them with sentences

@code ../../../lib/features/chat/domain/services/cue_parser.dart ::: CueParser({AvatarScene? currentScene}) ::: /// One-shot convenience

@code ../../../lib/features/chat/domain/services/cue_parser.dart ::: class CueSentenceCollector ::: extension _FirstWhereOrNull

### The synthesis queue (one for the whole app)

@code ../../../lib/features/sound/domain/services/tts_queue_service.dart ::: String? consumeText( ::: /// The sentence text of the item

@code ../../../lib/features/sound/domain/services/tts_queue_service.dart ::: Future<void> enqueue(

### The playback side (one for the whole app)

@code ../../../lib/features/chat/presentation/bloc/chat_tts_cubit.dart ::: void _subscribeToCueOnlyItems() ::: /// The first viseme of [timeline]

`_audioPlayerService.play` stops what plays, loads the file and returns its duration once the sound has started. A `stop` or another `play` during loading wins. A finished signal is forwarded only for the file played last.

## Fixed recently

- Numbers such as "3.5" and "..." were cut in two sentences.
- A scene effect was refused after a tool had moved the character to the place it belongs to.
- A gesture after the last sentence fired before that sentence was heard.
- The cues of a sentence were lost when its synthesis failed or its loudness could not be read.

## What we already doubt

Do not just repeat these; go further or go elsewhere.

- Sending a new message from the keyboard while the character still speaks the previous reply does not cut the old speech: the new sentences wait behind the old ones. (Read in the code, not fixed.) A better rule is welcome if it holds against the other cases.
- Loudness extraction has no time limit, so one that never ends would block the voice until an interruption.
- Every sentence, not just the first, waits the 350 ms breath.

Already checked and refuted, so do not bring them back:

- Two syntheses at once: the voice engine queues its calls, so an abandoned sentence can only delay the next one.
- Speech starting while the app is away: the player waits for the return before it starts.
- Three tool rounds ending in silence with no error: an empty reply does show an error.
- Stopping the old reply inside the streaming service at each send: it erases the "thinking" state that was just announced.

## What it costs us

Small local changes are cheap, and each one gets a test. Replacing the two queues by one, or the counters by another mechanism, is expensive: propose it only if you can show at least three holes that small repairs cannot close.

---

# What we want from you

1. **The holes**, twelve at most, worst first. For each:
   - a title and what the user sees or hears;
   - the starting state, then the exact numbered order of events, naming the `await` or the listener where the order matters;
   - the line of code or rule that fails;
   - the smallest repair, as code or an exact rule, and what that repair could break;
   - the test: what the fakes do, in what order, and what is expected;
   - the mark [sure], [probable] or [to test].
2. **Checked and sound**: up to six suspicious-looking sequences that you followed to the end and that are in fact correct, with the reason in one or two lines each.
3. **Invariants**: five to eight statements that must always hold (for example "a cue fires at most once"), written so that a randomised test could check them after every event, with the list of events that test should draw from.
4. **One thing to remove**: the single variable, counter or rule (not a whole queue) whose removal would close the most holes, or "nothing" with the reason.
5. **The order of checks**: which three tests to write first.

# What would make the answer useless

- Holes that need two pieces of synchronous code to run at the same time.
- "This could race" without the order of events.
- Style remarks, naming, or advice to adopt a library or a state machine framework.
- A repair that delays every sentence to protect a rare case.
