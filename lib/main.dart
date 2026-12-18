import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/splash_screen.dart';
import 'services/ai_service.dart';
import 'services/ble_watch_service.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'services/voice_service.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final controller = AppController(
    storage: StorageService(),
    notifications: NotificationService(),
    ble: BleWatchService(),
    ai: AiService(),
    voice: VoiceService(),
  );
  await controller.init();

  runApp(NeroBandApp(controller: controller));
}

class NeroBandApp extends StatelessWidget {
  final AppController controller;

  const NeroBandApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final isDark = controller.isDark;
        final isArabic = controller.isArabic;

        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          ),
        );

        return MaterialApp(
          title: 'NeroBand',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme(),
          darkTheme: AppTheme.darkTheme(),
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) {
            return Directionality(
              textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: SplashScreen(controller: controller),
        );
      },
    );
  }
}
