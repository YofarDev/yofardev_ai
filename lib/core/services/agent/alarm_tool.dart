import '../../models/function_info.dart';

import 'alarm_service.dart';
import 'agent_tool.dart';
import 'tool_error.dart';

/// Schedules the alarm, or throws.
typedef AlarmSetter = Future<void> Function(int minutesFromNow, String message);

class AlarmTool extends AgentTool {
  /// [setAlarm] is a test seam (default: [AlarmService]).
  AlarmTool({AlarmSetter? setAlarm})
    : _setAlarm = setAlarm ?? AlarmService.setAlarm;

  final AlarmSetter _setAlarm;

  @override
  String get name => 'setAlarm';

  @override
  String get description => 'Sets an alarm for a specific time';

  @override
  List<Parameter> get parameters => <Parameter>[
    Parameter(
      name: 'minutesFromNow',
      description: 'The number of minutes from now to set the alarm',
      type: 'number',
    ),
    Parameter(
      name: 'message',
      description: 'The message to display in the alarm notification',
      type: 'string',
    ),
  ];

  @override
  Map<String, String> get requiredConfigKeys => <String, String>{};

  @override
  Future<String> execute(
    Map<String, dynamic> args,
    Map<String, dynamic> configValues,
  ) async {
    // Models write numbers as 10, 10.0 or "10".
    final num? minutes = num.tryParse('${args['minutesFromNow']}');
    if (minutes == null || !minutes.isFinite || minutes <= 0) {
      return 'Error: minutesFromNow must be a number of minutes above 0';
    }
    final int minutesFromNow = minutes.ceil();
    final String message = args['message'] as String? ?? 'Hello world!';

    try {
      await _setAlarm(minutesFromNow, message);
    } catch (e) {
      return 'Error: the alarm was not set (${describeToolError(e)})';
    }
    return 'Alarm set for $minutesFromNow minutes from now with message: "$message"';
  }
}
