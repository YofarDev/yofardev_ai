import 'package:http/http.dart' as http;
import 'package:yofardev_ai/core/services/llm/llm_config_manager.dart';
import 'package:yofardev_ai/core/services/llm/llm_service.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';

/// The real [LlmService] with no configuration loaded: it answers nothing.
LlmService unconfiguredLlmService({http.Client? client}) => LlmService(
  configManager: LlmConfigManager(
    settingsDatasource: SettingsLocalDatasource(),
  ),
  client: client,
);
