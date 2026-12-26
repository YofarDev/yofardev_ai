# Break the pipeline that turns a streamed reply into speech

You are a senior engineer who specialises in concurrency bugs in event-driven, single-threaded asynchronous code (Dart, JavaScript).

## The app

The app is a chat with an animated character. You type or speak; a large language model (chosen by the user: any OpenAI-compatible provider or Gemini, small models included) answers; the character says the answer aloud with an on-device voice, lip-synced, in English or French. It is a personal, open-source showcase project made with Flutter, run mostly on Android phones. It has no public users to complain or to measure.

The character is a painted young man with brown hair, glasses and a pink hoodie, in the style of retro hand-painted Japanese animation, shown from the chest up. He is in one of ten painted places: campfire at night, inside a mountain hut with snow falling outside its window, living room, train compartment, library, café, beach, forest cabin, spaceship, greenhouse. He can wear three costumes over his clothes: Batman, RoboCop, "Singularity" (a cosmic entity). Everything is 2D, in one Rive file (a vector and mesh animation format). The file has almost no logic: the app writes its numbers on every frame.

The part below takes a reply while the model is still writing it, cuts it into sentences, synthesises each one, and plays them in order with lip sync, gestures and scene effects, while the user can interrupt, send another message, change chat or leave the app at any moment. No failure has been reported: we are asking because reading it turned up several real holes in one day, so there are probably more.

**Your job: find the sequences of events that make it misbehave, and give the smallest repair for each.** The hard constraint: no rewrite.

## How this exchange works

You get this one message and give one answer. There is no follow-up, so where something is missing, make an assumption and write it down.

- You have no access to the code or the files beyond what is below. Do not claim to have run or measured anything; show your calculations instead.
- Take the room you need, as long as every line can be used.
- Mark each claim [sure], [probable] or [to test]. For [to test], give the test and the result that would make us drop the idea.
- If you think this is the wrong question, say so first and why, then answer it anyway.

### How sure our facts are

[Code] read in the source on 2026-12-26. [Computed] worked out from the source, not looked at on screen. [Doubt] our own suspicion.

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

```dart
  Future<Failure?> _write(ReplyDraft draft, ReplyPlan plan) async {
    List<LlmMessage> messages = plan.messages;
    for (int round = 1; !stop.isStopped; round++) {
      final ToolCallAssembler toolCalls = ToolCallAssembler();
      final Failure? failure = await _stream(draft, plan, messages, toolCalls);
      if (failure != null || stop.isStopped) return failure;

      final List<ToolCall> calls = toolCalls.calls;
      if (plan.tools == null || calls.isEmpty) return null;
      if (round == maxRounds) {
        AppLogger.warning(
          'Tool round cap reached; dropping ${calls.length} tool calls',
          tag: _tag,
        );
        return null;
      }

      final ToolRoundResult? results = await _toolRunner.run(
        calls,
        stop: stop,
        onToolStart: listener.onToolActivity,
      );
      listener.onToolActivity(null);
      if (results == null || stop.isStopped) return null;
      messages = <LlmMessage>[
        ...messages,
        LlmMessage(
          role: LlmMessageRole.assistant,
          body: '',
          toolCalls: <Map<String, dynamic>>[
            for (final ToolCall call in calls) call.toRequestJson(),
          ],
          // Thinking-mode backends reject the tool results unless the message
          // that called the tools replays its reasoning.
          reasoningContent: draft.reasoning,
        ),
        ...results.messages,
      ];
      draft.insertBefore(results.entries);
      listener.onChatUpdated(draft.chat);
    }
    return null;
  }

  /// Streams one request into [draft] and [toolCalls]. Returns the error the
  /// stream reported, if any.
  Future<Failure?> _stream(
    ReplyDraft draft,
    ReplyPlan plan,
    List<LlmMessage> messages,
    ToolCallAssembler toolCalls,
  ) async {
    draft.startRound();
    // Cut on both sides of the sentence processor: cancelling the request
    // closes it instead of waiting for the provider's next chunk.
    final Stream<LlmStreamChunk> chunks = stop
        .cut(
          _llmService.promptModelStream(
            messages: messages,
            systemPrompt: plan.systemPrompt,
            config: plan.config,
            returnJson: true,
            tools: plan.tools,
          ),
        )
        .map((LlmStreamChunk chunk) {
          _collect(chunk, draft, toolCalls);
          return chunk;
        });

    Failure? failure;
    await for (final SentenceChunk chunk in stop.cut(
      _streamProcessor.processStream(chunks),
    )) {
      if (stop.isStopped) break;
      chunk.when(
        sentence: (String text, int _) {
          _cueParser.currentScene = _avatarNow.background;
          // Null for a chunk of cues only: they ride the next sentence.
          final CueDelivery? delivery = _cues.add(text);
          if (delivery != null) _deliver(draft, delivery);
        },
        metadata: (Map<String, dynamic> json) {
          if (json.containsKey('fullJson')) {
            draft.fullJson = CueParser.stripCuesFromReplyJson(
              json['fullJson'] as String?,
            );
          }
        },
        complete: () => AppLogger.debug('Stream complete', tag: _tag),
        error: (String message, LlmErrorKind kind) {
          AppLogger.error('Stream error: $message', tag: _tag);
          failure = switch (kind) {
            LlmErrorKind.config => ConfigFailure(message),
            LlmErrorKind.network => NetworkFailure(message),
            LlmErrorKind.unknown => UnknownFailure(message),
          };
        },
      );
      if (failure != null) break;
    }

    // Text or cues still waiting for a next sentence (`See you! [g:wave]`).
    // Not after a stop: the TTS queue was just cleared.
    final CueDelivery? leftover = _cues.finish();
    if (failure == null && !stop.isStopped && leftover != null) {
      _deliver(draft, leftover);
    }
    return failure;
  }

  /// Keeps what the sentence processor ignores: reasoning and tool calls.
  void _collect(
    LlmStreamChunk chunk,
    ReplyDraft draft,
    ToolCallAssembler toolCalls,
  ) {
    chunk.when(
      text: (String content, bool isComplete) {},
      error: (String message, LlmErrorKind kind) {},
      complete: () {},
      reasoning: draft.addReasoning,
      toolCallDelta:
          (int index, String? id, String? name, String? argumentsDelta) =>
              toolCalls.add(
                index,
                id: id,
                name: name,
                argumentsDelta: argumentsDelta,
              ),
    );
  }

  /// Adds a sentence to the chat and hands it to the avatar with its cues. The
  /// text is empty when only cues are left.
  void _deliver(ReplyDraft draft, CueDelivery delivery) {
    if (delivery.text.isNotEmpty) {
      draft.addSentence(delivery.text);
      listener.onChatUpdated(draft.chat);
    }
    if (!request.onlyText) {
      _ttsQueue?.enqueue(
        text: delivery.text,
        language: request.language,
        voiceEffect: _avatarNow.costume.voiceEffect,
        cues: delivery.cues,
      );
    } else if (delivery.cues.isNotEmpty) {
      listener.onTextCues(delivery.cues);
    }
  }
```

`stop.cut(stream)` gives the same stream, ended as soon as the reply is stopped. `listener.onChatUpdated` replaces the chat on screen.

### The stop signal of a reply

```dart
class ReplyStopSignal {
  /// Listens from the start, so an interruption during any wait of the reply
  /// ends it at once. [onStop] runs on every interruption.
  ReplyStopSignal(this._interruptions, {required void Function() onStop}) {
    _subscription = _interruptions.interruptionStream.listen((_) {
      if (!_stopped.isCompleted) _stopped.complete();
      onStop();
    });
  }

  final InterruptionService _interruptions;
  final Completer<void> _stopped = Completer<void>();
  late final StreamSubscription<void> _subscription;

  bool get isStopped => _stopped.isCompleted || _interruptions.isInterrupted;

  /// [future]'s value, or null as soon as the reply is stopped. A later error
  /// from [future] is dropped.
  Future<T?> guard<T>(Future<T> future) =>
      Future.any(<Future<T?>>[future, _stopped.future.then<T?>((_) => null)]);

  /// [source] until the reply is stopped: then its subscription is cancelled,
  /// without waiting for it, and the returned stream closes at once.
  Stream<T> cut<T>(Stream<T> source) {
    StreamSubscription<T>? subscription;
    // Never awaited: a stalled source may not acknowledge the cancel.
    void release() {
      final StreamSubscription<T>? released = subscription;
      subscription = null;
      if (released != null) unawaited(released.cancel());
    }

    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () {
        subscription = source.listen(
          controller.add,
          onError: controller.addError,
          onDone: () {
            subscription = null;
            unawaited(controller.close());
          },
        );
        unawaited(
          _stopped.future.then((_) {
            release();
            if (!controller.isClosed) unawaited(controller.close());
          }),
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: release,
    );
    return controller.stream;
  }

  void dispose() => unawaited(_subscription.cancel());
}
```

### The interruption service

```dart
class InterruptionService {
  final StreamController<void> _interruptionController =
      StreamController<void>.broadcast();
  bool _isInterrupted = false;

  /// Stream that broadcasts when interruption occurs
  Stream<void> get interruptionStream => _interruptionController.stream;

  /// Check if currently interrupted
  bool get isInterrupted => _isInterrupted;

  /// Trigger interruption (called by UI)
  ///
  /// Broadcasts interruption event to all listeners.
  /// Multiple interruptions are handled gracefully.
  Future<void> interrupt() async {
    try {
      AppLogger.debug('Interruption triggered', tag: 'InterruptionService');
      _isInterrupted = true;
      _interruptionController.add(null);
    } catch (e) {
      AppLogger.error(
        'Failed to trigger interruption',
        tag: 'InterruptionService',
        error: e,
      );
    }
  }

  /// Reset interruption state (called when starting new conversation)
  void reset() {
    AppLogger.debug('Interruption state reset', tag: 'InterruptionService');
    _isInterrupted = false;
  }

  /// Dispose resources
  void dispose() {
    _interruptionController.close();
  }
}
```

### Cutting sentences

```dart
import 'dart:math';

/// Splits text into sentences, handling incomplete final sentence
class SentenceSplitter {
  /// Sentence-ending punctuation with its closing quotes, or a colon before a
  /// line break. The text after it must have started: at the end of the
  /// buffer, "7." may still become "7.5" and "Wait." may become "Wait...".
  static final RegExp _sentenceEnd = RegExp(
    r'''[.!?]+(?:\s*»)?["'”’)*_]*(?=\s+[^\s»])|:(?=[^\S\n]*\n\s*\S)''',
  );

  /// A full stop that ends a title, a shortened word or a list number.
  static final RegExp _notAnEnd = RegExp(
    r'(?:^|[\s("«])(?:M|MM|Mr|Mrs|Ms|Dr|Prof|St|vs|e\.g|i\.e|p\. ?ex)\.$|^\d+\.$',
  );

  /// Buffer length beyond which an unpunctuated run is force-flushed at the
  /// last soft boundary. Bounds first-audio latency when the model produces a
  /// long clause without sentence-ending punctuation.
  final int maxBufferLength;

  /// Minimum prefix length when force-flushing at a soft boundary.
  static const int _minSoftFlushLength = 60;

  String _incompleteBuffer = '';
  int _sentenceCount = 0;

  SentenceSplitter({this.maxBufferLength = 180});

  /// Extract complete sentences from text
  ///
  /// Returns list of complete sentences found
  /// Keeps incomplete sentence in buffer for next call. The last sentence of a
  /// text stays there until [flush].
  List<String> extractCompleteSentences(String text) {
    final List<String> sentences = <String>[];
    final String fullText = '$_incompleteBuffer$text';

    int start = 0;
    for (final RegExpMatch match in _sentenceEnd.allMatches(fullText)) {
      final String sentence = fullText.substring(start, match.end).trim();
      if (_notAnEnd.hasMatch(sentence)) continue;
      sentences.add(sentence);
      _sentenceCount++;
      start = match.end;
    }

    // Keep remainder in buffer
    _incompleteBuffer = fullText.substring(start);

    // A long unpunctuated run would delay first audio; flush it at the last
    // soft boundary (or entirely if none exists).
    while (_incompleteBuffer.length >= maxBufferLength) {
      sentences.addAll(_flushLongBuffer());
    }

    return sentences;
  }

  /// Flushes the oversized buffer at its last soft boundary (", " preferred,
  /// else any space) between [_minSoftFlushLength] and [maxBufferLength]
  /// characters in; hard-flushes the whole buffer when there is none.
  List<String> _flushLongBuffer() {
    final String buffer = _incompleteBuffer;
    _incompleteBuffer = '';

    int cutIndex = -1;
    for (
      int i = min(buffer.length - 1, maxBufferLength);
      i >= _minSoftFlushLength;
      i--
    ) {
      if (buffer[i] != ' ') continue;
      if (buffer[i - 1] == ',') {
        cutIndex = i;
        break;
      }
      if (cutIndex == -1) cutIndex = i;
    }

    final String flushedText;
    if (cutIndex != -1) {
      flushedText = buffer.substring(0, cutIndex);
      _incompleteBuffer = buffer.substring(cutIndex + 1);
    } else {
      flushedText = buffer;
    }

    final String sentence = flushedText.trim();
    if (sentence.isNotEmpty) {
      _sentenceCount++;
      return <String>[sentence];
    }
    return const <String>[];
  }

  /// Get the current incomplete buffer
  String get incompleteBuffer => _incompleteBuffer;

  /// Get total sentences extracted so far
  int get sentenceCount => _sentenceCount;

  /// Clear all state
  void clear() {
    _incompleteBuffer = '';
    _sentenceCount = 0;
  }

  /// Force flush the buffer (returns incomplete sentence as complete)
  List<String> flush() {
    final List<String> flushed = <String>[];
    if (_incompleteBuffer.trim().isNotEmpty) {
      flushed.add(_incompleteBuffer.trim());
    }
    clear();
    return flushed;
  }
}
```

### Taking cues out of the text, and grouping them with sentences

```dart
  CueParser({AvatarScene? currentScene}) : _currentScene = currentScene;

  AvatarScene? _currentScene;

  set currentScene(AvatarScene? scene) => _currentScene = scene;

  /// Tail of the input that may still grow into a cue.
  String _pending = '';

  /// `shootingStar` — the longest cue name in the contract.
  static const int _maxCueNameLength = 12;

  static final RegExp _cuePrefix = RegExp(r'^\[([gs]):([a-zA-Z]*)');

  /// Parses one chunk, returning clean text plus the cues it completed.
  ParsedChunk parse(String input) {
    final StringBuffer out = StringBuffer();
    final List<AvatarCue> cues = <AvatarCue>[];
    final String buffer = _pending + input;
    _pending = '';

    int i = 0;
    while (i < buffer.length) {
      final int start = buffer.indexOf('[', i);
      if (start < 0) {
        out.write(buffer.substring(i));
        break;
      }
      out.write(buffer.substring(i, start));

      final String rest = buffer.substring(start);
      if (rest == '[' || rest == '[g' || rest == '[s') {
        // The buffer ends on the opening of a possible cue: hold it.
        _pending = rest;
        break;
      }
      final RegExpMatch? match = _cuePrefix.firstMatch(rest);
      if (match == null) {
        // Cannot be a cue: emit the bracket literally and rescan after it.
        out.write('[');
        i = start + 1;
        continue;
      }

      final int nameEnd = start + match.end;
      final bool atBufferEnd = nameEnd == buffer.length;
      final bool closed =
          !atBufferEnd && buffer.codeUnitAt(nameEnd) == 0x5D; // ']'
      if (!closed) {
        if (atBufferEnd && match.group(2)!.length <= _maxCueNameLength) {
          // The buffer ends inside a possible cue: hold until more input
          // arrives.
          _pending = buffer.substring(start);
          break;
        }
        // Followed by something other than ']' (or too long): never a cue,
        // emit literally.
        out.write('[');
        i = start + 1;
        continue;
      }

      final AvatarCue? cue = _resolveCue(match.group(1)!, match.group(2)!);
      if (cue != null) {
        cues.add(cue);
      }
      i = start + match.end + 1;
    }

    return ParsedChunk(out.toString(), cues);
  }

  /// Emits whatever the parser was still holding as literal text. Call at
  /// the end of the stream.
  String flush() {
    final String remaining = _pending;
    _pending = '';
    return remaining;
  }

  /// Drops any held partial text, e.g. when a new stream starts.
  void reset() {
    _pending = '';
  }

  AvatarCue? _resolveCue(String kind, String name) {
    if (kind == 'g') {
      final AvatarGesture? gesture = AvatarGesture.llmCues.firstWhereOrNull(
        (AvatarGesture g) => g.name == name,
      );
      if (gesture == null) {
        AppLogger.debug('Dropped unknown gesture cue: $name', tag: 'CueParser');
        return null;
      }
      return AvatarCue.gesture(gesture);
    }
    final SceneEvent? event = SceneEvent.values.firstWhereOrNull(
      (SceneEvent e) => e.name == name,
    );
    if (event == null) {
      AppLogger.debug(
        'Dropped unknown scene event cue: $name',
        tag: 'CueParser',
      );
      return null;
    }
    final AvatarScene? scene = _currentScene;
    if (scene != null && !scene.onStage.drawnEvents.contains(event)) {
      AppLogger.debug(
        'Dropped scene event cue "$name": not valid for scene ${scene.name}',
        tag: 'CueParser',
      );
      return null;
    }
    return AvatarCue.sceneEvent(event);
  }
```

```dart
class CueSentenceCollector {
  CueSentenceCollector(this._parser);

  final CueParser _parser;
  final List<AvatarCue> _carried = <AvatarCue>[];

  /// Parses one sentence chunk. Returns a delivery when the chunk has
  /// speakable text; null for a cue-only chunk (its cues are carried).
  CueDelivery? add(String chunk) {
    final ParsedChunk parsed = _parser.parse(chunk);
    _carried.addAll(parsed.cues);
    final String cleanText = parsed.text.trim();
    if (cleanText.isEmpty) {
      return null;
    }
    return _take(cleanText);
  }

  /// Ends the stream: a cue still waiting for its closing bracket is spoken
  /// as literal text, and cues still carried are delivered on their own.
  /// Returns null when nothing is left.
  CueDelivery? finish() {
    final String leftover = _parser.flush().trim();
    if (leftover.isEmpty && _carried.isEmpty) {
      return null;
    }
    return _take(leftover);
  }

  CueDelivery _take(String text) {
    final CueDelivery delivery = CueDelivery(
      text,
      List<AvatarCue>.unmodifiable(_carried),
    );
    _carried.clear();
    return delivery;
  }
}
```

### The synthesis queue (one for the whole app)

```dart
  String? consumeText(String audioPath) {
    final String? text = _textByPath.remove(audioPath);
    _languageByPath.remove(audioPath);
    _dryPathByPath.remove(audioPath);
    if (text != null) _notifyIfDrained();
    return text;
  }
```

```dart
  Future<void> enqueue({
    required String text,
    required String language,
    required VoiceEffect voiceEffect,
    TtsPriority priority = TtsPriority.normal,
    List<AvatarCue> cues = const <AvatarCue>[],
  }) async {
    // Skip empty text
    if (text.trim().isEmpty && cues.isEmpty) return;

    final TtsQueueItem item = TtsQueueItem(
      id: _uuid.v4(),
      text: text.trim(),
      language: language,
      voiceEffect: voiceEffect,
      priority: priority,
      timestamp: DateTime.now(),
      isProcessing: false,
      isCompleted: false,
      cues: cues,
    );

    // Insert in priority order
    _insertInPriorityOrder(item);

    AppLogger.debug(
      'Enqueued TTS item: ${text.substring(0, text.length > 30 ? 30 : text.length)}... (queue size: ${_queue.length})',
      tag: 'TtsQueueService',
    );

    // Start processing if not already running
    if (!_isProcessing && !_isPaused) {
      _processNext();
    }
  }

  /// Clear all pending items
  void clear() {
    _epoch++;
    _queue.clear();
    _cuesByPath.clear();
    _textByPath.clear();
    _languageByPath.clear();
    _dryPathByPath.clear();
    _isProcessing = false;
    AppLogger.debug('TTS queue cleared', tag: 'TtsQueueService');
  }

  /// Handle interruption by clearing queue and stopping processing
  void _handleInterruption() {
    AppLogger.debug(
      'TTS queue interrupted, clearing queue',
      tag: 'TtsQueueService',
    );
    clear();
  }

  /// Pause processing (doesn't clear queue). A sentence already being
  /// synthesized still finishes.
  void setPaused(bool paused) {
    _isPaused = paused;
    if (!paused) {
      _processNext();
    }
  }

  void _insertInPriorityOrder(TtsQueueItem item) {
    // Find insert position based on priority and timestamp
    int insertIndex = _queue.length;

    for (int i = 0; i < _queue.length; i++) {
      if (item.priority.index > _queue[i].priority.index) {
        insertIndex = i;
        break;
      } else if (item.priority == _queue[i].priority) {
        if (item.timestamp.isBefore(_queue[i].timestamp)) {
          insertIndex = i;
          break;
        }
      }
    }

    _queue.insert(insertIndex, item);
  }

  Future<void> _processNext() async {
    if (_isProcessing || _isPaused || _queue.isEmpty) return;

    _isProcessing = true;
    final int epoch = _epoch;
    // Once [clear] ran, the queue and [_isProcessing] belong to a newer run:
    // this one must leave both alone.
    bool cleared() => epoch != _epoch;

    final TtsQueueItem item = _queue.first;

    // Cue-only item (no speakable text): nothing to synthesize or play;
    // hand its cues to the playback side immediately and carry on.
    if (item.text.isEmpty) {
      if (item.cues.isNotEmpty) {
        _cueOnlyController.add(item.cues);
      }
      await _finishItem(item);
      return;
    }

    // Mark as processing
    _queue[0] = item.copyWith(isProcessing: true);

    try {
      AppLogger.debug(
        'Generating TTS for: ${item.text.substring(0, item.text.length > 30 ? 30 : item.text.length)}...',
        tag: 'TtsQueueService',
      );

      // Generate the dry audio (the synthesizers ignore the voice effect).
      final String rawAudioPath = await _ttsSynthesizer.synthesize(
        text: item.text,
        language: item.language,
        voiceEffect: item.voiceEffect,
      );
      if (cleared()) {
        _discardAudio(rawAudioPath);
        return;
      }

      // The costume's voice effect, written to a processed copy (the raw
      // path itself when there is none or it failed).
      final String processedAudioPath = await _voiceEffectsService
          .applyVoiceEffects(rawAudioPath, item.voiceEffect);
      if (cleared()) {
        _discardAudio(processedAudioPath);
        return;
      }

      // The cues fire when this audio starts playing; park them for the
      // playback side to consume.
      if (item.cues.isNotEmpty) {
        _cuesByPath[processedAudioPath] = item.cues;
      }
      _textByPath[processedAudioPath] = item.text;
      _languageByPath[processedAudioPath] = item.language;
      if (processedAudioPath != rawAudioPath) {
        _dryPathByPath[processedAudioPath] = rawAudioPath;
      }

      // Emit to stream for playback
      _audioController.add(processedAudioPath);

      AppLogger.debug(
        'TTS generated successfully: $processedAudioPath',
        tag: 'TtsQueueService',
      );
    } catch (e) {
      if (cleared()) {
        AppLogger.debug(
          'Synthesis of a cleared sentence failed: $e',
          tag: 'TtsQueueService',
        );
        return;
      }
      AppLogger.error(
        'Failed to generate TTS for: ${item.text}',
        tag: 'TtsQueueService',
        error: e,
      );
      // The sentence is not heard, but its gestures and scene events stay.
      if (item.cues.isNotEmpty) {
        _cueOnlyController.add(item.cues);
      }
    }
    await _finishItem(item);
  }

  /// Takes [item] off the queue (played, failed or cue-only) and goes on
  /// with the next one. By id: an item of higher priority may have been
  /// inserted before it meanwhile.
  Future<void> _finishItem(TtsQueueItem item) async {
    _queue.removeWhere((TtsQueueItem queued) => queued.id == item.id);
    _isProcessing = false;
    if (_queue.isNotEmpty && !_isPaused) {
      await _processNext();
    } else {
      // An item without audio may have been the last thing left to say.
      _notifyIfDrained();
    }
  }

  /// Deletes the audio of a sentence cleared while it was synthesized:
  /// nobody will play it, and nobody else knows its path.
  void _discardAudio(String path) {
    unawaited(
      _ttsSynthesizer.delete(path).catchError((Object e) {
        AppLogger.debug(
          'Could not delete the audio of a cleared sentence: $e',
          tag: 'TtsQueueService',
        );
      }),
    );
  }

  /// Dispose resources
  void dispose() {
    _interruptionSubscription?.cancel();
    _epoch++;
    _audioController.close();
    _cueOnlyController.close();
    _drainedController.close();
  }
}
```

### The playback side (one for the whole app)

```dart
  void _subscribeToCueOnlyItems() {
    _cueOnlySubscription?.cancel();
    _cueOnlySubscription = _ttsQueueManager.cueOnlyStream.listen((
      List<AvatarCue> cues,
    ) {
      final String? before =
          _pendingPlaybackQueue.lastOrNull ?? _playingFromQueue;
      if (before == null) {
        _ttsPlaybackService.fireCues(cues);
      } else {
        _cuesAfter.putIfAbsent(before, () => <AvatarCue>[]).addAll(cues);
      }
    });
  }

  void _subscribeToInterruptions() {
    _interruptionSubscription?.cancel();
    _interruptionSubscription = _interruptionService.interruptionStream.listen((
      _,
    ) async {
      AppLogger.debug('Interrupting active TTS playback', tag: 'ChatTtsCubit');
      _generation++;
      _pendingPlaybackQueue.clear();
      _cuesAfter.clear();
      _playingFromQueue = null;
      _amplitudeFutures.clear();
      _timelineFutures.clear();
      _onsets.clear();
      clearAudioPaths();
      if (!(_currentPlaybackStopSignal?.isCompleted ?? true)) {
        _currentPlaybackStopSignal!.complete();
      }
      // Stop the mouth animation first: while the player stop is awaited, a
      // resync would read position 0 and restart the mouth.
      _ttsPlaybackService.cancelAnimation();
      await _audioPlayerService.stop();
      await _ttsPlaybackService.interrupt();
    });
  }

  void _enqueueForPlayback(String audioPath) {
    _pendingPlaybackQueue.add(audioPath);

    if (_isPlayingFromQueue) {
      // Next sentence: start decoding it while the current one plays.
      unawaited(_audioPlayerService.preload(audioPath));
    }

    // Kick off amplitude extraction immediately so it overlaps with the
    // currently playing sentence. Future.sync routes synchronous throws into
    // the future so the playback path's error handling covers them.
    _amplitudeFutures.putIfAbsent(audioPath, () {
      return Future<List<int>>(
        () => _audioAmplitudeService.extractAmplitudes(audioPath),
      );
    });

    // Same for the speech analysis (off the UI isolate). The sentence text
    // and its language are parked in the queue until playback consumes
    // them: peek, not consume. A voice-effect sentence is analysed from its
    // dry WAV (the visemes follow the clean voice); the future stays keyed
    // by the played path.
    _timelineFutures.putIfAbsent(
      audioPath,
      () =>
          Future<SpeechTimeline?>(
            () => _audioAmplitudeService.analyzeSpeech(
              _ttsQueueManager.peekAnalysisPath(audioPath),
              text: _ttsQueueManager.peekText(audioPath),
              language: _ttsQueueManager.peekLanguage(audioPath) ?? 'en',
            ),
          ).then<SpeechTimeline?>(
            (SpeechTimeline? timeline) {
              final Viseme? onset = _onsetOf(timeline);
              if (onset != null) {
                _onsets[audioPath] = onset;
              }
              return timeline;
            },
            onError: (Object e) {
              AppLogger.error(
                'Speech analysis failed for $audioPath',
                tag: 'ChatTtsCubit',
                error: e,
              );
              return null;
            },
          ),
    );

    if (_isPlayingFromQueue) {
      return;
    }

    unawaited(_processPlaybackQueue());
  }

  Future<void> _processPlaybackQueue() async {
    if (_isPlayingFromQueue) {
      return;
    }

    _isPlayingFromQueue = true;
    try {
      while (_pendingPlaybackQueue.isNotEmpty) {
        final String nextAudioPath = _pendingPlaybackQueue.removeAt(0);
        _playingFromQueue = nextAudioPath;
        await _playAndExtractAmplitudes(nextAudioPath);
        // An interruption emptied the map: nothing fires after it.
        final List<AvatarCue>? cues = _cuesAfter.remove(nextAudioPath);
        if (cues != null && !isClosed) {
          _ttsPlaybackService.fireCues(cues);
        }
      }
    } finally {
      _playingFromQueue = null;
      _isPlayingFromQueue = false;
      if (_pendingPlaybackQueue.isNotEmpty) {
        unawaited(_processPlaybackQueue());
      }
    }
  }

  /// Play audio and extract amplitudes
  Future<void> _playAndExtractAmplitudes(String audioPath) async {
    // An interrupt during any await below drops this sentence instead of
    // playing it after the user stopped the speech.
    final int generation = _generation;
    bool interrupted() => isClosed || generation != _generation;
    try {
      AppLogger.debug(
        'Starting TTS playback for $audioPath',
        tag: 'ChatTtsCubit',
      );

      // 1. Amplitudes were prefetched on arrival; await them here so
      // lip-sync stays aligned (extract-before-play contract preserved).
      final List<int> amplitudes = await _amplitudeFutures.putIfAbsent(
        audioPath,
        () => _audioAmplitudeService.extractAmplitudes(audioPath),
      );
      AppLogger.debug(
        'Extracted ${amplitudes.length} amplitudes for $audioPath',
        tag: 'ChatTtsCubit',
      );

      if (interrupted()) {
        _dropUnplayed(audioPath);
        return;
      }
      // The analysis normally finished during the previous sentence; a slow
      // one never holds the audio back more than [timelineWait] past the
      // breath before speaking, which it may use whole (the first sentence
      // has nothing else to overlap with).
      // The budget (pre-roll + [timelineWait]) starts now, with the breath.
      bool analysisLate = false;
      final Future<SpeechTimeline?>? pendingTimeline = _timelineFutures.remove(
        audioPath,
      );
      final Future<SpeechTimeline?>? budgeted = pendingTimeline?.timeout(
        _speechPreroll + timelineWait,
        onTimeout: () {
          AppLogger.debug(
            'Speech analysis not ready for $audioPath, using amplitudes',
            tag: 'ChatTtsCubit',
          );
          analysisLate = true;
          return null;
        },
      );
      if (_speechPreroll > Duration.zero) {
        _ttsPlaybackService.announceSpeech(
          _speechPreroll,
          onset: _onsets.remove(audioPath),
        );
        await Future<void>.delayed(_speechPreroll);
      }
      final SpeechTimeline? timeline = await budgeted;
      if (interrupted()) {
        _dropUnplayed(audioPath);
        return;
      }

      // 2. Add to state for history
      final List<Map<String, dynamic>> currentList =
          List<Map<String, dynamic>>.from(state.audioPathsWaitingSentences);
      currentList.add(<String, dynamic>{
        'audioPath': audioPath,
        'amplitudes': amplitudes,
      });
      emit(state.copyWith(audioPathsWaitingSentences: currentList));

      // 3. Play the audio and get its duration. The stop signal exists before
      // the player starts: an interruption while it loads must end this
      // sentence, not leave the loop waiting for a completion.
      final Completer<void> stopSignal = Completer<void>();
      _currentPlaybackStopSignal = stopSignal;
      final Duration audioDuration = await _audioPlayerService.play(audioPath);
      if (interrupted()) {
        _dropUnplayed(audioPath);
        removeWaitingSentence(audioPath);
        return;
      }
      AppLogger.debug(
        'Audio duration: ${audioDuration.inMilliseconds}ms, amplitudes: ${amplitudes.length}',
        tag: 'ChatTtsCubit',
      );

      // 4. Trigger the animation via the playback service
      // TalkingCubit handles mouth state updates via the service's event stream
      _ttsPlaybackService.startAmplitudeAnimation(
        audioPath,
        amplitudes,
        audioDuration,
        // Consumed exactly once, here, when this audio starts playing.
        cues: _ttsQueueManager.consumeCues(audioPath),
        caption: _ttsQueueManager.consumeText(audioPath),
        timeline: timeline,
      );

      // 5. Wait for playback completion OR interruption before processing next.
      // A late analysis joins the sentence the moment it lands, if this
      // sentence still plays. (The playback service checks the same, for the
      // sentence that gave way to the next one.)
      bool sentenceOver = false;
      if (analysisLate && pendingTimeline != null) {
        unawaited(
          pendingTimeline.then((SpeechTimeline? late) {
            if (late == null || sentenceOver || interrupted()) {
              return;
            }
            _ttsPlaybackService.replaceTimeline(audioPath, late);
          }),
        );
      }
      // The completion watch budget: the audio's own length as far as
      // anything knows it — the player's duration, the amplitude frames
      // (they were read from the file itself) and a floor for when both
      // failed.
      final Duration completionBudget = <Duration>[
        audioDuration,
        Duration(
          milliseconds:
              amplitudes.length *
              AudioAmplitudeService.frameDuration.inMilliseconds,
        ),
        playbackCompletionFloor,
      ].reduce((Duration a, Duration b) => a > b ? a : b);
      // A lost completion event must not hang the voice on one sentence
      // forever: past the budget the sentence is over whether the player
      // said so or not.
      bool completionTimedOut = false;
      final Completer<void> completionWatch = Completer<void>();
      // While the app is away the player is held, not lost: the watch stops,
      // and starts over when the sentence goes on.
      final ValueListenable<bool> held = _audioPlayerService.paused;
      Timer? completionTimer;
      void watchCompletion() {
        completionTimer?.cancel();
        completionTimer = held.value
            ? null
            : Timer(completionBudget + playbackCompletionMargin, () {
                completionTimedOut = true;
                completionWatch.complete();
              });
      }

      held.addListener(watchCompletion);
      watchCompletion();
      try {
        await Future.any(<Future<void>>[
          _audioPlayerService.onPlaybackComplete.first,
          stopSignal.future,
          completionWatch.future,
        ]);
      } finally {
        held.removeListener(watchCompletion);
        completionTimer?.cancel();
      }
      sentenceOver = true;

      if (completionTimedOut) {
        AppLogger.warning(
          'No playback completion for $audioPath after '
          '${(completionBudget + playbackCompletionMargin).inMilliseconds} ms,'
          ' ending the sentence and moving on',
          tag: 'ChatTtsCubit',
        );
        // The player may still be producing sound: stop it before the next
        // sentence starts.
        await _audioPlayerService.stop();
      }

      AppLogger.debug('Audio playback completed', tag: 'ChatTtsCubit');
      _amplitudeFutures.remove(audioPath);
      await _ttsPlaybackService
          .stop(); // Return to idle state (also cancels animation)
      if (identical(_currentPlaybackStopSignal, stopSignal)) {
        _currentPlaybackStopSignal = null;
      }
      // The sentence is done: drop its entry so state does not grow for the
      // whole app session (audioPathsWaitingSentences is otherwise never
      // freed).
      removeWaitingSentence(audioPath);
      // Played TTS files are scratch: delete now instead of waiting for the
      // 10-minute sweep.
      unawaited(_ttsQueueManager.deleteAudio(audioPath));
    } catch (e) {
      AppLogger.error(
        'Failed to play/extract amplitudes for $audioPath',
        tag: 'ChatTtsCubit',
        error: e,
      );
      _currentPlaybackStopSignal = null;
      _timelineFutures.remove(audioPath);
      // The sentence never played: drop its parked caption text (no-op if
      // it was already consumed).
      _ttsQueueManager.consumeText(audioPath);
      removeWaitingSentence(audioPath);
      unawaited(_ttsQueueManager.deleteAudio(audioPath));
      if (interrupted()) return;
      emit(
        state.copyWith(
          hasError: true,
          error: TtsFailure('Failed to play audio: $e', e),
        ),
      );
    }
  }

  /// A sentence dropped before it played: its parked text, history entry
  /// and file go.
  void _dropUnplayed(String audioPath) {
    _amplitudeFutures.remove(audioPath);
    _timelineFutures.remove(audioPath);
    _onsets.remove(audioPath);
    _ttsQueueManager.consumeText(audioPath);
    _ttsQueueManager.consumeCues(audioPath);
    unawaited(_ttsQueueManager.deleteAudio(audioPath));
  }
```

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
