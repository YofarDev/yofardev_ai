import '../../../../../core/models/avatar_config.dart';
import '../../../../../core/models/function_info.dart';
import '../../../../../core/models/llm_config.dart';
import '../../../../../core/models/llm_message.dart';
import '../../../../../core/repositories/settings_repository.dart';
import '../../../../../core/services/agent/tool_registry.dart';
import '../../../../../core/services/llm/llm_service_interface.dart';
import '../../../../../core/services/prompt_datasource.dart';
import '../../../../../core/utils/extensions.dart';
import '../global_memory_service.dart';

/// Everything the requests of one reply are made of.
class ReplyPlan {
  const ReplyPlan({
    required this.config,
    required this.systemPrompt,
    required this.messages,
    this.tools,
  });

  final LlmConfig config;
  final String systemPrompt;
  final List<LlmMessage> messages;

  /// In OpenAI format, null when the reply may not call any.
  final List<Map<String, dynamic>>? tools;
}

/// Prepares the [ReplyPlan] of a reply.
class ReplyPlanner {
  const ReplyPlanner({
    required this.llmService,
    required this.promptDatasource,
    this.toolRegistry,
    this.settingsRepository,
    this.globalMemoryService,
  });

  final LlmServiceInterface llmService;
  final PromptDatasource promptDatasource;
  final ToolRegistry? toolRegistry;
  final SettingsRepository? settingsRepository;
  final GlobalMemoryService? globalMemoryService;

  /// The plan to answer [history], whose last user message is the new prompt.
  /// Null when no LLM configuration is selected.
  Future<ReplyPlan?> plan({
    required List<LlmMessage> history,
    required Avatar avatar,
    required String language,
    required bool withTools,
  }) async {
    await llmService.init();
    final LlmConfig? config = llmService.getCurrentConfig();
    if (config == null) return null;
    return ReplyPlan(
      config: config,
      messages: await _withContext(history, avatar, language),
      tools: withTools ? await _availableTools() : null,
      systemPrompt: await promptDatasource.getSystemPrompt(),
    );
  }

  /// [history] with the global memory, the date and the avatar right before
  /// the current user message. They change on every turn: kept out of the
  /// system prompt and after the history, they leave [system prompt | history]
  /// identical across turns, which is what provider-side prompt caches match.
  Future<List<LlmMessage>> _withContext(
    List<LlmMessage> history,
    Avatar avatar,
    String language,
  ) async {
    if (history.isEmpty) return history;
    final LlmMessage? memory = await globalMemoryService?.buildMemoryMessage();
    final int lastUser = history.lastIndexWhere(
      (LlmMessage message) => message.role == LlmMessageRole.user,
    );
    final int position = lastUser >= 0 ? lastUser : history.length - 1;
    return <LlmMessage>[
      ...history.sublist(0, position),
      ?memory,
      LlmMessage(
        role: LlmMessageRole.system,
        body:
            'Date : ${DateTime.now().toLongLocalDateString(language: language)}\n'
            'Avatar Config :\n'
            '{\n"background": "${avatar.background.onStage.name}"\n}\n',
      ),
      ...history.sublist(position),
    ];
  }

  Future<List<Map<String, dynamic>>?> _availableTools() async {
    final ToolRegistry? registry = toolRegistry;
    final SettingsRepository? settings = settingsRepository;
    if (registry == null || settings == null) return null;
    final List<FunctionInfo> functions = await registry.getFunctionInfos(
      settings,
    );
    return functions.isEmpty ? null : functions.toOpenAiTools();
  }
}
