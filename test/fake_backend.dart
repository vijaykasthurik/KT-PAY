import 'dart:async';

import 'package:kt_pay/data/backend_client.dart';
import 'package:kt_pay/data/device_effects.dart';
import 'package:kt_pay/data/payment_database.dart';
import 'package:kt_pay/models/payment_order.dart';

/// Test-only fake backend. Never imported from lib/.
class FakeBackendClient implements PaymentBackendClient {
  FakeBackendClient({
    required this.clock,
    this.nextOffsetPaise = 1,
  });

  final DateTime Function() clock;
  int nextOffsetPaise;

  final Map<String, PaymentOrder> orders = {};
  BackendException? failCreateWith;
  BackendException? failCheckWith;
  Completer<PaymentOrder>? pendingCreate;
  int createCalls = 0;
  int checkCalls = 0;
  int cancelCalls = 0;

  @override
  Future<void> ping() async {}

  @override
  Future<void> health() async {}

  @override
  Future<PaymentOrder> createOrder({
    required String orderId,
    required int rupees,
  }) async {
    createCalls++;
    if (pendingCreate != null) {
      return pendingCreate!.future;
    }
    if (failCreateWith != null) {
      throw failCreateWith!;
    }
    final existing = orders[orderId];
    if (existing != null) return existing;

    final now = clock().millisecondsSinceEpoch;
    final order = PaymentOrder(
      orderId: orderId,
      rupees: rupees,
      amountPaise: rupees * 100 + nextOffsetPaise,
      status: OrderStatus.waiting,
      createdAt: now,
      expiresAt: now + 5 * 60 * 1000,
    );
    orders[orderId] = order;
    return order;
  }

  @override
  Future<PaymentOrder> checkOrder({
    required String orderId,
    bool force = false,
  }) async {
    checkCalls++;
    if (failCheckWith != null) {
      throw failCheckWith!;
    }
    final order = orders[orderId];
    if (order == null) {
      throw const BackendException(BackendErrorType.serverError, 'Order not found');
    }
    return order;
  }

  @override
  Future<PaymentOrder> cancelOrder({required String orderId}) async {
    cancelCalls++;
    final order = orders[orderId];
    if (order == null) {
      throw const BackendException(BackendErrorType.serverError, 'Order not found');
    }
    if (order.isPaid) return order;
    final updated = order.copyWith(status: OrderStatus.cancelled);
    orders[orderId] = updated;
    return updated;
  }

  /// Simulate a confirmed bank email matching this exact order.
  void markPaid(
    String orderId, {
    String payerName = 'Test Payer',
    String bankRef = '123456789012',
    int? paidAtMs,
  }) {
    final existing = orders[orderId]!;
    orders[orderId] = existing.copyWith(
      status: OrderStatus.paid,
      paidAt: paidAtMs ?? clock().millisecondsSinceEpoch,
      payerName: payerName,
      bankRef: bankRef,
    );
  }
}

/// Test-only device effects recorder.
class FakeDeviceEffects implements DeviceEffects {
  int enterQrCalls = 0;
  int exitQrCalls = 0;
  int successFeedbackCalls = 0;

  @override
  Future<void> enterQrDisplayMode() async {
    enterQrCalls++;
  }

  @override
  Future<void> exitQrDisplayMode() async {
    exitQrCalls++;
  }

  @override
  Future<void> playPaymentSuccessFeedback() async {
    successFeedbackCalls++;
  }
}

/// In-memory database fake for widget tests (avoids FakeAsync vs FFI isolate deadlock).
/// Real SQLite behavior and 30-day boundary deletion are tested in database_retention_test.dart.
class InMemoryPaymentDatabase extends PaymentDatabase {
  final Map<String, PaymentOrder> _rows = {};

  @override
  Future<void> upsertOrder(PaymentOrder order) async {
    _rows[order.orderId] = order;
  }

  @override
  Future<PaymentOrder?> getOrderById(String orderId) async => _rows[orderId];

  @override
  Future<List<PaymentOrder>> getRecentOrders({int limit = 200}) async {
    final list = _rows.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(limit).toList();
  }

  @override
  Future<PaymentOrder?> getLatestWaitingOrder() async {
    final waiting = _rows.values.where((o) => o.isWaiting).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return waiting.isEmpty ? null : waiting.first;
  }

  @override
  Future<List<PaymentOrder>> getOrdersForLateCheck({required int nowMs}) async {
    final cutoff = nowMs - 30 * 60 * 1000;
    final list = _rows.values
        .where((o) => o.isWaiting && o.createdAt >= cutoff)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<int> pruneOlderThan30Days({required int nowMs}) async {
    final cutoff = nowMs - PaymentDatabase.retentionMs;
    final toRemove = _rows.values
        .where((o) => o.createdAt < cutoff)
        .map((o) => o.orderId)
        .toList();
    for (final id in toRemove) {
      _rows.remove(id);
    }
    return toRemove.length;
  }

  @override
  Future<void> close() async {}
}
