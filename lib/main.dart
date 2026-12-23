import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'screens/splash_screen.dart';
import 'strings.dart';
import 'theme/kt_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: KtColors.background,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const ProviderScope(child: KtPayApp()));
}

class KtPayApp extends StatelessWidget {
  const KtPayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: buildKtTheme(),
      home: AppConfig.isValid
          ? const SplashScreen()
          : const _ConfigErrorScreen(),
    );
  }
}

class _ConfigErrorScreen extends StatelessWidget {
  const _ConfigErrorScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: KtColors.background,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppStrings.configErrorTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: KtFonts.display,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: KtColors.textPrimary,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  AppStrings.configErrorBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: KtFonts.body,
                    fontFamilyFallback: KtFonts.bodyFallback,
                    fontSize: 15,
                    color: KtColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
