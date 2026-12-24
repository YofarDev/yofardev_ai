import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/llm_config.dart';
import '../../models/result.dart';
import '../../models/llm_task_type.dart';
import '../../models/task_llm_config.dart';
import '../../utils/logger.dart';
import '../../services/settings_local_datasource.dart';

class LlmConfigManager {
  static const String _configsKey = 'llm_configs';
  static const String _currentConfigIdKey = 'current_llm_config_id';

  final SettingsLocalDatasource _settingsDatasource;

  LlmConfigManager({required SettingsLocalDatasource settingsDatasource})
    : _settingsDatasource = settingsDatasource;

  List<LlmConfig> _configs = <LlmConfig>[];

  /// Stored entries this version cannot read, kept as they are: they hold
  /// keys the user typed, and the next save would otherwise erase them.
  List<Object?> _unreadable = <Object?>[];
  String? _currentConfigId;

  final ValueNotifier<bool?> _configured = ValueNotifier<bool?>(null);

  /// Whether at least one configuration exists: null until [init] has read
  /// the stored ones, then updated on every save and delete.
  ValueListenable<bool?> get configured => _configured;

  void _syncConfigured() => _configured.value = _configs.isNotEmpty;

  Future<void> init() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? configsJson = prefs.getString(_configsKey);
    if (configsJson != null) {
      try {
        final List<dynamic> list = json.decode(configsJson) as List<dynamic>;
        final List<LlmConfig> configs = <LlmConfig>[];
        final List<Object?> unreadable = <Object?>[];
        for (final Object? entry in list) {
          try {
            configs.add(LlmConfig.fromJson(entry! as Map<String, dynamic>));
          } catch (e) {
            unreadable.add(entry);
            // Never log the entry: it holds an API key.
            AppLogger.error(
              'Skipping an unreadable LLM config (${e.runtimeType})',
              tag: 'LlmConfigManager',
            );
          }
        }
        _configs = configs;
        _unreadable = unreadable;
      } catch (e) {
        AppLogger.error(
          'Error loading LLM configs',
          tag: 'LlmConfigManager',
          error: e,
        );
      }
    }

    _currentConfigId = prefs.getString(_currentConfigIdKey);
    _syncConfigured();
  }

  List<LlmConfig> getAllConfigs() => List<LlmConfig>.unmodifiable(_configs);

  LlmConfig? getCurrentConfig() {
    if (_currentConfigId == null) {
      if (_configs.isNotEmpty) return _configs.first;
      return null;
    }
    try {
      return _configs.firstWhere((LlmConfig c) => c.id == _currentConfigId);
    } catch (e) {
      AppLogger.debug(
        'Current config id not found, falling back to first config: $e',
        tag: 'LlmConfigManager',
      );
      if (_configs.isNotEmpty) return _configs.first;
      return null;
    }
  }

  Future<void> saveConfig(LlmConfig config) async {
    final int index = _configs.indexWhere((LlmConfig c) => c.id == config.id);
    if (index >= 0) {
      _configs[index] = config;
    } else {
      _configs.add(config);
    }
    _syncConfigured();
    await _saveToPrefs();

    if (_configs.length == 1) {
      await setCurrentConfig(config.id);
    }
  }

  Future<void> deleteConfig(String id) async {
    _configs.removeWhere((LlmConfig c) => c.id == id);
    _syncConfigured();
    if (_currentConfigId == id) {
      _currentConfigId = _configs.isNotEmpty ? _configs.first.id : null;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (_currentConfigId != null) {
        await prefs.setString(_currentConfigIdKey, _currentConfigId!);
      } else {
        await prefs.remove(_currentConfigIdKey);
      }
    }
    await _saveToPrefs();
  }

  Future<void> setCurrentConfig(String id) async {
    if (_configs.any((LlmConfig c) => c.id == id)) {
      _currentConfigId = id;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_currentConfigIdKey, id);
    }
  }

  Future<void> _saveToPrefs() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String jsonString = json.encode(<Object?>[
      ..._configs.map((LlmConfig c) => c.toJson()),
      ..._unreadable,
    ]);
    await prefs.setString(_configsKey, jsonString);
  }

  Future<TaskLlmConfig> _getTaskConfigFromSettings() async {
    try {
      final Result<TaskLlmConfig> result = await _settingsDatasource
          .getTaskLlmConfig();
      return result.getOrNull ?? const TaskLlmConfig();
    } catch (e) {
      AppLogger.error(
        'Failed to load task config',
        tag: 'LlmConfigManager',
        error: e,
      );
      return const TaskLlmConfig();
    }
  }

  String? _getConfigIdForTask(LlmTaskType task, TaskLlmConfig config) {
    switch (task) {
      case LlmTaskType.assistant:
        return config.assistantLlmId;
      case LlmTaskType.titleGeneration:
        return config.titleGenerationLlmId;
      case LlmTaskType.functionCalling:
        return config.functionCallingLlmId;
      case LlmTaskType.memoryExtraction:
        return config.memoryExtractionLlmId;
    }
  }

  Future<LlmConfig?> getConfigForTask(LlmTaskType task) async {
    try {
      final TaskLlmConfig taskConfig = await _getTaskConfigFromSettings();
      final String? configId = _getConfigIdForTask(task, taskConfig);

      if (configId != null) {
        try {
          return _configs.firstWhere((LlmConfig c) => c.id == configId);
        } catch (e) {
          AppLogger.warning(
            'Task-specific LLM config not found: $configId for task ${task.name}',
            tag: 'LlmConfigManager',
          );
        }
      }

      final LlmConfig? defaultConfig = getCurrentConfig();
      if (defaultConfig == null) {
        AppLogger.error(
          'No LLM configuration available for task: ${task.name}',
          tag: 'LlmConfigManager',
        );
      }
      return defaultConfig;
    } catch (e) {
      AppLogger.error(
        'Failed to get config for task: ${task.name}',
        tag: 'LlmConfigManager',
        error: e,
      );
      return getCurrentConfig();
    }
  }
}
