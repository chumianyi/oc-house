import 'package:flutter/material.dart';

import 'core/app_theme.dart';
import 'features/splash_page.dart';

class OcApp extends StatelessWidget {
  const OcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OC屋',
      debugShowCheckedModeBanner: false,
      theme: OcTheme.light(),
      darkTheme: OcTheme.dark(),
      themeMode: ThemeMode.system,
      home: const SplashPage(),
      builder: (context, child) {
        // 锁定文字缩放上限，避免系统超大字体把版式撑破。
        final mq = MediaQuery.of(context);
        final scale = mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.25);
        return MediaQuery(
          data: mq.copyWith(textScaler: scale),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
