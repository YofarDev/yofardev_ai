import 'package:alarm/alarm.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/agent/alarm_service.dart';
import 'package:yofardev_ai/core/services/agent/alarm_tool.dart';

void main() {
  late List<String> calls;
  late AlarmTool tool;

  setUp(() {
    calls = <String>[];
    tool = AlarmTool(
      setAlarm: (int minutesFromNow, String message) async =>
          calls.add('$minutesFromNow|$message'),
    );
  });

  Future<String> run(Map<String, dynamic> args) =>
      tool.execute(args, <String, dynamic>{});

  test('forwards minutes and message, returns the confirmation', () async {
    final String out = await run(<String, dynamic>{
      'minutesFromNow': 10,
      'message': 'tea time',
    });

    expect(calls, <String>['10|tea time']);
    expect(out, 'Alarm set for 10 minutes from now with message: "tea time"');
  });

  test('accepts the numbers models write, rounded up', () async {
    await run(<String, dynamic>{'minutesFromNow': 10.0});
    await run(<String, dynamic>{'minutesFromNow': '5'});
    await run(<String, dynamic>{'minutesFromNow': 0.5});

    expect(calls, <String>[
      '10|Hello world!',
      '5|Hello world!',
      '1|Hello world!',
    ]);
  });

  test('no alarm without a positive number of minutes', () async {
    for (final Object? minutes in <Object?>[null, 0, -3, 'soon']) {
      final String out = await run(<String, dynamic>{
        'minutesFromNow': minutes,
      });
      expect(out, startsWith('Error'), reason: '$minutes');
    }
    expect(calls, isEmpty);
  });

  test('never confirms an alarm that was not set', () async {
    tool = AlarmTool(
      setAlarm: (int m, String s) async => throw Exception('no'),
    );

    expect(
      await run(<String, dynamic>{'minutesFromNow': 10}),
      startsWith('Error: the alarm was not set'),
    );
  });

  test('metadata exposes the contract the LLM sees', () {
    expect(tool.name, 'setAlarm');
    expect(tool.requiredConfigKeys, isEmpty);
    expect(
      tool.parameters.map((dynamic p) => (p as dynamic).name as String),
      containsAll(<String>['minutesFromNow', 'message']),
    );
  });

  test('AlarmService builds settings with volume in 0.0..1.0 range', () {
    final AlarmSettings settings = AlarmService.buildAlarmSettings(
      dateTime: DateTime(2026, 12, 27, 13, 0),
      message: 'tea time',
    );
    expect(settings.volumeSettings.volume, inInclusiveRange(0.0, 1.0));
  });
}
