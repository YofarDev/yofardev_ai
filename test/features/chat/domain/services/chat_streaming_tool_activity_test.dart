import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/failure.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/core/models/function_info.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/core/models/llm_message.dart';
import 'package:yofardev_ai/core/models/llm_task_type.dart';
import 'package:yofardev_ai/core/models/result.dart';
import 'package:yofardev_ai/core/repositories/settings_repository.dart';
import 'package:yofardev_ai/core/services/agent/tool_registry.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/llm/llm_service_interface.dart';
import 'package:yofardev_ai/core/services/llm/llm_stream_chunk.dart';
import 'package:yofardev_ai/core/services/prompt_datasource.dart';
import 'package:yofardev_ai/core/services/stream_processor/sentence_chunk.dart';
import 'package:yofardev_ai/core/services/stream_processor/stream_processor_service.dart';
import 'package:yofardev_ai/core/repositories/chat_repository.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_entry_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_streaming_service.dart';

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockLlmService extends Mock implements LlmServiceInterface {}

class _MockSettingsRepository extends Mock implements SettingsRepository {}

class _FakeInterruptionService implements InterruptionService {
  @override
  Stream<void> get interruptionStream => const Stream<void>.empty();

  @override
  Future<void> interrupt() async {}

  @override
  void reset() {}

  @override
  bool get isInterrupted => false;

  @override
  void dispose() {}
}

class _FakePromptDatasource implements PromptDatasource {
  @override
  Future<String> getSystemPrompt() async => 'system';
}

/// Each text chunk is one sentence; tool-call deltas are drained.
class _SentencePerChunkProcessor implements StreamProcessorService {
  @override
  Stream<SentenceChunk> processStream(
    Stream<LlmStreamChunk> llmChunks, {
    bool expectJson = true,
  }) async* {
    int index = 0;
    await for (final LlmStreamChunk chunk in llmChunks) {
      final String? text = chunk.maybeWhen(
        text: (String content, bool _) => content,
        orElse: () => null,
      );
      if (text != null) {
        yield SentenceChunk.sentence(text: text, index: index++);
      }
    }
  }
}

class _FakeChatEntryService implements ChatEntryService {
  @override
  Future<ChatEntry> createUserEntry({
    required String prompt,
    required Avatar avatar,
    String? attachedImage,
  }) async => ChatEntry(
    id: 'user',
    entryType: EntryType.user,
    body: prompt,
    timestamp: DateTime.now(),
  );
}

/// A tool that records when it runs and returns [result].
class _FakeTool extends AgentTool {
  _FakeTool(this.log, {this.result = 'sunny', this.gate});

  final List<String> log;
  final Object result;

  /// When set, each run waits for it after logging (a slow tool).
  final Future<void>? gate;

  @override
  String get name => 'fakeTool';

  @override
  String get description => 'A fake tool';

  @override
  List<Parameter> get parameters => <Parameter>[];

  @override
  Map<String, String> get requiredConfigKeys => <String, String>{};

  @override
  Future<dynamic> execute(
    Map<String, dynamic> args,
    Map<String, dynamic> configValues,
  ) async {
    log.add('execute');
    await gate;
    return result;
  }
}

/// Registry exposing only the fake tool.
class _FakeToolRegistry extends ToolRegistry {
  _FakeToolRegistry(AgentTool tool)
    : _tool = tool,
      super(
        appLifecycleService: AppLifecycleService(),
        tools: <AgentTool>[tool],
      );

  final AgentTool _tool;

  @override
  Future<List<FunctionInfo>> getFunctionInfos(
    SettingsRepository settingsRepository,
  ) async => <FunctionInfo>[_tool.toFunctionInfo()];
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

  late _MockChatRepository chatRepository;
  late _MockLlmService llmService;
  late List<String> log;

  setUp(() {
    chatRepository = _MockChatRepository();
    llmService = _MockLlmService();
    log = <String>[];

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
    int round = 0;
    when(
      () => llmService.promptModelStream(
        messages: any(named: 'messages'),
        systemPrompt: any(named: 'systemPrompt'),
        config: any(named: 'config'),
        returnJson: any(named: 'returnJson'),
        debugLogs: any(named: 'debugLogs'),
        tools: any(named: 'tools'),
      ),
    ).thenAnswer((_) {
      // Round 1 calls the tool, round 2 answers.
      final List<LlmStreamChunk> chunks = round++ == 0
          ? const <LlmStreamChunk>[
              LlmStreamChunk.toolCallDelta(
                index: 0,
                id: 'call_1',
                name: 'fakeTool',
                argumentsDelta: '{}',
              ),
              LlmStreamChunk.complete(),
            ]
          : const <LlmStreamChunk>[
              LlmStreamChunk.text(content: 'Sunny.', isComplete: false),
              LlmStreamChunk.complete(),
            ];
      return Stream<LlmStreamChunk>.fromIterable(chunks);
    });
    when(
      () => chatRepository.saveEntries(any(), any()),
    ).thenAnswer((_) async => Result<void>.ok(null));
  });

  ChatStreamingService buildService(
    AgentTool tool, {
    InterruptionService? interruptionService,
    StreamProcessorService? streamProcessor,
  }) => ChatStreamingService(
    chatRepository: chatRepository,
    llmService: llmService,
    streamProcessor: streamProcessor ?? _SentencePerChunkProcessor(),
    promptDatasource: _FakePromptDatasource(),
    interruptionService: interruptionService ?? _FakeInterruptionService(),
    chatEntryService: _FakeChatEntryService(),
    toolRegistry: _FakeToolRegistry(tool),
    settingsRepository: _MockSettingsRepository(),
  );

  Future<void> run(
    ChatStreamingService service, {
    void Function(Failure failure)? onError,
    void Function(Chat chat)? onChatUpdated,
  }) => service.streamResponse(
    prompt: 'Weather?',
    onlyText: true,
    avatar: const Avatar(),
    currentChat: const Chat(id: 'chat-1'),
    language: 'en',
    onChatUpdated: onChatUpdated ?? (_) {},
    onStreamComplete: (_) => log.add('complete'),
    onError: onError ?? (Failure _) => log.add('error'),
    onToolActivity: (String? name) => log.add('tool:$name'),
  );

  test('reports the tool before it runs, then null once it finished', () async {
    await run(buildService(_FakeTool(log)));

    expect(log, <String>['tool:fakeTool', 'execute', 'tool:null', 'complete']);
  });

  test('offers the tools only to a model that uses them', () async {
    Future<Object?> toolsSentTo(LlmConfig config) async {
      when(() => llmService.getCurrentConfig()).thenReturn(config);
      await run(buildService(_FakeTool(log)));
      return verify(
        () => llmService.promptModelStream(
          messages: any(named: 'messages'),
          systemPrompt: any(named: 'systemPrompt'),
          config: any(named: 'config'),
          returnJson: any(named: 'returnJson'),
          debugLogs: any(named: 'debugLogs'),
          tools: captureAny(named: 'tools'),
        ),
      ).captured.first;
    }

    const LlmConfig config = LlmConfig(
      id: 'test',
      label: 'test',
      baseUrl: 'http://localhost',
      apiKey: 'key',
      model: 'test-model',
    );

    expect(await toolsSentTo(config), isNotNull);
    expect(await toolsSentTo(config.copyWith(useTools: false)), isNull);
  });

  test('clears the running tool before reporting an error', () async {
    // A result that cannot be JSON-encoded makes the tool round throw after
    // the tool started.
    await run(buildService(_FakeTool(log, result: Object())));

    expect(log, <String>['tool:fakeTool', 'execute', 'tool:null', 'error']);
  });

  test('an answer that fails after a tool leaves no empty reply, on screen '
      'nor in storage', () async {
    int round = 0;
    when(
      () => llmService.promptModelStream(
        messages: any(named: 'messages'),
        systemPrompt: any(named: 'systemPrompt'),
        config: any(named: 'config'),
        returnJson: any(named: 'returnJson'),
        debugLogs: any(named: 'debugLogs'),
        tools: any(named: 'tools'),
      ),
    ).thenAnswer(
      (_) => Stream<LlmStreamChunk>.fromIterable(
        round++ == 0
            ? const <LlmStreamChunk>[
                LlmStreamChunk.toolCallDelta(
                  index: 0,
                  id: 'call_1',
                  name: 'fakeTool',
                  argumentsDelta: '{}',
                ),
                LlmStreamChunk.complete(),
              ]
            : const <LlmStreamChunk>[
                LlmStreamChunk.error('down', kind: LlmErrorKind.network),
              ],
      ),
    );
    Chat? shown;

    await run(
      buildService(_FakeTool(log), streamProcessor: StreamProcessorService()),
      onChatUpdated: (Chat chat) {
        shown = chat;
        log.add('chat');
      },
      onError: (Failure failure) => log.add('${failure.runtimeType}'),
    );

    const List<EntryType> kept = <EntryType>[
      EntryType.user,
      EntryType.functionCalling,
    ];
    expect(shown!.entries.map((ChatEntry e) => e.entryType), kept);
    // The chat update means "streaming": the error must come after it.
    expect(log.last, 'NetworkFailure');
    final List<ChatEntry> saved =
        verify(
              () => chatRepository.saveEntries(any(), captureAny()),
            ).captured.last
            as List<ChatEntry>;
    expect(saved.map((ChatEntry e) => e.entryType), kept);
  });

  test('never reports a tool when none is called', () async {
    when(
      () => llmService.promptModelStream(
        messages: any(named: 'messages'),
        systemPrompt: any(named: 'systemPrompt'),
        config: any(named: 'config'),
        returnJson: any(named: 'returnJson'),
        debugLogs: any(named: 'debugLogs'),
        tools: any(named: 'tools'),
      ),
    ).thenAnswer(
      (_) => Stream<LlmStreamChunk>.fromIterable(const <LlmStreamChunk>[
        LlmStreamChunk.text(content: 'Hello.', isComplete: false),
        LlmStreamChunk.complete(),
      ]),
    );

    await run(buildService(_FakeTool(log)));

    expect(log, <String>['complete']);
  });

  test('an interruption clears the running tool at once and no later tool '
      'is reported', () async {
    // Round 1 calls the tool twice.
    when(
      () => llmService.promptModelStream(
        messages: any(named: 'messages'),
        systemPrompt: any(named: 'systemPrompt'),
        config: any(named: 'config'),
        returnJson: any(named: 'returnJson'),
        debugLogs: any(named: 'debugLogs'),
        tools: any(named: 'tools'),
      ),
    ).thenAnswer(
      (_) => Stream<LlmStreamChunk>.fromIterable(const <LlmStreamChunk>[
        LlmStreamChunk.toolCallDelta(
          index: 0,
          id: 'call_1',
          name: 'fakeTool',
          argumentsDelta: '{}',
        ),
        LlmStreamChunk.toolCallDelta(
          index: 1,
          id: 'call_2',
          name: 'fakeTool',
          argumentsDelta: '{}',
        ),
        LlmStreamChunk.complete(),
      ]),
    );
    final InterruptionService interruption = InterruptionService();
    addTearDown(interruption.dispose);
    final Completer<void> toolGate = Completer<void>();
    final _FakeTool tool = _FakeTool(log, gate: toolGate.future);

    final Future<void> reply = run(
      buildService(tool, interruptionService: interruption),
    );
    while (!log.contains('execute')) {
      await Future<void>.delayed(Duration.zero);
    }

    await interruption.interrupt();
    await Future<void>.delayed(Duration.zero);
    // Cleared while the (uncancellable) tool is still running.
    expect(log.take(3), <String>['tool:fakeTool', 'execute', 'tool:null']);

    // The reply ends without waiting for the tool, and the second call
    // never runs.
    await reply;
    toolGate.complete();
    await Future<void>.delayed(Duration.zero);

    expect(log, <String>['tool:fakeTool', 'execute', 'tool:null', 'complete']);
  });

  test('the model reads again what it said before the tool, and the last '
      'request takes no tool call', () async {
    final List<List<LlmMessage>> sent = <List<LlmMessage>>[];
    final List<bool> mayCall = <bool>[];
    when(
      () => llmService.promptModelStream(
        messages: any(named: 'messages'),
        systemPrompt: any(named: 'systemPrompt'),
        config: any(named: 'config'),
        returnJson: any(named: 'returnJson'),
        debugLogs: any(named: 'debugLogs'),
        tools: any(named: 'tools', that: isNotNull),
        allowToolCalls: any(named: 'allowToolCalls'),
      ),
    ).thenAnswer((Invocation call) {
      sent.add(
        List<LlmMessage>.of(call.namedArguments[#messages] as List<LlmMessage>),
      );
      final bool allowed = call.namedArguments[#allowToolCalls] as bool;
      mayCall.add(allowed);
      return Stream<LlmStreamChunk>.fromIterable(<LlmStreamChunk>[
        LlmStreamChunk.text(
          content: allowed ? 'Checking ${sent.length}.' : 'Sunny.',
          isComplete: false,
        ),
        if (allowed)
          LlmStreamChunk.toolCallDelta(
            index: 0,
            id: 'call_${sent.length}',
            name: 'fakeTool',
            argumentsDelta: '{}',
          ),
        const LlmStreamChunk.complete(),
      ]);
    });
    Chat? shown;

    await run(
      buildService(_FakeTool(log)),
      onChatUpdated: (Chat chat) => shown = chat,
    );

    expect(mayCall.last, isFalse);
    expect(mayCall.take(mayCall.length - 1), everyElement(isTrue));
    expect(
      sent.last
          .where((LlmMessage m) => m.toolCalls?.isNotEmpty ?? false)
          .map((LlmMessage m) => m.body),
      <String>[for (int i = 1; i < sent.length; i++) 'Checking $i.'],
    );
    expect(shown!.entries.last.body, 'Sunny.');
    expect(log.last, 'complete');
  });
}
