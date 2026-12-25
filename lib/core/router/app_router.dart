import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:nested/nested.dart';

import '../../../core/di/service_locator.dart';
import '../../features/avatar/presentation/bloc/avatar_cubit.dart';
import '../../features/avatar/presentation/bloc/avatar_state.dart';
import '../../features/avatar/domain/services/camera_director.dart';
import '../../features/avatar/domain/services/face_performer.dart';
import '../../features/avatar/domain/services/npc_director.dart';
import '../../features/avatar/presentation/rive/rive_lab_screen.dart';
import '../../features/chat/presentation/screens/chat_details_screen.dart';
import '../../features/chat/presentation/screens/chats_list_screen.dart';
import '../../features/chat/presentation/screens/image_full_screen.dart';
import '../../features/demo/presentation/bloc/demo_cubit.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/home/presentation/screens/ui_lab_screen.dart';
import '../../features/settings/presentation/screens/function_calling_config_screen.dart';
import '../../features/settings/presentation/screens/llm/llm_config_page.dart';
import '../../features/settings/presentation/screens/llm/llm_selection_page.dart';
import '../../features/settings/presentation/screens/llm/task_llm_config_page.dart';
import '../../features/settings/presentation/screens/memory_page.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/sound/sound.dart';
import '../../core/res/app_constants.dart';
import '../../core/services/app_lifecycle_service.dart';
import '../../core/services/llm/llm_service_interface.dart';
import '../../core/services/audio/ambient_bed_service.dart';
import '../../core/services/audio/foley_service.dart';
import '../../core/services/motion/parallax_source.dart';
import '../../core/services/quality/quality_tier_service.dart';
import '../../core/services/world/world_state_service.dart';
import '../../core/services/presence/composer_activity_service.dart';
import '../../core/services/speech/speech_input_service.dart';
import '../../core/design/components/components.dart';
import '../../core/l10n/generated/app_localizations.dart';
import '../../core/utils/logger.dart';
import 'route_constants.dart';

/// Application router configuration using go_router.
///
/// Provides declarative routing with deep linking support
/// and type-safe navigation.
class AppRouter {
  AppRouter._();

  /// Debug service extension that opens the UI lab (`/ui-lab`).
  static const String openUiLabExtension = 'ext.yofardev.uiLab.open';

  /// Becomes `true` once Home's stage has painted its first scene.
  static final ValueNotifier<bool> firstStageShown = ValueNotifier<bool>(false);

  // A tear-off, not a closure: Home rebuilds its whole stage when one of its
  // parameters changes, and a closure is new on every page build.
  static void _markFirstStageShown() => firstStageShown.value = true;

  static bool _openExtensionRegistered = false;

  /// The app's router. In debug builds, the first access also registers the
  /// `ext.yofardev.*` navigation service extensions.
  static GoRouter get router {
    _registerDebugExtensions();
    return _router;
  }

  static final GoRouter _router = GoRouter(
    debugLogDiagnostics: true,
    routes: <RouteBase>[
      GoRoute(
        path: RouteConstants.home,
        pageBuilder: (BuildContext context, GoRouterState state) {
          // Built once per page, outside the BlocBuilder below: an avatar
          // change resizes the frame without rebuilding Home.
          final HomeScreen home = HomeScreen(
            speech: getIt<SpeechInputService>(),
            composerActivity: getIt<ComposerActivityService>(),
            parallax: getIt<ParallaxSource>(),
            world: getIt<WorldStateService>(),
            facePerformer: getIt<FacePerformer>(),
            camera: getIt<CameraDirector>(),
            npc: getIt<NpcDirector>(),
            foley: getIt<FoleyService>(),
            beds: getIt<AmbientBedService>(),
            lifecycle: getIt<AppLifecycleService>(),
            quality: getIt<QualityTierService>(),
            voiceEngine: getIt<TtsEngineStatusService>(),
            llm: getIt<LlmServiceInterface>(),
            onStageShown: _markFirstStageShown,
          );
          return MaterialPage<void>(
            key: state.pageKey,
            child:
                BlocSelector<
                  AvatarCubit,
                  AvatarState,
                  (AvatarStatus, double, double)
                >(
                  selector: (AvatarState avatarState) => (
                    avatarState.status,
                    avatarState.baseOriginalWidth,
                    avatarState.scaleFactor,
                  ),
                  builder:
                      (
                        BuildContext context,
                        (AvatarStatus, double, double) avatarSelection,
                      ) {
                        final AvatarStatus avatarStatus = avatarSelection.$1;
                        final double baseOriginalWidth = avatarSelection.$2;
                        final double scaleFactor = avatarSelection.$3;
                        final double computedWidth =
                            avatarStatus == AvatarStatus.initial
                            ? AppConstants.avatarWidth
                            : baseOriginalWidth * scaleFactor;
                        final double avatarWidth =
                            computedWidth.isFinite && computedWidth > 0
                            ? computedWidth
                            : AppConstants.avatarWidth;
                        return ConstrainedWidth(
                          avatarWidth: avatarWidth,
                          child: MultiBlocProvider(
                            providers: <SingleChildWidget>[
                              BlocProvider<DemoCubit>(
                                create: (BuildContext context) =>
                                    getIt<DemoCubit>(),
                              ),
                            ],
                            child: home,
                          ),
                        );
                      },
                ),
          );
        },
      ),
      GoRoute(
        path: RouteConstants.chats,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            MaterialPage<void>(
              key: state.pageKey,
              child: const ConstrainedWidth(child: ChatsListPage()),
            ),
        routes: <RouteBase>[
          GoRoute(
            path: ':id',
            pageBuilder: (BuildContext context, GoRouterState state) {
              final String? chatId = state.pathParameters['id'];
              return MaterialPage<void>(
                key: state.pageKey,
                child: ConstrainedWidth(child: ChatDetailsPage(chatId: chatId)),
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: RouteConstants.settings,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            MaterialPage<void>(
              key: state.pageKey,
              child: const ConstrainedWidth(child: SettingsPage()),
            ),
        routes: <RouteBase>[
          GoRoute(
            path: 'llm',
            pageBuilder: (BuildContext context, GoRouterState state) =>
                MaterialPage<void>(
                  key: state.pageKey,
                  child: const ConstrainedWidth(child: LlmSelectionPage()),
                ),
            routes: <RouteBase>[
              GoRoute(
                path: 'config/:id',
                pageBuilder: (BuildContext context, GoRouterState state) {
                  final String? configId = state.pathParameters['id'];
                  return MaterialPage<void>(
                    key: state.pageKey,
                    child: ConstrainedWidth(
                      child: LlmConfigPage(configId: configId),
                    ),
                  );
                },
              ),
              GoRoute(
                path: 'task-llm',
                pageBuilder: (BuildContext context, GoRouterState state) {
                  return MaterialPage<void>(
                    key: state.pageKey,
                    child: const ConstrainedWidth(child: TaskLlmConfigPage()),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'function-calling',
            pageBuilder: (BuildContext context, GoRouterState state) {
              return MaterialPage<void>(
                key: state.pageKey,
                child: const ConstrainedWidth(
                  child: FunctionCallingConfigScreen(),
                ),
              );
            },
          ),
          GoRoute(
            path: 'memory',
            pageBuilder: (BuildContext context, GoRouterState state) {
              return MaterialPage<void>(
                key: state.pageKey,
                child: const ConstrainedWidth(child: MemoryPage()),
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: RouteConstants.imageFullScreen,
        pageBuilder: (BuildContext context, GoRouterState state) {
          final String? path = state.uri.queryParameters['path'];
          return MaterialPage<void>(
            key: state.pageKey,
            child: ImageFullScreen(imagePath: path ?? ''),
          );
        },
      ),
      if (kDebugMode)
        GoRoute(
          path: RouteConstants.riveLab,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              MaterialPage<void>(
                key: state.pageKey,
                child: const RiveLabScreen(),
              ),
        ),
      if (kDebugMode)
        GoRoute(
          path: RouteConstants.uiLab,
          pageBuilder: (BuildContext context, GoRouterState state) =>
              MaterialPage<void>(
                key: state.pageKey,
                child: UiLabScreen(
                  world: getIt<WorldStateService>(),
                  quality: getIt<QualityTierService>(),
                ),
              ),
        ),
      // fgen:routes
    ],
    errorBuilder: (BuildContext context, GoRouterState state) => Scaffold(
      body: Center(child: Text(AppLocalizations.of(context).pageNotFound)),
    ),
  );

  /// Registers the debug-only extension that opens the UI lab. Registered
  /// once per isolate (registering a name twice throws) and acting on the
  /// live [_router].
  static void _registerDebugExtensions() {
    if (!kDebugMode || _openExtensionRegistered) {
      return;
    }
    _openExtensionRegistered = true;
    try {
      developer.registerExtension(openUiLabExtension, (
        String method,
        Map<String, String> params,
      ) async {
        try {
          final String current =
              _router.routeInformationProvider.value.uri.path;
          if (current != RouteConstants.uiLab) {
            unawaited(_router.push<void>(RouteConstants.uiLab));
          }
          return developer.ServiceExtensionResponse.result(
            jsonEncode(<String, Object?>{'location': RouteConstants.uiLab}),
          );
        } on Object catch (e) {
          return developer.ServiceExtensionResponse.error(
            developer.ServiceExtensionResponse.extensionError,
            jsonEncode(<String, String>{'message': '$e'}),
          );
        }
      });
    } on ArgumentError catch (e) {
      AppLogger.warning(
        'Could not register $openUiLabExtension: $e',
        tag: 'AppRouter',
      );
    }
  }
}
