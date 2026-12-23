import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/payment_order.dart';

/// SQLite storage for KT Pay orders on the device.
/// Automatically supports pruning records older than 30 days based on createdAt.
class PaymentDatabase {
  PaymentDatabase({Database? database}) : _injectedDb = database;

  static const String _dbName = 'kt_pay.db';
  static const int _dbVersion = 1;
  static const String tableOrders = 'orders';
  static const int retentionMs = 30 * 24 * 60 * 60 * 1000; // 30 days in ms

  final Database? _injectedDb;
  Database? _db;

  Future<Database> _getDb() async {
    if (_injectedDb != null) return _injectedDb;
    if (_db != null) return _db!;

    final databasesPath = await getDatabasesPath();
    final path = p.join(databasesPath, _dbName);
    _db = await openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, version) async {
        await createSchema(db);
      },
    );
    return _db!;
  }

  /// Create database schema (exposed for unit tests).
  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableOrders (
        orderId TEXT PRIMARY KEY,
        rupees INTEGER NOT NULL,
        amountPaise INTEGER NOT NULL,
        status TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        expiresAt INTEGER NOT NULL,
        paidAt INTEGER,
        payerName TEXT NOT NULL DEFAULT '',
        bankRef TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_orders_created_at ON $tableOrders (createdAt DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_orders_status ON $tableOrders (status)',
    );
  }

  Future<void> upsertOrder(PaymentOrder order) async {
    final db = await _getDb();
    await db.insert(
      tableOrders,
      order.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<PaymentOrder?> getOrderById(String orderId) async {
    final db = await _getDb();
    final rows = await db.query(
      tableOrders,
      where: 'orderId = ?',
      whereArgs: [orderId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PaymentOrder.fromDbMap(rows.first);
  }

  /// Return all saved orders newest first.
  Future<List<PaymentOrder>> getRecentOrders({int limit = 200}) async {
    final db = await _getDb();
    final rows = await db.query(
      tableOrders,
      orderBy: 'createdAt DESC',
      limit: limit,
    );
    return rows.map(PaymentOrder.fromDbMap).toList();
  }

  /// Return the most recent unfinished (WAITING) order, if any.
  Future<PaymentOrder?> getLatestWaitingOrder() async {
    final db = await _getDb();
    final rows = await db.query(
      tableOrders,
      where: 'status = ?',
      whereArgs: [OrderStatus.waiting],
      orderBy: 'createdAt DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PaymentOrder.fromDbMap(rows.first);
  }

  /// Return orders still within the 30-minute late-check window.
  Future<List<PaymentOrder>> getOrdersForLateCheck({required int nowMs}) async {
    final db = await _getDb();
    final cutoff = nowMs - 30 * 60 * 1000;
    final rows = await db.query(
      tableOrders,
      where: 'status = ? AND createdAt >= ?',
      whereArgs: [OrderStatus.waiting, cutoff],
      orderBy: 'createdAt DESC',
    );
    return rows.map(PaymentOrder.fromDbMap).toList();
  }

  /// Delete orders strictly older than 30 days based on createdAt.
  /// Exact boundary: records with age == 30 days are kept; age > 30 days are deleted.
  Future<int> pruneOlderThan30Days({required int nowMs}) async {
    final db = await _getDb();
    final cutoffMs = nowMs - retentionMs;
    return db.delete(
      tableOrders,
      where: 'createdAt < ?',
      whereArgs: [cutoffMs],
    );
  }

  Future<void> close() async {
    if (_injectedDb != null) return;
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}
