import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config.dart';
import '../core/money.dart';
import '../core/upi_uri.dart';
import '../models/payment_order.dart';
import '../state/payment_controller.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';

/// Top "stage" zone transitioning smoothly across all 6 payment states.
class StagePanel extends StatelessWidget {
  const StagePanel({
    super.key,
    required this.state,
    required this.amountController,
    required this.amountFocusNode,
    required this.onAmountChanged,
    required this.onQuickAmount,
    required this.onShowQr,
    required this.onCancel,
    required this.onCheckAgain,
    required this.onNewPayment,
    required this.onRetry,
  });

  final PaymentState state;
  final TextEditingController amountController;
  final FocusNode amountFocusNode;
  final ValueChanged<String> onAmountChanged;
  final ValueChanged<int> onQuickAmount;
  final VoidCallback onShowQr;
  final VoidCallback onCancel;
  final VoidCallback onCheckAgain;
  final VoidCallback onNewPayment;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final Widget child = switch (state.stage) {
      StageKind.amount => _AmountStage(
          key: const ValueKey('stage_amount'),
          state: state,
          controller: amountController,
          focusNode: amountFocusNode,
          onChanged: onAmountChanged,
          onQuickAmount: onQuickAmount,
          onShowQr: onShowQr,
        ),
      StageKind.creating => const _CreatingStage(
          key: ValueKey('stage_creating'),
        ),
      StageKind.qrWaiting => _QrWaitingStage(
          key: const ValueKey('stage_qr'),
          order: state.activeOrder!,
          secondsRemaining: state.secondsRemaining,
          isCancelling: state.isCancelling,
          onCancel: onCancel,
        ),
      StageKind.success => _SuccessStage(
          key: const ValueKey('stage_success'),
          order: state.activeOrder!,
          onTap: onNewPayment,
        ),
      StageKind.notConfirmed => _NotConfirmedStage(
          key: const ValueKey('stage_not_confirmed'),
          order: state.activeOrder!,
          isCheckingNow: state.isCheckingNow,
          onCheckAgain: onCheckAgain,
          onNewPayment: onNewPayment,
        ),
      StageKind.error => _ErrorStage(
          key: const ValueKey('stage_error'),
          isOffline: state.errorIsOffline,
          message: state.errorMessage,
          onRetry: onRetry,
          onBack: onNewPayment,
        ),
    };

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            ?currentChild,
          ],
        );
      },
      child: child,
    );
  }
}

class _AmountStage extends StatelessWidget {
  const _AmountStage({
    super.key,
    required this.state,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onQuickAmount,
    required this.onShowQr,
  });

  final PaymentState state;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<int> onQuickAmount;
  final VoidCallback onShowQr;

  static const List<int> _quickAmounts = [50, 100, 200, 500];

  @override
  Widget build(BuildContext context) {
    final isValid = state.isAmountValid;
    final hasInput = state.amountInput.isNotEmpty;
    final parsed = int.tryParse(state.amountInput);
    final isOverLimit = hasInput && parsed != null && parsed > Money.maxRupees;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppStrings.enterAmountLabel,
            style: const TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: KtColors.textSecondary,
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text(
                AppStrings.rupeeSymbol,
                style: TextStyle(
                  fontFamily: KtFonts.display,
                  fontSize: 44,
                  fontWeight: FontWeight.w600,
                  color: KtColors.textPrimary,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onChanged: onChanged,
                  onSubmitted: (_) {
                    if (isValid) onShowQr();
                  },
                  cursorColor: KtColors.textPrimary,
                  cursorWidth: 2.5,
                  style: const TextStyle(
                    fontFamily: KtFonts.display,
                    fontSize: 52,
                    fontWeight: FontWeight.w700,
                    color: KtColors.textPrimary,
                    height: 1.05,
                    letterSpacing: -1.5,
                    fontFeatures: KtFonts.tabularFigures,
                  ),
                  decoration: const InputDecoration(
                    hintText: '0',
                    hintStyle: TextStyle(
                      fontFamily: KtFonts.display,
                      fontSize: 52,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFD0D0D0),
                      height: 1.05,
                      letterSpacing: -1.5,
                      fontFeatures: KtFonts.tabularFigures,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
              ),
              if (hasInput)
                IconButton(
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  tooltip: 'Clear',
                  icon: const Icon(
                    Icons.close_rounded,
                    color: KtColors.textSecondary,
                    size: 22,
                  ),
                ),
            ],
          ),
          const Divider(height: 1, thickness: 1, color: KtColors.hairline),
          const SizedBox(height: 8),
          Text(
            isOverLimit ? AppStrings.amountRangeHint : AppStrings.wholeRupeesOnly,
            style: const TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 13,
              color: KtColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          // Quick amounts wrap gracefully on 360dp / 1.3x text scale.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickAmounts.map((amount) {
              final selected = state.parsedRupees == amount;
              return _QuickAmountChip(
                amount: amount,
                selected: selected,
                onTap: () => onQuickAmount(amount),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              onPressed: isValid ? onShowQr : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: KtColors.textPrimary,
                foregroundColor: KtColors.background,
                disabledBackgroundColor: KtColors.surfaceSubtle,
                disabledForegroundColor: KtColors.textSecondary,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.display,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              child: const Text(AppStrings.showQrButton),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAmountChip extends StatelessWidget {
  const _QuickAmountChip({
    required this.amount,
    required this.selected,
    required this.onTap,
  });

  final int amount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? KtColors.textPrimary : KtColors.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 72),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? KtColors.textPrimary : KtColors.hairline,
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            Money.formatRupees(amount),
            style: TextStyle(
              fontFamily: KtFonts.display,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: selected ? KtColors.background : KtColors.textPrimary,
              fontFeatures: KtFonts.tabularFigures,
            ),
          ),
        ),
      ),
    );
  }
}

class _CreatingStage extends StatelessWidget {
  const _CreatingStage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: KtColors.textPrimary,
            ),
          ),
          SizedBox(height: 16),
          Text(
            AppStrings.creatingQr,
            style: TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: KtColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _QrWaitingStage extends StatelessWidget {
  const _QrWaitingStage({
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

  String _formatCountdown(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final m = safe ~/ 60;
    final s = safe % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.sizeOf(context).height;
    final qrSize = screenH < 700 ? 176.0 : (screenH < 820 ? 196.0 : 216.0);
    final (rupeesPart, paisePart) = Money.splitPaiseDisplay(order.amountPaise);
    final upiData = UpiUri.build(
      upiId: AppConfig.upiId,
      payeeName: AppConfig.payeeName,
      amountPaise: order.amountPaise,
      orderId: order.orderId,
    );
    final note = UpiUri.buildNote(order.orderId);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Exact hero amount with clear paise
          FittedBox(
            fit: BoxFit.scaleDown,
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: rupeesPart,
                    style: const TextStyle(
                      fontFamily: KtFonts.display,
                      fontSize: 40,
                      fontWeight: FontWeight.w700,
                      color: KtColors.textPrimary,
                      letterSpacing: -1.2,
                      fontFeatures: KtFonts.tabularFigures,
                    ),
                  ),
                  TextSpan(
                    text: paisePart,
                    style: const TextStyle(
                      fontFamily: KtFonts.display,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: KtColors.textPrimary,
                      letterSpacing: -0.5,
                      fontFeatures: KtFonts.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Pure white quiet zone around high-contrast black QR (level M, no logo inside)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: KtColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: KtColors.hairline, width: 1),
            ),
            child: QrImageView(
              data: upiData,
              version: QrVersions.auto,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              size: qrSize,
              padding: const EdgeInsets.all(4),
              backgroundColor: KtColors.background,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: KtColors.textPrimary,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: KtColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              const _WaitingPulseDot(),
              const Text(
                AppStrings.waitingForPayment,
                style: TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: KtColors.textPrimary,
                ),
              ),
              Text(
                _formatCountdown(secondsRemaining),
                style: const TextStyle(
                  fontFamily: KtFonts.display,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: KtColors.textSecondary,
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
              fontSize: 12,
              color: KtColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: isCancelling ? null : onCancel,
            style: TextButton.styleFrom(
              foregroundColor: KtColors.textPrimary,
              minimumSize: const Size(120, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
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
              isCancelling ? AppStrings.cancelingButton : AppStrings.cancelButton,
            ),
          ),
        ],
      ),
    );
  }
}

class _WaitingPulseDot extends StatefulWidget {
  const _WaitingPulseDot();

  @override
  State<_WaitingPulseDot> createState() => _WaitingPulseDotState();
}

class _WaitingPulseDotState extends State<_WaitingPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 1.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.3, end: 1.0).animate(_controller),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: KtColors.textPrimary,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _SuccessStage extends StatelessWidget {
  const _SuccessStage({
    super.key,
    required this.order,
    required this.onTap,
  });

  final PaymentOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final timeText = _formatTime(order.paidAt ?? order.createdAt);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 34, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AnimatedReceivedBadge(disableAnimations: disableAnimations),
            const SizedBox(height: 16),
            const Text(
              AppStrings.paymentReceived,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: KtFonts.display,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: KtColors.confirmed,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              Money.formatPaise(order.amountPaise),
              style: const TextStyle(
                fontFamily: KtFonts.display,
                fontSize: 42,
                fontWeight: FontWeight.w700,
                color: KtColors.textPrimary,
                letterSpacing: -1.2,
                fontFeatures: KtFonts.tabularFigures,
              ),
            ),
            const SizedBox(height: 6),
            if (order.payerName.isNotEmpty)
              Text(
                order.payerName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: KtColors.textPrimary,
                ),
              ),
            const SizedBox(height: 4),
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
    );
  }
}

class _AnimatedReceivedBadge extends StatefulWidget {
  const _AnimatedReceivedBadge({required this.disableAnimations});

  final bool disableAnimations;

  @override
  State<_AnimatedReceivedBadge> createState() => _AnimatedReceivedBadgeState();
}

class _AnimatedReceivedBadgeState extends State<_AnimatedReceivedBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void initState() {
    super.initState();
    if (widget.disableAnimations) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 96,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final discScale = widget.disableAnimations
              ? 1.0
              : Curves.easeOutBack.transform((t / 0.65).clamp(0.0, 1.0));
          final ringProgress = widget.disableAnimations
              ? 1.0
              : Curves.easeOutCubic.transform(t);
          final tickProgress = widget.disableAnimations
              ? 1.0
              : Curves.easeOutCubic.transform(((t - 0.25) / 0.75).clamp(0.0, 1.0));

          return Stack(
            alignment: Alignment.center,
            children: [
              // Subtle expanding confirmation ring (hidden once settled)
              if (!widget.disableAnimations && t < 1.0)
                Opacity(
                  opacity: (1.0 - ringProgress) * 0.45,
                  child: Transform.scale(
                    scale: 0.72 + ringProgress * 0.56,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: KtColors.confirmed,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
              // Main solid confirmed disc with animated self-drawing checkmark
              Transform.scale(
                scale: 0.6 + 0.4 * discScale,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    color: KtColors.confirmed,
                    shape: BoxShape.circle,
                  ),
                  child: CustomPaint(
                    painter: _AnimatedTickPainter(progress: tickProgress),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnimatedTickPainter extends CustomPainter {
  const _AnimatedTickPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.67)
      ..lineTo(size.width * 0.73, size.height * 0.35);

    final metric = path.computeMetrics().first;
    final extract = metric.extractPath(0, metric.length * progress);

    final paint = Paint()
      ..color = KtColors.background
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(extract, paint);
  }

  @override
  bool shouldRepaint(covariant _AnimatedTickPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _NotConfirmedStage extends StatelessWidget {
  const _NotConfirmedStage({
    super.key,
    required this.order,
    required this.isCheckingNow,
    required this.onCheckAgain,
    required this.onNewPayment,
  });

  final PaymentOrder order;
  final bool isCheckingNow;
  final VoidCallback onCheckAgain;
  final VoidCallback onNewPayment;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: KtColors.unconfirmedTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.schedule_rounded,
                color: KtColors.unconfirmed,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            Money.formatPaise(order.amountPaise),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: KtFonts.display,
              fontSize: 36,
              fontWeight: FontWeight.w700,
              color: KtColors.textPrimary,
              letterSpacing: -1.0,
              fontFeatures: KtFonts.tabularFigures,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            AppStrings.notConfirmedMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: KtColors.unconfirmed,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: isCheckingNow ? null : onCheckAgain,
              style: ElevatedButton.styleFrom(
                backgroundColor: KtColors.textPrimary,
                foregroundColor: KtColors.background,
                disabledBackgroundColor: KtColors.surfaceSubtle,
                disabledForegroundColor: KtColors.textSecondary,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(
                isCheckingNow
                    ? AppStrings.checkingStatus
                    : AppStrings.checkAgainButton,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: onNewPayment,
              style: OutlinedButton.styleFrom(
                foregroundColor: KtColors.textPrimary,
                side: const BorderSide(color: KtColors.hairline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text(AppStrings.newPaymentButton),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorStage extends StatelessWidget {
  const _ErrorStage({
    super.key,
    required this.isOffline,
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final bool isOffline;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: KtColors.surfaceSubtle,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isOffline ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
                color: KtColors.textPrimary,
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isOffline ? AppStrings.offlineTitle : AppStrings.serverErrorTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: KtFonts.display,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: KtColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message.isNotEmpty
                ? message
                : (isOffline
                    ? AppStrings.offlineMessage
                    : AppStrings.serverErrorDefault),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 15,
              color: KtColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: KtColors.textPrimary,
                foregroundColor: KtColors.background,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text(AppStrings.retryButton),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: onBack,
              style: OutlinedButton.styleFrom(
                foregroundColor: KtColors.textPrimary,
                side: const BorderSide(color: KtColors.hairline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text(AppStrings.backButton),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTime(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final hour24 = dt.hour;
  final period = hour24 >= 12 ? 'PM' : 'AM';
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  return '$hour12:$min $period';
}
