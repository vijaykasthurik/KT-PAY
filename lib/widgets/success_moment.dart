import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../models/payment_order.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';

/// Success moment (Section 8) — triggered ONLY by backend returning PAID:
/// 1. Countdown ring closes and flashes neon blue once.
/// 2. Small QR squares fly inward and morph into a bold single-stroke checkmark tick.
/// 3. Exact amount counts up very large (readable from 2 metres).
/// 4. "Received" in electric blue (#1746FF), then payer name (if present) and time.
/// 5. No confetti. Tap anywhere or wait 4 seconds to settle into the list.
class SuccessMoment extends StatefulWidget {
  const SuccessMoment({
    super.key,
    required this.order,
    required this.onTap,
    required this.rippleNotifier,
  });

  final PaymentOrder order;
  final VoidCallback onTap;
  final ValueNotifier<double> rippleNotifier;

  @override
  State<SuccessMoment> createState() => _SuccessMomentState();
}

class _SuccessMomentState extends State<SuccessMoment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: KtMotion.successSequence,
  );
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncRipple);
  }

  void _syncRipple() {
    if (_disableAnimations) return;
    widget.rippleNotifier.value = _controller.value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations) {
      _controller.stop();
      _controller.value = 1.0;
    } else if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_syncRipple);
    _controller.dispose();
    // Reset ripple safely after frame so no listener fires during unmount.
    scheduleMicrotask(() {
      try {
        widget.rippleNotifier.value = 0.0;
      } catch (_) {}
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timeText = _formatTime(widget.order.paidAt ?? widget.order.createdAt);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Semantics(
        liveRegion: true,
        label:
            '${AppStrings.paymentReceived} ${Money.formatPaise(widget.order.amountPaise)}'
            '${widget.order.payerName.isNotEmpty ? ' from ${widget.order.payerName}' : ''}',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 48, 22, 26),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _disableAnimations ? 1.0 : _controller.value;

              // Phase timings
              final countT = Curves.easeOutCubic.transform(
                ((t - 0.16) / 0.56).clamp(0.0, 1.0),
              );
              final currentPaise = (widget.order.amountPaise * countT).round();
              final labelT = Curves.easeOutCubic.transform(
                ((t - 0.42) / 0.30).clamp(0.0, 1.0),
              );
              final metaT = Curves.easeOutCubic.transform(
                ((t - 0.58) / 0.30).clamp(0.0, 1.0),
              );

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 124,
                    height: 124,
                    child: CustomPaint(
                      painter: _SuccessBadgePainter(progress: t),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Huge count-up amount readable from 2 metres
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Money.formatPaise(
                        _disableAnimations ? widget.order.amountPaise : currentPaise,
                      ),
                      style: const TextStyle(
                        fontFamily: KtFonts.display,
                        fontSize: 56,
                        fontWeight: FontWeight.w700,
                        color: KtColors.textPrimary,
                        letterSpacing: -1.8,
                        height: 1.05,
                        fontFeatures: KtFonts.tabularFigures,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // "Received" in electric blue
                  Opacity(
                    opacity: labelT,
                    child: Transform.translate(
                      offset: Offset(0, (1.0 - labelT) * 10),
                      child: const Text(
                        AppStrings.receivedLabel,
                        style: TextStyle(
                          fontFamily: KtFonts.display,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: KtColors.received,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Payer name (hidden if absent) + time
                  Opacity(
                    opacity: metaT,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.order.payerName.trim().isNotEmpty)
                          Text(
                            widget.order.payerName.trim(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: KtFonts.body,
                              fontFamilyFallback: KtFonts.bodyFallback,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: KtColors.textPrimary,
                            ),
                          ),
                        const SizedBox(height: 3),
                        Text(
                          timeText,
                          style: const TextStyle(
                            fontFamily: KtFonts.body,
                            fontFamilyFallback: KtFonts.bodyFallback,
                            fontSize: 14,
                            color: KtColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          AppStrings.tapToContinue,
                          style: TextStyle(
                            fontFamily: KtFonts.body,
                            fontFamilyFallback: KtFonts.bodyFallback,
                            fontSize: 13,
                            color: KtColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _formatTime(int epochMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    return '$h12:${dt.minute.toString().padLeft(2, '0')} $period';
  }
}

class _SuccessBadgePainter extends CustomPainter {
  const _SuccessBadgePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width * 0.48;

    // 1. Inward flying QR squares (0.0 -> 0.40)
    if (progress < 0.44) {
      final sqT = Curves.easeInCubic.transform((progress / 0.40).clamp(0.0, 1.0));
      final fade = (1.0 - sqT).clamp(0.0, 1.0);
      for (var i = 0; i < 8; i++) {
        final angle = (i / 8) * math.pi * 2 + math.pi / 8;
        final dist = (1.0 - sqT) * maxR * 1.15;
        final p = Offset(
          center.dx + math.cos(angle) * dist,
          center.dy + math.sin(angle) * dist,
        );
        final sz = 7.0 * (1.0 - sqT * 0.5);
        canvas.drawRect(
          Rect.fromCenter(center: p, width: sz, height: sz),
          Paint()
            ..color = (i.isEven ? KtColors.brand : KtColors.textPrimary)
                .withValues(alpha: fade * 0.78),
        );
      }
    }

    // 2. Closed ring flashing neon blue once (0.12 -> 0.62)
    if (progress > 0.10 && progress < 0.72) {
      final ringT = ((progress - 0.10) / 0.56).clamp(0.0, 1.0);
      final ringAlpha = math.sin(ringT * math.pi) * 0.75;
      final ringR = 34 + Curves.easeOutCubic.transform(ringT) * 28;
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..color = KtColors.neon.withValues(alpha: ringAlpha * 0.6),
      );
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = KtColors.brand.withValues(alpha: ringAlpha),
      );
    }

    // 3. Solid electric blue disc popping in smoothly (0.18 -> 0.52)
    final discT = Curves.easeOutBack.transform(
      ((progress - 0.18) / 0.34).clamp(0.0, 1.0),
    );
    final discR = 38.0 * discT;
    if (discR > 1) {
      // Soft electric-blue glow beneath disc
      canvas.drawCircle(
        center,
        discR + 4,
        Paint()
          ..color = KtColors.neon.withValues(alpha: 0.18 * discT)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
      canvas.drawCircle(center, discR, Paint()..color = KtColors.received);
    }

    // 4. Bold single-stroke white tick drawn smoothly (0.34 -> 0.76)
    final tickT = Curves.easeOutCubic.transform(
      ((progress - 0.34) / 0.42).clamp(0.0, 1.0),
    );
    if (tickT > 0) {
      final path = Path()
        ..moveTo(center.dx - 17, center.dy + 1)
        ..lineTo(center.dx - 5, center.dy + 13)
        ..lineTo(center.dx + 19, center.dy - 13);
      final metric = path.computeMetrics().first;
      final segment = metric.extractPath(0, metric.length * tickT);
      canvas.drawPath(
        segment,
        Paint()
          ..color = KtColors.background
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SuccessBadgePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
