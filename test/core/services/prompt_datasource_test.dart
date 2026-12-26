import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/services/prompt_datasource.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';

class _MockSettings extends Mock implements SettingsLocalDatasource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockSettings settings;

  setUp(() {
    settings = _MockSettings();
    when(() => settings.getLanguage()).thenAnswer((_) async => 'en');
    when(
      () => settings.getBaseSystemPrompt('en'),
    ).thenAnswer((_) async => r'$PERSONA hat: $hatList');
    when(() => settings.getUsername()).thenAnswer((_) async => null);
    when(
      () => settings.getPersona(),
    ).thenAnswer((_) async => ChatPersona.normal);
  });

  Future<String> promptFor(String base) {
    when(
      () => settings.getBaseSystemPrompt('en'),
    ).thenAnswer((_) async => base);
    return PromptDatasource(settingsDatasource: settings).getSystemPrompt();
  }

  test('nothing about a December outfit is added', () async {
    final String prompt = await promptFor(r'$PERSONA end');
    expect(prompt, endsWith(' end'));
    expect(prompt, isNot(contains('santaHat')));
    expect(prompt, isNot(contains('December outfit')));
  });

  test('only the drawn costumes are listed, and no clothes', () async {
    final String prompt = await promptFor(
      r'h:$hatList|t:$topList|g:$glassesList|c:$costumeList|n:$tintList|',
    );
    expect(prompt, 'h:|t:|g:|c:none, batman, robocop, singularity, |n:|');
  });

  test('only the drawn gestures are listed', () async {
    final String prompt = await promptFor(r'gestures: $gestureList');
    expect(prompt, 'gestures: wave, nod, headshake, think, laugh, ');
  });

  test('only the drawn scenes and their events are listed', () async {
    final String prompt = await promptFor(
      r'scenes: $backgroundList. events: $sceneEventList',
    );
    expect(
      prompt,
      'scenes: ${AvatarScene.llmList}. '
      'events: campfire: flare, owlHoot, ; mountainHut: flare, gust, ; '
      'livingRoom: lightsOff, lightsOn, ; '
      'library: lightning, clockChime, lightsOff, lightsOn, ; '
      'cafe: espresso, ; beach: bigWave, seagulls, ; '
      'forestCabin: gust, lanternFlicker, ; '
      'deepSpace: meteor, warp, alienShip, lightsOff, lightsOn, ; '
      'greenhouse: lightsOff, lightsOn, ; ',
    );
  });

  test('every drawn scene comes with words a user would say', () async {
    final String prompt = await promptFor(r'$backgroundList');
    for (final AvatarScene scene in AvatarScene.drawn) {
      expect(prompt, contains('${scene.name} (${scene.llmHint})'));
    }
    // The picker calls it "Refuge" in French: the reply said so and stayed put.
    expect(prompt, contains('mountainHut (refuge, '));
    expect(prompt, isNot(contains(r'$')));
  });

  test('the shipped prompts give the name of the user', () {
    for (final String language in <String>['en', 'fr']) {
      final String prompt = File(
        'assets/txt/system_prompt_$language.txt',
      ).readAsStringSync();
      expect(prompt, contains(r'$USERNAME'), reason: language);
    }
  });

  test('the shipped prompts offer costumes and no other clothes', () {
    for (final String lang in <String>['en', 'fr']) {
      final String text = File(
        'assets/txt/system_prompt_$lang.txt',
      ).readAsStringSync();
      for (final String banned in <String>[
        r'$hatList',
        r'$topList',
        r'$glassesList',
        r'$tintList',
        'topTint',
        '"hat"',
        '"top"',
        '"glasses"',
      ]) {
        expect(text, isNot(contains(banned)), reason: '$lang $banned');
      }
      for (final String kept in <String>[
        r'$backgroundList',
        r'$costumeList',
        r'$gestureList',
        r'$sceneEventList',
      ]) {
        expect(text, contains(kept), reason: '$lang $kept');
      }
    }
  });
}
