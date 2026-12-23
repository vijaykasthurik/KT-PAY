import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import '../core/money.dart';
import '../data/backend_client.dart';
import '../data/device_effects.dart';
import '../data/payment_database.dart';
import '../models/payment_order.dart';
import '../strings.dart';

enum StageKind {
  amount,
  creating,
  qrWaiting,
  success,
  notConfirmed,
  error,
}

class PaymentState {
  const PaymentState({
    this.stage = StageKind.amount,
    this.amountInput = '',
    this.activeOrder,
    this.secondsRemaining = 300,
    this.isCancelling = false,
    this.isCheckingNow = false,
    this.errorIsOffline = false,
    this.errorMessage = '',
    this.pendingRupeesForRetry,
    this.recentOrders = const [],
    this.lateBannerMessage,
    this.initialized = false,
    this.isOffline = false,
    this.lastConfirmedOrderId,
  });

  final StageKind stage;
  final String amountInput;
  final PaymentOrder? activeOrder;
  final int secondsRemaining;
  final bool isCancelling;
  final bool isCheckingNow;
  final bool errorIsOffline;
  final String errorMessage;
  final int? pendingRupeesForRetry;
  final List<PaymentOrder> recentOrders;
  final String? lateBannerMessage;
  final bool initialized;
  final bool isOffline;
  final String? lastConfirmedOrderId;

  bool get hasActiveWaitingPayment =>
      stage == StageKind.qrWaiting || stage == StageKind.notConfirmed;

  int? get parsedRupees => Money.parseWholeRupees(amountInput);
  bool get isAmountValid => parsedRupees != null;

  /// Confirmed orders from today (local calendar date).
  ({int totalPaise, int count}) get todayConfirmedSummary {
    final now = DateTime.now();
    var total = 0;
    var count = 0;
    for (final order in recentOrders) {
      if (!order.isPaid) continue;
      final ts = DateTime.fromMillisecondsSinceEpoch(
        order.paidAt ?? order.createdAt,
      );
      if (ts.year == now.year && ts.month == now.month && ts.day == now.day) {
        total += order.amountPaise;
        count++;
      }
    }
    return (totalPaise: total, count: count);
  }

  PaymentState copyWith({
    StageKind? stage,
    String? amountInput,
    PaymentOrder? activeOrder,
    bool clearActiveOrder = false,
    int? secondsRemaining,
    bool? isCancelling,
    bool? isCheckingNow,
    bool? errorIsOffline,
    String? errorMessage,
    int? pendingRupeesForRetry,
    bool clearPendingRetry = false,
    List<PaymentOrder>? recentOrders,
    String? lateBannerMessage,
    bool clearLateBanner = false,
    bool? initialized,
    bool? isOffline,
    String? lastConfirmedOrderId,
    bool clearLastConfirmed = false,
  }) {
    return PaymentState(
      stage: stage ?? this.stage,
      amountInput: amountInput ?? this.amountInput,
      activeOrder: clearActiveOrder ? null : (activeOrder ?? this.activeOrder),
      secondsRemaining: secondsRemaining ?? this.secondsRemaining,
      isCancelling: isCancelling ?? this.isCancelling,
      isCheckingNow: isCheckingNow ?? this.isCheckingNow,
      errorIsOffline: errorIsOffline ?? this.errorIsOffline,
      errorMessage: errorMessage ?? this.errorMessage,
      pendingRupeesForRetry: clearPendingRetry
          ? null
          : (pendingRupeesForRetry ?? this.pendingRupeesForRetry),
      recentOrders: recentOrders ?? this.recentOrders,
      lateBannerMessage: clearLateBanner
          ? null
          : (lateBannerMessage ?? this.lateBannerMessage),
      initialized: initialized ?? this.initialized,
      isOffline: isOffline ?? this.isOffline,
      lastConfirmedOrderId: clearLastConfirmed
          ? null
          : (lastConfirmedOrderId ?? this.lastConfirmedOrderId),
    );
  }
}

final paymentBackendProvider = Provider<PaymentBackendClient>((ref) {
  return AppsScriptBackendClient(
    backendUrl: AppConfig.backendUrl,
    appKey: AppConfig.appKey,
  );
});

final paymentDatabaseProvider = Provider<PaymentDatabase>((ref) {
  final db = PaymentDatabase();
  ref.onDispose(() {
    db.close();
  });
  return db;
});

final deviceEffectsProvider = Provider<DeviceEffects>((ref) {
  return RealDeviceEffects();
});

final clockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

final paymentControllerProvider =
    NotifierProvider<PaymentController, PaymentState>(PaymentController.new);

class PaymentController extends Notifier<PaymentState> {
  static const Duration activePollInterval = Duration(seconds: 2);
  static const Duration latePollFastInterval = Duration(seconds: 6);
  static const Duration latePollSlowInterval = Duration(seconds: 15);
  static const Duration maxBackoff = Duration(seconds: 4);
  static const Duration lateWindow = Duration(minutes: 30);
  static const Duration successAutoDismiss = Duration(seconds: 4);
  static const Duration dailyPruneInterval = Duration(hours: 24);
  static const Duration keepWarmMinGap = Duration(seconds: 45);

  final Uuid _uuid = const Uuid();

  Timer? _countdownTimer;
  Timer? _pollTimer;
  Timer? _latePollTimer;
  Timer? _successTimer;
  Timer? _dailyPruneTimer;
  Timer? _bannerTimer;

  bool _isCheckInFlight = false;
  bool _isInForeground = true;
  bool _disposed = false;
  int _consecutivePollErrors = 0;
  int _lastKeepWarmMs = 0;

  late PaymentBackendClient _backend;
  late PaymentDatabase _db;
  late DeviceEffects _effects;
  late DateTime Function() _clock;
  int _nowMs() => _clock().millisecondsSinceEpoch;

  @override
  PaymentState build() {
    _backend = ref.read(paymentBackendProvider);
    _db = ref.read(paymentDatabaseProvider);
    _effects = ref.read(deviceEffectsProvider);
    _clock = ref.read(clockProvider);
    _disposed = false;
    ref.onDispose(_cleanup);
    _scheduleDailyPrune();
    Future<void>.microtask(_initialize);
    return const PaymentState();
  }

  void _cleanup() {
    _disposed = true;
    _cancelAllTimers();
    _effects.exitQrDisplayMode();
  }

  void _cancelAllTimers() {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    _latePollTimer?.cancel();
    _successTimer?.cancel();
    _dailyPruneTimer?.cancel();
    _bannerTimer?.cancel();
  }

  Future<void> _initialize() async {
    if (_disposed) return;
    await pruneOldRecords();
    final orders = await _db.getRecentOrders();
    final waiting = await _db.getLatestWaitingOrder();
    if (_disposed) return;

    state = state.copyWith(recentOrders: orders, initialized: true);

    if (waiting != null) {
      final now = _nowMs();
      final lateEnd = waiting.createdAt + lateWindow.inMilliseconds;
      if (now < waiting.expiresAt) {
        // Restore active QR / Waiting state.
        final remaining = ((waiting.expiresAt - now) / 1000).ceil();
        state = state.copyWith(
          stage: StageKind.qrWaiting,
          activeOrder: waiting,
          secondsRemaining: math.max(1, remaining),
        );
        await _effects.enterQrDisplayMode();
        _startCountdown();
        _scheduleNextActivePoll(immediate: true);
      } else if (now < lateEnd) {
        // Countdown already ended, but still within 30-min late confirmation window.
        state = state.copyWith(
          stage: StageKind.notConfirmed,
          activeOrder: waiting,
          secondsRemaining: 0,
        );
        _startLatePolling(immediate: true);
      } else {
        // Older than 30 min without confirmation — keep visible in history, start on Amount.
        _ensureLatePollingIfNeeded();
      }
    }
  }

  /// Fire one non-blocking health call during the intro to warm the backend
  /// and detect offline state. Never delays the intro.
  Future<void> warmUpHealth() async {
    try {
      await _backend.health();
      if (!_disposed && state.isOffline) {
        state = state.copyWith(isOffline: false);
      }
    } on BackendException catch (e) {
      if (!_disposed && e.isOffline) {
        state = state.copyWith(isOffline: true);
      }
    } catch (_) {
      // Ignore silent warmup failures.
    }
  }

  Future<void> pruneOldRecords() async {
    try {
      await _db.pruneOlderThan30Days(nowMs: _nowMs());
      if (!_disposed && state.initialized) {
        final orders = await _db.getRecentOrders();
        if (!_disposed) {
          state = state.copyWith(recentOrders: orders);
        }
      }
    } catch (_) {
      // Never block UI if prune fails transiently.
    }
  }

  void _scheduleDailyPrune() {
    _dailyPruneTimer?.cancel();
    _dailyPruneTimer = Timer.periodic(dailyPruneInterval, (_) {
      pruneOldRecords();
    });
  }

  /// Lightweight keep-warm ping when user starts typing an amount or app resumes,
  /// throttled to at most once every 45s. Keeps Google Apps Script hot so Create QR
  /// and Received checks never suffer cold-start sleep.
  void _keepServerWarm() {
    final now = _nowMs();
    if (now - _lastKeepWarmMs < keepWarmMinGap.inMilliseconds) return;
    _lastKeepWarmMs = now;
    unawaited(
      _backend.ping().then((_) {
        if (!_disposed && state.isOffline) {
          state = state.copyWith(isOffline: false);
        }
      }).catchError((_) {}),
    );
  }

  void setAmountInput(String raw) {
    // Allow only whole digits, max 6 digits (1,00,000).
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final trimmed = digits.replaceFirst(RegExp(r'^0+'), '');
    final capped = trimmed.length > 6 ? trimmed.substring(0, 6) : trimmed;
    if (capped.isNotEmpty) {
      _keepServerWarm();
    }
    if (capped == state.amountInput) return;
    state = state.copyWith(amountInput: capped);
  }

  void setQuickAmount(int rupees) {
    if (rupees < Money.minRupees || rupees > Money.maxRupees) return;
    _keepServerWarm();
    state = state.copyWith(amountInput: rupees.toString());
  }

  Future<void> showQr() async {
    final rupees = state.parsedRupees;
    if (rupees == null) return;
    await _createOrderForRupees(rupees);
  }

  Future<void> retryCreateOrder() async {
    final rupees = state.pendingRupeesForRetry ?? state.parsedRupees;
    if (rupees == null) {
      resetToAmount();
      return;
    }
    await _createOrderForRupees(rupees);
  }

  Future<void> _createOrderForRupees(int rupees) async {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _successTimer?.cancel();

    state = state.copyWith(
      stage: StageKind.creating,
      errorMessage: '',
      errorIsOffline: false,
      pendingRupeesForRetry: rupees,
    );

    final orderId = _uuid.v4();
    try {
      final order = await _backend.createOrder(
        orderId: orderId,
        rupees: rupees,
      );
      if (_disposed) return;

      await _db.upsertOrder(order);
      final orders = await _db.getRecentOrders();
      if (_disposed) return;

      final now = _nowMs();
      final remaining = math.max(1, ((order.expiresAt - now) / 1000).ceil());
      _consecutivePollErrors = 0;

      state = state.copyWith(
        stage: StageKind.qrWaiting,
        activeOrder: order,
        secondsRemaining: remaining,
        recentOrders: orders,
        clearPendingRetry: true,
        isOffline: false,
      );

      await _effects.enterQrDisplayMode();
      _startCountdown();
      _scheduleNextActivePoll(immediate: false);
    } on BackendException catch (e) {
      if (_disposed) return;
      await _effects.exitQrDisplayMode();
      state = state.copyWith(
        stage: StageKind.error,
        errorIsOffline: e.isOffline,
        errorMessage: e.isOffline ? AppStrings.offlineMessage : e.message,
        isOffline: e.isOffline ? true : state.isOffline,
      );
    } catch (_) {
      if (_disposed) return;
      await _effects.exitQrDisplayMode();
      state = state.copyWith(
        stage: StageKind.error,
        errorIsOffline: false,
        errorMessage: AppStrings.serverErrorDefault,
      );
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || state.stage != StageKind.qrWaiting) {
        _countdownTimer?.cancel();
        return;
      }
      final order = state.activeOrder;
      if (order == null) {
        _countdownTimer?.cancel();
        return;
      }
      final remaining = ((order.expiresAt - _nowMs()) / 1000).ceil();
      if (remaining <= 0) {
        _countdownTimer?.cancel();
        _pollTimer?.cancel();
        _effects.exitQrDisplayMode();
        state = state.copyWith(
          stage: StageKind.notConfirmed,
          secondsRemaining: 0,
        );
        _startLatePolling(immediate: true);
      } else if (remaining != state.secondsRemaining) {
        state = state.copyWith(secondsRemaining: remaining);
      }
    });
  }

  void _scheduleNextActivePoll({required bool immediate}) {
    _pollTimer?.cancel();
    if (_disposed || !_isInForeground || state.stage != StageKind.qrWaiting) {
      return;
    }
    final delay = immediate ? Duration.zero : _computeActivePollDelay();
    _pollTimer = Timer(delay, () async {
      await _checkActiveOrder();
      if (!_disposed && _isInForeground && state.stage == StageKind.qrWaiting) {
        _scheduleNextActivePoll(immediate: false);
      }
    });
  }

  Duration _computeActivePollDelay() {
    if (_consecutivePollErrors <= 0) return activePollInterval;
    final ms = math.min(
      maxBackoff.inMilliseconds,
      activePollInterval.inMilliseconds * (1 << math.min(_consecutivePollErrors, 3)),
    );
    return Duration(milliseconds: ms);
  }

  Future<void> _checkActiveOrder({
    bool manual = false,
    bool forceCheck = false,
  }) async {
    final order = state.activeOrder;
    if (order == null || _isCheckInFlight || _disposed) return;

    _isCheckInFlight = true;
    if (manual) {
      state = state.copyWith(isCheckingNow: true);
    }

    try {
      final updated = await _backend.checkOrder(
        orderId: order.orderId,
        force: manual || forceCheck,
      );
      _consecutivePollErrors = 0;
      if (_disposed) return;

      await _db.upsertOrder(updated);
      final orders = await _db.getRecentOrders();
      if (_disposed) return;

      // Ignore if user already moved to a different order.
      if (state.activeOrder?.orderId != order.orderId) {
        state = state.copyWith(recentOrders: orders);
        return;
      }

      if (updated.isPaid) {
        await _handleConfirmedOrder(updated, orders, isLate: false);
      } else {
        state = state.copyWith(
          activeOrder: updated,
          recentOrders: orders,
          isCheckingNow: false,
          isOffline: false,
        );
      }
    } on BackendException catch (e) {
      _consecutivePollErrors++;
      if (!_disposed) {
        state = state.copyWith(
          isCheckingNow: false,
          isOffline: e.isOffline ? true : state.isOffline,
        );
      }
    } catch (_) {
      _consecutivePollErrors++;
      if (!_disposed && manual) {
        state = state.copyWith(isCheckingNow: false);
      }
    } finally {
      _isCheckInFlight = false;
      if (!_disposed && state.isCheckingNow) {
        state = state.copyWith(isCheckingNow: false);
      }
    }
  }

  Future<void> _handleConfirmedOrder(
    PaymentOrder paidOrder,
    List<PaymentOrder> orders, {
    required bool isLate,
  }) async {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    await _effects.exitQrDisplayMode();

    state = state.copyWith(
      stage: StageKind.success,
      activeOrder: paidOrder,
      recentOrders: orders,
      isCheckingNow: false,
      isCancelling: false,
      isOffline: false,
      lastConfirmedOrderId: paidOrder.orderId,
      lateBannerMessage: isLate
          ? AppStrings.latePaymentConfirmed(Money.formatPaise(paidOrder.amountPaise))
          : null,
    );

    unawaited(_effects.playPaymentSuccessFeedback());

    _successTimer?.cancel();
    _successTimer = Timer(successAutoDismiss, () {
      if (!_disposed && state.stage == StageKind.success) {
        resetToAmount();
      }
    });
  }

  Future<void> checkAgain() async {
    await _checkActiveOrder(manual: true);
  }

  Future<void> cancelActiveOrder() async {
    final order = state.activeOrder;
    if (order == null || state.isCancelling) return;

    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    state = state.copyWith(isCancelling: true);

    try {
      final updated = await _backend.cancelOrder(orderId: order.orderId);
      if (_disposed) return;
      await _db.upsertOrder(updated);
      final orders = await _db.getRecentOrders();
      if (_disposed) return;

      if (updated.isPaid) {
        // Payment arrived right as cancel happened — never hide money!
        await _handleConfirmedOrder(updated, orders, isLate: false);
        return;
      }

      await _effects.exitQrDisplayMode();
      state = state.copyWith(
        stage: StageKind.amount,
        amountInput: '',
        clearActiveOrder: true,
        isCancelling: false,
        recentOrders: orders,
      );
    } catch (_) {
      // Mark cancelled locally only after leaving QR mode; backend keeps watching late payments.
      await _effects.exitQrDisplayMode();
      final cancelled = order.copyWith(status: OrderStatus.cancelled);
      await _db.upsertOrder(cancelled);
      final orders = await _db.getRecentOrders();
      if (_disposed) return;
      state = state.copyWith(
        stage: StageKind.amount,
        amountInput: '',
        clearActiveOrder: true,
        isCancelling: false,
        recentOrders: orders,
      );
    }
  }

  void resetToAmount() {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    _successTimer?.cancel();
    _effects.exitQrDisplayMode();

    state = state.copyWith(
      stage: StageKind.amount,
      amountInput: '',
      clearActiveOrder: true,
      isCancelling: false,
      isCheckingNow: false,
      errorMessage: '',
      errorIsOffline: false,
      clearPendingRetry: true,
    );

    _ensureLatePollingIfNeeded();
  }

  void dismissLateBanner() {
    _bannerTimer?.cancel();
    state = state.copyWith(clearLateBanner: true);
  }

  void _startLatePolling({required bool immediate}) {
    _latePollTimer?.cancel();
    if (_disposed || !_isInForeground) return;
    final now = _nowMs();
    final active = state.activeOrder;
    final ageMs = active != null ? now - active.createdAt : 0;
    final interval = ageMs < 15 * 60 * 1000
        ? latePollFastInterval
        : latePollSlowInterval;
    final delay = immediate ? Duration.zero : interval;
    _latePollTimer = Timer(delay, () async {
      await _runLateChecks();
      if (!_disposed && _isInForeground) {
        final remaining = await _db.getOrdersForLateCheck(nowMs: _nowMs());
        if (remaining.isNotEmpty) {
          _startLatePolling(immediate: false);
        }
      }
    });
  }

  Future<void> _ensureLatePollingIfNeeded() async {
    final waiting = await _db.getOrdersForLateCheck(nowMs: _nowMs());
    if (waiting.isNotEmpty && _isInForeground && !_disposed) {
      _startLatePolling(immediate: false);
    }
  }

  Future<void> _runLateChecks() async {
    if (_isCheckInFlight || _disposed) return;
    final now = _nowMs();
    final pending = await _db.getOrdersForLateCheck(nowMs: now);
    if (pending.isEmpty) {
      _latePollTimer?.cancel();
      return;
    }

    _isCheckInFlight = true;
    try {
      for (final order in pending) {
        if (_disposed || !_isInForeground) break;
        if (now - order.createdAt > lateWindow.inMilliseconds) continue;
        try {
          final updated = await _backend.checkOrder(orderId: order.orderId);
          if (updated.isPaid) {
            await _db.upsertOrder(updated);
            final orders = await _db.getRecentOrders();
            if (_disposed) return;

            if (state.stage == StageKind.notConfirmed &&
                state.activeOrder?.orderId == updated.orderId) {
              await _handleConfirmedOrder(updated, orders, isLate: true);
            } else {
              // Late payment confirmed while user is already on Amount/other screen.
              final formatted = Money.formatPaise(updated.amountPaise);
              state = state.copyWith(
                recentOrders: orders,
                lateBannerMessage: AppStrings.latePaymentConfirmed(formatted),
              );
              unawaited(_effects.playPaymentSuccessFeedback());
              _bannerTimer?.cancel();
              _bannerTimer = Timer(const Duration(seconds: 6), () {
                if (!_disposed) {
                  state = state.copyWith(clearLateBanner: true);
                }
              });
            }
          }
        } catch (_) {
          // Ignore transient errors during background late checks.
        }
      }
    } finally {
      _isCheckInFlight = false;
    }
  }

  void onAppPaused() {
    _isInForeground = false;
    _pollTimer?.cancel();
    _latePollTimer?.cancel();
    if (state.stage == StageKind.qrWaiting) {
      _effects.exitQrDisplayMode();
    }
  }

  void onAppResumed() {
    _isInForeground = true;
    pruneOldRecords();

    if (state.stage == StageKind.qrWaiting) {
      final order = state.activeOrder;
      if (order != null) {
        final remaining = ((order.expiresAt - _nowMs()) / 1000).ceil();
        if (remaining <= 0) {
          _countdownTimer?.cancel();
          _pollTimer?.cancel();
          state = state.copyWith(
            stage: StageKind.notConfirmed,
            secondsRemaining: 0,
          );
          _startLatePolling(immediate: true);
          return;
        }
        state = state.copyWith(secondsRemaining: remaining);
        _effects.enterQrDisplayMode();
        _startCountdown();
        // Force immediate fresh Gmail check on return from GPay/PhonePe/unlock.
        unawaited(_checkActiveOrder(manual: false, forceCheck: true));
        _scheduleNextActivePoll(immediate: false);
      }
    } else if (state.stage == StageKind.notConfirmed) {
      _startLatePolling(immediate: true);
    } else {
      _keepServerWarm();
      _ensureLatePollingIfNeeded();
    }
  }
}
