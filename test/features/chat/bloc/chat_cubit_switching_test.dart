import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/app_lifecycle_event.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/core/models/failure.dart';
import 'package:yofardev_ai/core/models/result.dart';
import 'package:yofardev_ai/core/repositories/chat_repository.dart';
import 'package:yofardev_ai/core/repositories/settings_repository.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_streaming_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_title_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/global_memory_service.dart';
import 'package:yofardev_ai/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:yofardev_ai/features/chat/presentation/bloc/chat_state.dart';

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockSettingsRepository extends Mock implements SettingsRepository {}

class _MockChatTitleService extends Mock implements ChatTitleService {}

class _MockGlobalMemoryService extends Mock implements GlobalMemoryService {}

/// One reply under way: the test speaks for the model.
class _Reply {
  _Reply(this.chat, this.onChatUpdated, this.onStreamComplete, this.onError);

  final Chat chat;
  final void Function(Chat) onChatUpdated;
  final void Function(Chat) onStreamComplete;
  final void Function(Failure) onError;
  final Completer<void> done = Completer<void>();

  Chat saying(String text) => chat.copyWith(
    entries: <ChatEntry>[...chat.entries, _entry(text, EntryType.yofardev)],
  );
}

class _ManualStreamingService extends Mock implements ChatStreamingService {
  final List<_Reply> replies = <_Reply>[];
  int stops = 0;

  @override
  void stopReply() => stops++;

  @override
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
  }) {
    final _Reply reply = _Reply(
      currentChat,
      onChatUpdated,
      onStreamComplete,
      onError,
    );
    replies.add(reply);
    return reply.done.future;
  }
}

ChatEntry _entry(String text, [EntryType type = EntryType.user]) =>
    ChatEntry(id: text, entryType: type, body: text, timestamp: DateTime(2026));

List<String> _texts(Chat chat) =>
    chat.entries.map((ChatEntry e) => e.body).toList();

void main() {
  late _MockChatRepository repository;
  late _ManualStreamingService streaming;
  late _MockChatTitleService titles;
  late AppLifecycleService lifecycle;
  late List<String> chatChanges;
  late ChatCubit cubit;

  final Chat a = Chat(id: 'a', entries: <ChatEntry>[_entry('hello a')]);
  final Chat b = Chat(id: 'b', entries: <ChatEntry>[_entry('hello b')]);

  setUpAll(() {
    registerFallbackValue(const Chat());
    registerFallbackValue(const Avatar());
  });

  setUp(() async {
    repository = _MockChatRepository();
    when(
      () => repository.setCurrentChatId(any()),
    ).thenAnswer((_) async => const Result<void>.ok(null));
    when(
      () => repository.updateAvatar(any(), any()),
    ).thenAnswer((_) async => const Result<void>.ok(null));
    when(
      () => repository.deleteChat(any()),
    ).thenAnswer((_) async => const Result<void>.ok(null));
    when(
      () => repository.createNewChat(language: any(named: 'language')),
    ).thenAnswer((_) async => const Result<Chat>.ok(Chat(id: 'new')));
    final _MockSettingsRepository settings = _MockSettingsRepository();
    when(
      () => settings.getLanguage(),
    ).thenAnswer((_) async => const Result<String?>.ok('en'));
    titles = _MockChatTitleService();
    when(() => titles.shouldGenerateTitle(any())).thenReturn(false);
    final _MockGlobalMemoryService memory = _MockGlobalMemoryService();
    when(() => memory.updateMemory(any())).thenAnswer((_) async {});

    streaming = _ManualStreamingService();
    lifecycle = AppLifecycleService();
    chatChanges = <String>[];
    lifecycle.chatChangedEvents.listen(chatChanges.add);
    cubit = ChatCubit(
      chatRepository: repository,
      settingsRepository: settings,
      avatarAnimationService: AvatarAnimationService(),
      chatTitleService: titles,
      chatStreamingService: streaming,
      appLifecycleService: lifecycle,
      globalMemoryService: memory,
    );
    cubit.emit(cubit.state.copyWith(currentChat: a, chatsList: <Chat>[a, b]));
  });

  tearDown(() => cubit.close());

  _Reply ask() {
    unawaited(
      cubit.streamResponse(
        'question',
        onlyText: true,
        avatar: const Avatar(),
        currentChat: cubit.state.currentChat,
        language: 'en',
      ),
    );
    // Sending stops the previous reply: the tests count what comes after.
    streaming.stops = 0;
    return streaming.replies.last;
  }

  Chat listed(String id) =>
      cubit.state.chatsList.firstWhere((Chat c) => c.id == id);

  test('sending stops the previous reply before the next one starts', () {
    ask();
    unawaited(
      cubit.streamResponse(
        'again',
        onlyText: true,
        avatar: const Avatar(),
        currentChat: cubit.state.currentChat,
        language: 'en',
      ),
    );
    expect(streaming.stops, 1);
    expect(cubit.state.status, ChatStatus.typing);
  });

  test('the caller of a reply cut short does not end the "typing" of the '
      'next one', () async {
    final _Reply first = ask();
    final _Reply second = ask();
    first.done.complete();
    await pumpEventQueue();
    cubit.resetStatus();
    expect(cubit.state.status, ChatStatus.typing);

    second.done.complete();
    await pumpEventQueue();
    cubit.resetStatus();
    expect(cubit.state.status, ChatStatus.success);
  });

  test(
    'returning to the current route cancels a pending uncached open',
    () async {
      final Completer<Result<Chat?>> pending = Completer<Result<Chat?>>();
      when(() => repository.getChat('slow')).thenAnswer((_) => pending.future);
      final Future<void> opening = cubit.openChatById('slow');
      await cubit.openChatById(a.id);
      pending.complete(const Result<Chat?>.ok(Chat(id: 'slow')));
      await opening;
      expect(cubit.currentChat.id, a.id);
      expect(streaming.stops, 0);
      verifyNever(() => repository.setCurrentChatId(any()));
    },
  );

  group('opening another chat while a reply streams', () {
    test('stops the reply, saves the choice and tells the avatar', () async {
      ask();
      cubit.openChat(b);
      await pumpEventQueue();
      expect(streaming.stops, 1);
      expect(cubit.state.currentChat.id, 'b');
      verify(() => repository.setCurrentChatId('b')).called(1);
      expect(chatChanges, <String>['b']);
    });

    test('what the old reply still says goes to its own chat', () async {
      final List<NewChatEntryPayload> played = <NewChatEntryPayload>[];
      lifecycle.newChatEntryEvents.listen(played.add);
      final _Reply reply = ask();
      cubit.openChat(b);
      reply.onChatUpdated(reply.saying('late'));
      reply.onStreamComplete(reply.saying('late'));
      await pumpEventQueue();

      expect(cubit.state.currentChat.id, 'b');
      expect(_texts(cubit.state.currentChat), <String>['hello b']);
      expect(_texts(listed('a')), <String>['hello a', 'late']);
      expect(played, isEmpty);
    });

    test('opening the chat on screen again changes nothing', () async {
      ask();
      cubit.openChat(a);
      await pumpEventQueue();
      expect(streaming.stops, 0);
      expect(chatChanges, isEmpty);
    });
  });

  test('a stopped reply that ends late leaves the next one alone', () async {
    final _Reply first = ask();
    final _Reply second = ask();
    second.onChatUpdated(second.saying('second answer'));
    first.onStreamComplete(first.saying('first answer'));
    first.onError(const UnknownFailure('boom'));

    expect(_texts(cubit.state.currentChat), <String>[
      'hello a',
      'second answer',
    ]);
    expect(cubit.state.status, isNot(ChatStatus.success));
    expect(cubit.state.status, isNot(ChatStatus.error));
  });

  test('a reply keeps the title and the avatar set while it streams', () async {
    when(() => titles.generateTitle(any(), any())).thenAnswer((_) async => 'T');
    final _Reply reply = ask();
    await cubit.generateTitle('a', a);
    await cubit.updateAvatar(const AvatarConfig(hat: AvatarHat.beanie));
    reply.onStreamComplete(reply.saying('answer'));

    for (final Chat chat in <Chat>[cubit.state.currentChat, listed('a')]) {
      expect(chat.title, 'T');
      expect(chat.titleGenerated, isTrue);
      expect(chat.avatar.hat, AvatarHat.beanie);
      expect(_texts(chat), <String>['hello a', 'answer']);
    }
  });

  test('messages received while an avatar change is saved are kept', () async {
    final Completer<Result<void>> save = Completer<Result<void>>();
    when(
      () => repository.updateAvatar(any(), any()),
    ).thenAnswer((_) => save.future);
    final _Reply reply = ask();
    final Future<bool> change = cubit.updateAvatar(
      const AvatarConfig(hat: AvatarHat.beanie),
    );
    reply.onChatUpdated(reply.saying('meanwhile'));
    save.complete(const Result<void>.err(StorageFailure('disk full')));

    expect(await change, isFalse);
    expect(_texts(cubit.state.currentChat), <String>['hello a', 'meanwhile']);
    expect(cubit.state.currentChat.avatar, a.avatar);
  });

  group('deleting', () {
    test('the chat on screen opens the next one', () async {
      ask();
      await cubit.deleteChat('a');
      await pumpEventQueue();
      expect(streaming.stops, greaterThan(0));
      expect(cubit.state.currentChat.id, 'b');
      expect(chatChanges, <String>['b']);
    });

    test('the last chat starts a new one', () async {
      cubit.emit(cubit.state.copyWith(chatsList: <Chat>[a]));
      await cubit.deleteChat('a');
      expect(cubit.state.currentChat.id, 'new');
    });

    test('that fails puts the chat back in its place', () async {
      when(() => repository.deleteChat(any())).thenAnswer(
        (_) async => const Result<void>.err(StorageFailure('disk full')),
      );
      final Future<void> deletion = cubit.deleteChat('a');
      expect(cubit.state.chatsList.map((Chat c) => c.id), <String>['b']);
      await deletion;
      expect(cubit.state.chatsList.map((Chat c) => c.id), <String>['a', 'b']);
      expect(cubit.state.currentChat.id, 'a');
      expect(cubit.state.status, ChatStatus.error);
    });
  });

  test('a new chat keeps the tools setting and stops the old reply', () async {
    ask();
    cubit.toggleFunctionCalling();
    final bool tools = cubit.state.functionCallingEnabled;
    await cubit.createNewChat();
    await pumpEventQueue();
    expect(cubit.state.currentChat.id, 'new');
    expect(cubit.state.functionCallingEnabled, tools);
    expect(streaming.stops, 1);
    expect(chatChanges, <String>['new']);

    cubit.toggleFunctionCalling();
    await cubit.createNewChat();
    expect(cubit.state.functionCallingEnabled, !tools);
  });
}
