import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../models/payment_order.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';

/// Bottom zone: recent payments grouped by Today, Yesterday, and calendar date.
class RecentPaymentsList extends StatelessWidget {
  const RecentPaymentsList({
    super.key,
    required this.orders,
    required this.todayTotalPaise,
    required this.todayCount,
    this.activeOrderId,
  });

  final List<PaymentOrder> orders;
  final int todayTotalPaise;
  final int todayCount;
  final String? activeOrderId;

  @override
  Widget build(BuildContext context) {
    final grouped = _groupOrders(orders);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section header with today's confirmed total & count
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Expanded(
                child: Text(
                  AppStrings.recentPaymentsTitle,
                  style: TextStyle(
                    fontFamily: KtFonts.display,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: KtColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (todayCount > 0)
                Flexible(
                  child: Text(
                    AppStrings.todaySummary(
                      Money.formatPaise(todayTotalPaise),
                      todayCount,
                    ),
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: KtFonts.body,
                      fontFamilyFallback: KtFonts.bodyFallback,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: KtColors.confirmed,
                      fontFeatures: KtFonts.tabularFigures,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (orders.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 28, 24, 32),
            child: Column(
              children: [
                Text(
                  AppStrings.emptyHistoryTitle,
                  style: TextStyle(
                    fontFamily: KtFonts.display,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: KtColors.textPrimary,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  AppStrings.emptyHistoryBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: KtFonts.body,
                    fontFamilyFallback: KtFonts.bodyFallback,
                    fontSize: 14,
                    color: KtColors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          ...grouped.expand((entry) {
            return [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                child: Text(
                  entry.label,
                  style: const TextStyle(
                    fontFamily: KtFonts.body,
                    fontFamilyFallback: KtFonts.bodyFallback,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: KtColors.textSecondary,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              ...entry.items.map(
                (order) => _PaymentRow(
                  order: order,
                  isActiveWaiting: order.orderId == activeOrderId,
                  onTap: () => _showOrderDetails(context, order),
                ),
              ),
            ];
          }),
        const SizedBox(height: 24),
      ],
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

  void _showOrderDetails(BuildContext context, PaymentOrder order) {
    final statusInfo = _statusInfo(order);
    final timeStr = _formatDateTime(
      order.isPaid ? (order.paidAt ?? order.createdAt) : order.createdAt,
    );

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: KtColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: KtColors.hairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  Money.formatPaise(order.amountPaise),
                  style: const TextStyle(
                    fontFamily: KtFonts.display,
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: KtColors.textPrimary,
                    letterSpacing: -0.8,
                    fontFeatures: KtFonts.tabularFigures,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, color: KtColors.hairline),
                _DetailRow(
                  label: AppStrings.detailsStatus,
                  value: statusInfo.label,
                  valueColor: statusInfo.color,
                ),
                _DetailRow(
                  label: AppStrings.detailsTime,
                  value: timeStr,
                ),
                // Hide any field the email did not contain. Never invent values.
                if (order.payerName.trim().isNotEmpty)
                  _DetailRow(
                    label: AppStrings.detailsPayer,
                    value: order.payerName.trim(),
                  ),
                if (order.bankRef.trim().isNotEmpty)
                  _DetailRow(
                    label: AppStrings.detailsUpiRef,
                    value: order.bankRef.trim(),
                    tabular: true,
                  ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KtColors.textPrimary,
                      side: const BorderSide(color: KtColors.hairline),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(AppStrings.closeButton),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.order,
    required this.isActiveWaiting,
    required this.onTap,
  });

  final PaymentOrder order;
  final bool isActiveWaiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final statusInfo = _statusInfo(order, isActiveWaiting: isActiveWaiting);
    final displayName = order.payerName.trim().isNotEmpty
        ? order.payerName.trim()
        : AppStrings.customerFallback;
    final timeStr = _formatTime(
      order.isPaid ? (order.paidAt ?? order.createdAt) : order.createdAt,
    );

    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: KtColors.hairline, width: 1),
          ),
        ),
        child: Row(
          children: [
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
                      fontSize: 16,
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
                      fontSize: 13,
                      color: KtColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  Money.formatPaise(order.amountPaise),
                  style: const TextStyle(
                    fontFamily: KtFonts.display,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: KtColors.textPrimary,
                    fontFeatures: KtFonts.tabularFigures,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusInfo.label,
                  style: TextStyle(
                    fontFamily: KtFonts.body,
                    fontFamilyFallback: KtFonts.bodyFallback,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusInfo.color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: KtColors.hairline, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: KtFonts.body,
                fontFamilyFallback: KtFonts.bodyFallback,
                fontSize: 14,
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
                fontSize: 15,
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

({String label, Color color}) _statusInfo(
  PaymentOrder order, {
  bool isActiveWaiting = false,
}) {
  if (order.isPaid) {
    return (label: AppStrings.statusPaid, color: KtColors.confirmed);
  }
  if (order.isCancelled) {
    return (label: AppStrings.statusCancelled, color: KtColors.textSecondary);
  }
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  if (isActiveWaiting || nowMs < order.expiresAt) {
    return (label: AppStrings.statusWaiting, color: KtColors.unconfirmed);
  }
  return (label: AppStrings.statusUnconfirmed, color: KtColors.unconfirmed);
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(DateTime dt) {
  return '${dt.day} ${_months[dt.month - 1]} ${dt.year}';
}

String _formatTime(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  return '$hour12:$min $period';
}

String _formatDateTime(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return '${_formatDate(dt)}, ${_formatTime(epochMs)}';
}
