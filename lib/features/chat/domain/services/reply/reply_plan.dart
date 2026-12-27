import '../../../../../core/models/avatar_config.dart';
import '../../../../../core/models/function_info.dart';
import '../../../../../core/models/llm_config.dart';
import '../../../../../core/models/llm_message.dart';
import '../../../../../core/models/llm_task_type.dart';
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

  /// Names of the tools offered in [tools], or null when no tools are allowed.
  Set<String>? get allowedToolNames {
    final List<Map<String, dynamic>>? offered = tools;
    if (offered == null) return null;
    final Set<String> names = <String>{};
    for (final Map<String, dynamic> tool in offered) {
      final Object? fn = tool['function'];
      if (fn is Map<String, dynamic>) {
        final Object? name = fn['name'];
        if (name is String && name.isNotEmpty) {
          names.add(name);
        }
      }
    }
    return names;
  }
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
    // The assistant model owns the conversation reply and inline tool rounds
    // so enabling tools never routes ordinary chats to a different model.
    final LlmConfig? config =
        await llmService.getConfigForTask(LlmTaskType.assistant) ??
        llmService.getCurrentConfig();
    if (config == null) return null;

    return ReplyPlan(
      config: config,
      messages: await _withContext(history, avatar, language),
      tools: withTools && config.useTools ? await _availableTools() : null,
      systemPrompt: await promptDatasource.getSystemPrompt(),
    );
  }

  /// [history] with the global memory, the date and the avatar at the top of
  /// the current user message. They change on every turn: kept out of the
  /// system prompt and after the history, they leave [system prompt | history]
  /// identical across turns, which is what provider-side prompt caches match.
  /// They ride the user message because strict chat templates (Qwen's, for
  /// one) refuse a system message that is not the first.
  Future<List<LlmMessage>> _withContext(
    List<LlmMessage> history,
    Avatar avatar,
    String language,
  ) async {
    final int current = history.lastIndexWhere(
      (LlmMessage message) => message.role == LlmMessageRole.user,
    );
    if (current < 0) return history;
    final String? memory = await globalMemoryService?.buildMemoryContext();
    final String context = <String>[
      ?memory,
      'Date : ${DateTime.now().toLongLocalDateString(language: language)}',
      'Avatar Config :\n{\n"background": "${avatar.background.onStage.name}",\n"costume": "${avatar.costume.onStage.name}"\n}',
    ].join('\n');
    final LlmMessage question = history[current];
    return <LlmMessage>[
      ...history.sublist(0, current),
      LlmMessage(
        role: LlmMessageRole.user,
        body: '<context>\n$context\n</context>\n\n${question.body}',
        attachedFile: question.attachedFile,
      ),
      ...history.sublist(current + 1),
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
