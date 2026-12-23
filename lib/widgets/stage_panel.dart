import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../models/payment_order.dart';
import '../state/payment_controller.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';
import 'amount_stage.dart';
import 'qr_moment.dart';
import 'success_moment.dart';

/// Top stage orchestrating smooth transitions across all 6 KT Pay states.
class StagePanel extends StatelessWidget {
  const StagePanel({
    super.key,
    required this.state,
    required this.amountController,
    required this.amountFocusNode,
    required this.onAmountChanged,
    required this.onQuickAmount,
    required this.onCreateQr,
    required this.onCancel,
    required this.onCheckAgain,
    required this.onNewPayment,
    required this.onRetry,
    required this.onSuccessRipple,
  });

  final PaymentState state;
  final TextEditingController amountController;
  final FocusNode amountFocusNode;
  final ValueChanged<String> onAmountChanged;
  final ValueChanged<int> onQuickAmount;
  final VoidCallback onCreateQr;
  final VoidCallback onCancel;
  final VoidCallback onCheckAgain;
  final VoidCallback onNewPayment;
  final VoidCallback onRetry;
  final ValueChanged<double> onSuccessRipple;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : KtMotion.standard;

    final Widget child = switch (state.stage) {
      StageKind.amount => AmountStage(
          key: const ValueKey('stage_amount'),
          state: state,
          controller: amountController,
          focusNode: amountFocusNode,
          onChanged: onAmountChanged,
          onQuickAmount: onQuickAmount,
          onCreateQr: onCreateQr,
        ),
      StageKind.creating => const _CreatingStage(
          key: ValueKey('stage_creating'),
        ),
      StageKind.qrWaiting => QrMoment(
          key: const ValueKey('stage_qr'),
          order: state.activeOrder!,
          secondsRemaining: state.secondsRemaining,
          isCancelling: state.isCancelling,
          onCancel: onCancel,
        ),
      StageKind.success => SuccessMoment(
          key: const ValueKey('stage_success'),
          order: state.activeOrder!,
          onTap: onNewPayment,
          onRippleProgress: onSuccessRipple,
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
      switchInCurve: KtMotion.easeOut,
      switchOutCurve: KtMotion.easeIn,
      transitionBuilder: (child, animation) {
        if (disableAnimations) return FadeTransition(opacity: animation, child: child);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class _CreatingStage extends StatelessWidget {
  const _CreatingStage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 72),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(
              strokeWidth: 2.8,
              color: KtColors.brand,
            ),
          ),
          SizedBox(height: 18),
          Text(
            AppStrings.creatingQr,
            style: TextStyle(
              fontFamily: KtFonts.body,
              fontFamilyFallback: KtFonts.bodyFallback,
              fontSize: 15.5,
              fontWeight: FontWeight.w500,
              color: KtColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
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
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: KtColors.unconfirmedTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.schedule_rounded,
                color: KtColors.unconfirmed,
                size: 32,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            Money.formatPaise(order.amountPaise),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: KtFonts.display,
              fontSize: 40,
              fontWeight: FontWeight.w700,
              color: KtColors.textPrimary,
              letterSpacing: -1.1,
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
              fontWeight: FontWeight.w600,
              color: KtColors.unconfirmed,
              height: 1.42,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              onPressed: isCheckingNow ? null : onCheckAgain,
              style: ElevatedButton.styleFrom(
                backgroundColor: KtColors.unconfirmed,
                foregroundColor: KtColors.background,
                disabledBackgroundColor: KtColors.surfaceSubtle,
                disabledForegroundColor: KtColors.textSecondary,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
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
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 15.5,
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
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: KtColors.unconfirmedTint,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isOffline ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
                color: KtColors.unconfirmed,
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
          const SizedBox(height: 22),
          SizedBox(
            height: 54,
            child: ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: KtColors.textPrimary,
                foregroundColor: KtColors.background,
                elevation: 0,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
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
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontFamily: KtFonts.body,
                  fontFamilyFallback: KtFonts.bodyFallback,
                  fontSize: 15.5,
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
