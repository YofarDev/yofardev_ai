import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/core/services/llm/llm_config_manager.dart';
import 'package:yofardev_ai/core/services/secrets/secret_store.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';

import '../../../helpers/fake_secret_vault.dart';

void main() {
  late FakeSecretVault vault;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    vault = FakeSecretVault();
  });

  LlmConfigManager manager() => LlmConfigManager(
    settingsDatasource: SettingsLocalDatasource(),
    secrets: SecretStore(vault: vault),
  );

  test(
    'configured: unknown until init, then follows save and delete',
    () async {
      final LlmConfigManager configs = manager();
      expect(configs.configured.value, isNull);

      await configs.init();
      expect(configs.configured.value, isFalse);

      final LlmConfig config = LlmConfig.create(
        label: 'Mine',
        baseUrl: 'https://example.test/v1',
        apiKey: 'test-key',
        model: 'model',
      );
      await configs.saveConfig(config);
      expect(configs.configured.value, isTrue);

      await configs.deleteConfig(config.id);
      expect(configs.configured.value, isFalse);
    },
  );

  test('configured: true after init when a config is stored', () async {
    final LlmConfigManager first = manager();
    await first.init();
    await first.saveConfig(
      LlmConfig.create(
        label: 'Mine',
        baseUrl: 'https://example.test/v1',
        apiKey: 'test-key',
        model: 'model',
      ),
    );

    final LlmConfigManager second = manager();
    await second.init();
    expect(second.configured.value, isTrue);
  });

  test('one unreadable config neither hides nor erases the others', () async {
    final LlmConfig good = LlmConfig.create(
      label: 'Mine',
      baseUrl: 'https://example.test/v1',
      apiKey: 'test-key',
      model: 'model',
    );
    const Map<String, Object> foreign = <String, Object>{'id': 7};
    SharedPreferences.setMockInitialValues(<String, Object>{
      'llm_configs': jsonEncode(<Object>[foreign, good.toJson()]),
    });

    final LlmConfigManager configs = manager();
    await configs.init();
    expect(configs.getAllConfigs().map((LlmConfig c) => c.id), <String>[
      good.id,
    ]);

    await configs.saveConfig(good.copyWith(label: 'Renamed'));
    final List<dynamic> stored =
        jsonDecode(vault.values['llm_configs']!) as List<dynamic>;
    expect(stored, hasLength(2));
    expect(stored, contains(equals(foreign)));
  });
}
