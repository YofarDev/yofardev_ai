import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../errors/exception_mapper.dart';
import '../models/chat.dart';
import '../models/result.dart';
import '../models/task_llm_config.dart';
import '../utils/app_utils.dart';
import 'secrets/secret_store.dart';

class SettingsLocalDatasource {
  SettingsLocalDatasource({SecretStore? secrets})
    : _secrets = secrets ?? SecretStore();

  /// The API keys; everything else is in the plain preferences.
  final SecretStore _secrets;

  static const String _customSystemPromptKey = 'customSystemPrompt';
  static const String _keyTaskLlmConfig = 'task_llm_config';

  // Function Calling Configuration Keys
  static const String _googleSearchKeyKey = 'google_search_key';
  static const String _googleSearchEngineIdKey = 'google_search_engine_id';
  static const String _googleSearchEnabledKey = 'google_search_enabled';
  static const String _openWeatherKeyKey = 'open_weather_key';
  static const String _openWeatherEnabledKey = 'open_weather_enabled';
  static const String _newYorkTimesKeyKey = 'new_york_times_key';
  static const String _newYorkTimesEnabledKey = 'new_york_times_enabled';

  // Global Memory Configuration
  static const String _memoryEnabledKey = 'memory_enabled';

  // Live captions
  static const String _captionsEnabledKey = 'captions_enabled';

  // Avatar quality tier probe
  static const String _qualityTierKey = 'quality_tier';

  /// The benchmark version the stored tier came from (M11: 2; absent = an
  /// older one).
  static const String _qualityTierBenchKey = 'quality_tier_bench';

  // Generic helper methods to reduce boilerplate
  Future<Result<String>> _getStringKey(String keyName) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String value = prefs.getString(keyName) ?? '';
      return Result<String>.ok(value);
    } catch (e, st) {
      return Result<String>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<void>> _setStringKey(String keyName, String value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(keyName, value);
      return Result<void>.ok(null);
    } catch (e, st) {
      return Result<void>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<String>> _getSecret(String keyName) async {
    try {
      return Result<String>.ok(await _secrets.read(keyName) ?? '');
    } catch (e, st) {
      return Result<String>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<void>> _setSecret(String keyName, String value) async {
    try {
      await _secrets.write(keyName, value);
      return Result<void>.ok(null);
    } catch (e, st) {
      return Result<void>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<bool>> _getBoolKey(String keyName, bool defaultValue) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool value = prefs.getBool(keyName) ?? defaultValue;
      return Result<bool>.ok(value);
    } catch (e, st) {
      return Result<bool>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<void>> _setBoolKey(String keyName, bool value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(keyName, value);
      return Result<void>.ok(null);
    } catch (e, st) {
      return Result<void>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<TaskLlmConfig>> getTaskLlmConfig() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? json = prefs.getString(_keyTaskLlmConfig);

      if (json == null) {
        return Result<TaskLlmConfig>.ok(const TaskLlmConfig());
      }

      final Map<String, dynamic> data =
          jsonDecode(json) as Map<String, dynamic>;
      final TaskLlmConfig parsedConfig = TaskLlmConfig.fromJson(data);
      return Result<TaskLlmConfig>.ok(parsedConfig);
    } catch (e, st) {
      return Result<TaskLlmConfig>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<void>> setTaskLlmConfig(TaskLlmConfig config) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String json = jsonEncode(config.toJson());
      await prefs.setString(_keyTaskLlmConfig, json);
      return Result<void>.ok(null);
    } catch (e, st) {
      return Result<void>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<void> setPersona(ChatPersona persona) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('persona', persona.name);
  }

  Future<ChatPersona> getPersona() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return ChatPersona.fromName(prefs.getString('persona'));
  }

  Future<void> setUsername(String username) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', username);
  }

  Future<String?> getUsername() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString('username');
  }

  Future<void> setLanguage(String language) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', language);
  }

  Future<String?> getLanguage() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString('language');
  }

  Future<void> setBaseSystemPrompt(String baseSystemPrompt) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customSystemPromptKey, baseSystemPrompt);
  }

  /// The user's custom base prompt when one is saved, else the bundled
  /// default for [languageCode]. Placeholders (`$PERSONA`, …) stay in —
  /// the prompt datasource replaces them.
  ///
  /// The older `baseSystemPrompt` key is ignored: every save of the settings
  /// page used to write the bundled prompt of the day there, which froze the
  /// language and hid every later prompt (moods, gestures, tints).
  Future<String> getBaseSystemPrompt(String languageCode) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? custom = prefs.getString(_customSystemPromptKey);
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    return rootBundle.loadString(
      AppUtils.fixAssetsPath('assets/txt/system_prompt_$languageCode.txt'),
    );
  }

  Future<void> setSoundEffects(bool soundEffects) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('soundEffects', soundEffects);
  }

  Future<bool> getSoundEffects() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getBool('soundEffects') ?? true;
  }

  Future<void> setTtsVoice(String name, String language) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('ttsVoice_$language', name);
  }

  // Function Calling Configuration - Google Search
  Future<Result<String>> getGoogleSearchKey() =>
      _getSecret(_googleSearchKeyKey);

  Future<Result<void>> setGoogleSearchKey(String key) =>
      _setSecret(_googleSearchKeyKey, key);

  Future<Result<String>> getGoogleSearchEngineId() =>
      _getStringKey(_googleSearchEngineIdKey);

  Future<Result<void>> setGoogleSearchEngineId(String engineId) =>
      _setStringKey(_googleSearchEngineIdKey, engineId);

  Future<Result<bool>> getGoogleSearchEnabled() =>
      _getBoolKey(_googleSearchEnabledKey, true);

  Future<Result<void>> setGoogleSearchEnabled(bool enabled) =>
      _setBoolKey(_googleSearchEnabledKey, enabled);

  // Function Calling Configuration - OpenWeather
  Future<Result<String>> getOpenWeatherKey() => _getSecret(_openWeatherKeyKey);

  Future<Result<void>> setOpenWeatherKey(String key) =>
      _setSecret(_openWeatherKeyKey, key);

  Future<Result<bool>> getOpenWeatherEnabled() =>
      _getBoolKey(_openWeatherEnabledKey, true);

  Future<Result<void>> setOpenWeatherEnabled(bool enabled) =>
      _setBoolKey(_openWeatherEnabledKey, enabled);

  // Function Calling Configuration - New York Times
  Future<Result<String>> getNewYorkTimesKey() =>
      _getSecret(_newYorkTimesKeyKey);

  Future<Result<void>> setNewYorkTimesKey(String key) =>
      _setSecret(_newYorkTimesKeyKey, key);

  Future<Result<bool>> getNewYorkTimesEnabled() =>
      _getBoolKey(_newYorkTimesEnabledKey, true);

  Future<Result<void>> setNewYorkTimesEnabled(bool enabled) =>
      _setBoolKey(_newYorkTimesEnabledKey, enabled);

  // Global Memory Configuration
  Future<Result<bool>> getMemoryEnabled() =>
      _getBoolKey(_memoryEnabledKey, true);

  Future<Result<void>> setMemoryEnabled(bool enabled) =>
      _setBoolKey(_memoryEnabledKey, enabled);

  // Live captions
  Future<Result<bool>> getCaptionsEnabled() =>
      _getBoolKey(_captionsEnabledKey, true);

  Future<Result<void>> setCaptionsEnabled(bool enabled) =>
      _setBoolKey(_captionsEnabledKey, enabled);

  Future<Result<String>> getQualityTier() => _getStringKey(_qualityTierKey);

  Future<Result<void>> setQualityTier(String tier) =>
      _setStringKey(_qualityTierKey, tier);

  /// The benchmark version of the stored tier (0 when none is stored).
  Future<Result<int>> getQualityTierBench() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return Result<int>.ok(prefs.getInt(_qualityTierBenchKey) ?? 0);
    } catch (e, st) {
      return Result<int>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }

  Future<Result<void>> setQualityTierBench(int version) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_qualityTierBenchKey, version);
      return Result<void>.ok(null);
    } catch (e, st) {
      return Result<void>.err(
        mapExceptionToFailure(
          e,
          stackTrace: st,
          tag: 'SettingsLocalDatasource',
        ),
      );
    }
  }
}
