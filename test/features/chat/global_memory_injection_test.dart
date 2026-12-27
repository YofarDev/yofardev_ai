import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/core/models/llm_message.dart';
import 'package:yofardev_ai/core/models/llm_task_type.dart';
import 'package:yofardev_ai/core/models/result.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/llm/llm_service_interface.dart';
import 'package:yofardev_ai/core/services/llm/llm_stream_chunk.dart';
import 'package:yofardev_ai/core/services/prompt_datasource.dart';
import 'package:yofardev_ai/core/services/stream_processor/sentence_chunk.dart';
import 'package:yofardev_ai/core/services/stream_processor/stream_processor_service.dart';
import 'package:yofardev_ai/core/repositories/chat_repository.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_entry_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_streaming_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/global_memory_service.dart';

class MockChatRepository extends Mock implements ChatRepository {}

class MockLlmService extends Mock implements LlmServiceInterface {}

class MockInterruptionService implements InterruptionService {
  final StreamController<void> _controller = StreamController<void>.broadcast();

  @override
  Stream<void> get interruptionStream => _controller.stream;

  @override
  Future<void> interrupt() async => _controller.add(null);

  @override
  void reset() {}

  @override
  bool get isInterrupted => false;

  @override
  void dispose() => _controller.close();
}

class MockPromptDatasource implements PromptDatasource {
  @override
  Future<String> getSystemPrompt() async => 'Test system prompt';
}

class MockStreamProcessorService implements StreamProcessorService {
  @override
  Stream<SentenceChunk> processStream(
    Stream<LlmStreamChunk> llmChunks, {
    bool expectJson = true,
  }) async* {
    // Empty implementation: no sentence chunks for these tests
  }
}

class MockChatEntryService implements ChatEntryService {
  @override
  Future<ChatEntry> createUserEntry({
    required String prompt,
    required Avatar avatar,
    String? attachedImage,
  }) async {
    return ChatEntry(
      id: 'user-entry-id',
      entryType: EntryType.user,
      body: prompt,
      timestamp: DateTime.now(),
      attachedImage: attachedImage,
    );
  }
}

/// Fake memory service returning a configurable context
class FakeGlobalMemoryService implements GlobalMemoryService {
  FakeGlobalMemoryService(this.context);

  final String? context;

  @override
  Future<String?> buildMemoryContext() async => context;

  @override
  Future<void> updateMemory(Chat chat) async {}
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en', null);
    Intl.defaultLocale = 'en';
    registerFallbackValue(<LlmMessage>[]);
    registerFallbackValue(<Map<String, dynamic>>[]);
    registerFallbackValue(const Chat());
    registerFallbackValue(
      const LlmConfig(
        id: 'fallback',
        label: 'fallback',
        baseUrl: 'http://localhost',
        apiKey: 'key',
        model: 'fallback-model',
      ),
    );
  });

  late MockChatRepository chatRepository;
  late MockLlmService llmService;
  late List<LlmMessage> capturedMessages;
  late List<List<ChatEntry>> savedEntries;

  ChatStreamingService buildService(GlobalMemoryService memoryService) {
    return ChatStreamingService(
      chatRepository: chatRepository,
      llmService: llmService,
      streamProcessor: MockStreamProcessorService(),
      promptDatasource: MockPromptDatasource(),
      interruptionService: MockInterruptionService(),
      chatEntryService: MockChatEntryService(),
      globalMemoryService: memoryService,
    );
  }

  setUp(() {
    chatRepository = MockChatRepository();
    llmService = MockLlmService();
    capturedMessages = <LlmMessage>[];
    savedEntries = <List<ChatEntry>>[];

    when(() => llmService.init()).thenAnswer((_) async {});
    when(() => llmService.getCurrentConfig()).thenReturn(
      const LlmConfig(
        id: 'test',
        label: 'test',
        baseUrl: 'http://localhost',
        apiKey: 'key',
        model: 'test-model',
      ),
    );
    when(
      () => llmService.getConfigForTask(LlmTaskType.assistant),
    ).thenAnswer((_) async => llmService.getCurrentConfig());
    when(
      () => llmService.promptModelStream(
        messages: any(named: 'messages'),
        systemPrompt: any(named: 'systemPrompt'),
        config: any(named: 'config'),
        returnJson: any(named: 'returnJson'),
        debugLogs: any(named: 'debugLogs'),
        tools: any(named: 'tools'),
      ),
    ).thenAnswer((Invocation invocation) {
      capturedMessages =
          invocation.namedArguments[#messages] as List<LlmMessage>;
      return Stream<LlmStreamChunk>.fromIterable(const <LlmStreamChunk>[
        LlmStreamChunk.complete(),
      ]);
    });
    when(() => chatRepository.saveEntries(any(), any())).thenAnswer((
      Invocation invocation,
    ) async {
      savedEntries.add(invocation.positionalArguments[1] as List<ChatEntry>);
      return Result<void>.ok(null);
    });
  });

  Future<void> runStream(ChatStreamingService service) {
    return service.streamResponse(
      prompt: 'What do you remember about me?',
      onlyText: true,
      avatar: const Avatar(),
      currentChat: Chat(
        id: 'chat-1',
        entries: <ChatEntry>[
          ChatEntry(
            id: 'old-user',
            entryType: EntryType.user,
            body: "User : \n'''previous message'''",
            timestamp: DateTime.now(),
          ),
        ],
      ),
      language: 'en',
      functionCallingEnabled: false,
      onChatUpdated: (_) {},
      onStreamComplete: (_) {},
      onError: (_) {},
    );
  }

  test('puts the memory at the top of the current user message', () async {
    final ChatStreamingService service = buildService(
      FakeGlobalMemoryService(
        'Global memory about the user...\n- Likes hiking',
      ),
    );

    await runStream(service);

    final LlmMessage current = capturedMessages.lastWhere(
      (LlmMessage m) => m.role == LlmMessageRole.user,
    );
    expect(current.body, startsWith('<context>\nGlobal memory about the user'));
    expect(
      capturedMessages.where((LlmMessage m) => m.body.contains('Likes hiking')),
      hasLength(1),
    );
    // History before the current message is untouched: providers cache it.
    expect(capturedMessages.first.role, LlmMessageRole.user);
    expect(capturedMessages.first.body, contains('previous message'));
    expect(capturedMessages.first.body, isNot(contains('<context>')));
  });

  test('sends no system message besides the system prompt', () async {
    // Strict chat templates (Qwen's) refuse one that is not the first.
    final ChatStreamingService service = buildService(
      FakeGlobalMemoryService('Global memory about the user...'),
    );

    await runStream(service);

    expect(
      capturedMessages.map((LlmMessage m) => m.role),
      isNot(contains(LlmMessageRole.system)),
    );
  });

  Chat slimPayloadChat() => Chat(
    id: 'chat-id',
    entries: <ChatEntry>[
      ChatEntry(
        id: 'u1',
        entryType: EntryType.user,
        body:
            "Date : vendredi 23 octobre 2026 - 14:30\nAvatar Config :\n{\n\"background\": \"beach\",\n}\nUser : \n'''hello'''",
        timestamp: DateTime(2026),
        attachedImage: '/tmp/old.png',
      ),
      ChatEntry(
        id: 'a1',
        entryType: EntryType.yofardev,
        body: '{"text": "hi there", "mood": "happy"}',
        timestamp: DateTime(2026),
      ),
      ChatEntry(
        id: 'u2',
        entryType: EntryType.user,
        body:
            "Date : vendredi 23 octobre 2026 - 14:31\nAvatar Config :\n{\n}\nUser : \n'''second question'''",
        timestamp: DateTime(2026),
        attachedImage: '/tmp/new.png',
      ),
      ChatEntry(
        id: 'a2',
        entryType: EntryType.yofardev,
        body: '',
        timestamp: DateTime(2026),
      ),
    ],
  );

  Future<void> runSlim(ChatStreamingService service) {
    return service.streamResponse(
      prompt: 'second question',
      onlyText: true,
      avatar: const Avatar(),
      currentChat: slimPayloadChat(),
      language: 'en',
      functionCallingEnabled: false,
      onChatUpdated: (_) {},
      onStreamComplete: (_) {},
      onError: (_) {},
    );
  }

  test(
    'request payloads are slimmed: wrapper stripped, JSON extracted, single image',
    () async {
      final ChatStreamingService service = buildService(
        FakeGlobalMemoryService(null),
      );
      await runSlim(service);

      final List<LlmMessage> sent = capturedMessages;
      // User wrappers stripped: the only context left is the current one.
      expect(sent.any((LlmMessage m) => m.body.contains("'''")), isFalse);
      expect(
        sent.where((LlmMessage m) => m.body.contains('Avatar Config')),
        hasLength(1),
      );
      // Visible prompts only:
      expect(sent.any((LlmMessage m) => m.body == 'hello'), isTrue);
      expect(
        sent.any(
          (LlmMessage m) => m.body.endsWith('</context>\n\nsecond question'),
        ),
        isTrue,
      );
      // Assistant JSON extracted to clean text:
      expect(sent.any((LlmMessage m) => m.body == 'hi there'), isTrue);
      expect(sent.any((LlmMessage m) => m.body.contains('"mood"')), isFalse);
      // Only the LATEST entry keeps its image:
      expect(sent.where((LlmMessage m) => m.attachedFile != null).length, 1);
      expect(
        sent.firstWhere((LlmMessage m) => m.attachedFile != null).attachedFile,
        '/tmp/new.png',
      );
    },
  );

  test(
    'current avatar config and date ride the current user message',
    () async {
      final ChatStreamingService service = buildService(
        FakeGlobalMemoryService(null),
      );
      await runSlim(service);

      final LlmMessage contextMessage = capturedMessages.firstWhere(
        (LlmMessage m) =>
            m.role == LlmMessageRole.user && m.body.contains('Avatar Config'),
      );
      // Avatar() defaults to the campfire, not beach
      expect(contextMessage.body, contains('campfire'));
      // The clothes are not drawn yet: the LLM hears nothing about them.
      expect(contextMessage.body, isNot(contains('"top"')));
      expect(contextMessage.body, contains('Date :'));
    },
  );

  test('injects no memory content when memory is empty', () async {
    final ChatStreamingService service = buildService(
      FakeGlobalMemoryService(null),
    );

    await runStream(service);

    // The avatar and date context is still sent, but no global-memory
    // content may appear.
    expect(
      capturedMessages.any(
        (LlmMessage m) => m.body.contains('Global memory about the user'),
      ),
      isFalse,
    );
    expect(
      capturedMessages.any(
        (LlmMessage m) =>
            m.role == LlmMessageRole.user && m.body.contains('Avatar Config'),
      ),
      isTrue,
    );
  });

  test('never persists the memory into chat entries', () async {
    final ChatStreamingService service = buildService(
      FakeGlobalMemoryService('Global memory about the user...'),
    );

    await runStream(service);

    expect(savedEntries, isNotEmpty);
    for (final List<ChatEntry> entries in savedEntries) {
      expect(
        entries.where(
          (ChatEntry e) => e.body.contains('Global memory about the user'),
        ),
        isEmpty,
        reason: 'memory must stay request-scoped',
      );
    }
  });

  test('request payload never ends with an empty assistant message', () async {
    // The empty streaming placeholder entry must not leak into the LLM
    // request: thinking-mode backends (DeepSeek) reject an assistant
    // message without reasoning_content.
    final ChatStreamingService service = buildService(
      FakeGlobalMemoryService(null),
    );

    await runStream(service);

    expect(capturedMessages, isNotEmpty);
    expect(
      capturedMessages.last.role,
      LlmMessageRole.user,
      reason: 'request must end on the current user message',
    );
    expect(
      capturedMessages.where(
        (LlmMessage m) => m.role == LlmMessageRole.assistant && m.body.isEmpty,
      ),
      isEmpty,
      reason: 'no empty assistant message may be sent',
    );
  });
}
