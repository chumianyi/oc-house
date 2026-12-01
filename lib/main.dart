import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/app_paths.dart';
import 'core/app_settings.dart';
import 'core/crash_reporter.dart';
import 'core/native_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  CrashReporter.install();
  runZonedGuarded(() async {
    await NativeBridge.instance.init();
    if (NativeBridge.instance.initialized) {
      await AppPaths.instance.ensure();
    }
    await AppSettings.instance.load();
    // 全局竖屏；跑酷页会临时切成横屏全屏，退出时再切回来。
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Color(0x00000000),
    ));
    runApp(const OcApp());
  }, (Object error, StackTrace stack) {
    CrashReporter.record('Zone', error, stack);
  });
}
