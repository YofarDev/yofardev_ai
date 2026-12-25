import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:yofardev_ai/core/models/app_lifecycle_event.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/function_info.dart';
import 'package:yofardev_ai/core/services/agent/avatar_tool.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';

void main() {
  late final GetIt getIt;
  late AppLifecycleService lifecycleService;

  setUpAll(() {
    getIt = GetIt.instance;
  });

  setUp(() {
    lifecycleService = AppLifecycleService();
    getIt.registerSingleton<AppLifecycleService>(lifecycleService);
  });

  tearDown(() {
    getIt.reset();
    lifecycleService.dispose();
  });

  group('AvatarTool - LLM Function Calling for Background/Clothes', () {
    late AvatarTool tool;

    setUp(() {
      tool = AvatarTool(lifecycleService);
    });

    // Test 1: Tool exists and has correct schema
    test('tool exists with name "change_avatar"', () {
      expect(tool.name, equals('change_avatar'));
      expect(tool.description, isNotEmpty);
    });

    // Test 2: Schema declares the scene and the costume only
    test('schema declares the background and the costume', () {
      expect(tool.parameters.map((Parameter p) => p.name), <String>[
        'background',
        'costume',
      ]);
      for (final Parameter p in tool.parameters) {
        expect(p.type, equals('string'));
        expect(p.isRequired, isFalse);
      }
    });

    // Test 3: Happy path - LLM changes background
    test('execute changes background when called by LLM', () async {
      // Arrange
      final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
      final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
          .avatarChangeRequestedEvents
          .listen(events.add);

      // Act - This simulates LLM calling: change_avatar(background="cafe")
      final String result = await tool.execute(
        <String, String>{'background': 'cafe'},
        <String, dynamic>{}, // No config values needed
      );

      // Assert
      expect(result, isA<String>());
      expect(result, contains('Successfully changed'));
      expect(events, hasLength(1));
      expect(events.single.newConfig.background, equals(AvatarScene.cafe));
      expect(events.single.backgroundOnly, isTrue);
      await sub.cancel();
    });

    test('the scene options say what each place is', () {
      expect(
        tool.parameters.first.description,
        contains('mountainHut (refuge, '),
      );
    });

    test('execute accepts a scene name copied with its hint', () async {
      final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
      final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
          .avatarChangeRequestedEvents
          .listen(events.add);
      for (final AvatarScene scene in AvatarScene.drawn) {
        await tool.execute(<String, dynamic>{
          'background': '${scene.name} (${scene.llmHint})',
        }, <String, dynamic>{});
      }
      await Future<void>.delayed(Duration.zero);

      expect(
        events.map((AvatarChangeRequested e) => e.newConfig.background),
        AvatarScene.drawn,
      );
      await sub.cancel();
    });

    // Test 4: an older chat's habit
    test(
      'execute ignores other arguments when a background is there',
      () async {
        final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
        final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
            .avatarChangeRequestedEvents
            .listen(events.add);

        final String result = await tool.execute(<String, dynamic>{
          'background': 'cafe',
          'hat': 'beanie',
          'top': 'longCoat',
          'topTint': 'teal',
        }, <String, dynamic>{});
        await Future<void>.delayed(Duration.zero);

        expect(result, 'Successfully changed background to cafe.');
        expect(
          events.single.newConfig,
          const AvatarConfig(background: AvatarScene.cafe),
        );
        expect(events.single.backgroundOnly, isTrue);
        await sub.cancel();
      },
    );

    // Test 5: nothing but withdrawn arguments
    test('execute says only the scene and the costume change', () async {
      final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
      final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
          .avatarChangeRequestedEvents
          .listen(events.add);

      for (final Map<String, dynamic> args in <Map<String, dynamic>>[
        <String, dynamic>{'hat': 'frenchBeret'},
        <String, dynamic>{'top': 'longCoat', 'specials': 'onScreen'},
        <String, dynamic>{},
      ]) {
        final String result = await tool.execute(args, <String, dynamic>{});
        expect(result, contains('only the scene and the costume'));
        expect(result, contains('campfire, mountainHut'));
        expect(result, contains('none, batman, robocop, singularity'));
      }
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
      await sub.cancel();
    });

    // Test 6: Invalid background value returns error (not crash)
    test('execute returns error message for invalid background', () async {
      // Act - LLM calls with invalid value
      final String result = await tool.execute(<String, String>{
        'background': 'mars_colony',
      }, <String, dynamic>{});

      // Assert - Should not throw
      expect(result, isA<String>());
      expect(result, contains('Error'));
      expect(result, contains('Invalid background'));
    });

    // Test 7: Tool never throws, always returns result
    test('execute returns error message when emit fails', () async {
      // Arrange - Service disposed so emit throws
      lifecycleService.dispose();

      // Act
      final String result = await tool.execute(<String, String>{
        'background': 'cafe',
      }, <String, dynamic>{});

      // Assert - Tool should catch and return error result
      expect(result, isA<String>());
      expect(result, contains('Error'));
    });

    // Test 8: No config keys required
    test('requires no API configuration', () {
      expect(tool.requiredConfigKeys, isEmpty);
    });

    // Test 9: Converts to FunctionInfo correctly
    test('toFunctionInfo creates valid FunctionInfo', () {
      final FunctionInfo functionInfo = tool.toFunctionInfo();

      expect(functionInfo.name, equals('change_avatar'));
      expect(functionInfo.description, isNotEmpty);
      expect(functionInfo.parameters.length, greaterThan(0));
    });

    // Test 10: Request includes leaveAndComeBack animation for background change
    test('configWithAnimation has leaveAndComeBack for background', () async {
      // Arrange
      final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
      final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
          .avatarChangeRequestedEvents
          .listen(events.add);

      // Act
      await tool.execute(<String, String>{
        'background': 'cafe',
      }, <String, dynamic>{});

      // Assert
      expect(
        events.single.configWithAnimation.specials,
        equals(AvatarSpecials.leaveAndComeBack),
      );
      expect(
        events.single.configWithAnimation.background,
        equals(AvatarScene.cafe),
      );
      await sub.cancel();
    });

    // Test 12: Emits actual avatar config (without animation specials) for persistence
    test(
      'newConfig is the actual avatar config, not the animation config',
      () async {
        final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
        final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
            .avatarChangeRequestedEvents
            .listen(events.add);

        await tool.execute(<String, String>{
          'background': 'cafe',
        }, <String, dynamic>{});

        expect(events.single.newConfig.background, equals(AvatarScene.cafe));
        expect(
          events.single.newConfig.specials,
          isNull,
        ); // No animation special
        await sub.cancel();
      },
    );

    // Test 13: Background-only change sets backgroundOnly
    test('background-only change sets backgroundOnly', () async {
      // Arrange
      final List<AvatarChangeRequested> events = <AvatarChangeRequested>[];
      final StreamSubscription<AvatarChangeRequested> sub = lifecycleService
          .avatarChangeRequestedEvents
          .listen(events.add);

      // Act
      await tool.execute(<String, String>{
        'background': 'cafe',
      }, <String, dynamic>{});

      // Assert
      expect(events.single.backgroundOnly, isTrue);
      await sub.cancel();
    });
  });

  group('AvatarTool costumes', () {
    late AvatarTool tool;
    late List<AvatarChangeRequested> events;
    late StreamSubscription<AvatarChangeRequested> sub;

    setUp(() {
      tool = AvatarTool(lifecycleService);
      events = <AvatarChangeRequested>[];
      sub = lifecycleService.avatarChangeRequestedEvents.listen(events.add);
    });

    tearDown(() => sub.cancel());

    test('puts a costume on in the same place', () async {
      final String result = await tool.execute(<String, dynamic>{
        'costume': 'RoboCop',
      }, <String, dynamic>{});
      await Future<void>.delayed(Duration.zero);

      expect(result, 'Successfully changed costume to RoboCop.');
      expect(
        events.single.newConfig,
        const AvatarConfig(costume: AvatarCostume.robocop),
      );
      expect(events.single.backgroundOnly, isFalse);
      expect(
        events.single.configWithAnimation.specials,
        AvatarSpecials.outOfScreen,
      );
    });

    test('changes the place and the costume in one request', () async {
      final String result = await tool.execute(<String, dynamic>{
        'background': 'cafe',
        'costume': 'batman',
      }, <String, dynamic>{});
      await Future<void>.delayed(Duration.zero);

      expect(
        result,
        'Successfully changed background to cafe and costume to batman.',
      );
      expect(events.single.newConfig.background, AvatarScene.cafe);
      expect(events.single.newConfig.costume, AvatarCostume.batman);
      expect(events.single.backgroundOnly, isFalse);
      expect(
        events.single.configWithAnimation.specials,
        AvatarSpecials.leaveAndComeBack,
      );
    });

    test('refuses a costume without a drawing', () async {
      final String result = await tool.execute(<String, dynamic>{
        'costume': 'soubrette',
      }, <String, dynamic>{});
      await Future<void>.delayed(Duration.zero);

      expect(
        result,
        'Error: Invalid costume "soubrette". '
        'Valid options: none, batman, robocop, singularity',
      );
      expect(events, isEmpty);
    });
  });

  group('AvatarTool offers the drawn scenes only', () {
    late AvatarTool tool;

    setUp(() {
      tool = AvatarTool(lifecycleService);
    });

    test('background options are exactly AvatarScene.drawn', () {
      final String options = tool.parameters.first.description
          .split('Options: ')
          .last;
      expect(
        options.replaceAll(RegExp(r' \([^)]*\)'), ''),
        'campfire, mountainHut, livingRoom, trainCompartment, library, cafe, '
        'beach, forestCabin, deepSpace, greenhouse',
      );
    });

    test('every drawn scene is accepted', () async {
      for (final AvatarScene scene in AvatarScene.drawn) {
        final String result = await tool.execute(<String, dynamic>{
          'background': scene.name,
        }, <String, dynamic>{});
        expect(result, startsWith('Successfully changed'), reason: scene.name);
      }
    });
  });
}
