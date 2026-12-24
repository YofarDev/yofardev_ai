import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:yofardev_ai/core/services/agent/tool_error.dart';

void main() {
  test('an HTTP error loses the query, which holds the API key', () {
    final String text = describeToolError(
      http.ClientException(
        'Failed host lookup',
        Uri.parse('https://api.test/v1/find?q=x&key=SECRET'),
      ),
    );

    expect(text, contains('Failed host lookup'));
    expect(text, contains('https://api.test/v1/find'));
    expect(text, isNot(contains('SECRET')));
  });
}
