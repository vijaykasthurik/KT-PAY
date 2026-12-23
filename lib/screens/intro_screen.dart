import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/payment_controller.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';
import '../widgets/kt_pay_logo.dart';
import 'home_screen.dart';

/// Fresh-launch choreographed intro (~2.4 seconds):
/// - 0.0–0.7s: Pure white canvas matching system splash; furrow lines sweep in.
/// - 0.7–1.3s: Lines converge at centre and form the Tread KT logo + soft neon pulse + light haptic.
/// - 1.3–2.0s: Logo lifts slightly; KUMAR TRACTORS reveals letter by letter from a mask,
///             PAYMENT PLATFORM appears underneath.
/// - 2.0–2.4s: Logo glides to the home header position as lines spread into the edges.
///
/// Tap skips immediately. Skips automatically if a waiting payment is restored.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: KtMotion.introTotal,
  );

  Timer? _skipTimer;
  bool _hapticFired = false;
  bool _navigated = false;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    // Kick off ONE non-blocking health call during the intro (never delays intro).
    unawaited(
      Future<void>.microtask(
        () => ref.read(paymentControllerProvider.notifier).warmUpHealth(),
      ),
    );
    _controller.addListener(_onTick);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _goHome(instant: false);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations) {
      _controller.stop();
      _skipTimer?.cancel();
      _skipTimer = Timer(const Duration(milliseconds: 220), () {
        _goHome(instant: true);
      });
    } else if (_controller.status == AnimationStatus.dismissed && !_navigated) {
      _controller.forward();
    }
  }

  void _onTick() {
    final t = _controller.value;
    // Light haptic exactly when the logo lands (~0.82s / 2.4s = 0.34).
    if (!_hapticFired && t >= 0.34) {
      _hapticFired = true;
      HapticFeedback.lightImpact();
    }
  }

  void _goHome({required bool instant}) {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration:
            instant || _disableAnimations ? Duration.zero : const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => const HomeScreen(),
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _skipTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // If an unfinished payment exists, skip the intro immediately and show it.
    ref.listen<PaymentState>(paymentControllerProvider, (prev, next) {
      if (next.initialized && next.hasActiveWaitingPayment && !_navigated) {
        _goHome(instant: true);
      }
    });

    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);

    // Exact target coordinate matching HomeScreen's top-left header logo (32px).
    final targetCenter = Offset(pad.left + 20 + 16, pad.top + 14 + 16);
    final screenCenter = Offset(size.width / 2, size.height * 0.44);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _goHome(instant: true),
      child: Scaffold(
        backgroundColor: KtColors.background,
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _disableAnimations ? 0.82 : _controller.value;

            // Phase timelines mapped cleanly across 0.0 -> 1.0 (2.4s total)
            final sweepIn = Curves.easeOutCubic.transform((t / 0.29).clamp(0.0, 1.0));
            final converge = Curves.easeInOutCubic.transform(((t - 0.29) / 0.25).clamp(0.0, 1.0));
            final logoReveal = Curves.easeOutCubic.transform(((t - 0.30) / 0.16).clamp(0.0, 1.0));
            final pulseT = ((t - 0.33) / 0.20).clamp(0.0, 1.0);
            final liftT = Curves.easeInOutCubic.transform(((t - 0.54) / 0.16).clamp(0.0, 1.0));
            final titleT = ((t - 0.56) / 0.24).clamp(0.0, 1.0);
            final subtitleT = Curves.easeOutCubic.transform(((t - 0.68) / 0.14).clamp(0.0, 1.0));
            final glideT = Curves.easeInOutCubic.transform(((t - 0.83) / 0.17).clamp(0.0, 1.0));

            // Logo position & size interpolation (center -> lifted -> header!)
            final liftedPos = Offset(screenCenter.dx, screenCenter.dy - 46);
            final preGlidePos = Offset.lerp(screenCenter, liftedPos, liftT)!;
            final currentPos = Offset.lerp(preGlidePos, targetCenter, glideT)!;
            final baseSize = 96.0 - liftT * 10.0;
            final logoSize = baseSize + (32.0 - baseSize) * glideT;

            // Soft electric-blue -> neon-cyan pulse behind the logo on reveal
            final pulseOpacity =
                pulseT > 0 && pulseT < 1 ? (1.0 - pulseT) * 0.42 : 0.0;
            final pulseScale = 0.72 + Curves.easeOutCubic.transform(pulseT) * 1.15;

            // Text fades out gently as logo glides into home header
            final textExitOpacity = (1.0 - glideT * 1.45).clamp(0.0, 1.0);

            return Stack(
              children: [
                // Furrow sweep & spread animation layer
                Positioned.fill(
                  child: CustomPaint(
                    painter: _IntroFurrowPainter(
                      sweepIn: sweepIn,
                      converge: converge,
                      spreadOut: glideT,
                      center: preGlidePos,
                    ),
                  ),
                ),

                // Soft neon pulse aura (decoration only, never text)
                if (pulseOpacity > 0)
                  Positioned(
                    left: currentPos.dx - 76,
                    top: currentPos.dy - 76,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: pulseOpacity,
                        child: Transform.scale(
                          scale: pulseScale,
                          child: Container(
                            width: 152,
                            height: 152,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  KtColors.neon.withValues(alpha: 0.75),
                                  KtColors.brand.withValues(alpha: 0.25),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Tread KT Logo gliding continuously into the Home header
                Positioned(
                  left: currentPos.dx - logoSize / 2,
                  top: currentPos.dy - logoSize / 2,
                  child: Opacity(
                    opacity: logoReveal,
                    child: Transform.scale(
                      scale: 0.84 + 0.16 * Curves.easeOutBack.transform(logoReveal),
                      child: KtPayLogo(
                        size: logoSize,
                        color: KtColors.brand,
                      ),
                    ),
                  ),
                ),

                // KUMAR TRACTORS letter-by-letter masked reveal + PAYMENT PLATFORM
                if (titleT > 0 && textExitOpacity > 0)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: liftedPos.dy + 60,
                    child: Opacity(
                      opacity: textExitOpacity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _LetterRevealWord(
                            text: AppStrings.introTitle,
                            progress: titleT,
                          ),
                          const SizedBox(height: 10),
                          Opacity(
                            opacity: subtitleT,
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - subtitleT) * 8),
                              child: const Text(
                                AppStrings.introSubtitle,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: KtFonts.body,
                                  fontFamilyFallback: KtFonts.bodyFallback,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: KtColors.textSecondary,
                                  letterSpacing: 3.4,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LetterRevealWord extends StatelessWidget {
  const _LetterRevealWord({
    required this.text,
    required this.progress,
  });

  final String text;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final chars = text.split('');
    final total = chars.length;

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: List.generate(total, (i) {
          final start = (i / total) * 0.58;
          final local = Curves.easeOutCubic.transform(
            ((progress - start) / 0.42).clamp(0.0, 1.0),
          );
          return ClipRect(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Transform.translate(
                offset: Offset(0, (1.0 - local) * 32),
                child: Opacity(
                  opacity: local.clamp(0.0, 1.0),
                  child: Text(
                    chars[i],
                    style: const TextStyle(
                      fontFamily: KtFonts.display,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: KtColors.textPrimary,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _IntroFurrowPainter extends CustomPainter {
  const _IntroFurrowPainter({
    required this.sweepIn,
    required this.converge,
    required this.spreadOut,
    required this.center,
  });

  final double sweepIn;
  final double converge;
  final double spreadOut;
  final Offset center;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const count = 8;

    for (var i = 0; i < count; i++) {
      final frac = i / (count - 1);
      final isAccent = i == 2 && converge > 0.1 && spreadOut < 0.7;
      final baseColor = isAccent
          ? Color.lerp(KtColors.furrow, KtColors.brand.withValues(alpha: 0.45),
              math.sin(converge * math.pi) * (1.0 - spreadOut))!
          : KtColors.furrow.withValues(alpha: (0.95 - frac * 0.55).clamp(0.2, 0.95));

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isAccent ? 1.8 : 1.25
        ..strokeCap = StrokeCap.round
        ..color = baseColor;

      // Lines start off-screen, sweep toward edges, bend gently to center, then spread to home edges!
      final xSpread = frac * (w * 0.25);
      final bendStrength = math.sin(converge * math.pi) * (1.0 - spreadOut);
      final midPull = bendStrength * (w * 0.34 - xSpread * 0.5);

      final startSlideX = (1.0 - sweepIn) * (w * 0.45);
      final bow = 22.0 + frac * 14.0;

      final left = Path()
        ..moveTo(-18 + xSpread * 0.82 - startSlideX, -24)
        ..cubicTo(
          xSpread + bow + midPull - startSlideX,
          h * 0.28,
          xSpread * 0.88 - bow * 0.35 + midPull * 0.9 - startSlideX,
          h * 0.66,
          xSpread * 0.58 - 6 - startSlideX,
          h + 24,
        );
      canvas.drawPath(left, paint);

      final right = Path()
        ..moveTo(w + 18 - xSpread * 0.82 + startSlideX, -24)
        ..cubicTo(
          w - xSpread - bow - midPull + startSlideX,
          h * 0.28,
          w - xSpread * 0.88 + bow * 0.35 - midPull * 0.9 + startSlideX,
          h * 0.66,
          w - xSpread * 0.58 + 6 + startSlideX,
          h + 24,
        );
      canvas.drawPath(right, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _IntroFurrowPainter oldDelegate) =>
      oldDelegate.sweepIn != sweepIn ||
      oldDelegate.converge != converge ||
      oldDelegate.spreadOut != spreadOut ||
      oldDelegate.center != center;
}
