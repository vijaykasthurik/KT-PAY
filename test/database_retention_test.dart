import 'package:flutter_test/flutter_test.dart';
import 'package:kt_pay/data/payment_database.dart';
import 'package:kt_pay/models/payment_order.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Database rawDb;
  late PaymentDatabase db;

  setUp(() async {
    rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (database, version) => PaymentDatabase.createSchema(database),
      ),
    );
    db = PaymentDatabase(database: rawDb);
  });

  tearDown(() async {
    await rawDb.close();
  });

  test('30-day auto deletion keeps exact boundary and deletes older by 1ms', () async {
    final now = DateTime.utc(2026, 12, 23, 12, 0, 0).millisecondsSinceEpoch;
    const thirtyDaysMs = 30 * 24 * 60 * 60 * 1000;

    final tooOld = PaymentOrder(
      orderId: 'old-by-1ms',
      rupees: 100,
      amountPaise: 10001,
      status: OrderStatus.paid,
      createdAt: now - thirtyDaysMs - 1,
      expiresAt: now - thirtyDaysMs - 1 + 300000,
      paidAt: now - thirtyDaysMs,
      payerName: 'Old Customer',
      bankRef: '111111111111',
    );
    final exactBoundary = PaymentOrder(
      orderId: 'exact-30d',
      rupees: 200,
      amountPaise: 20001,
      status: OrderStatus.paid,
      createdAt: now - thirtyDaysMs,
      expiresAt: now - thirtyDaysMs + 300000,
      paidAt: now - thirtyDaysMs + 10000,
      payerName: 'Boundary Customer',
      bankRef: '222222222222',
    );
    final recent = PaymentOrder(
      orderId: 'recent-order',
      rupees: 50,
      amountPaise: 5001,
      status: OrderStatus.paid,
      createdAt: now - 1000,
      expiresAt: now + 299000,
      paidAt: now,
      payerName: 'Recent Customer',
      bankRef: '333333333333',
    );

    await db.upsertOrder(tooOld);
    await db.upsertOrder(exactBoundary);
    await db.upsertOrder(recent);

    final deleted = await db.pruneOlderThan30Days(nowMs: now);
    expect(deleted, 1);

    final remaining = await db.getRecentOrders();
    expect(remaining.map((o) => o.orderId).toList(), ['recent-order', 'exact-30d']);
    expect(await db.getOrderById('old-by-1ms'), isNull);
  });

  test('getLatestWaitingOrder returns newest waiting order and ignores paid/cancelled', () async {
    final now = 1_700_000_000_000;
    await db.upsertOrder(PaymentOrder(
      orderId: 'w-old',
      rupees: 100,
      amountPaise: 10001,
      status: OrderStatus.waiting,
      createdAt: now - 10000,
      expiresAt: now + 290000,
    ));
    await db.upsertOrder(PaymentOrder(
      orderId: 'w-new',
      rupees: 250,
      amountPaise: 25001,
      status: OrderStatus.waiting,
      createdAt: now - 1000,
      expiresAt: now + 299000,
    ));
    await db.upsertOrder(PaymentOrder(
      orderId: 'paid-newest',
      rupees: 500,
      amountPaise: 50001,
      status: OrderStatus.paid,
      createdAt: now,
      expiresAt: now + 300000,
    ));

    final latest = await db.getLatestWaitingOrder();
    expect(latest?.orderId, 'w-new');
  });
}
