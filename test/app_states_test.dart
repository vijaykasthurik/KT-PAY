import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kt_pay/data/backend_client.dart';
import 'package:kt_pay/data/payment_database.dart';
import 'package:kt_pay/models/payment_order.dart';
import 'package:kt_pay/screens/home_screen.dart';
import 'package:kt_pay/screens/intro_screen.dart';
import 'package:kt_pay/state/payment_controller.dart';
import 'package:kt_pay/strings.dart';
import 'package:kt_pay/theme/kt_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

void main() {
  (PaymentDatabase, FakeBackendClient, FakeDeviceEffects) createHarness({
    required DateTime Function() clock,
  }) {
    return (
      InMemoryPaymentDatabase(),
      FakeBackendClient(clock: clock),
      FakeDeviceEffects(),
    );
  }

  Widget buildApp({
    required WidgetTester tester,
    required PaymentDatabase db,
    required FakeBackendClient backend,
    required FakeDeviceEffects effects,
    required DateTime Function() clock,
    double textScale = 1.0,
    Size size = const Size(360, 780),
    Widget home = const HomeScreen(),
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    return ProviderScope(
      overrides: [
        paymentDatabaseProvider.overrideWithValue(db),
        paymentBackendProvider.overrideWithValue(backend),
        deviceEffectsProvider.overrideWithValue(effects),
        clockProvider.overrideWithValue(clock),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          theme: buildKtTheme(),
          home: home,
        ),
      ),
    );
  }

  testWidgets('Full happy path: Amount -> Creating -> QR -> Received (only on PAID)', (tester) async {
    var now = DateTime(2026, 12, 23, 12, 0, 0);
    final (db, backend, effects) = createHarness(clock: () => now);

    await tester.pumpWidget(buildApp(
      tester: tester,
      db: db,
      backend: backend,
      effects: effects,
      clock: () => now,
      textScale: 1.3,
      size: const Size(360, 780),
    ));
    await tester.pumpAndSettle();

    // Empty state + Create QR disabled
    expect(find.text(AppStrings.emptyHistoryTitle), findsOneWidget);
    final buttonBefore = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, AppStrings.createQrButton),
    );
    expect(buttonBefore.onPressed, isNull);

    // Quick amount ₹200
    await tester.tap(find.text('₹200'));
    await tester.pump();

    // Creating state
    backend.pendingCreate = Completer<PaymentOrder>();
    await tester.tap(find.widgetWithText(ElevatedButton, AppStrings.createQrButton));
    await tester.pump();
    expect(find.text(AppStrings.creatingQr), findsOneWidget);

    // QR Moment
    final created = PaymentOrder(
      orderId: 'order-200-test',
      rupees: 200,
      amountPaise: 20001,
      status: OrderStatus.waiting,
      createdAt: now.millisecondsSinceEpoch,
      expiresAt: now.millisecondsSinceEpoch + 5 * 60 * 1000,
    );
    backend.orders[created.orderId] = created;
    backend.pendingCreate!.complete(created);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(AppStrings.waitingForPayment), findsOneWidget);
    expect(effects.enterQrCalls, 1);

    // Still WAITING must NOT show success
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(AppStrings.receivedLabel), findsNothing);
    expect(find.text(AppStrings.waitingForPayment), findsOneWidget);

    // Backend marks PAID -> Received moment confirms within 2s
    backend.markPaid(
      created.orderId,
      payerName: 'Mr Test Payer',
      bankRef: '123456789012',
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(AppStrings.receivedLabel), findsWidgets);
    expect(find.text('Mr Test Payer'), findsWidgets);
    expect(effects.exitQrCalls, greaterThanOrEqualTo(1));
    expect(effects.successFeedbackCalls, 1);

    // Tap to return to Amount stage
    await tester.tap(find.text(AppStrings.tapToContinue));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.enterAmountLabel), findsOneWidget);

    // No overflow at 360dp & 1.3x font scale
    expect(tester.takeException(), isNull);
  });

  testWidgets('Offline and server error states show Retry and never show a QR', (tester) async {
    var now = DateTime(2026, 12, 23, 12, 0, 0);
    final (db, backend, effects) = createHarness(clock: () => now);

    backend.failCreateWith = const BackendException(
      BackendErrorType.offline,
      'No internet connection.',
    );

    await tester.pumpWidget(buildApp(
      tester: tester,
      db: db,
      backend: backend,
      effects: effects,
      clock: () => now,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('₹100'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, AppStrings.createQrButton));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.offlineTitle), findsOneWidget);
    expect(find.text(AppStrings.offlineBadge), findsOneWidget);
    expect(find.text(AppStrings.waitingForPayment), findsNothing);
    expect(find.text(AppStrings.retryButton), findsOneWidget);

    backend.failCreateWith = null;
    await tester.tap(find.widgetWithText(ElevatedButton, AppStrings.retryButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(AppStrings.waitingForPayment), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Not confirmed state uses amber copy and never says "Failed"', (tester) async {
    var now = DateTime(2026, 12, 23, 12, 0, 0);
    final (db, backend, effects) = createHarness(clock: () => now);

    final expiredOrder = PaymentOrder(
      orderId: 'expired-waiting-1',
      rupees: 250,
      amountPaise: 25001,
      status: OrderStatus.waiting,
      createdAt: now.millisecondsSinceEpoch - 6 * 60 * 1000,
      expiresAt: now.millisecondsSinceEpoch - 1 * 60 * 1000,
    );
    await db.upsertOrder(expiredOrder);
    backend.orders[expiredOrder.orderId] = expiredOrder;

    await tester.pumpWidget(buildApp(
      tester: tester,
      db: db,
      backend: backend,
      effects: effects,
      clock: () => now,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text(AppStrings.notConfirmedMessage), findsOneWidget);
    expect(find.textContaining('Failed'), findsNothing);
    expect(find.text(AppStrings.checkAgainButton), findsOneWidget);
    expect(find.text(AppStrings.newPaymentButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('App restart while waiting restores QR and skips intro', (tester) async {
    var now = DateTime(2026, 12, 23, 12, 0, 0);
    final (db, backend, effects) = createHarness(clock: () => now);

    final activeOrder = PaymentOrder(
      orderId: 'restore-order-1',
      rupees: 500,
      amountPaise: 50001,
      status: OrderStatus.waiting,
      createdAt: now.millisecondsSinceEpoch - 30 * 1000,
      expiresAt: now.millisecondsSinceEpoch + 270 * 1000,
    );
    await db.upsertOrder(activeOrder);
    backend.orders[activeOrder.orderId] = activeOrder;

    await tester.pumpWidget(buildApp(
      tester: tester,
      db: db,
      backend: backend,
      effects: effects,
      clock: () => now,
      home: const IntroScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(AppStrings.waitingForPayment), findsOneWidget);
    expect(backend.checkCalls, greaterThanOrEqualTo(1));
    expect(effects.enterQrCalls, 1);

    backend.markPaid(activeOrder.orderId, payerName: 'Restart Payer');
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(AppStrings.receivedLabel), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inline expanded row hides missing payer name and UPI reference', (tester) async {
    var now = DateTime(2026, 12, 23, 12, 0, 0);
    final (db, backend, effects) = createHarness(clock: () => now);

    final orderNoMetadata = PaymentOrder(
      orderId: 'no-meta-order',
      rupees: 50,
      amountPaise: 5001,
      status: OrderStatus.paid,
      createdAt: now.millisecondsSinceEpoch - 60000,
      expiresAt: now.millisecondsSinceEpoch + 240000,
      paidAt: now.millisecondsSinceEpoch - 30000,
      payerName: '',
      bankRef: '',
    );
    await db.upsertOrder(orderNoMetadata);

    await tester.pumpWidget(buildApp(
      tester: tester,
      db: db,
      backend: backend,
      effects: effects,
      clock: () => now,
    ));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.customerFallback), findsOneWidget);
    await tester.ensureVisible(find.text(AppStrings.customerFallback));
    await tester.tap(find.text(AppStrings.customerFallback));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.detailsPayer), findsNothing);
    expect(find.text(AppStrings.detailsUpiRef), findsNothing);
    expect(find.text(AppStrings.detailsStatus), findsOneWidget);
    expect(find.text(AppStrings.detailsTime), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Intro screen shows KUMAR TRACTORS and tap skips immediately', (tester) async {
    var now = DateTime(2026, 12, 23, 12, 0, 0);
    final (db, backend, effects) = createHarness(clock: () => now);

    await tester.pumpWidget(buildApp(
      tester: tester,
      db: db,
      backend: backend,
      effects: effects,
      clock: () => now,
      home: const IntroScreen(),
    ));
    await tester.pump();

    expect(find.text(AppStrings.introSubtitle), findsOneWidget);

    await tester.tap(find.byType(IntroScreen));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.enterAmountLabel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
