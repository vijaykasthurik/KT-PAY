import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/kt_theme.dart';

/// Ambient "Furrow" background — fine parallel curved tractor-field lines
/// resting delicately along the sides and edges of the white screen.
///
/// - Never crosses behind the QR code or reduces text readability.
/// - Drifts extremely slowly; stops when hidden/paused or remove-animations is set.
/// - Automatically reduces line detail if frame timings drop on slower phones.
class FurrowBackground extends StatefulWidget {
  const FurrowBackground({
    super.key,
    this.isActive = true,
    this.quietCenter = false,
    this.rippleListenable,
  });

  /// Stops background motion when app is backgrounded or inactive.
  final bool isActive;

  /// Slightly widens the calm white center zone (used while QR is displayed).
  final bool quietCenter;

  /// Optional listenable driving one crisp furrow ripple across the screen
  /// during the Payment Received moment without rebuilding the whole screen.
  final ValueNotifier<double>? rippleListenable;

  @override
  State<FurrowBackground> createState() => _FurrowBackgroundState();
}

class _FurrowBackgroundState extends State<FurrowBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  );

  int _lineDensity = 7; // Automatically drops to 4 if slow frames detected.
  int _slowFrameStreak = 0;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || _lineDensity <= 4) return;
    for (final t in timings) {
      if (t.totalSpan.inMilliseconds > 22) {
        _slowFrameStreak++;
        if (_slowFrameStreak >= 8) {
          setState(() => _lineDensity = 4);
          return;
        }
      } else {
        _slowFrameStreak = math.max(0, _slowFrameStreak - 1);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant FurrowBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncMotion();
    }
  }

  void _syncMotion() {
    final disable = MediaQuery.disableAnimationsOf(context);
    if (!widget.isActive || disable) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Listenable merged = widget.rippleListenable != null
        ? Listenable.merge([_drift, widget.rippleListenable!])
        : _drift;
    return RepaintBoundary(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: merged,
          builder: (context, _) {
            return CustomPaint(
              painter: _FurrowEdgePainter(
                phase: _drift.value * math.pi * 2,
                density: _lineDensity,
                quietCenter: widget.quietCenter,
                rippleProgress: widget.rippleListenable?.value,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _FurrowEdgePainter extends CustomPainter {
  const _FurrowEdgePainter({
    required this.phase,
    required this.density,
    required this.quietCenter,
    this.rippleProgress,
  });

  final double phase;
  final int density;
  final bool quietCenter;
  final double? rippleProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final maxBand = quietCenter ? w * 0.16 : w * 0.25;
    final driftOffset = math.sin(phase) * 7.0;

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..isAntiAlias = true;

    for (var i = 0; i < density; i++) {
      final frac = density <= 1 ? 0.0 : i / (density - 1);
      final alpha = (0.95 - frac * 0.62).clamp(0.18, 0.95);
      linePaint.color = KtColors.furrow.withValues(alpha: alpha);

      final xSpread = frac * maxBand;
      final curveBow = 22.0 + frac * 14.0 + driftOffset * (0.4 + frac * 0.6);

      // Left edge flowing parallel furrow (starts spaced apart, never pinched at corner)
      final left = Path()
        ..moveTo(-18 + xSpread * 0.82, -24)
        ..cubicTo(
          xSpread + curveBow,
          h * 0.28,
          xSpread * 0.88 - curveBow * 0.35,
          h * 0.66,
          xSpread * 0.58 - 6,
          h + 24,
        );
      canvas.drawPath(left, linePaint);

      // Right edge mirrored flowing parallel furrow
      final right = Path()
        ..moveTo(w + 18 - xSpread * 0.82, -24)
        ..cubicTo(
          w - xSpread - curveBow,
          h * 0.28,
          w - xSpread * 0.88 + curveBow * 0.35,
          h * 0.66,
          w - xSpread * 0.58 + 6,
          h + 24,
        );
      canvas.drawPath(right, linePaint);
    }

    // Success ripple wave spreading cleanly across the white canvas
    if (rippleProgress != null && rippleProgress! > 0 && rippleProgress! < 1) {
      final p = Curves.easeOutCubic.transform(rippleProgress!);
      final center = Offset(w / 2, h * 0.34);
      final maxR = math.sqrt(w * w + h * h) * 0.72;
      for (var r = 0; r < 3; r++) {
        final local = ((p - r * 0.14) / 0.72).clamp(0.0, 1.0);
        if (local <= 0 || local >= 1) continue;
        final opacity = (1.0 - local) * (r == 0 ? 0.55 : 0.28);
        final rp = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r == 0 ? 2.2 : 1.3
          ..color = (r == 0 ? KtColors.brand : KtColors.neon)
              .withValues(alpha: opacity);
        canvas.drawCircle(center, 28 + local * maxR, rp);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FurrowEdgePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.density != density ||
      oldDelegate.quietCenter != quietCenter ||
      oldDelegate.rippleProgress != rippleProgress;
}

/// Deterministic mini furrow avatar tile generated from the payer's name.
class FurrowAvatar extends StatelessWidget {
  const FurrowAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.highlight = false,
  });

  final String name;
  final double size;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial =
        trimmed.isNotEmpty ? trimmed.characters.first.toUpperCase() : 'C';
    final seed = _hashName(trimmed.isEmpty ? 'customer' : trimmed.toLowerCase());

    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.3),
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _FurrowTilePainter(seed: seed, highlight: highlight),
            child: Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontFamily: KtFonts.display,
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w700,
                  color: highlight ? KtColors.brand : KtColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int _hashName(String input) {
    var h = 2166136261;
    for (final code in input.codeUnits) {
      h ^= code;
      h = (h * 16777619) & 0x7fffffff;
    }
    return h;
  }
}

class _FurrowTilePainter extends CustomPainter {
  const _FurrowTilePainter({required this.seed, required this.highlight});

  final int seed;
  final bool highlight;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = highlight ? KtColors.receivedTint : KtColors.surfaceSubtle,
    );

    final angle = ((seed % 6) - 2.5) * 0.22;
    final spacing = 7.0 + (seed % 3) * 1.4;
    final curveAmp = 4.0 + (seed % 5) * 1.2;

    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = (highlight ? KtColors.brand : KtColors.textSecondary)
          .withValues(alpha: highlight ? 0.16 : 0.14);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(angle);
    for (var y = -size.height; y <= size.height; y += spacing) {
      final path = Path()
        ..moveTo(-size.width, y)
        ..quadraticBezierTo(0, y + curveAmp, size.width, y - curveAmp * 0.5);
      canvas.drawPath(path, p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FurrowTilePainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.highlight != highlight;
}

/// Thoughtful furrow mark illustration for the empty recent-payments state.
class FurrowEmptyMark extends StatelessWidget {
  const FurrowEmptyMark({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 52,
      child: CustomPaint(painter: _FurrowEmptyPainter()),
    );
  }
}

class _FurrowEmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    for (var i = 0; i < 4; i++) {
      final t = i / 3;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = i == 1 ? 1.8 : 1.2
        ..strokeCap = StrokeCap.round
        ..color = i == 1
            ? KtColors.brand.withValues(alpha: 0.45)
            : KtColors.furrow.withValues(alpha: 1.0 - t * 0.25);
      final y = 10.0 + i * 10.5;
      final path = Path()
        ..moveTo(4, y + 6)
        ..cubicTo(w * 0.32, y - 9, w * 0.68, y + 12, w - 4, y - 3);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FurrowEmptyPainter oldDelegate) => false;
}
