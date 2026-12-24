import 'dart:collection';
import 'dart:convert';

import '../../../../../core/utils/logger.dart';

/// A tool call the model asked for.
class ToolCall {
  const ToolCall({
    required this.id,
    required this.name,
    required this.argumentsJson,
  });

  final String id;
  final String name;

  /// The arguments exactly as the model wrote them.
  final String argumentsJson;

  /// The decoded arguments, empty when the model sent none or invalid JSON.
  Map<String, dynamic> get arguments {
    if (argumentsJson.isEmpty) return <String, dynamic>{};
    try {
      return json.decode(argumentsJson) as Map<String, dynamic>;
    } catch (e) {
      AppLogger.warning(
        'Failed to parse tool arguments for $name: $e',
        tag: 'ToolCall',
      );
      return <String, dynamic>{};
    }
  }

  /// OpenAI format, to replay the call on the next request.
  Map<String, dynamic> toRequestJson() => <String, dynamic>{
    'id': id,
    'type': 'function',
    'function': <String, dynamic>{'name': name, 'arguments': argumentsJson},
  };
}

/// Rebuilds the tool calls a stream delivers in fragments, several calls
/// possibly interleaved.
class ToolCallAssembler {
  final SplayTreeMap<int, _PartialCall> _calls =
      SplayTreeMap<int, _PartialCall>();

  void add(int index, {String? id, String? name, String? argumentsDelta}) {
    final _PartialCall call = _calls.putIfAbsent(index, _PartialCall.new);
    call.id = id ?? call.id;
    call.name = name ?? call.name;
    call.arguments.write(argumentsDelta ?? '');
  }

  /// The calls received so far, in the model's order.
  List<ToolCall> get calls => <ToolCall>[
    for (final MapEntry<int, _PartialCall>(
          key: int index,
          value: _PartialCall call,
        )
        in _calls.entries)
      ToolCall(
        id: call.id.isEmpty ? 'call_$index' : call.id,
        name: call.name,
        argumentsJson: call.arguments.toString(),
      ),
  ];
}

class _PartialCall {
  String id = '';
  String name = '';
  final StringBuffer arguments = StringBuffer();
}
