import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../theme/kt_theme.dart';
import '../widgets/kt_pay_logo.dart';
import 'home_screen.dart';

/// Short logo splash (< 1 second), then straight to the home screen.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 650), _goHome);
  }

  void _goHome() {
    if (_navigated || !mounted) return;
    _navigated = true;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 200),
        pageBuilder: (_, _, _) => const HomeScreen(),
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: KtColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KtPayLogo(size: 88),
            SizedBox(height: 18),
            Text(
              AppStrings.appName,
              style: TextStyle(
                fontFamily: KtFonts.display,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: KtColors.textPrimary,
                letterSpacing: -0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
