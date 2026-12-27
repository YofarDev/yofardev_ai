import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../errors/secret_storage_exception.dart';
import '../../models/llm_config.dart';
import '../../models/result.dart';
import '../../models/llm_task_type.dart';
import '../../models/task_llm_config.dart';
import '../../utils/logger.dart';
import '../../services/settings_local_datasource.dart';
import '../secrets/secret_store.dart';

class LlmConfigManager {
  static const String _configsKey = 'llm_configs';
  static const String _currentConfigIdKey = 'current_llm_config_id';

  final SettingsLocalDatasource _settingsDatasource;

  /// The configurations are stored whole in here: they hold the API keys.
  final SecretStore _secrets;

  LlmConfigManager({
    required SettingsLocalDatasource settingsDatasource,
    SecretStore? secrets,
  }) : _settingsDatasource = settingsDatasource,
       _secrets = secrets ?? SecretStore();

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

  bool _loaded = false;
  Future<void>? _loading;

  /// Reads the stored configurations once; after a failed read, the next call
  /// tries again.
  Future<void> init() async {
    if (_loaded) return;
    await (_loading ??= _load().whenComplete(() => _loading = null));
  }

  Future<void> _load() async {
    final String? configsJson;
    try {
      configsJson = await _secrets.read(_configsKey);
    } catch (e) {
      AppLogger.error(
        'Could not read the LLM configs',
        tag: 'LlmConfigManager',
        error: e,
      );
      return;
    }
    if (configsJson != null && configsJson.isNotEmpty) {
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
        // Never log the error itself: it quotes the text, API keys included.
        // Leave _loaded false so later writes cannot erase a damaged document.
        AppLogger.error(
          'Error loading LLM configs (${e.runtimeType})',
          tag: 'LlmConfigManager',
        );
        return;
      }
    }

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _currentConfigId = prefs.getString(_currentConfigIdKey);
    _loaded = true;
    _syncConfigured();
  }

  /// Before a write: writing without having read would erase the stored ones.
  Future<void> _requireLoaded() async {
    await init();
    if (!_loaded) {
      throw const SecretStorageException('the LLM configs are not readable');
    }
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

  /// Throws [SecretStorageException] when nothing could be stored.
  Future<void> saveConfig(LlmConfig config) async {
    await _requireLoaded();
    final List<LlmConfig> next = List<LlmConfig>.of(_configs);
    final int index = next.indexWhere((LlmConfig c) => c.id == config.id);
    if (index >= 0) {
      next[index] = config;
    } else {
      next.add(config);
    }
    await _replaceConfigs(next);

    if (_configs.length == 1) {
      await setCurrentConfig(config.id);
    }
  }

  /// Throws [SecretStorageException] when nothing could be stored.
  Future<void> deleteConfig(String id) async {
    await _requireLoaded();
    await _replaceConfigs(_configs.where((LlmConfig c) => c.id != id).toList());
    if (_currentConfigId == id) {
      _currentConfigId = _configs.isNotEmpty ? _configs.first.id : null;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (_currentConfigId != null) {
        await prefs.setString(_currentConfigIdKey, _currentConfigId!);
      } else {
        await prefs.remove(_currentConfigIdKey);
      }
    }
    await _clearTaskMappingsFor(id);
  }

  Future<void> _clearTaskMappingsFor(String deletedId) async {
    final TaskLlmConfig taskConfig = await _getTaskConfigFromSettings();
    final bool clearAssistant = taskConfig.assistantLlmId == deletedId;
    final bool clearTitle = taskConfig.titleGenerationLlmId == deletedId;
    final bool clearTools = taskConfig.functionCallingLlmId == deletedId;
    final bool clearMemory = taskConfig.memoryExtractionLlmId == deletedId;
    if (!clearAssistant && !clearTitle && !clearTools && !clearMemory) return;

    final TaskLlmConfig updated = TaskLlmConfig(
      assistantLlmId: clearAssistant ? null : taskConfig.assistantLlmId,
      titleGenerationLlmId: clearTitle ? null : taskConfig.titleGenerationLlmId,
      functionCallingLlmId: clearTools ? null : taskConfig.functionCallingLlmId,
      memoryExtractionLlmId: clearMemory
          ? null
          : taskConfig.memoryExtractionLlmId,
    );
    await _settingsDatasource.setTaskLlmConfig(updated);
  }

  Future<void> setCurrentConfig(String id) async {
    if (_configs.any((LlmConfig c) => c.id == id)) {
      _currentConfigId = id;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_currentConfigIdKey, id);
    }
  }

  /// Shows [next] at once, and takes it back when it cannot be stored.
  Future<void> _replaceConfigs(List<LlmConfig> next) async {
    final List<LlmConfig> previous = _configs;
    _configs = next;
    _syncConfigured();
    try {
      await _secrets.write(
        _configsKey,
        json.encode(<Object?>[
          ...next.map((LlmConfig c) => c.toJson()),
          ..._unreadable,
        ]),
      );
    } catch (_) {
      if (identical(_configs, next)) {
        _configs = previous;
        _syncConfigured();
      }
      rethrow;
    }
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
