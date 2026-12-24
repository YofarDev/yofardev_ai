import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/chat/domain/services/reply/tool_call.dart';

void main() {
  group('ToolCallAssembler', () {
    test('rebuilds interleaved calls in the order of their indexes', () {
      final ToolCallAssembler assembler = ToolCallAssembler()
        ..add(1, id: 'b', name: 'getNews')
        ..add(0, id: 'a', name: 'getWeather', argumentsDelta: '{"city":')
        ..add(1, argumentsDelta: '{}')
        ..add(0, argumentsDelta: '"Paris"}');

      final List<ToolCall> calls = assembler.calls;

      expect(calls.map((ToolCall call) => call.id), <String>['a', 'b']);
      expect(calls.first.name, 'getWeather');
      expect(calls.first.arguments, <String, dynamic>{'city': 'Paris'});
      expect(calls.last.argumentsJson, '{}');
    });

    test('names a call the provider sent without an id after its index', () {
      final ToolCallAssembler assembler = ToolCallAssembler()
        ..add(2, name: 'getNews');

      expect(assembler.calls.single.id, 'call_2');
    });
  });

  group('ToolCall', () {
    test('has no arguments when the model wrote invalid JSON', () {
      const ToolCall call = ToolCall(
        id: 'a',
        name: 'getWeather',
        argumentsJson: '{"city": "Par',
      );

      expect(call.arguments, isEmpty);
    });

    test('is replayed with the arguments exactly as received', () {
      const ToolCall call = ToolCall(
        id: 'a',
        name: 'getWeather',
        argumentsJson: '{ "city" : "Paris" }',
      );

      expect(call.toRequestJson(), <String, dynamic>{
        'id': 'a',
        'type': 'function',
        'function': <String, dynamic>{
          'name': 'getWeather',
          'arguments': '{ "city" : "Paris" }',
        },
      });
    });
  });
}
