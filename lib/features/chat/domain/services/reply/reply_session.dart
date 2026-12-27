import 'package:uuid/uuid.dart';

import '../../../../../core/errors/exception_mapper.dart';
import '../../../../../core/models/avatar_config.dart';
import '../../../../../core/models/avatar_cue.dart';
import '../../../../../core/models/chat.dart';
import '../../../../../core/models/chat_entry.dart';
import '../../../../../core/models/failure.dart';
import '../../../../../core/models/llm_message.dart';
import '../../../../../core/models/result.dart';
import '../../../../../core/repositories/chat_repository.dart';
import '../../../../../core/services/llm/llm_service_interface.dart';
import '../../../../../core/services/llm/llm_stream_chunk.dart';
import '../../../../../core/services/stream_processor/sentence_chunk.dart';
import '../../../../../core/services/stream_processor/stream_processor_service.dart';
import '../../../../../core/utils/logger.dart';
import '../../../../sound/sound.dart';
import '../chat_entry_service.dart';
import '../cue_parser.dart';
import 'reply_draft.dart';
import 'reply_plan.dart';
import 'reply_stop_signal.dart';
import 'reply_tool_runner.dart';
import 'tool_call.dart';

/// The message to answer and how.
class ReplyRequest {
  const ReplyRequest({
    required this.prompt,
    required this.chat,
    required this.avatar,
    required this.language,
    required this.onlyText,
    required this.functionCallingEnabled,
    this.attachedImage,
  });

  final String prompt;

  /// The chat as it was when the message was sent.
  final Chat chat;
  final Avatar avatar;
  final String language;

  /// No speech: the avatar's cues fire as the sentences arrive.
  final bool onlyText;
  final bool functionCallingEnabled;
  final String? attachedImage;
}

/// What a reply reports while it is written.
class ReplyListener {
  const ReplyListener({
    required this.onChatUpdated,
    required this.onComplete,
    required this.onError,
    required this.onToolActivity,
    required this.onTextCues,
    this.currentAvatar,
  });

  final void Function(Chat chat) onChatUpdated;
  final void Function(Chat chat) onComplete;
  final void Function(Failure failure) onError;

  /// The running tool's name, null when none runs any more.
  final void Function(String? name) onToolActivity;

  /// The cues of a sentence that no speech will time.
  final void Function(List<AvatarCue> cues) onTextCues;

  /// The avatar as it is now: a tool may change it while the reply is written.
  final Avatar Function()? currentAvatar;
}

/// One reply, from the user's message to the stored answer.
///
/// The model is asked at most [maxRounds] times: when it calls tools instead
/// of answering, they run and their results go into the next request. Its
/// sentences reach the chat and the TTS queue as they arrive.
class ReplySession {
  ReplySession({
    required this.request,
    required this.listener,
    required this.stop,
    required ChatRepository chatRepository,
    required ChatEntryService chatEntryService,
    required LlmServiceInterface llmService,
    required StreamProcessorService streamProcessor,
    required ReplyPlanner planner,
    required ReplyToolRunner toolRunner,
    TtsQueueService? ttsQueue,
    bool Function()? canSave,
  }) : _chatRepository = chatRepository,
       _chatEntryService = chatEntryService,
       _llmService = llmService,
       _streamProcessor = streamProcessor,
       _planner = planner,
       _toolRunner = toolRunner,
       _ttsQueue = ttsQueue,
       _canSave = canSave;

  static const String _tag = 'ReplySession';

  /// Keeps a model that never stops calling tools from looping: the last
  /// request asks for an answer, with no more tool calls.
  static const int maxRounds = 3;

  final ReplyRequest request;
  final ReplyListener listener;
  final ReplyStopSignal stop;
  final ChatRepository _chatRepository;
  final ChatEntryService _chatEntryService;
  final LlmServiceInterface _llmService;
  final StreamProcessorService _streamProcessor;
  final ReplyPlanner _planner;
  final ReplyToolRunner _toolRunner;
  final TtsQueueService? _ttsQueue;
  final bool Function()? _canSave;

  /// Takes the avatar's cues out of the text.
  late final CueParser _cueParser = CueParser(chatId: request.chat.id);
  late final CueSentenceCollector _cues = CueSentenceCollector(_cueParser);

  Avatar get _avatarNow => listener.currentAvatar?.call() ?? request.avatar;

  bool get _isCurrent => _canSave?.call() ?? true;

  Future<void> run() async {
    final Chat? chat = await _addPrompt();
    if (chat == null || !_isCurrent) return;
    // Taken before the draft joins the chat: thinking-mode backends (DeepSeek)
    // reject a trailing assistant message with no content.
    final List<LlmMessage> history = chat.llmMessages;
    final ReplyDraft draft = ReplyDraft(chat);
    try {
      final ReplyPlan? plan = await _planner.plan(
        history: history,
        avatar: request.avatar,
        language: request.language,
        withTools: request.functionCallingEnabled,
      );
      if (!_isCurrent) return;
      if (plan == null) {
        listener.onError(const ConfigFailure('No LLM configuration selected'));
        return;
      }
      final Failure? failure = await _write(draft, plan);
      if (stop.isStopped) {
        _endStopped(draft);
      } else if (failure != null) {
        _endFailed(draft, failure);
      } else {
        _endAnswered(draft);
      }
    } catch (e, st) {
      if (!_isCurrent) return;
      listener.onToolActivity(null);
      draft.dropIfEmpty();
      if (!stop.isStopped) listener.onChatUpdated(draft.chat);
      listener.onError(mapExceptionToFailure(e, stackTrace: st, tag: _tag));
    }
    await _save(draft.chat);
  }

  // --- The prompt -----------------------------------------------------------

  /// The chat with the user's message, shown at once and replaced when its
  /// final entry is ready. Saved before the request: the prompt survives a
  /// failed reply, or the app being closed while the answer streams.
  /// Returns null if a newer reply replaced this one during setup.
  Future<Chat?> _addPrompt() async {
    final List<ChatEntry> before = request.chat.entries;
    final ChatEntry temporary = ChatEntry(
      id: const Uuid().v4(),
      entryType: EntryType.user,
      body: "User : \n'''${request.prompt}'''",
      timestamp: DateTime.now(),
      attachedImage: request.attachedImage,
    );
    if (!_isCurrent) return null;
    listener.onChatUpdated(
      request.chat.copyWith(entries: <ChatEntry>[...before, temporary]),
    );
    final ChatEntry entry = await _chatEntryService.createUserEntry(
      prompt: request.prompt,
      avatar: request.avatar,
      attachedImage: request.attachedImage,
    );
    if (!_isCurrent) return null;
    final Chat chat = request.chat.copyWith(
      entries: <ChatEntry>[...before, entry],
    );
    listener.onChatUpdated(chat);
    await _save(chat);
    return chat;
  }

  // --- The answer -----------------------------------------------------------

  /// Asks the model until it answers without calling a tool. Returns what went
  /// wrong, if anything.
  Future<Failure?> _write(ReplyDraft draft, ReplyPlan plan) async {
    List<LlmMessage> messages = plan.messages;
    for (int round = 1; !stop.isStopped; round++) {
      final ToolCallAssembler toolCalls = ToolCallAssembler();
      final Failure? failure = await _stream(
        draft,
        plan,
        messages,
        toolCalls,
        allowToolCalls: round < maxRounds,
      );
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
        allowedTools: plan.allowedToolNames,
      );
      listener.onToolActivity(null);
      if (results == null || stop.isStopped) return null;
      messages = <LlmMessage>[
        ...messages,
        LlmMessage(
          role: LlmMessageRole.assistant,
          // What was shown and spoken before the call: without it the model
          // does not know and may say it again.
          body: draft.text,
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
    ToolCallAssembler toolCalls, {
    required bool allowToolCalls,
  }) async {
    draft.startRound();
    _cueParser.reset();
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
            allowToolCalls: allowToolCalls,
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
          AppLogger.error(
            'Stream error (kind=${kind.name}, messageLength=${message.length})',
            tag: _tag,
          );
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
        voiceEffect:
            (_cueParser.scriptedCostume ?? _avatarNow.costume).voiceEffect,
        cues: delivery.cues,
      );
    } else if (delivery.cues.isNotEmpty) {
      listener.onTextCues(delivery.cues);
    }
  }

  // --- The end --------------------------------------------------------------

  /// Keeps what was received, or only the prompt and the tool entries when the
  /// stop came before the first sentence.
  void _endStopped(ReplyDraft draft) {
    draft.dropIfEmpty();
    draft.wear(listener.currentAvatar);
    listener.onComplete(draft.chat);
  }

  /// Keeps what was received before the error. The chat goes first: updating
  /// it says "streaming", and the error ends that.
  void _endFailed(ReplyDraft draft, Failure failure) {
    draft.dropIfEmpty();
    listener.onChatUpdated(draft.chat);
    listener.onError(failure);
  }

  void _endAnswered(ReplyDraft draft) {
    final bool answered = draft.complete();
    listener.onChatUpdated(draft.chat);
    if (answered) {
      draft.wear(listener.currentAvatar);
      listener.onComplete(draft.chat);
    } else {
      // The provider closed the stream without a word: say so instead of
      // leaving the prompt unanswered.
      listener.onError(
        const UnknownFailure('The model returned an empty reply'),
      );
    }
  }

  /// A failure is only logged: the conversation goes on in memory.
  /// Superseded replies never write over a newer reply's entries.
  Future<void> _save(Chat chat) async {
    if (!_isCurrent) return;
    final Result<void> saved = await _chatRepository.saveEntries(
      chat.id,
      chat.entries,
    );
    saved.when(
      err: (Failure failure) => AppLogger.error(
        'Failed to save the messages of chat ${chat.id}',
        tag: _tag,
        error: failure,
      ),
      ok: (_) {},
    );
  }
}
