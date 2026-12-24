import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';

void main() {
  const LlmConfig config = LlmConfig(
    id: 'id',
    label: 'label',
    baseUrl: 'http://localhost',
    apiKey: 'key',
    model: 'model',
  );

  test('a configuration saved before the tools setting keeps its tools', () {
    final Map<String, dynamic> saved = config.toJson()..remove('useTools');

    expect(LlmConfig.fromJson(saved).useTools, isTrue);
  });

  test('tools turned off stay off once stored', () {
    final LlmConfig withoutTools = config.copyWith(useTools: false);

    expect(LlmConfig.fromJson(withoutTools.toJson()), withoutTools);
  });
}
