import '../../models/app_lifecycle_event.dart';
import '../../models/avatar_config.dart';
import '../../models/avatar_scene.dart';
import '../../models/function_info.dart';
import 'agent_tool.dart';
import '../app_lifecycle_service.dart';
import '../../utils/logger.dart';

/// Agent tool that lets the LLM change the scene behind the avatar and the
/// costume it wears.
///
/// The options are [AvatarScene.drawn] and [AvatarCostume.drawn], so the schema
/// never offers what the stage cannot show.
class AvatarTool extends AgentTool {
  AvatarTool(this._appLifecycleService);

  final AppLifecycleService _appLifecycleService;

  @override
  String get name => 'change_avatar';

  @override
  String get description =>
      'Changes the scene (background) around the avatar, its costume, or both.';

  @override
  List<Parameter> get parameters => <Parameter>[
    Parameter(
      name: 'background',
      description:
          'Scene, the name before the brackets only. '
          'Options: ${AvatarScene.llmList}',
      type: 'string',
      isRequired: false,
    ),
    Parameter(
      name: 'costume',
      description:
          'Costume; none is the everyday clothes. Options: $_costumeOptions',
      type: 'string',
      isRequired: false,
    ),
  ];

  static String get _sceneOptions => _names(AvatarScene.drawn);

  static String get _costumeOptions => _names(AvatarCostume.drawn);

  static String _names(List<Enum> values) =>
      values.map((Enum value) => value.name).join(', ');

  @override
  Map<String, String> get requiredConfigKeys => <String, String>{};

  @override
  Future<String> execute(
    Map<String, dynamic> args,
    Map<String, dynamic> configValues,
  ) async {
    try {
      final String? backgroundStr = args['background'] as String?;
      final String? costumeStr = args['costume'] as String?;
      // Other arguments (an older chat's habit) are ignored.
      if (backgroundStr == null && costumeStr == null) {
        return 'Error: only the scene and the costume can be changed for now. '
            'Use "background" with one of: $_sceneOptions, '
            'or "costume" with one of: $_costumeOptions';
      }
      AvatarScene? background;
      if (backgroundStr != null) {
        // The hint of the options may come along with the name.
        background = parseEnumName(
          AvatarScene.drawn,
          backgroundStr.split('(').first,
        );
        if (background == null) {
          return 'Error: Invalid background "$backgroundStr". '
              'Valid options: $_sceneOptions';
        }
      }
      AvatarCostume? costume;
      if (costumeStr != null) {
        costume = parseEnumName(AvatarCostume.drawn, costumeStr);
        if (costume == null) {
          return 'Error: Invalid costume "$costumeStr". '
              'Valid options: $_costumeOptions';
        }
      }

      final AvatarConfig newConfig = AvatarConfig(
        background: background,
        costume: costume,
      );
      AppLogger.debug(
        'AvatarTool: emitting avatarChangeRequested (newConfig=$newConfig)',
        tag: 'AvatarTool',
      );
      _appLifecycleService.emitAvatarChangeRequested(
        AvatarChangeRequested(
          newConfig: newConfig,
          configWithAnimation: newConfig.copyWith(
            specials: background != null
                ? AvatarSpecials.leaveAndComeBack
                : AvatarSpecials.outOfScreen,
          ),
          backgroundOnly: costume == null,
        ),
      );

      final List<String> changes = <String>[
        if (background != null) 'background to $backgroundStr',
        if (costume != null) 'costume to $costumeStr',
      ];
      return 'Successfully changed ${changes.join(' and ')}.';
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
