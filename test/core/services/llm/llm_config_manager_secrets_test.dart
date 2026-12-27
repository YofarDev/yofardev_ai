import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/errors/secret_storage_exception.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/core/models/task_llm_config.dart';
import 'package:yofardev_ai/core/services/llm/llm_config_manager.dart';
import 'package:yofardev_ai/core/services/secrets/secret_store.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';

import '../../../helpers/fake_secret_vault.dart';

void main() {
  late FakeSecretVault vault;

  const LlmConfig stored = LlmConfig(
    id: 'stored',
    label: 'Stored',
    baseUrl: 'https://example.test/v1',
    apiKey: 'sk-stored',
    model: 'model',
  );
  final LlmConfig added = stored.copyWith(id: 'added', apiKey: 'sk-added');
  final String storedJson = jsonEncode(<Object>[stored.toJson()]);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    vault = FakeSecretVault();
  });

  LlmConfigManager manager() {
    final SecretStore secrets = SecretStore(vault: vault);
    return LlmConfigManager(
      settingsDatasource: SettingsLocalDatasource(secrets: secrets),
      secrets: secrets,
    );
  }

  Future<String> allPreferences() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getKeys().map((String k) => '$k=${prefs.get(k)}').join('\n');
  }

  test(
    'the configs of an earlier version survive, out of plain text',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'llm_configs': storedJson,
        'current_llm_config_id': stored.id,
      });

      final LlmConfigManager first = manager();
      await first.init();
      expect(first.getCurrentConfig(), stored);
      await first.saveConfig(added);

      expect(await allPreferences(), isNot(contains('sk-')));
      final LlmConfigManager second = manager();
      await second.init();
      expect(second.getAllConfigs(), <LlmConfig>[stored, added]);
      expect(second.getCurrentConfig(), stored);
    },
  );

  test('unreadable configs are not replaced by the next save', () async {
    vault.values['llm_configs'] = storedJson;
    vault.failReads = true;
    final LlmConfigManager configs = manager();
    await configs.init();

    await expectLater(
      configs.saveConfig(added),
      throwsA(isA<SecretStorageException>()),
    );
    expect(vault.values['llm_configs'], storedJson);

    vault.failReads = false;
    await configs.saveConfig(added);
    expect(configs.getAllConfigs(), <LlmConfig>[stored, added]);
  });

  test('a save or delete that fails changes nothing', () async {
    vault.values['llm_configs'] = storedJson;
    final LlmConfigManager configs = manager();
    await configs.init();
    vault.failWrites = true;

    await expectLater(
      configs.saveConfig(added),
      throwsA(isA<SecretStorageException>()),
    );
    await expectLater(
      configs.deleteConfig(stored.id),
      throwsA(isA<SecretStorageException>()),
    );

    expect(configs.getAllConfigs(), <LlmConfig>[stored]);
    expect(configs.getCurrentConfig(), stored);
    expect(configs.configured.value, isTrue);
  });

  test('damaged outer JSON blocks writes and preserves raw bytes', () async {
    const String damaged = '{not-valid-json-with-secret-key';
    vault.values['llm_configs'] = damaged;
    final LlmConfigManager configs = manager();
    await configs.init();

    await expectLater(
      configs.saveConfig(added),
      throwsA(isA<SecretStorageException>()),
    );
    expect(vault.values['llm_configs'], damaged);
  });

  test('deleting a config clears task mappings referencing it', () async {
    final SecretStore secrets = SecretStore(vault: vault);
    final SettingsLocalDatasource settings = SettingsLocalDatasource(
      secrets: secrets,
    );
    vault.values['llm_configs'] = storedJson;
    await settings.setTaskLlmConfig(
      TaskLlmConfig(
        assistantLlmId: stored.id,
        titleGenerationLlmId: stored.id,
        functionCallingLlmId: stored.id,
        memoryExtractionLlmId: 'other',
      ),
    );
    final LlmConfigManager configs = LlmConfigManager(
      settingsDatasource: settings,
      secrets: secrets,
    );
    await configs.init();

    await configs.deleteConfig(stored.id);

    final TaskLlmConfig updated =
        (await settings.getTaskLlmConfig()).getOrNull ?? const TaskLlmConfig();
    expect(updated.assistantLlmId, isNull);
    expect(updated.titleGenerationLlmId, isNull);
    expect(updated.functionCallingLlmId, isNull);
    expect(updated.memoryExtractionLlmId, 'other');
  });
}
