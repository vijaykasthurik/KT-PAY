import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config.dart';
import '../core/money.dart';
import '../core/upi_uri.dart';
import '../models/payment_order.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';

/// QR Moment (Section 7):
/// 1. Exact amount stays prominent above the card.
/// 2. Separate overlay layer animates small squares assembling from centre outward
///    within 660ms, then hides completely so nothing ever sits over the QR.
/// 3. The actual QR is ALWAYS pure black (#000000) on pure white (#FFFFFF), full
///    quiet zone, error correction M, NO logo, NO coloured or rounded modules.
/// 4. Thin electric-blue-to-cyan progress border around the OUTER card runs down
///    as the 5-minute countdown, with numeric MM:SS also displayed below.
class QrMoment extends StatefulWidget {
  const QrMoment({
    super.key,
    required this.order,
    required this.secondsRemaining,
    required this.isCancelling,
    required this.onCancel,
  });

  final PaymentOrder order;
  final int secondsRemaining;
  final bool isCancelling;
  final VoidCallback onCancel;

  static const int totalCountdownSeconds = 300;

  @override
  State<QrMoment> createState() => _QrMomentState();
}

class _QrMomentState extends State<QrMoment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _assemble = AnimationController(
    vsync: this,
    duration: KtMotion.qrAssemble,
  );
  bool _assembled = false;

  @override
  void initState() {
    super.initState();
    _assemble.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _assembled = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _assemble.value = 1.0;
      _assembled = true;
    } else if (_assemble.status == AnimationStatus.dismissed) {
      _assemble.forward();
    }
  }

  @override
  void dispose() {
    _assemble.dispose();
    super.dispose();
  }

  String _formatCountdown(int s) {
    final safe = s.clamp(0, 9999);
    final m = safe ~/ 60;
    final rem = safe % 60;
    return '$m:${rem.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.sizeOf(context).height;
    final qrSize = screenH < 700 ? 174.0 : (screenH < 820 ? 198.0 : 216.0);
    final cardSize = qrSize + 36.0;
    final progress =
        (widget.secondsRemaining / QrMoment.totalCountdownSeconds).clamp(0.0, 1.0);

    final (rupeesPart, paisePart) = Money.splitPaiseDisplay(widget.order.amountPaise);
    final upiData = UpiUri.build(
      upiId: AppConfig.upiId,
      payeeName: AppConfig.payeeName,
      amountPaise: widget.order.amountPaise,
      orderId: widget.order.orderId,
    );
    final note = UpiUri.buildNote(widget.order.orderId);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Exact amount always visible above the QR
          Semantics(
            label: 'Pay ${Money.formatPaise(widget.order.amountPaise)}',
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: rupeesPart,
                      style: const TextStyle(
                        fontFamily: KtFonts.display,
                        fontSize: 44,
                        fontWeight: FontWeight.w700,
                        color: KtColors.textPrimary,
                        letterSpacing: -1.4,
                        fontFeatures: KtFonts.tabularFigures,
                      ),
                    ),
                    TextSpan(
                      text: paisePart,
                      style: const TextStyle(
                        fontFamily: KtFonts.display,
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: KtColors.brand,
                        letterSpacing: -0.6,
                        fontFeatures: KtFonts.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Outer countdown ring border (separate from pure QR canvas!)
          SizedBox(
            width: cardSize + 10,
            height: cardSize + 10,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Thin electric-blue-to-cyan countdown border around outer card
                CustomPaint(
                  size: Size(cardSize + 10, cardSize + 10),
                  painter: _CountdownBorderPainter(
                    progress: progress,
                    cornerRadius: 24,
                  ),
                ),

                // Pure white card holding sharp, completely still, scannable QR
                Container(
                  width: cardSize,
                  height: cardSize,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  alignment: Alignment.center,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Real scannable QR — ZERO rounding, ZERO color, ZERO logo, ZERO glow
                      AnimatedOpacity(
                        duration: _assembled ? Duration.zero : const Duration(milliseconds: 140),
                        opacity: _assembled ? 1.0 : 0.0,
                        child: QrImageView(
                          data: upiData,
                          version: QrVersions.auto,
                          errorCorrectionLevel: QrErrorCorrectLevel.M,
                          size: qrSize,
                          padding: const EdgeInsets.all(8),
                          backgroundColor: const Color(0xFFFFFFFF),
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Color(0xFF000000),
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Color(0xFF000000),
                          ),
                        ),
                      ),

                      // Separate assembly overlay (removed from tree completely once settled!)
                      if (!_assembled)
                        IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _assemble,
                            builder: (context, _) {
                              return CustomPaint(
                                size: Size(qrSize, qrSize),
                                painter: _QrAssemblePainter(
                                  progress: _assemble.value,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Status + countdown numbers
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              const _LiveBlueDot(),
              const Text(
                AppStrings.waitingForPayment,
                style: TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: KtColors.textPrimary,
                ),
              ),
              Text(
                _formatCountdown(widget.secondsRemaining),
                style: const TextStyle(
                  fontFamily: KtFonts.display,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: KtColors.brand,
                  fontFeatures: KtFonts.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${AppStrings.scanToPay} · ${AppStrings.refPrefix} $note',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 12.5,
              color: KtColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: widget.isCancelling ? null : widget.onCancel,
            style: TextButton.styleFrom(
              foregroundColor: KtColors.textPrimary,
              minimumSize: const Size(124, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: KtColors.hairline),
              ),
              textStyle: const TextStyle(
                fontFamily: KtFonts.body,
                fontFamilyFallback: KtFonts.bodyFallback,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(
              widget.isCancelling ? AppStrings.cancelingButton : AppStrings.cancelButton,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountdownBorderPainter extends CustomPainter {
  const _CountdownBorderPainter({
    required this.progress,
    required this.cornerRadius,
  });

  final double progress;
  final double cornerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(2),
      Radius.circular(cornerRadius),
    );

    // Subtle static hairline track
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = KtColors.hairline;
    canvas.drawRRect(rrect, trackPaint);

    if (progress <= 0) return;

    // Build perimeter path starting from top-center going clockwise
    final path = Path()..addRRect(rrect);
    final metric = path.computeMetrics().first;
    final length = metric.length;
    final drawLen = length * progress.clamp(0.0, 1.0);

    final segment = metric.extractPath(0, drawLen);
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5)
      ..color = KtColors.neon.withValues(alpha: 0.35);
    canvas.drawPath(segment, glowPaint);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [KtColors.brand, KtColors.neon],
      ).createShader(rect);
    canvas.drawPath(segment, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _CountdownBorderPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _QrAssemblePainter extends CustomPainter {
  const _QrAssemblePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(progress);
    const grid = 9;
    final pad = 12.0;
    final cell = (size.width - pad * 2) / grid;
    final center = Offset(size.width / 2, size.height / 2);

    // Subtle converging furrow arcs feeding the center in early phase
    if (t < 0.72) {
      final arcAlpha = (1.0 - t / 0.72) * 0.45;
      final ap = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = KtColors.brand.withValues(alpha: arcAlpha);
      for (var i = 0; i < 3; i++) {
        final r = (1.0 - t) * (size.width * 0.48) + i * 10;
        canvas.drawCircle(center, math.max(8, r), ap);
      }
    }

    // Small crisp squares assembling outward from center
    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        final isCornerFinder =
            (r < 2 && c < 2) || (r < 2 && c >= grid - 2) || (r >= grid - 2 && c < 2);
        final dist = math.sqrt(math.pow(r - 4, 2) + math.pow(c - 4, 2)) / 5.7;
        final local = ((t - dist * 0.42) / 0.58).clamp(0.0, 1.0);
        if (local <= 0) continue;

        final cx = pad + c * cell + cell / 2;
        final cy = pad + r * cell + cell / 2;
        final fadeOut = t > 0.72 ? 1.0 - ((t - 0.72) / 0.28) : 1.0;
        final sqSize = cell * 0.72 * local;
        final color = isCornerFinder ? KtColors.brand : KtColors.textPrimary;

        canvas.drawRect(
          Rect.fromCenter(center: Offset(cx, cy), width: sqSize, height: sqSize),
          Paint()..color = color.withValues(alpha: (fadeOut * 0.9).clamp(0.0, 1.0)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrAssemblePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _LiveBlueDot extends StatefulWidget {
  const _LiveBlueDot();

  @override
  State<_LiveBlueDot> createState() => _LiveBlueDotState();
}

class _LiveBlueDotState extends State<_LiveBlueDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 1.0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 1.0).animate(_pulse),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: KtColors.brand,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
