import 'package:flutter_test/flutter_test.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/data/models/{{FEATURE_SNAKE}}_dto.dart';
import 'package:{{PROJECT_NAME}}/features/{{FEATURE_SNAKE}}/domain/models/{{FEATURE_SNAKE}}.dart';

/// Pins the transport contract: a representative payload reaches the domain
/// model intact. Replace the payload with a real one from the API. Add a
/// toJson test when the app sends this DTO (a write API).
void main() {
  test('a representative payload maps to the domain model', () {
    const Map<String, dynamic> json = <String, dynamic>{
      'id': '1',
      'name': 'Test',
    };

    expect(
      {{FEATURE_PASCAL}}Dto.fromJson(json).toDomain(),
      const {{FEATURE_PASCAL}}(id: '1', name: 'Test'),
    );
  });
}
