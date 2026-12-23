/// Immutable order status constants matching the Apps Script backend.
class OrderStatus {
  OrderStatus._();

  static const String waiting = 'WAITING';
  static const String paid = 'PAID';
  static const String cancelled = 'CANCELLED';
}

/// Payment order model stored in SQLite and returned by the backend.
class PaymentOrder {
  const PaymentOrder({
    required this.orderId,
    required this.rupees,
    required this.amountPaise,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.paidAt,
    this.payerName = '',
    this.bankRef = '',
  });

  final String orderId;
  final int rupees;
  final int amountPaise;
  final String status;
  final int createdAt; // epoch ms
  final int expiresAt; // epoch ms
  final int? paidAt; // epoch ms
  final String payerName;
  final String bankRef;

  bool get isPaid => status == OrderStatus.paid;
  bool get isWaiting => status == OrderStatus.waiting;
  bool get isCancelled => status == OrderStatus.cancelled;

  PaymentOrder copyWith({
    String? status,
    int? expiresAt,
    int? paidAt,
    String? payerName,
    String? bankRef,
  }) {
    return PaymentOrder(
      orderId: orderId,
      rupees: rupees,
      amountPaise: amountPaise,
      status: status ?? this.status,
      createdAt: createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      paidAt: paidAt ?? this.paidAt,
      payerName: payerName ?? this.payerName,
      bankRef: bankRef ?? this.bankRef,
    );
  }

  factory PaymentOrder.fromJson(Map<String, dynamic> json) {
    final createdAt = (json['createdAt'] as num).toInt();
    final expiresAt = json['expiresAt'] != null
        ? (json['expiresAt'] as num).toInt()
        : createdAt + 5 * 60 * 1000;
    return PaymentOrder(
      orderId: json['orderId'] as String,
      rupees: (json['rupees'] as num).toInt(),
      amountPaise: (json['amountPaise'] as num).toInt(),
      status: json['status'] as String,
      createdAt: createdAt,
      expiresAt: expiresAt,
      paidAt: json['paidAt'] != null ? (json['paidAt'] as num).toInt() : null,
      payerName: (json['payerName'] as String?)?.trim() ?? '',
      bankRef: (json['bankRef'] as String?)?.trim() ?? '',
    );
  }

  factory PaymentOrder.fromDbMap(Map<String, Object?> map) {
    return PaymentOrder(
      orderId: map['orderId'] as String,
      rupees: (map['rupees'] as int),
      amountPaise: (map['amountPaise'] as int),
      status: map['status'] as String,
      createdAt: (map['createdAt'] as int),
      expiresAt: (map['expiresAt'] as int),
      paidAt: map['paidAt'] as int?,
      payerName: (map['payerName'] as String?) ?? '',
      bankRef: (map['bankRef'] as String?) ?? '',
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'orderId': orderId,
      'rupees': rupees,
      'amountPaise': amountPaise,
      'status': status,
      'createdAt': createdAt,
      'expiresAt': expiresAt,
      'paidAt': paidAt,
      'payerName': payerName,
      'bankRef': bankRef,
    };
  }
}
