import 'package:flutter/services.dart';

import '../models/avatar_config.dart';
import '../models/avatar_gesture.dart';
import '../models/avatar_mood.dart';
import '../models/avatar_scene.dart';
import '../models/chat.dart';
import '../models/sound_effects.dart';
import '../utils/app_utils.dart';
import 'settings_local_datasource.dart';

class PromptDatasource {
  final SettingsLocalDatasource _settingsDatasource;

  PromptDatasource({required SettingsLocalDatasource settingsDatasource})
    : _settingsDatasource = settingsDatasource;

  Future<String> getSystemPrompt() async {
    final String? language = await _settingsDatasource.getLanguage();
    final String languageCode = language ?? 'fr';
    String systemPrompt = await _settingsDatasource.getBaseSystemPrompt(
      languageCode,
    );

    // Replace lists
    systemPrompt = _replacePlaceholder(
      systemPrompt,
      r'$backgroundList',
      AvatarScene.drawn,
    );
    systemPrompt = _replacePlaceholder(
      systemPrompt,
      r'$costumeList',
      AvatarCostume.drawn,
    );
    // The clothes have no drawing yet, only the costumes do. A saved custom prompt may still hold
    // these placeholders: they must never reach the LLM raw.
    for (final String placeholder in _wardrobePlaceholders) {
      systemPrompt = _replacePlaceholder(
        systemPrompt,
        placeholder,
        const <Enum>[],
      );
    }
    systemPrompt = _replacePlaceholder(
      systemPrompt,
      r'$soundEffectsList',
      SoundEffects.values,
    );
    systemPrompt = _replacePlaceholder(
      systemPrompt,
      r'$moodList',
      AvatarMood.values,
    );
    systemPrompt = _replacePlaceholder(
      systemPrompt,
      r'$gestureList',
      AvatarGesture.llmCues,
    );
    systemPrompt = systemPrompt.replaceAll(
      r'$sceneEventList',
      _sceneEventList(),
    );

    // Replace user info
    final String? username = await _settingsDatasource.getUsername();
    systemPrompt = systemPrompt.replaceAll(
      r'$USERNAME',
      username != null && username.isNotEmpty ? "Username : $username\n" : '',
    );

    // Replace Persona
    final ChatPersona persona = await _settingsDatasource.getPersona();
    final String personaStr = await rootBundle.loadString(
      AppUtils.fixAssetsPath(
        'assets/txt/persona_${persona.name}_$languageCode.txt',
      ),
    );

    systemPrompt = systemPrompt.replaceAll(r'$PERSONA', personaStr);

    return systemPrompt;
  }

  static const List<String> _wardrobePlaceholders = <String>[
    r'$hatList',
    r'$topList',
    r'$glassesList',
    r'$tintList',
  ];

  String _replacePlaceholder(
    String text,
    String placeholder,
    List<Enum> values,
  ) {
    final StringBuffer buffer = StringBuffer();
    for (final Enum value in values) {
      buffer.write("${value.name}, ");
    }
    return text.replaceAll(placeholder, buffer.toString());
  }

  /// Scene events grouped by scene, since an event is only valid for the
  /// scene currently on screen.
  String _sceneEventList() {
    final StringBuffer buffer = StringBuffer();
    for (final AvatarScene scene in AvatarScene.drawn) {
      if (scene.drawnEvents.isEmpty) {
        continue;
      }
      buffer.write('${scene.name}: ');
      for (final SceneEvent event in scene.drawnEvents) {
        buffer.write('${event.name}, ');
      }
      buffer.write('; ');
    }
    return buffer.toString();
  }
}
