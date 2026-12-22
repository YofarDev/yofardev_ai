import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/utils/logger.dart';

/// A line names the code that logged it. Release builds must not copy exception text (possibly user content from a
/// data provider) or stack traces into the device log.
void main() {
  late List<String> lines;
  late DebugPrintCallback originalPrint;
  late bool wasEnabled;
  late bool wasRedacting;

  setUp(() {
    lines = <String>[];
    originalPrint = debugPrint;
    wasEnabled = AppLogger.enabled;
    wasRedacting = AppLogger.redactErrors;
    debugPrint = (String? message, {int? wrapWidth}) =>
        lines.add(message ?? '');
    AppLogger.enabled = true;
  });

  tearDown(() {
    debugPrint = originalPrint;
    AppLogger.enabled = wasEnabled;
    AppLogger.redactErrors = wasRedacting;
  });

  test('a line names the file and line that logged it', () {
    AppLogger.warning('where am I?');

    expect(lines.single, matches(RegExp(r'\(logger_test\.dart:\d+\)')));
  });

  test('redacted errors log their type only, without message or stack', () {
    AppLogger.redactErrors = true;

    AppLogger.error(
      'Exception mapped to Failure',
      error: const FormatException('secret@mail.example'),
      stackTrace: StackTrace.current,
    );

    final String output = lines.join('\n');
    expect(output, contains('FormatException'));
    expect(output, isNot(contains('secret@mail.example')));
    expect(output, isNot(contains('StackTrace')));
  });
}
