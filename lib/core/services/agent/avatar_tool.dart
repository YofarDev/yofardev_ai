import '../../models/app_lifecycle_event.dart';
import '../../models/avatar_config.dart';
import '../../models/avatar_scene.dart';
import '../../models/function_info.dart';
import 'agent_tool.dart';
import '../app_lifecycle_service.dart';
import '../../utils/logger.dart';

/// Agent tool that lets the LLM change the scene behind the avatar.
///
/// The options are [AvatarScene.drawn], so the schema never offers a scene the
/// stage cannot show.
class AvatarTool extends AgentTool {
  AvatarTool(this._appLifecycleService);

  final AppLifecycleService _appLifecycleService;

  @override
  String get name => 'change_avatar';

  @override
  String get description => 'Changes the scene (background) around the avatar.';

  @override
  List<Parameter> get parameters => <Parameter>[
    Parameter(
      name: 'background',
      description: 'Scene. Options: $_sceneOptions',
      type: 'string',
      isRequired: false,
    ),
  ];

  static String get _sceneOptions =>
      AvatarScene.drawn.map((AvatarScene s) => s.name).join(', ');

  @override
  Map<String, String> get requiredConfigKeys => <String, String>{};

  @override
  Future<String> execute(
    Map<String, dynamic> args,
    Map<String, dynamic> configValues,
  ) async {
    try {
      final String? backgroundStr = args['background'] as String?;
      // Other arguments (an older chat's habit) are ignored.
      if (backgroundStr == null) {
        return 'Error: only the scene can be changed for now. '
            'Use "background" with one of: $_sceneOptions';
      }
      final AvatarScene? background = parseEnumName(
        AvatarScene.drawn,
        backgroundStr,
      );
      if (background == null) {
        return 'Error: Invalid background "$backgroundStr". '
            'Valid options: $_sceneOptions';
      }

      final AvatarConfig newConfig = AvatarConfig(background: background);
      AppLogger.debug(
        'AvatarTool: emitting avatarChangeRequested (newConfig=$newConfig)',
        tag: 'AvatarTool',
      );
      _appLifecycleService.emitAvatarChangeRequested(
        AvatarChangeRequested(
          newConfig: newConfig,
          configWithAnimation: newConfig.copyWith(
            specials: AvatarSpecials.leaveAndComeBack,
          ),
          backgroundOnly: true,
        ),
      );

      return 'Successfully changed background to $backgroundStr.';
    } catch (e) {
      return 'Error changing avatar: $e';
    }
  }
}

/// Enum lookup by name that ignores case and word separators ("pink hoodie",
/// "pink_hoodie" and "Pink-Hoodie" all find `pinkHoodie`).
T? parseEnumName<T extends Enum>(List<T> values, String value) {
  final String normalized = value.toLowerCase().replaceAll(
    RegExp(r'[\s_-]'),
    '',
  );
  for (final T candidate in values) {
    if (candidate.name.toLowerCase() == normalized) {
      return candidate;
    }
  }
  return null;
}
