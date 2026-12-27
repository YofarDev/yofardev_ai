import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/core/models/demo_script.dart';
import 'package:yofardev_ai/core/models/function_info.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/core/models/llm_task_type.dart';
import 'package:yofardev_ai/core/models/failure.dart';
import 'package:yofardev_ai/core/models/result.dart';
import 'package:yofardev_ai/core/repositories/chat_repository.dart';
import 'package:yofardev_ai/core/repositories/settings_repository.dart';
import 'package:yofardev_ai/core/services/agent/avatar_tool.dart';
import 'package:yofardev_ai/core/services/agent/tool_registry.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/llm/fake_llm_service.dart';
import 'package:yofardev_ai/core/services/llm/llm_service_interface.dart';
import 'package:yofardev_ai/core/services/prompt_datasource.dart';
import 'package:yofardev_ai/core/services/stream_processor/stream_processor_service.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart';
import 'package:yofardev_ai/features/chat/data/datasources/chat_local_datasource.dart';
import 'package:yofardev_ai/features/chat/data/repositories/yofardev_repository_impl.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_entry_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_streaming_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_title_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/global_memory_service.dart';
import 'package:yofardev_ai/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:yofardev_ai/features/chat/presentation/bloc/chat_state.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';

class _MockLlmService extends Mock implements LlmServiceInterface {}

class _MockSettingsRepository extends Mock implements SettingsRepository {}

class _MockAvatarAnimationService extends Mock
    implements AvatarAnimationService {}

class _MockChatTitleService extends Mock implements ChatTitleService {}

class _MockGlobalMemoryService extends Mock implements GlobalMemoryService {}

/// The real chat repository with [updateAvatar] stubbed, so avatar-save
/// failures and successes are observable without touching storage.
class _StubbedUpdateAvatarRepository extends YofardevRepositoryImpl {
  _StubbedUpdateAvatarRepository({
    required super.chatDatasource,
    required this.saveResult,
  });

  final Result<void> saveResult;

  @override
  Future<Result<void>> updateAvatar(String chatId, Avatar avatar) async =>
      saveResult;
}

class _FakePromptDatasource implements PromptDatasource {
  @override
  Future<String> getSystemPrompt() async => 'system';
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

/// The real tool list, offered without reading any setting.
class _OpenToolRegistry extends ToolRegistry {
  _OpenToolRegistry(AppLifecycleService lifecycle)
    : super(
        appLifecycleService: lifecycle,
        tools: <AgentTool>[AvatarTool(lifecycle)],
      );

  @override
  Future<List<FunctionInfo>> getFunctionInfos(
    SettingsRepository settingsRepository,
  ) async => functionInfos;
}

/// A reply whose LLM calls `change_avatar` must leave the tool's avatar in
/// the stored chat (and in the cubit's chat): the reply's own chat was
/// captured when the message was sent, before the tool ran.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('en', null);
    Intl.defaultLocale = 'en';
  });

  late AppLifecycleService lifecycle;
  late ChatLocalDatasource datasource;
  late ChatCubit cubit;
  late FakeLlmService llm;
  late _MockChatTitleService titles;

  const Chat seeded = Chat(
    id: 'chat-1',
    avatar: Avatar(background: AvatarScene.livingRoom),
  );

  /// Builds a ChatCubit around [repository] with the file's standard fakes.
  ChatCubit buildCubit(ChatRepository repository) {
    final _MockGlobalMemoryService memory = _MockGlobalMemoryService();
    when(() => memory.updateMemory(any())).thenAnswer((_) async {});
    when(() => memory.buildMemoryContext()).thenAnswer((_) async => null);
    return ChatCubit(
      chatRepository: repository,
      settingsRepository: _MockSettingsRepository(),
      avatarAnimationService: _MockAvatarAnimationService(),
      chatTitleService: titles,
      chatStreamingService: ChatStreamingService(
        chatRepository: repository,
        llmService: llm,
        streamProcessor: StreamProcessorService(),
        promptDatasource: _FakePromptDatasource(),
        interruptionService: InterruptionService(),
        chatEntryService: _FakeChatEntryService(),
        toolRegistry: _OpenToolRegistry(lifecycle),
        settingsRepository: _MockSettingsRepository(),
        globalMemoryService: memory,
      ),
      appLifecycleService: lifecycle,
      globalMemoryService: memory,
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    lifecycle = AppLifecycleService();
    final SettingsLocalDatasource settings = SettingsLocalDatasource();
    datasource = ChatLocalDatasource(settingsDatasource: settings);
    await (await SharedPreferences.getInstance()).setString(
      'chat_${seeded.id}',
      json.encode(seeded.toMap()),
    );
    final YofardevRepositoryImpl repository = YofardevRepositoryImpl(
      chatDatasource: datasource,
    );

    final _MockLlmService delegate = _MockLlmService();
    when(() => delegate.init()).thenAnswer((_) async {});
    when(() => delegate.getCurrentConfig()).thenReturn(
      const LlmConfig(
        id: 'test',
        label: 'test',
        baseUrl: 'http://localhost',
        apiKey: 'key',
        model: 'test-model',
      ),
    );
    when(
      () => delegate.getConfigForTask(LlmTaskType.assistant),
    ).thenAnswer((_) async => delegate.getCurrentConfig());
    llm = FakeLlmService(realService: delegate);

    titles = _MockChatTitleService();
    when(() => titles.shouldGenerateTitle(any())).thenReturn(false);

    cubit = buildCubit(repository);
    cubit.openChat(seeded);
  });

  setUpAll(() => registerFallbackValue(const Chat()));

  tearDown(() => cubit.close());

  Future<void> reply(Map<String, dynamic> arguments) async {
    llm.activate(<FakeLlmResponse>[
      FakeLlmResponse(
        jsonBody: '',
        toolCalls: <FakeToolCall>[
          FakeToolCall(name: 'change_avatar', arguments: arguments),
        ],
      ),
      const FakeLlmResponse(jsonBody: '{"message": "Voilà, new look!"}'),
    ]);
    await cubit.streamResponse(
      'Dress up!',
      onlyText: true,
      avatar: cubit.state.currentChat.avatar,
      currentChat: cubit.state.currentChat,
      language: 'en',
    );
    // Lets the fire-and-forget avatar handlers settle.
    await pumpEventQueue();
  }

  test('the stored chat keeps the scene change_avatar set', () async {
    await reply(<String, dynamic>{'background': 'cafe', 'hat': 'beanie'});

    final Chat stored = (await datasource.getChat(seeded.id))!;
    expect(stored.entries.last.body, contains('Voilà'));
    expect(stored.avatar.background, AvatarScene.cafe);
    expect(stored.avatar.hat, AvatarHat.noHat);
    expect(cubit.state.currentChat.avatar, stored.avatar);
  });

  test('the stored chat keeps the costume change_avatar set', () async {
    await reply(<String, dynamic>{'costume': 'batman'});

    final Chat stored = (await datasource.getChat(seeded.id))!;
    expect(stored.avatar.costume, AvatarCostume.batman);
    expect(stored.avatar.background, seeded.avatar.background);
    expect(cubit.state.currentChat.avatar, stored.avatar);
  });

  test(
    'a withdrawn argument alone changes nothing in the stored chat',
    () async {
      await reply(<String, dynamic>{'glasses': 'sunglasses'});

      final Chat stored = (await datasource.getChat(seeded.id))!;
      expect(stored.avatar, seeded.avatar);
      expect(cubit.state.currentChat.avatar, seeded.avatar);
    },
  );

  test('the stored avatar keeps the legacy map keys', () async {
    await cubit.updateAvatar(
      const AvatarConfig(hat: AvatarHat.beanie, top: AvatarTop.longCoat),
    );

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> map =
        json.decode(prefs.getString('chat_${seeded.id}')!)
            as Map<String, dynamic>;
    final Map<String, dynamic> avatar = map['avatar'] as Map<String, dynamic>;
    // Hat under 'top', top under 'bottom' (the v1 field mapping).
    expect(avatar['top'], 'beanie');
    expect(avatar['bottom'], 'longCoat');
  });

  group('updateAvatar persistence', () {
    Future<ChatCubit> stubbedCubit(Result<void> saveResult) async {
      final ChatCubit c = buildCubit(
        _StubbedUpdateAvatarRepository(
          chatDatasource: datasource,
          saveResult: saveResult,
        ),
      );
      c.openChat(seeded);
      await c.updateAvatar(const AvatarConfig(hat: AvatarHat.beanie));
      return c;
    }

    test(
      'a failed avatar save surfaces ChatStatus.error with the failure',
      () async {
        final ChatCubit c = await stubbedCubit(
          const Result<void>.err(StorageFailure('disk full')),
        );
        addTearDown(c.close);
        expect(c.state.status, ChatStatus.error);
        expect(c.state.error, isA<StorageFailure>());
        // The optimistic state update is rolled back to the stored avatar.
        expect(c.state.currentChat.avatar, seeded.avatar);
      },
    );

    test('a successful save keeps the new avatar', () async {
      final ChatCubit c = await stubbedCubit(const Result<void>.ok(null));
      addTearDown(c.close);
      expect(c.state.error, isNull);
      expect(c.state.currentChat.avatar.hat, AvatarHat.beanie);
    });
  });
}
