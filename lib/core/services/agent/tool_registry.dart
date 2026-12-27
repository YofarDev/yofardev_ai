import '../../models/failure.dart';
import '../../models/result.dart';
import '../../repositories/settings_repository.dart';
import '../../models/function_info.dart';
import '../../models/weather_report.dart';
import '../app_lifecycle_service.dart';
import 'agent_tool.dart';
import 'alarm_tool.dart';
import 'avatar_tool.dart';
import 'calculator_tool.dart';
import 'character_counter_tool.dart';
import 'google_search_tool.dart';
import 'news_tool.dart';
import 'weather_tool.dart';
import 'web_reader_tool.dart';

export 'agent_tool.dart';

class ToolRegistry {
  late final List<AgentTool> _tools;

  final AppLifecycleService _appLifecycleService;

  ToolRegistry({
    required AppLifecycleService appLifecycleService,
    List<AgentTool>? tools,
    void Function(WeatherReport report)? onOwnLocationReport,
    void Function(WeatherReport report)? onWeatherReport,
  }) : _appLifecycleService = appLifecycleService {
    _tools =
        tools ??
        <AgentTool>[
          AlarmTool(),
          AvatarTool(_appLifecycleService),
          WeatherTool(
            onOwnLocationReport: onOwnLocationReport,
            onReport: onWeatherReport,
          ),
          NewsTool(),
          CharacterCounterTool(),
          CalculatorTool(),
          GoogleSearchTool(),
          WebReaderTool(),
        ];
  }

  List<AgentTool> get tools => List<AgentTool>.unmodifiable(_tools);

  AgentTool? getTool(String name) {
    try {
      return _tools.firstWhere((AgentTool tool) => tool.name == name);
    } catch (_) {
      return null;
    }
  }

  /// Returns the list of FunctionInfo for LlmService
  List<FunctionInfo> get functionInfos {
    return _tools.map((AgentTool t) => t.toFunctionInfo()).toList();
  }

  /// The tools the model may call now: those whose keys are all filled in and
  /// that are not switched off in the settings.
  Future<List<FunctionInfo>> getFunctionInfos(
    SettingsRepository settingsRepository,
  ) async => <FunctionInfo>[
    for (final AgentTool tool in _tools)
      if (await isAvailable(tool, settingsRepository)) tool.toFunctionInfo(),
  ];

  /// Whether [tool] has all required settings filled in and is not switched
  /// off in [settings].
  Future<bool> isAvailable(AgentTool tool, SettingsRepository settings) async {
    for (final String settingKey in tool.requiredConfigKeys.keys) {
      final Object? value = await _getSettingValue(settings, settingKey);
      if (value is! String || value.isEmpty) return false;

      final Result<bool>? enabled = switch (settingKey) {
        'googleSearchKey' => await settings.getGoogleSearchEnabled(),
        'openWeatherKey' => await settings.getOpenWeatherEnabled(),
        'newYorkTimesKey' => await settings.getNewYorkTimesEnabled(),
        _ => null,
      };
      if (enabled != null && enabled.getOrNull != true) return false;
    }
    return true;
  }

  /// Executes a tool with the provided arguments and settings repository.
  /// Fetches the required configuration values and passes them to the tool.
  Future<dynamic> executeTool(
    AgentTool tool,
    Map<String, dynamic> args,
    SettingsRepository settingsRepository,
  ) async {
    // Fetch required configuration values based on the tool's requirements
    final Map<String, dynamic> configValues = <String, dynamic>{};

    for (final MapEntry<String, String> entry
        in tool.requiredConfigKeys.entries) {
      final String settingKey = entry.key;
      final String paramName = entry.value;

      final dynamic value = await _getSettingValue(
        settingsRepository,
        settingKey,
      );
      configValues[paramName] = value;
    }

    // Execute the tool with the fetched configuration values
    return tool.execute(args, configValues);
  }

  /// Helper method to fetch a setting value from the repository.
  Future<dynamic> _getSettingValue(
    SettingsRepository settingsRepository,
    String settingKey,
  ) async {
    final Result<dynamic> result;

    switch (settingKey) {
      case 'googleSearchKey':
        result = await settingsRepository.getGoogleSearchKey();
        break;
      case 'googleSearchEngineId':
        result = await settingsRepository.getGoogleSearchEngineId();
        break;
      case 'openWeatherKey':
        result = await settingsRepository.getOpenWeatherKey();
        break;
      case 'newYorkTimesKey':
        result = await settingsRepository.getNewYorkTimesKey();
        break;
      default:
        throw UnsupportedError('Unknown setting key: $settingKey');
    }

    return result.when(
      err: (Failure failure) => null,
      ok: (dynamic value) => value,
    );
  }
}
