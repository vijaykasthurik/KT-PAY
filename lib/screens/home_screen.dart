import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../state/payment_controller.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';
import '../widgets/furrow_background.dart';
import '../widgets/kt_pay_logo.dart';
import '../widgets/recent_payments_sheet.dart';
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
  final ValueNotifier<double> _rippleNotifier = ValueNotifier<double>(0.0);

  bool _isForeground = true;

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
    _rippleNotifier.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(paymentControllerProvider.notifier);
    if (state == AppLifecycleState.resumed) {
      setState(() => _isForeground = true);
      controller.onAppResumed();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // Do NOT stop polling on transient `inactive` (e.g. notification shade / dialog).
      setState(() => _isForeground = false);
      controller.onAppPaused();
    }
  }

  void _announcePaid(int amountPaise) {
    final view = View.maybeOf(context);
    if (view == null) return;
    SemanticsService.sendAnnouncement(
      view,
      '${AppStrings.paymentReceived} ${Money.formatPaise(amountPaise)}',
      TextDirection.ltr,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paymentControllerProvider);
    final controller = ref.read(paymentControllerProvider.notifier);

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
      if (prev?.stage != StageKind.success &&
          next.stage == StageKind.success &&
          next.activeOrder != null) {
        _announcePaid(next.activeOrder!.amountPaise);
      }
    });

    final summary = state.todayConfirmedSummary;
    final screenH = MediaQuery.sizeOf(context).height;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isQrActive = state.stage == StageKind.qrWaiting;
    final sheetInitial = isQrActive
        ? (screenH < 720 ? 0.19 : 0.24)
        : (textScale > 1.15 ? 0.25 : (screenH < 720 ? 0.28 : 0.34));

    return Scaffold(
      backgroundColor: KtColors.background,
      body: Stack(
        children: [
          // Ambient Furrow background — sits strictly at sides/edges, never behind QR
          Positioned.fill(
            child: FurrowBackground(
              isActive: _isForeground,
              quietCenter: isQrActive,
              rippleListenable: _rippleNotifier,
            ),
          ),

          // Main top header + stage area
          SafeArea(
            child: Column(
              children: [
                // Minimal header: small Tread KT mark, "Kumar Tractors", offline-only label
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                  child: Row(
                    children: [
                      const KtPayLogo(size: 32, color: KtColors.brand),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          AppStrings.shopShortName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: KtFonts.display,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: KtColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      Semantics(
                        label: state.isOffline ? AppStrings.offlineBadge : 'Online',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: state.isOffline
                                    ? KtColors.unconfirmed
                                    : KtColors.brand,
                                shape: BoxShape.circle,
                              ),
                            ),
                            if (state.isOffline) ...[
                              const SizedBox(width: 6),
                              const Text(
                                AppStrings.offlineBadge,
                                style: TextStyle(
                                  fontFamily: KtFonts.body,
                                  fontFamilyFallback: KtFonts.bodyFallback,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: KtColors.unconfirmed,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Late confirmation banner (if payment arrived after countdown)
                if (state.lateBannerMessage != null &&
                    state.stage != StageKind.success)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                    child: Material(
                      color: KtColors.receivedTint,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: controller.dismissLateBanner,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: KtColors.received,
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
                                    color: KtColors.received,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.close_rounded,
                                color: KtColors.received,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // Stage area leaves clean space below for the draggable white sheet
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.only(
                      bottom: screenH * sheetInitial + 12,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: StagePanel(
                          state: state,
                          amountController: _amountController,
                          amountFocusNode: _amountFocusNode,
                          onAmountChanged: controller.setAmountInput,
                          onQuickAmount: (amount) {
                            controller.setQuickAmount(amount);
                            _amountFocusNode.unfocus();
                          },
                          onCreateQr: () {
                            _amountFocusNode.unfocus();
                            controller.showQr();
                          },
                          onCancel: controller.cancelActiveOrder,
                          onCheckAgain: controller.checkAgain,
                          onNewPayment: controller.resetToAmount,
                          onRetry: controller.retryCreateOrder,
                          rippleNotifier: _rippleNotifier,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Rising draggable white sheet: today's total + Recent payments
          RecentPaymentsSheet(
            orders: state.recentOrders,
            todayTotalPaise: summary.totalPaise,
            todayCount: summary.count,
            activeOrderId:
                state.stage == StageKind.qrWaiting ? state.activeOrder?.orderId : null,
            lastConfirmedOrderId: state.lastConfirmedOrderId,
            initialChildSize: sheetInitial,
            minChildSize: 0.18,
          ),
        ],
      ),
    );
  }
}
