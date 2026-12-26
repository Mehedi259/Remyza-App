import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:device_preview/device_preview.dart';
import 'package:get/get.dart';

import 'core/router/app_router.dart';
import 'core/services/app_dependencies.dart';
import 'core/utils/page_transitions.dart';
import 'core/utils/snackbar_helper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDependencies.init();

  runApp(
    DevicePreview(
      enabled: false, // Turn flutter device preview on if needed manually
      builder: (context) => const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(393, 852),
      minTextAdapt: true,
      splitScreenMode: true,
      ensureScreenSize: true,
      builder: (context, child) {
        return GetMaterialApp.router(
          scaffoldMessengerKey: SnackbarHelper.messengerKey,
          title: 'Chesera',
          debugShowCheckedModeBanner: false,
          theme: _lightTheme,
          routeInformationParser: AppRouter.router.routeInformationParser,
          routerDelegate: AppRouter.router.routerDelegate,
          routeInformationProvider: AppRouter.router.routeInformationProvider,

          // REQUIRED BY DevicePreview - Chain both builders
          builder: (context, widget) {
            // First apply DevicePreview's builder
            widget = DevicePreview.appBuilder(context, widget);
            // Then apply ScreenUtil's builder if needed
            return widget;
          },
          locale: DevicePreview.locale(context),
        );
      },
    );
  }

  ThemeData get _lightTheme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      // Every screen is light. Without this, transparent app bars get white
      // status bar icons.
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      hintStyle: TextStyle(color: Color(0xFF9CA3AF)),
    ),
    fontFamily: 'Inter',
    // Custom page transitions to eliminate white flick during navigation
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: NoTransitionPageTransitionsBuilder(),
        TargetPlatform.iOS: NoTransitionPageTransitionsBuilder(),
        TargetPlatform.windows: NoTransitionPageTransitionsBuilder(),
        TargetPlatform.macOS: NoTransitionPageTransitionsBuilder(),
        TargetPlatform.linux: NoTransitionPageTransitionsBuilder(),
      },
    ),
  );
}
