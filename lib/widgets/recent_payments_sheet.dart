import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../models/payment_order.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';
import 'furrow_background.dart';

/// Clean white draggable sheet holding today's rolling total and Recent payments.
/// - Sticky date headers (Today, Yesterday, date).
/// - Each row shows a deterministic FurrowAvatar, payer name, time, bold amount,
///   and status (Received + tick in electric blue / Not confirmed yet + clock in amber).
/// - Tapping a row smoothly expands inline details (hiding any missing field).
class RecentPaymentsSheet extends StatefulWidget {
  const RecentPaymentsSheet({
    super.key,
    required this.orders,
    required this.todayTotalPaise,
    required this.todayCount,
    this.activeOrderId,
    this.lastConfirmedOrderId,
    this.initialChildSize = 0.34,
    this.minChildSize = 0.24,
  });

  final List<PaymentOrder> orders;
  final int todayTotalPaise;
  final int todayCount;
  final String? activeOrderId;
  final String? lastConfirmedOrderId;
  final double initialChildSize;
  final double minChildSize;

  @override
  State<RecentPaymentsSheet> createState() => _RecentPaymentsSheetState();
}

class _RecentPaymentsSheetState extends State<RecentPaymentsSheet> {
  String? _expandedOrderId;

  @override
  Widget build(BuildContext context) {
    final grouped = _groupOrders(widget.orders);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return DraggableScrollableSheet(
      initialChildSize: widget.initialChildSize,
      minChildSize: widget.minChildSize,
      maxChildSize: 0.88,
      snap: true,
      snapSizes: [widget.minChildSize, widget.initialChildSize, 0.88],
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: KtColors.background,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: const Border(
              top: BorderSide(color: KtColors.hairline, width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: KtColors.textPrimary.withValues(alpha: 0.05),
                blurRadius: 20,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: CustomScrollView(
            controller: scrollController,
            slivers: [
              // Drag handle + Today's rolling total header
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 12),
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: KtColors.hairline,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  AppStrings.recentPaymentsTitle,
                                  style: TextStyle(
                                    fontFamily: KtFonts.display,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: KtColors.textPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                if (widget.todayCount > 0)
                                  Text(
                                    AppStrings.paymentCount(widget.todayCount),
                                    style: const TextStyle(
                                      fontFamily: KtFonts.body,
                                      fontFamilyFallback: KtFonts.bodyFallback,
                                      fontSize: 12.5,
                                      color: KtColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (widget.todayCount > 0)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  AppStrings.todayReceivedLabel,
                                  style: TextStyle(
                                    fontFamily: KtFonts.body,
                                    fontFamilyFallback: KtFonts.bodyFallback,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: KtColors.textSecondary,
                                  ),
                                ),
                                TweenAnimationBuilder<double>(
                                  tween: Tween<double>(
                                    end: widget.todayTotalPaise.toDouble(),
                                  ),
                                  duration: disableAnimations
                                      ? Duration.zero
                                      : const Duration(milliseconds: 520),
                                  curve: KtMotion.easeOut,
                                  builder: (context, val, _) {
                                    return Text(
                                      Money.formatPaise(val.round()),
                                      style: const TextStyle(
                                        fontFamily: KtFonts.display,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        color: KtColors.received,
                                        letterSpacing: -0.4,
                                        fontFeatures: KtFonts.tabularFigures,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: KtColors.hairline),
                  ],
                ),
              ),

              if (widget.orders.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(28, 30, 28, 36),
                    child: Column(
                      children: [
                        FurrowEmptyMark(),
                        SizedBox(height: 14),
                        Text(
                          AppStrings.emptyHistoryTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: KtFonts.display,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: KtColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          AppStrings.emptyHistoryBody,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: KtFonts.body,
                            fontFamilyFallback: KtFonts.bodyFallback,
                            fontSize: 13.5,
                            color: KtColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...grouped.expand((group) {
                  return [
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _StickyDateHeaderDelegate(label: group.label),
                    ),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final order = group.items[index];
                          return _ExpandablePaymentRow(
                            key: ValueKey('row_${order.orderId}'),
                            order: order,
                            isActiveWaiting: order.orderId == widget.activeOrderId,
                            isExpanded: _expandedOrderId == order.orderId,
                            highlightArrival:
                                order.orderId == widget.lastConfirmedOrderId,
                            onTap: () {
                              setState(() {
                                _expandedOrderId =
                                    _expandedOrderId == order.orderId
                                        ? null
                                        : order.orderId;
                              });
                            },
                          );
                        },
                        childCount: group.items.length,
                      ),
                    ),
                  ];
                }),

              const SliverToBoxAdapter(child: SizedBox(height: 36)),
            ],
          ),
        );
      },
    );
  }

  List<_OrderGroup> _groupOrders(List<PaymentOrder> list) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final map = <String, _OrderGroup>{};

    for (final order in list) {
      final dt = DateTime.fromMillisecondsSinceEpoch(
        order.isPaid ? (order.paidAt ?? order.createdAt) : order.createdAt,
      );
      final day = DateTime(dt.year, dt.month, dt.day);
      final String label;
      if (day == today) {
        label = AppStrings.todayLabel;
      } else if (day == yesterday) {
        label = AppStrings.yesterdayLabel;
      } else {
        label = _formatDate(dt);
      }
      final key = '${day.year}-${day.month}-${day.day}';
      map.putIfAbsent(key, () => _OrderGroup(label: label, items: []));
      map[key]!.items.add(order);
    }

    return map.values.toList();
  }
}

class _StickyDateHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _StickyDateHeaderDelegate({required this.label});

  final String label;

  @override
  double get minExtent => 32;

  @override
  double get maxExtent => 32;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: KtColors.background.withValues(alpha: 0.96),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      alignment: Alignment.centerLeft,
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontFamily: KtFonts.body,
          fontFamilyFallback: KtFonts.bodyFallback,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: KtColors.textSecondary,
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyDateHeaderDelegate oldDelegate) =>
      oldDelegate.label != label;
}

class _ExpandablePaymentRow extends StatelessWidget {
  const _ExpandablePaymentRow({
    super.key,
    required this.order,
    required this.isActiveWaiting,
    required this.isExpanded,
    required this.highlightArrival,
    required this.onTap,
  });

  final PaymentOrder order;
  final bool isActiveWaiting;
  final bool isExpanded;
  final bool highlightArrival;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.disableAnimationsOf(context);
    final status = _statusInfo(order, isActiveWaiting: isActiveWaiting);
    final displayName = order.payerName.trim().isNotEmpty
        ? order.payerName.trim()
        : AppStrings.customerFallback;
    final eventMs = order.isPaid ? (order.paidAt ?? order.createdAt) : order.createdAt;
    final timeStr = _formatTime(eventMs);
    final dateTimeStr = _formatDateTime(eventMs);

    final rowWidget = Material(
      color: isExpanded ? KtColors.surfaceSubtle : KtColors.background,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: KtColors.hairline, width: 1),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  FurrowAvatar(
                    name: order.payerName,
                    size: 44,
                    highlight: order.isPaid,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: KtFonts.body,
                            fontFamilyFallback: KtFonts.bodyFallback,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: KtColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          timeStr,
                          style: const TextStyle(
                            fontFamily: KtFonts.body,
                            fontFamilyFallback: KtFonts.bodyFallback,
                            fontSize: 12.5,
                            color: KtColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        Money.formatPaise(order.amountPaise),
                        style: const TextStyle(
                          fontFamily: KtFonts.display,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: KtColors.textPrimary,
                          fontFeatures: KtFonts.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            status.icon,
                            size: 13,
                            color: status.color,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            status.label,
                            style: TextStyle(
                              fontFamily: KtFonts.body,
                              fontFamilyFallback: KtFonts.bodyFallback,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: status.color,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),

              // Smooth inline details expansion (hides missing fields, never invents values!)
              if (isExpanded)
                Padding(
                  padding: const EdgeInsets.only(top: 12, left: 56),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: disable ? Duration.zero : KtMotion.quick,
                    curve: KtMotion.easeOut,
                    builder: (context, t, child) {
                      return Opacity(
                        opacity: t,
                        child: Transform.translate(
                          offset: Offset(0, (1.0 - t) * -6),
                          child: child,
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 1, color: KtColors.hairline),
                        const SizedBox(height: 10),
                        _InlineDetail(
                          label: AppStrings.detailsStatus,
                          value: status.label,
                          valueColor: status.color,
                        ),
                        _InlineDetail(
                          label: AppStrings.detailsTime,
                          value: dateTimeStr,
                        ),
                        if (order.payerName.trim().isNotEmpty)
                          _InlineDetail(
                            label: AppStrings.detailsPayer,
                            value: order.payerName.trim(),
                          ),
                        if (order.bankRef.trim().isNotEmpty)
                          _InlineDetail(
                            label: AppStrings.detailsUpiRef,
                            value: order.bankRef.trim(),
                            tabular: true,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (!highlightArrival || disable) return rowWidget;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: KtMotion.settle,
      curve: KtMotion.easeOut,
      builder: (context, t, child) {
        return Transform.translate(
          offset: Offset(0, (1.0 - t) * -18),
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
        );
      },
      child: rowWidget,
    );
  }
}

class _InlineDetail extends StatelessWidget {
  const _InlineDetail({
    required this.label,
    required this.value,
    this.valueColor,
    this.tabular = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: KtFonts.body,
                fontFamilyFallback: KtFonts.bodyFallback,
                fontSize: 12.5,
                color: KtColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontFamily: KtFonts.body,
                fontFamilyFallback: KtFonts.bodyFallback,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: valueColor ?? KtColors.textPrimary,
                fontFeatures: tabular ? KtFonts.tabularFigures : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderGroup {
  _OrderGroup({required this.label, required this.items});
  final String label;
  final List<PaymentOrder> items;
}

({String label, Color color, IconData icon}) _statusInfo(
  PaymentOrder order, {
  bool isActiveWaiting = false,
}) {
  if (order.isPaid) {
    return (
      label: AppStrings.statusReceived,
      color: KtColors.received,
      icon: Icons.check_rounded,
    );
  }
  if (order.isCancelled) {
    return (
      label: AppStrings.statusCancelled,
      color: KtColors.textSecondary,
      icon: Icons.close_rounded,
    );
  }
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  if (isActiveWaiting || nowMs < order.expiresAt) {
    return (
      label: AppStrings.statusWaiting,
      color: KtColors.unconfirmed,
      icon: Icons.schedule_rounded,
    );
  }
  return (
    label: AppStrings.statusUnconfirmed,
    color: KtColors.unconfirmed,
    icon: Icons.schedule_rounded,
  );
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(DateTime dt) => '${dt.day} ${_months[dt.month - 1]} ${dt.year}';

String _formatTime(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  return '$h12:${dt.minute.toString().padLeft(2, '0')} $period';
}

String _formatDateTime(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${_formatDate(dt)}, ${_formatTime(epochMs)}';
}
