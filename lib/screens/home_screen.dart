import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/payment_controller.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';
import '../widgets/kt_pay_logo.dart';
import '../widgets/recent_payments_list.dart';
import '../widgets/stage_panel.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final TextEditingController _amountController = TextEditingController();
  final FocusNode _amountFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _amountController.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(paymentControllerProvider.notifier);
    if (state == AppLifecycleState.resumed) {
      controller.onAppResumed();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      controller.onAppPaused();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paymentControllerProvider);
    final controller = ref.read(paymentControllerProvider.notifier);

    // Keep text field synced when controller resets amount or sets quick amount.
    ref.listen<PaymentState>(paymentControllerProvider, (prev, next) {
      if (_amountController.text != next.amountInput) {
        _amountController.value = TextEditingValue(
          text: next.amountInput,
          selection: TextSelection.collapsed(offset: next.amountInput.length),
        );
      }
      if (prev?.stage != next.stage && next.stage != StageKind.amount) {
        _amountFocusNode.unfocus();
      }
    });

    final summary = state.todayConfirmedSummary;

    return Scaffold(
      backgroundColor: KtColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Minimal header bar with brand mark
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Row(
                children: [
                  const KtPayLogo(size: 32),
                  const SizedBox(width: 10),
                  const Text(
                    AppStrings.appName,
                    style: TextStyle(
                      fontFamily: KtFonts.display,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: KtColors.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),

            // Late-payment confirmation banner (only when confirmed after countdown)
            if (state.lateBannerMessage != null &&
                state.stage != StageKind.success)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Material(
                  color: KtColors.confirmedTint,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: controller.dismissLateBanner,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: KtColors.confirmed,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              state.lateBannerMessage!,
                              style: const TextStyle(
                                fontFamily: KtFonts.body,
                                fontFamilyFallback: KtFonts.bodyFallback,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: KtColors.confirmed,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.close_rounded,
                            color: KtColors.confirmed,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Scrollable unified layout: top stage + bottom recent payments.
            // Keeps QR visible at top and Recent payments visible below it on normal phones.
            Expanded(
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: StagePanel(
                      state: state,
                      amountController: _amountController,
                      amountFocusNode: _amountFocusNode,
                      onAmountChanged: controller.setAmountInput,
                      onQuickAmount: (amount) {
                        controller.setQuickAmount(amount);
                        _amountFocusNode.unfocus();
                      },
                      onShowQr: () {
                        _amountFocusNode.unfocus();
                        controller.showQr();
                      },
                      onCancel: controller.cancelActiveOrder,
                      onCheckAgain: controller.checkAgain,
                      onNewPayment: controller.resetToAmount,
                      onRetry: controller.retryCreateOrder,
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: KtColors.hairline,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: RecentPaymentsList(
                      orders: state.recentOrders,
                      todayTotalPaise: summary.totalPaise,
                      todayCount: summary.count,
                      activeOrderId: state.stage == StageKind.qrWaiting
                          ? state.activeOrder?.orderId
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
