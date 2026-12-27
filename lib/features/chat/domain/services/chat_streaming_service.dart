import 'dart:async';

import '../../../../core/models/avatar_config.dart';
import '../../../../core/models/avatar_cue.dart';
import '../../../../core/models/chat.dart';
import '../../../../core/models/failure.dart';
import '../../../../core/repositories/chat_repository.dart';
import '../../../../core/repositories/settings_repository.dart';
import '../../../../core/services/agent/tool_registry.dart';
import '../../../../core/services/audio/interruption_service.dart';
import '../../../../core/services/llm/llm_service_interface.dart';
import '../../../../core/services/prompt_datasource.dart';
import '../../../../core/services/stream_processor/stream_processor_service.dart';
import '../../../sound/sound.dart';
import 'chat_entry_service.dart';
import 'global_memory_service.dart';
import 'reply/reply_plan.dart';
import 'reply/reply_session.dart';
import 'reply/reply_stop_signal.dart';
import 'reply/reply_tool_runner.dart';

/// Answers the user's messages. Each one gets its own [ReplySession]; this
/// service starts them and broadcasts what the rest of the app follows.
class ChatStreamingService {
  ChatStreamingService({
    required ChatRepository chatRepository,
    required LlmServiceInterface llmService,
    required StreamProcessorService streamProcessor,
    required PromptDatasource promptDatasource,
    required InterruptionService interruptionService,
    required ChatEntryService chatEntryService,
    TtsQueueService? ttsQueueManager,
    ToolRegistry? toolRegistry,
    SettingsRepository? settingsRepository,
    GlobalMemoryService? globalMemoryService,
  }) : _chatRepository = chatRepository,
       _llmService = llmService,
       _streamProcessor = streamProcessor,
       _interruptionService = interruptionService,
       _chatEntryService = chatEntryService,
       _ttsQueueManager = ttsQueueManager,
       _planner = ReplyPlanner(
         llmService: llmService,
         promptDatasource: promptDatasource,
         toolRegistry: toolRegistry,
         settingsRepository: settingsRepository,
         globalMemoryService: globalMemoryService,
       ),
       _toolRunner = ReplyToolRunner(
         toolRegistry: toolRegistry,
         settingsRepository: settingsRepository,
       );

  final ChatRepository _chatRepository;
  final LlmServiceInterface _llmService;
  final StreamProcessorService _streamProcessor;
  final InterruptionService _interruptionService;
  final ChatEntryService _chatEntryService;
  final TtsQueueService? _ttsQueueManager;
  final ReplyPlanner _planner;
  final ReplyToolRunner _toolRunner;

  final StreamController<List<AvatarCue>> _streamingCuesController =
      StreamController<List<AvatarCue>>.broadcast();

  /// Cues of each streamed sentence when TTS is disabled (onlyText mode):
  /// with no playback to time them against, they fire as soon as their
  /// sentence chunk finishes streaming.
  Stream<List<AvatarCue>> get streamingCues => _streamingCuesController.stream;

  final StreamController<String?> _toolActivityController =
      StreamController<String?>.broadcast();

  /// The tool the current reply is running (null when none). Mirrors the
  /// per-call `onToolActivity` callback for app-wide listeners (the avatar's
  /// performance director).
  Stream<String?> get toolActivity => _toolActivityController.stream;

  final StreamController<String> _userMessagesController =
      StreamController<String>.broadcast();

  /// Per-chat revision bumped whenever a new reply starts on that chat.
  /// An earlier reply paused during setup or stopped mid-stream checks this
  /// before replacing stored entries so it cannot overwrite newer messages.
  final Map<String, int> _chatRevisions = <String, int>{};

  /// Every prompt the user sends, as a reply to it starts: the scenes'
  /// animals hear their names in it. Stays on the device.
  Stream<String> get userMessages => _userMessagesController.stream;

  /// Stops the reply being written and its speech, as the Stop button does.
  /// What was already received stays in its chat.
  void stopReply() => unawaited(_interruptionService.interrupt());

  /// Answers [prompt] and completes when the reply has ended, stopped and
  /// failed ones included.
  ///
  /// [onToolActivity] reports the tool being run: its name right before it
  /// executes, then `null` once the round's tools finished, on error, and
  /// when the reply ends (never twice in a row with the same value).
  ///
  /// [currentAvatar] gives the chat's avatar as it is when the reply ends: a
  /// tool (`change_avatar`) may change it mid-reply, and [currentChat] was
  /// captured when the message was sent, so the completed (and stored) chat
  /// wears it instead of the avatar the reply started with.
  Future<void> streamResponse({
    required String prompt,
    required bool onlyText,
    String? attachedImage,
    required Avatar avatar,
    required Chat currentChat,
    required String language,
    bool functionCallingEnabled = true,
    required void Function(Chat updatedChat) onChatUpdated,
    required void Function(Chat finalChat) onStreamComplete,
    required void Function(Failure failure) onError,
    void Function(String? toolName)? onToolActivity,
    Avatar Function()? currentAvatar,
  }) async {
    // Do this before broadcasting or saving the prompt. Otherwise a later
    // live request would replay a message the user intended for the demo.
    if (_llmService case DemoSession demo when demo.endIfExhausted()) {
      onError(const DemoEndedFailure());
      return;
    }
    _interruptionService.reset();
    if (prompt.trim().isNotEmpty) {
      _userMessagesController.add(prompt);
    }

    String? activeTool;
    void setActiveTool(String? name) {
      if (name == activeTool) return;
      activeTool = name;
      onToolActivity?.call(name);
      _toolActivityController.add(name);
    }

    final String chatId = currentChat.id;
    final int revision = (_chatRevisions[chatId] ?? 0) + 1;
    _chatRevisions[chatId] = revision;
    bool isCurrentRevision() => _chatRevisions[chatId] == revision;

    // A running tool cannot be cancelled: a stop clears it from the screen.
    final ReplyStopSignal stop = ReplyStopSignal(
      _interruptionService,
      onStop: () => setActiveTool(null),
    );
    try {
      await ReplySession(
        request: ReplyRequest(
          prompt: prompt,
          chat: currentChat,
          avatar: avatar,
          language: language,
          onlyText: onlyText,
          functionCallingEnabled: functionCallingEnabled,
          attachedImage: attachedImage,
        ),
        listener: ReplyListener(
          onChatUpdated: onChatUpdated,
          onComplete: onStreamComplete,
          onError: onError,
          onToolActivity: setActiveTool,
          onTextCues: _streamingCuesController.add,
          currentAvatar: currentAvatar,
        ),
        stop: stop,
        chatRepository: _chatRepository,
        chatEntryService: _chatEntryService,
        llmService: _llmService,
        streamProcessor: _streamProcessor,
        planner: _planner,
        toolRunner: _toolRunner,
        ttsQueue: _ttsQueueManager,
        canSave: isCurrentRevision,
      ).run();
    } finally {
      stop.dispose();
      setActiveTool(null);
    }
  }
}
