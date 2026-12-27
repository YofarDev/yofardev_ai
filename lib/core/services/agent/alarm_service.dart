import 'dart:io';

import 'package:alarm/alarm.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../utils/logger.dart';

class AlarmService {
  static Future<void> checkAndroidScheduleExactAlarmPermission() async {
    final PermissionStatus status = await Permission.scheduleExactAlarm.status;
    if (status.isDenied) {
      final PermissionStatus res = await Permission.scheduleExactAlarm
          .request();
      AppLogger.debug(res.toString(), tag: 'AlarmService');
    }
  }

  /// Builds the [AlarmSettings] passed to the scheduler. The pinned `alarm`
  /// package expects volume in the range 0.0–1.0.
  static AlarmSettings buildAlarmSettings({
    required DateTime dateTime,
    required String message,
  }) => AlarmSettings(
    // One id per second (positive, 32 bits): the plugin keeps one alarm per
    // second anyway, and an id drawn twice would replace another alarm.
    id: dateTime.millisecondsSinceEpoch ~/ 1000 % 0x7fffffff,
    volumeSettings: VolumeSettings.fixed(volume: 1.0),
    dateTime: dateTime,
    warningNotificationOnKill: Platform.isIOS,
    assetAudioPath: 'assets/chillAlarm.mp3',
    notificationSettings: NotificationSettings(
      title: 'Yofardev AI',
      body: message,
    ),
  );

  /// Throws when the alarm could not be scheduled.
  static Future<void> setAlarm(int minutesFromNow, String message) async {
    await checkAndroidScheduleExactAlarmPermission();
    final DateTime dateTime = DateTime.now().add(
      Duration(minutes: minutesFromNow),
    );
    final AlarmSettings alarmSettings = buildAlarmSettings(
      dateTime: dateTime,
      message: message,
    );
    if (!await Alarm.set(alarmSettings: alarmSettings)) {
      throw Exception('the system refused the alarm');
    }
  }
}
