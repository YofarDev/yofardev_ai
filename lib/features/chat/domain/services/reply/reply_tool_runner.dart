import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../../../../core/models/chat_entry.dart';
import '../../../../../core/models/llm_message.dart';
import '../../../../../core/repositories/settings_repository.dart';
import '../../../../../core/services/agent/tool_error.dart';
import '../../../../../core/services/agent/tool_registry.dart';
import 'reply_stop_signal.dart';
import 'tool_call.dart';

/// What running the tools of one round produced.
class ToolRoundResult {
  const ToolRoundResult({required this.messages, required this.entries});

  /// One tool result per call, for the next request.
  final List<LlmMessage> messages;

  /// One function-calling entry per call, for the chat.
  final List<ChatEntry> entries;
}

/// Runs the tools a reply asks for, one after the other.
class ReplyToolRunner {
  const ReplyToolRunner({this.toolRegistry, this.settingsRepository});

  final ToolRegistry? toolRegistry;
  final SettingsRepository? settingsRepository;

  /// Runs [calls]. [onToolStart] is given each tool's name right before it
  /// runs. Null once [stop] fires: no further tool runs, and a running one,
  /// which cannot be cancelled, is not waited for.
  ///
  /// When [allowedTools] is provided, any call whose name is not in the set is
  /// rejected without invoking the tool. Each allowed tool is also rechecked
  /// against current settings right before dispatch.
  Future<ToolRoundResult?> run(
    List<ToolCall> calls, {
    required ReplyStopSignal stop,
    required void Function(String name) onToolStart,
    Set<String>? allowedTools,
  }) async {
    final List<LlmMessage> messages = <LlmMessage>[];
    final List<ChatEntry> entries = <ChatEntry>[];
    for (final ToolCall call in calls) {
      if (stop.isStopped) return null;
      final Map<String, dynamic> arguments = call.arguments;
      final Object? result = await _run(
        call,
        arguments,
        stop,
        onToolStart,
        allowedTools,
      );
      if (stop.isStopped) return null;

      messages.add(
        LlmMessage(
          role: LlmMessageRole.tool,
          body: result.toString(),
          toolCallId: call.id,
        ),
      );
      entries.add(
        ChatEntry(
          id: const Uuid().v4(),
          entryType: EntryType.functionCalling,
          body: json.encode(<Map<String, dynamic>>[
            <String, dynamic>{
              'name': call.name,
              'parameters': arguments,
              'result': result,
            },
          ]),
          timestamp: DateTime.now(),
        ),
      );
    }
    return ToolRoundResult(messages: messages, entries: entries);
  }

  /// The tool's result. A failure becomes a result too: the model reads it and
  /// answers accordingly.
  Future<Object?> _run(
    ToolCall call,
    Map<String, dynamic> arguments,
    ReplyStopSignal stop,
    void Function(String name) onToolStart,
    Set<String>? allowedTools,
  ) async {
    if (allowedTools != null && !allowedTools.contains(call.name)) {
      return 'Tool not allowed: ${call.name}';
    }
    final ToolRegistry? registry = toolRegistry;
    final SettingsRepository? settings = settingsRepository;
    final AgentTool? tool = registry?.getTool(call.name);
    if (tool == null || registry == null || settings == null) {
      return 'Unknown tool: ${call.name}';
    }
    final bool available = await registry.isAvailable(tool, settings);
    if (!available) {
      return 'Tool is disabled or unavailable: ${call.name}';
    }
    if (stop.isStopped) return null;
    onToolStart(call.name);
    try {
      return await stop.guard<dynamic>(
        registry.executeTool(tool, arguments, settings),
      );
    } catch (e) {
      return 'Error executing tool: ${describeToolError(e)}';
    }
  }
}
