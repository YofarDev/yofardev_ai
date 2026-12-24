// ftest:isolate
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/di/service_locator.dart';
import 'package:yofardev_ai/core/repositories/settings_repository.dart';
import 'package:yofardev_ai/core/services/agent/tool_registry.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';
import 'package:yofardev_ai/core/services/audio/ambient_bed_service.dart';
import 'package:yofardev_ai/core/services/audio/foley_service.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/audio/sound_effects_setting.dart';
import 'package:yofardev_ai/core/services/llm/llm_service_interface.dart';
import 'package:yofardev_ai/core/models/performance/shot.dart';
import 'package:yofardev_ai/core/services/motion/parallax_source.dart';
import 'package:yofardev_ai/core/services/motion/reduce_motion_source.dart';
import 'package:yofardev_ai/core/services/world/tablet_weather_source.dart';
import 'package:yofardev_ai/core/services/world/world_state_service.dart';
import 'package:yofardev_ai/core/services/power/power_saver_source.dart';
import 'package:yofardev_ai/core/services/presence/composer_activity_service.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';
import 'package:yofardev_ai/core/services/speech/speech_input_service.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart';
import 'package:yofardev_ai/features/avatar/data/datasources/avatar_local_datasource.dart';
import 'package:yofardev_ai/features/chat/chat.dart';
import 'package:yofardev_ai/features/chat/data/datasources/chat_local_datasource.dart';
import 'package:yofardev_ai/features/chat/data/datasources/global_memory_datasource.dart';
import 'package:yofardev_ai/features/chat/domain/services/chat_streaming_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/global_memory_service.dart';
import 'package:yofardev_ai/features/demo/demo.dart';
import 'package:yofardev_ai/features/settings/settings.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_datasource.dart';
import 'package:yofardev_ai/features/sound/domain/repositories/sound_repository.dart';
import 'package:yofardev_ai/features/sound/domain/services/tts_queue_service.dart';
import 'package:yofardev_ai/features/talking/domain/repositories/talking_repository.dart';
import 'package:yofardev_ai/features/talking/presentation/bloc/caption_cubit.dart';
import 'package:yofardev_ai/features/talking/presentation/bloc/talking_cubit.dart';

/// DI smoke test: the whole pure-Dart graph registers and resolves.
///
/// Deliberate scope exclusion: instance methods of plugin-backed audio types
/// (AudioPlayerService, AudioAmplitudeService, VoiceEffectsService,
/// PhononTtsDatasource) touch platform channels when *used*; here they are only
/// constructed, which is safe. If construction itself ever needs a channel,
/// exclude that one type here with a comment naming the plugin. `fgen`
/// adds a resolve line per generated feature at the `// fgen:resolve`
/// marker; add one for every hand-written registration.
void main() {
  test('service locator resolves the pure-Dart dependency graph', () async {
    // Plugin-backed audio types construct audioplayers AudioPlayers that
    // read EventChannels at construction; the test binding provides a mock
    // binary messenger so no real platform channel is touched.
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await setupServiceLocator();

    // Datasources / repositories
    expect(getIt<ChatRepository>(), isNotNull);
    expect(getIt<SettingsRepository>(), isNotNull);
    expect(getIt<AvatarRepository>(), isNotNull);
    expect(getIt<GlobalMemoryRepository>(), isNotNull);
    expect(getIt<SoundRepository>(), isNotNull);
    expect(getIt<TalkingRepository>(), isNotNull);
    expect(getIt<DemoRepository>(), isNotNull);
    // fgen:resolve

    // Cross-feature domain services
    expect(getIt<ToolRegistry>(), isNotNull);
    expect(getIt<LlmServiceInterface>(), isNotNull);
    expect(getIt<ChatStreamingService>(), isNotNull);
    expect(getIt<GlobalMemoryService>(), isNotNull);
    expect(getIt<AvatarAnimationService>(), isNotNull);
    expect(getIt<AvatarCueService>(), isNotNull);
    // Presence: the composer's reports, the power saver and the idle ladder
    // (started by setup on the real battery source, which reads false where
    // there is no plugin; no await here: see the binding note above).
    expect(getIt<ComposerActivityService>(), isNotNull);
    expect(getIt<PowerSaverSource>(), isA<BatteryPowerSaverSource>());
    expect(getIt<ParallaxSource>(), same(getIt<ParallaxSource>()));
    expect(getIt<ParallaxSource>().usesAccelerometer, isFalse);
    expect(getIt<WorldStateService>(), same(getIt<WorldStateService>()));
    expect(getIt<WorldStateService>().rain.value, 0);
    expect(getIt<TabletWeatherSource>(), same(getIt<TabletWeatherSource>()));
    expect(getIt<NpcDirector>(), same(getIt<NpcDirector>()));
    expect(getIt<NpcFeed>(), isNotNull);
    expect(getIt<SoundEffectsSetting>().enabled.value, isTrue);
    expect(getIt<FoleyService>(), same(getIt<FoleyService>()));
    expect(getIt<AmbientBedService>().cracklePlaying, isFalse);
    expect(getIt<AmbientBedService>().windPlaying, isFalse);
    expect(getIt<IdleLadder>(), same(getIt<IdleLadder>()));
    expect(getIt<IdleLadder>().stage, 0);
    expect(getIt<PropReactionService>(), isNotNull);
    expect(getIt<TtsQueueService>(), isNotNull);
    expect(getIt<AppLifecycleService>(), isNotNull);
    expect(getIt<InterruptionService>(), isNotNull);
    expect(getIt<DemoService>(), isNotNull);
    // Construction touches no plugin: SpeechToText is created on start().
    expect(getIt<SpeechInputService>(), isNotNull);

    // Datasources resolve too (constructed lazily via services above)
    expect(getIt<SettingsLocalDatasource>(), isNotNull);
    expect(getIt<AvatarLocalDatasource>(), isNotNull);
    expect(getIt<ChatLocalDatasource>(), isNotNull);
    expect(getIt<GlobalMemoryLocalDatasource>(), isNotNull);
    expect(getIt<PhononTtsDatasource>(), isNotNull);

    // A lifetime contract, not plumbing: a singleton cubit would be reused
    // (already closed) after its route was popped. Every cubit
    // (registerFactory) constructs
    expect(getIt<ChatCubit>(), isNotNull);
    expect(getIt<ChatTtsCubit>(), isNotNull);
    expect(getIt<SettingsCubit>(), isNotNull);
    expect(getIt<AvatarCubit>(), isNotNull);
    expect(getIt<DemoCubit>(), isNotNull);
    expect(getIt<TalkingCubit>(), isNotNull);
    expect(getIt<CaptionCubit>(), isNotNull);
    // fgen:route-cubits

    // M11 ruling 18: reduce motion is followed live by the services that
    // are not widgets (the camera locks medium the moment it flips).
    final TestWidgetsFlutterBinding binding =
        TestWidgetsFlutterBinding.ensureInitialized();
    addTearDown(binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    expect(getIt<ReduceMotionSource>().value, isFalse);
    expect(getIt<CameraDirector>().shot.value.shot, Shot.wide);
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    expect(getIt<ReduceMotionSource>().value, isTrue);
    expect(getIt<CameraDirector>().shot.value.shot, Shot.medium);
    expect(getIt<IdleLadder>().stage, 0);
    expect(getIt<ParallaxSource>().value, Offset.zero);
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    expect(getIt<ReduceMotionSource>().value, isFalse);
  });
}

/// Resolves [T] twice: each route must get its own instance. `fgen` calls it
/// for every new feature.
void expectFreshInstances<T extends BlocBase<Object?>>() {
  final T first = getIt<T>();
  final T second = getIt<T>();
  addTearDown(first.close);
  addTearDown(second.close);
  expect(identical(first, second), isFalse, reason: '$T');
}
