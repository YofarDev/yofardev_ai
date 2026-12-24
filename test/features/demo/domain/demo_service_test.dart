import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/demo_script.dart';
import 'package:yofardev_ai/core/models/result.dart';
import 'package:yofardev_ai/core/services/llm/fake_llm_service.dart';
import 'package:yofardev_ai/core/services/llm/llm_service_interface.dart';
import 'package:yofardev_ai/features/demo/domain/repositories/demo_repository.dart';
import 'package:yofardev_ai/features/demo/domain/services/demo_controller.dart';
import 'package:yofardev_ai/features/demo/domain/services/demo_service.dart';

class _MockDemoRepository extends Mock implements DemoRepository {}

class _MockLlmService extends Mock implements LlmServiceInterface {}

void main() {
  late _MockDemoRepository repository;
  late DemoController controller;
  late FakeLlmService llm;
  late DemoService service;

  const DemoScript script = DemoScripts.beachDemo;

  setUp(() {
    registerFallbackValue(AvatarScene.livingRoom);
    repository = _MockDemoRepository();
    when(
      () => repository.setAvatarBackground(any(), any()),
    ).thenAnswer((_) async => Result<void>.ok(null));
    controller = DemoController();
    llm = FakeLlmService(realService: _MockLlmService());
    service = DemoService(
      repository: repository,
      demoController: controller,
      fakeLlmService: llm,
    );
  });

  tearDown(() => controller.reset());

  test('counts down, then plays the script', () {
    fakeAsync((FakeAsync async) {
      service.activateDemo(chatId: 'c', script: script);
      async.flushMicrotasks();
      expect(controller.isCountingDown, isTrue);
      expect(llm.isActive, isFalse);

      async.elapse(const Duration(seconds: 3));

      expect(controller.isActive, isTrue);
      expect(service.remainingResponses, script.responses.length);
    });
  });

  test('the script opens on the campfire and only visits drawn scenes', () {
    fakeAsync((FakeAsync async) {
      service.activateDemo(chatId: 'c', script: script);
      async.elapse(const Duration(seconds: 3));
      verify(
        () => repository.setAvatarBackground('c', AvatarScene.campfire),
      ).called(1);
    });
    for (final FakeLlmResponse response in script.responses) {
      final Map<String, dynamic> reply =
          jsonDecode(response.jsonBody) as Map<String, dynamic>;
      expect(reply.keys, everyElement(anyOf('message', 'background')));
      expect(reply['background'], anyOf(isNull, 'rooftop'));
    }
  });

  test('an undrawn opening scene shows the campfire', () {
    fakeAsync((FakeAsync async) {
      service.activateDemo(
        chatId: 'c',
        script: const DemoScript(
          name: 'old',
          description: 'old',
          initialBackground: 'beach',
          responses: <FakeLlmResponse>[],
        ),
      );
      async.elapse(const Duration(seconds: 3));
      verify(
        () => repository.setAvatarBackground('c', AvatarScene.campfire),
      ).called(1);
    });
  });

  test('a second start during the countdown is ignored', () {
    fakeAsync((FakeAsync async) {
      service.activateDemo(chatId: 'c', script: script);
      async.elapse(const Duration(seconds: 2));
      service.activateDemo(chatId: 'c', script: script);
      async.elapse(const Duration(seconds: 1));

      // One countdown of 3 s, one activation, no value counting up again.
      expect(controller.isActive, isTrue);
      expect(controller.countdownValue, 0);
      async.elapse(const Duration(seconds: 3));
      expect(controller.isActive, isTrue);
      verify(() => repository.setAvatarBackground('c', any())).called(1);
    });
  });
}
