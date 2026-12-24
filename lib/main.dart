import 'package:alarm/alarm.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/di/service_locator.dart';
import 'core/utils/logger.dart';
import 'core/utils/platform_utils.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await setupServiceLocator();
  await bootstrapApp();
  if (PlatformUtils.isDesktop()) {
    final Window? window = WindowManager.instance.getCurrent();
    if (window != null) {
      final Display? primaryDisplay = DisplayManager.instance.getPrimary();
      if (primaryDisplay != null) {
        try {
          final double displayHeight =
              primaryDisplay.size.toSize().height * 0.8;
          window.setSize(
            Size(displayHeight * 9 / 16, displayHeight).toNative(),
            false,
          );
        } finally {
          primaryDisplay.dispose();
        }
      }
      window.title = "Yofardev AI";
      window.isVisibleInTaskbar = true;
      window.center();
      window.show();
      window.focus();
    }
  }
  if (PlatformUtils.isMobile()) {
    // Only the alarm tool needs it: a plugin failure must not leave the user
    // on a blank screen.
    try {
      await Alarm.init();
    } catch (e, st) {
      AppLogger.error(
        'Alarms unavailable',
        tag: 'main',
        error: e,
        stackTrace: st,
      );
    }
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
  }
  runApp(const App());
}
