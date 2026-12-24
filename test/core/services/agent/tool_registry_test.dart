import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/function_info.dart';
import 'package:yofardev_ai/core/models/result.dart';
import 'package:yofardev_ai/core/repositories/settings_repository.dart';
import 'package:yofardev_ai/core/services/agent/tool_registry.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';

class _MockSettingsRepository extends Mock implements SettingsRepository {}

void main() {
  late _MockSettingsRepository settings;

  setUp(() {
    settings = _MockSettingsRepository();
    when(
      () => settings.getGoogleSearchKey(),
    ).thenAnswer((_) async => Result<String>.ok('key'));
    when(
      () => settings.getGoogleSearchEngineId(),
    ).thenAnswer((_) async => Result<String>.ok('engine'));
    when(
      () => settings.getOpenWeatherKey(),
    ).thenAnswer((_) async => Result<String>.ok('key'));
    when(
      () => settings.getNewYorkTimesKey(),
    ).thenAnswer((_) async => Result<String>.ok(''));
    when(
      () => settings.getGoogleSearchEnabled(),
    ).thenAnswer((_) async => Result<bool>.ok(true));
    when(
      () => settings.getOpenWeatherEnabled(),
    ).thenAnswer((_) async => Result<bool>.ok(false));
    when(
      () => settings.getNewYorkTimesEnabled(),
    ).thenAnswer((_) async => Result<bool>.ok(true));
  });

  Future<List<String>> offered() async => <String>[
    for (final FunctionInfo info in await ToolRegistry(
      appLifecycleService: AppLifecycleService(),
    ).getFunctionInfos(settings))
      info.name,
  ];

  test('offers a tool that needs no key', () async {
    expect(
      await offered(),
      containsAll(<String>['setAlarm', 'getTextContentFromWebsite']),
    );
  });

  test('offers a tool with its keys filled in and switched on', () async {
    expect(await offered(), contains('searchGoogle'));
  });

  test('hides a tool switched off, or whose key is empty', () async {
    final List<String> names = await offered();
    expect(names, isNot(contains('getCurrentWeather')));
    expect(names, isNot(contains('getMostPopularNewsOfTheDay')));
  });

  test('hides a tool that misses one key of two', () async {
    when(
      () => settings.getGoogleSearchEngineId(),
    ).thenAnswer((_) async => Result<String>.ok(''));
    expect(await offered(), isNot(contains('searchGoogle')));
  });
}
