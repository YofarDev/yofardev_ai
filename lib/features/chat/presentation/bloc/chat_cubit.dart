import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/models/app_lifecycle_event.dart';
import '../../../../core/models/avatar_config.dart';
import '../../../../core/models/chat_entry.dart';
import '../../../../core/models/failure.dart';
import '../../../../core/models/result.dart';
import '../../../../core/repositories/settings_repository.dart';
import '../../../../core/services/app_lifecycle_service.dart';
import '../../../avatar/avatar.dart';
import '../../../../features/chat/domain/services/chat_streaming_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/models/chat.dart';
import '../../../../core/repositories/chat_repository.dart';
import '../../domain/services/chat_title_service.dart';
import '../../domain/services/global_memory_service.dart';
import 'chat_state.dart';

/// Main coordinator cubit for chat operations.
///
/// This cubit manages chat state and CRUD operations.
/// Streaming logic has been extracted to ChatStreamingService.
class ChatCubit extends Cubit<ChatState> {
  ChatCubit({
    required ChatRepository chatRepository,
    required SettingsRepository settingsRepository,
    required AvatarAnimationService avatarAnimationService,
    required ChatTitleService chatTitleService,
    required ChatStreamingService chatStreamingService,
    required AppLifecycleService appLifecycleService,
    required GlobalMemoryService globalMemoryService,
  }) : _chatRepository = chatRepository,
       _settingsRepository = settingsRepository,
       _avatarAnimationService = avatarAnimationService,
       _chatTitleService = chatTitleService,
       _chatStreamingService = chatStreamingService,
       _appLifecycleService = appLifecycleService,
       _globalMemoryService = globalMemoryService,
       super(ChatState.initial()) {
    // Subscribe to new chat entry events to persist avatar changes
    _newChatEntrySubscription = _appLifecycleService.newChatEntryEvents.listen(
      _handleNewChatEntryEvent,
      onError: (Object error) {
        AppLogger.error(
          'New chat entry stream error',
          tag: 'ChatCubit',
          error: error,
        );
      },
    );

    // Subscribe to avatar change requests from AvatarTool
    _avatarChangeRequestedSubscription = _appLifecycleService
        .avatarChangeRequestedEvents
        .listen(
          _handleAvatarChangeRequested,
          onError: (Object error) {
            AppLogger.error(
              'Avatar change requested stream error',
              tag: 'ChatCubit',
              error: error,
            );
          },
        );
  }

  final ChatRepository _chatRepository;
  final SettingsRepository _settingsRepository;
  final AvatarAnimationService _avatarAnimationService;
  final ChatTitleService _chatTitleService;
  final ChatStreamingService _chatStreamingService;
  final AppLifecycleService _appLifecycleService;
  final GlobalMemoryService _globalMemoryService;
  StreamSubscription<NewChatEntryPayload>? _newChatEntrySubscription;
  StreamSubscription<AvatarChangeRequested>? _avatarChangeRequestedSubscription;

  /// Chats whose deletion is in flight; a concurrent [fetchChatsList] must
  /// not resurrect them in the emitted list. The value records whether the
  /// repository delete has completed; an id leaves the set only once the
  /// delete is done AND no fetch is outstanding (otherwise the racing fetch
  /// would still resurrect it).
  final Map<String, bool> _pendingDeletedChatIds = <String, bool>{};
  int _inFlightFetches = 0;

  /// How many replies were started, and the revision per chat.
  int _replies = 0;
  final Map<String, int> _chatReplyRevisions = <String, int>{};

  /// Incremented on every explicit chat selection (createNewChat, openChat)
  /// so a late startup read never overwrites what the user opened.
  int _selectionRevision = 0;

  /// Calls to [streamResponse] that have not returned yet.
  int _runningReplies = 0;

  void _drainPendingDeletedIds() {
    if (_inFlightFetches == 0) {
      _pendingDeletedChatIds.removeWhere(
        (String id, bool completed) => completed,
      );
    }
  }

  /// Handle avatar change requests emitted by AvatarTool.
  ///
  /// Persists the new avatar and triggers the animation, both on the chat that
  /// was current when the request came in.
  Future<void> _handleAvatarChangeRequested(
    AvatarChangeRequested request,
  ) async {
    AppLogger.debug(
      'ChatCubit: avatar change requested (backgroundOnly=${request.backgroundOnly})',
      tag: 'ChatCubit',
    );
    final String chatId = state.currentChat.id;
    if (request.playedForChat != null) {
      if (request.playedForChat == chatId) {
        await _changeAvatar(chatId, request.newConfig);
      }
      return;
    }
    final bool saved = await _changeAvatar(
      chatId,
      request.backgroundOnly
          ? AvatarConfig(background: request.newConfig.background)
          : request.newConfig,
    );
    if (!saved) return;
    _avatarAnimationService.emitUpdateConfig(
      chatId,
      request.configWithAnimation,
    );
  }

  /// Persists the avatar configuration a new reply carries.
  void _handleNewChatEntryEvent(NewChatEntryPayload payload) {
    // The entry holds the avatar's appearance; payload.newAvatarConfig also
    // has animation triggers (leaveAndComeBack), which are not saved.
    final AvatarConfig config = payload.entry.getAvatarConfig();
    final bool changesAvatar =
        config.background != null ||
        config.hat != null ||
        config.top != null ||
        config.glasses != null ||
        config.costume != null ||
        config.topTint != null ||
        config.hatTint != null;
    if (changesAvatar) {
      unawaited(_changeAvatar(payload.chatId, config));
    }
  }

  @override
  Future<void> close() async {
    await _newChatEntrySubscription?.cancel();
    await _avatarChangeRequestedSubscription?.cancel();
    return super.close();
  }

  /// Announces the current chat's persona whenever another chat becomes
  /// current (or its persona changes): the avatar's body language follows
  /// it through [AppLifecycleService], like the mood.
  @override
  void onChange(Change<ChatState> change) {
    super.onChange(change);
    final Chat before = change.currentState.currentChat;
    final Chat after = change.nextState.currentChat;
    if (before.id != after.id || before.persona != after.persona) {
      _appLifecycleService.emitPersonaChanged(after.persona);
    }
  }

  /// Initialize the chat system
  Future<void> init() async {
    await getCurrentChat();
    await fetchChatsList();
    if (isClosed) return;
    emit(state.copyWith(initializing: false));
  }

  /// Get the current active chat
  Future<void> getCurrentChat() async {
    final int selectionAtStart = _selectionRevision;
    emit(state.copyWith(status: ChatStatus.loading));
    final Result<Chat> currentChatResult = await _chatRepository
        .getCurrentChat();
    if (isClosed) return;

    currentChatResult.when(
      err: (Failure failure) {
        emit(state.copyWith(status: ChatStatus.error, error: failure));
      },
      ok: (Chat currentChat) {
        // Only update if user hasn't created or opened a chat while reading.
        if (state.userCreatedChatDuringInit ||
            selectionAtStart != _selectionRevision) {
          emit(state.copyWith(status: ChatStatus.success));
        } else {
          // Normal initialization, set the current chat from storage
          emit(
            state.copyWith(
              status: ChatStatus.success,
              currentChat: currentChat,
            ),
          );
          // Notify AvatarCubit to load the avatar for this chat
          _appLifecycleService.emitChatChanged(currentChat.id);
        }
      },
    );
  }

  /// Fetch the list of all chats
  Future<void> fetchChatsList() async {
    emit(state.copyWith(status: ChatStatus.loading));
    _inFlightFetches += 1;
    try {
      final Result<List<Chat>> result = await _chatRepository.getChatsList();
      if (isClosed) return;
      result.when(
        err: (Failure failure) {
          emit(state.copyWith(status: ChatStatus.error, error: failure));
        },
        ok: (List<Chat> chatsList) {
          final List<Chat> reversed = chatsList
              .where((Chat c) => !_pendingDeletedChatIds.containsKey(c.id))
              .toList()
              .reversed
              .toList();
          emit(state.copyWith(status: ChatStatus.success, chatsList: reversed));
        },
      );
    } finally {
      _inFlightFetches -= 1;
      _drainPendingDeletedIds();
    }
  }

  /// Create a new chat. The reply of the chat left behind stops: it would go
  /// on speaking over the new one.
  Future<void> createNewChat() async {
    emit(state.copyWith(status: ChatStatus.updating));
    final String language = await _settingsRepository.getLanguage().then(
      (Result<String?> result) => result.getOrNull ?? 'fr',
    );
    final Result<Chat> result = await _chatRepository.createNewChat(
      language: language,
    );
    if (isClosed) return;
    result.when(
      err: (Failure failure) {
        emit(state.copyWith(status: ChatStatus.error, error: failure));
      },
      ok: (Chat newChat) {
        // If creating chat during initialization, set the flag
        // This prevents getCurrentChat from overwriting this new chat
        final bool wasInitializing = state.initializing;
        _selectionRevision++;

        _chatStreamingService.stopReply();
        emit(
          state.copyWith(
            status: ChatStatus.success,
            chatsList: <Chat>[
              newChat,
              // Creating a chat drops the empty ones from storage.
              ...state.chatsList.where((Chat c) => c.entries.isNotEmpty),
            ],
            currentChat: newChat,
            chatCreated: true,
            userCreatedChatDuringInit: wasInitializing,
          ),
        );
        emit(state.copyWith(chatCreated: false));
        _appLifecycleService.emitChatChanged(newChat.id);

        // The chat is ready: the animation plays on by itself.
        unawaited(
          _avatarAnimationService.playNewChatSequence(
            newChat.id,
            AvatarConfig(
              background: newChat.avatar.background,
              hat: newChat.avatar.hat,
              top: newChat.avatar.top,
              glasses: newChat.avatar.glasses,
              costume: newChat.avatar.costume,
              topTint: newChat.avatar.topTint,
              hatTint: newChat.avatar.hatTint,
            ),
          ),
        );
      },
    );
  }

  /// Delete a chat by ID. It leaves the list at once (the swiped row must not
  /// be built again) and comes back if the deletion fails. Deleting the
  /// current chat moves on to the most recent one left, or to a new one.
  Future<void> deleteChat(String id) async {
    final int index = state.chatsList.indexWhere((Chat c) => c.id == id);
    final Chat? removed = index < 0 ? null : state.chatsList[index];
    _pendingDeletedChatIds[id] = false;
    emit(
      state.copyWith(
        chatsList: state.chatsList.where((Chat c) => c.id != id).toList(),
        status: ChatStatus.updating,
      ),
    );
    if (state.currentChat.id == id) _chatStreamingService.stopReply();
    try {
      final Result<void> result = await _chatRepository.deleteChat(id);
      _pendingDeletedChatIds[id] = true;
      if (isClosed) return;
      await result.when(
        err: (Failure failure) async {
          final List<Chat> restored = List<Chat>.of(state.chatsList);
          if (removed != null && !restored.any((Chat c) => c.id == id)) {
            restored.insert(index.clamp(0, restored.length), removed);
          }
          emit(
            state.copyWith(
              chatsList: restored,
              status: ChatStatus.error,
              error: failure,
            ),
          );
        },
        ok: (_) async {
          emit(state.copyWith(status: ChatStatus.success));
          if (state.currentChat.id != id) return;
          if (state.chatsList.isEmpty) {
            await createNewChat();
          } else {
            openChat(state.chatsList.first);
          }
        },
      );
    } finally {
      _drainPendingDeletedIds();
    }
  }

  /// Makes [chat] the conversation on screen: messages go to it, and the
  /// avatar wears its outfit in its scene. The reply of the chat left behind
  /// stops.
  void openChat(Chat chat) {
    _selectionRevision++;
    if (state.currentChat.id == chat.id) return;
    _chatStreamingService.stopReply();
    emit(state.copyWith(currentChat: chat));
    unawaited(_chatRepository.setCurrentChatId(chat.id));
    _appLifecycleService.emitChatChanged(chat.id);
  }

  /// Opens the chat with [chatId]: no-op when it is already the current chat,
  /// otherwise loads it (list cache first, then the repository). Makes
  /// /chats/:id self-sufficient.
  Future<void> openChatById(String chatId) async {
    if (state.currentChat.id == chatId) {
      _selectionRevision++;
      return;
    }
    final Chat? cached = getChatById(chatId);
    if (cached != null) {
      openChat(cached);
      return;
    }
    final int requestRevision = ++_selectionRevision;
    final Result<Chat?> result = await _chatRepository.getChat(chatId);
    if (isClosed || requestRevision != _selectionRevision) return;
    result.when(
      err: (Failure failure) => _failReply(failure),
      ok: (Chat? chat) {
        if (chat == null) {
          _failReply(StorageFailure('Chat not found', chatId));
        } else {
          openChat(chat);
        }
      },
    );
  }

  /// [state] with [update] applied to chat [id] wherever it is held (the
  /// current chat, the list). Replies, titles and avatar changes overlap, so
  /// each one changes only its own field of the chat it belongs to.
  ChatState _withChat(String id, Chat Function(Chat held) update) =>
      state.copyWith(
        currentChat: state.currentChat.id == id
            ? update(state.currentChat)
            : state.currentChat,
        chatsList: state.chatsList
            .map((Chat c) => c.id == id ? update(c) : c)
            .toList(),
      );

  /// Changes the current chat's avatar. Returns whether it was saved.
  Future<bool> updateAvatar(AvatarConfig config) =>
      _changeAvatar(state.currentChat.id, config);

  /// Dresses chat [chatId] in [config], then saves it. The state changes
  /// first: a reply streams at the same time, and nothing it writes meanwhile
  /// may be undone by the end of the save. A failed save puts the stored avatar
  /// back.
  Future<bool> _changeAvatar(String chatId, AvatarConfig config) async {
    final Chat? chat = state.currentChat.id == chatId
        ? state.currentChat
        : getChatById(chatId);
    if (chat == null) return false;
    final Avatar avatar = config.applyTo(chat.avatar);
    emit(_withChat(chatId, (Chat held) => held.copyWith(avatar: avatar)));

    final Result<void> saved = await _chatRepository.updateAvatar(
      chatId,
      avatar,
    );
    if (isClosed) return false;
    return saved.when(
      err: (Failure failure) {
        AppLogger.error(
          'Failed to save avatar change for chat $chatId',
          error: failure,
          tag: 'ChatCubit',
        );
        emit(
          _withChat(
            chatId,
            (Chat held) => held.copyWith(avatar: chat.avatar),
          ).copyWith(status: ChatStatus.error, error: failure),
        );
        return false;
      },
      ok: (_) => true,
    );
  }

  /// Toggle function calling feature
  void toggleFunctionCalling() {
    emit(state.copyWith(functionCallingEnabled: !state.functionCallingEnabled));
  }

  /// Reset status to success, once no reply is running: the caller of a reply
  /// cut short by a newer one must not end the newer one's "typing".
  void resetStatus() {
    if (isClosed || _runningReplies > 0) return;
    emit(state.copyWith(status: ChatStatus.success));
  }

  /// Shows the messages streamed so far in [chat], without saving them. Only
  /// the messages are taken: the avatar (`change_avatar`) and the title may
  /// have changed since the reply started.
  void updateChatStreaming(Chat chat) {
    if (isClosed) return;
    emit(
      _withChat(
        chat.id,
        (Chat held) => held.copyWith(entries: chat.entries),
      ).copyWith(status: ChatStatus.streaming),
    );
  }

  /// Generate a title for a chat based on its first user message.
  ///
  /// This is a convenience wrapper around ChatTitleService.
  /// Use ChatTitleService.generateTitle() directly for more control.
  Future<void> generateTitle(String chatId, Chat chat) async {
    // Prevent duplicate generation attempts
    if (state.generatingTitleChatIds.contains(chatId)) {
      AppLogger.debug(
        'Already generating title for chat $chatId, skipping',
        tag: 'ChatCubit',
      );
      return;
    }

    // Add to generating set
    emit(
      state.copyWith(
        generatingTitleChatIds: <String>{
          ...state.generatingTitleChatIds,
          chatId,
        },
      ),
    );

    try {
      final String? title = await _chatTitleService.generateTitle(chatId, chat);

      if (title != null && !isClosed) {
        emit(
          _withChat(
            chatId,
            (Chat held) => held.copyWith(title: title, titleGenerated: true),
          ).copyWith(
            lastGeneratedTitle: TitleResult(chatId: chatId, title: title),
          ),
        );
      }
    } finally {
      // Remove from generating set
      final Set<String> updatedIds = state.generatingTitleChatIds.toSet()
        ..remove(chatId);
      if (!isClosed) {
        emit(state.copyWith(generatingTitleChatIds: updatedIds));
      }
    }
  }

  /// Check if title generation should be triggered for a chat.
  ///
  /// This is a convenience wrapper around ChatTitleService.
  /// Use ChatTitleService.shouldGenerateTitle() directly for more control.
  bool shouldGenerateTitle(Chat chat) {
    return _chatTitleService.shouldGenerateTitle(chat);
  }

  /// Streams a response from the LLM for the given prompt.
  ///
  /// Delegates to ChatStreamingService which handles:
  /// - User entry creation
  /// - Function calling
  /// - Response streaming
  /// - TTS enqueuing
  Future<void> streamResponse(
    String prompt, {
    required bool onlyText,
    String? attachedImage,
    required Avatar avatar,
    required Chat currentChat,
    required String language,
    bool functionCallingEnabled = true,
  }) async {
    // Set status to typing to show typing animation
    AppLogger.debug(
      'Setting status to typing, current status: ${state.status}',
      tag: 'ChatCubit',
    );
    _runningReplies++;
    // The previous reply ends here, written or spoken: its next sentences
    // would mix with the new one's. Before "typing", which the stop would
    // otherwise erase.
    _chatStreamingService.stopReply();
    emit(state.copyWith(status: ChatStatus.typing));
    AppLogger.debug('Status after emit: ${state.status}', tag: 'ChatCubit');
    _appLifecycleService.emitStreamingStateChanged(ChatStatus.typing);

    try {
      await _streamWith(
        prompt,
        onlyText: onlyText,
        attachedImage: attachedImage,
        avatar: avatar,
        currentChat: currentChat,
        language: language,
        functionCallingEnabled: functionCallingEnabled,
      );
    } catch (e, stackTrace) {
      // A failure outside the service's own error path (before its stream
      // starts): end the reply like any other failure.
      AppLogger.error(
        'streamResponse failed',
        tag: 'ChatCubit',
        error: e,
        stackTrace: stackTrace,
      );
      _failReply(UnknownFailure(e.toString(), e));
    } finally {
      _runningReplies--;
    }
  }

  /// Ends a failed reply: the error state for the UI, and the error
  /// streaming state so the talking state leaves "generating" (the avatar's
  /// thought bubble and the Stage orb's thinking).
  void _failReply(Failure failure) {
    if (isClosed) return;
    emit(
      state.copyWith(
        status: ChatStatus.error,
        error: failure,
        activeTool: null,
      ),
    );
    _appLifecycleService.emitStreamingStateChanged(ChatStatus.error);
  }

  Future<void> _streamWith(
    String prompt, {
    required bool onlyText,
    String? attachedImage,
    required Avatar avatar,
    required Chat currentChat,
    required String language,
    required bool functionCallingEnabled,
  }) async {
    final int reply = ++_replies;
    final int chatRevision = (_chatReplyRevisions[currentChat.id] ?? 0) + 1;
    _chatReplyRevisions[currentChat.id] = chatRevision;
    // A stopped reply may still end after the next one started. It then says
    // nothing about the chat's status any more, nor about the messages of a
    // chat the newer reply writes to.
    bool isLatest() => reply == _replies;
    bool superseded(Chat chat) =>
        _chatReplyRevisions[chat.id] != null &&
        chat.id == currentChat.id &&
        _chatReplyRevisions[chat.id] != chatRevision;

    await _chatStreamingService.streamResponse(
      prompt: prompt,
      onlyText: onlyText,
      attachedImage: attachedImage,
      avatar: avatar,
      currentChat: currentChat,
      language: language,
      functionCallingEnabled: functionCallingEnabled,
      onChatUpdated: (Chat updatedChat) {
        if (superseded(updatedChat)) return;
        updateChatStreaming(updatedChat);
      },
      onStreamComplete: (Chat finalChat) {
        if (isClosed || superseded(finalChat)) return;
        ChatState next = _withChat(
          finalChat.id,
          (Chat held) => held.copyWith(entries: finalChat.entries),
        );
        if (isLatest()) {
          next = next.copyWith(status: ChatStatus.success, activeTool: null);
        }
        emit(next);
        if (isLatest()) {
          _appLifecycleService.emitStreamingStateChanged(ChatStatus.success);
        }

        // Trigger avatar animation if the last entry contains avatar changes.
        // Not for a chat the user has left: the avatar plays another one now.
        if (finalChat.id == state.currentChat.id &&
            finalChat.entries.isNotEmpty) {
          final ChatEntry lastEntry = finalChat.entries.last;
          if (lastEntry.entryType == EntryType.yofardev) {
            // Get the current avatar config before the change
            final AvatarConfig currentAvatarConfig = AvatarConfig(
              background: finalChat.avatar.background,
              hat: finalChat.avatar.hat,
              top: finalChat.avatar.top,
              glasses: finalChat.avatar.glasses,
              costume: finalChat.avatar.costume,
              topTint: finalChat.avatar.topTint,
              hatTint: finalChat.avatar.hatTint,
              specials: finalChat.avatar.specials,
            );

            // Emit event to trigger avatar animation
            _appLifecycleService.emitNewChatEntry(
              lastEntry,
              finalChat.id,
              currentAvatarConfig,
            );
          }
        }

        // Generate title if needed
        if (shouldGenerateTitle(finalChat)) {
          unawaited(generateTitle(finalChat.id, finalChat));
        }

        // Update the global memory from this exchange
        unawaited(_globalMemoryService.updateMemory(finalChat));
      },
      onError: (Failure failure) {
        if (isLatest()) _failReply(failure);
      },
      onToolActivity: (String? toolName) {
        if (isClosed || !isLatest()) return;
        emit(state.copyWith(activeTool: toolName));
      },
      // The avatar a tool set mid-reply is the one the rest of the reply is
      // spoken by.
      currentAvatar: () => state.currentChat.id == currentChat.id
          ? state.currentChat.avatar
          : (getChatById(currentChat.id) ?? currentChat).avatar,
    );
  }

  // Getters for convenience
  Chat get currentChat => state.currentChat;
  ChatStatus get status => state.status;
  bool get functionCallingEnabled => state.functionCallingEnabled;

  /// Get a chat by its ID from the chats list
  Chat? getChatById(String id) =>
      state.chatsList.where((Chat c) => c.id == id).firstOrNull;
}
