import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kt_pay/models/payment_order.dart';
import 'package:kt_pay/screens/home_screen.dart';
import 'package:kt_pay/screens/intro_screen.dart';
import 'package:kt_pay/state/payment_controller.dart';
import 'package:kt_pay/theme/kt_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

const String _outDir =
    r'C:\Users\kvija\.gemini\antigravity\brain\e9bf8205-5ca1-41ea-8c47-0669c4108c39\scratch';

Future<void> _loadBundledFonts() async {
  final bricolage = FontLoader('BricolageGrotesque')
    ..addFont(rootBundle.load('assets/fonts/BricolageGrotesque-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/BricolageGrotesque-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/BricolageGrotesque-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/BricolageGrotesque-Bold.ttf'));
  final instrument = FontLoader('InstrumentSans')
    ..addFont(rootBundle.load('assets/fonts/InstrumentSans-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/InstrumentSans-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/InstrumentSans-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/InstrumentSans-Bold.ttf'));
  await bricolage.load();
  await instrument.load();
  // Load MaterialIcons font from Flutter SDK so preview screenshots match release rendering.
  final iconFile = File(r'C:\src\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final bytes = await iconFile.readAsBytes();
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await icons.load();
  }
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_outDir/$name.png');
    await file.writeAsBytes(byteData!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('Render KT Pay v2 state screenshots for visual review', (tester) async {
    await _loadBundledFonts();

    const phoneSize = Size(390, 844);
    tester.view.physicalSize = phoneSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime(2026, 12, 23, 14, 15, 0);
    final nowMs = now.millisecondsSinceEpoch;
    final sampleOrders = [
      PaymentOrder(
        orderId: 'p1',
        rupees: 600,
        amountPaise: 60001,
        status: OrderStatus.paid,
        createdAt: nowMs - 8 * 60 * 1000,
        expiresAt: nowMs - 3 * 60 * 1000,
        paidAt: nowMs - 7 * 60 * 1000,
        payerName: 'Ramesh Kumar',
        bankRef: '635712345678',
      ),
      PaymentOrder(
        orderId: 'p2',
        rupees: 1250,
        amountPaise: 125001,
        status: OrderStatus.paid,
        createdAt: nowMs - 45 * 60 * 1000,
        expiresAt: nowMs - 40 * 60 * 1000,
        paidAt: nowMs - 44 * 60 * 1000,
        payerName: 'Senthil Murugan',
        bankRef: '635712349901',
      ),
      PaymentOrder(
        orderId: 'p3',
        rupees: 250,
        amountPaise: 25002,
        status: OrderStatus.waiting,
        createdAt: nowMs - 90 * 60 * 1000,
        expiresAt: nowMs - 85 * 60 * 1000,
      ),
    ];

    Future<void> pumpState(
      String filename,
      PaymentState state, {
      Widget? overrideHome,
    }) async {
      final db = InMemoryPaymentDatabase();
      for (final o in state.recentOrders) {
        await db.upsertOrder(o);
      }
      final backend = FakeBackendClient(clock: () => now);
      final effects = FakeDeviceEffects();
      if (state.activeOrder != null) {
        backend.orders[state.activeOrder!.orderId] = state.activeOrder!;
      }

      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            paymentDatabaseProvider.overrideWithValue(db),
            paymentBackendProvider.overrideWithValue(backend),
            deviceEffectsProvider.overrideWithValue(effects),
            clockProvider.overrideWithValue(() => now),
            if (overrideHome == null)
              paymentControllerProvider.overrideWith(
                () => _SeededController(state),
              ),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: phoneSize,
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: buildKtTheme(),
              home: RepaintBoundary(
                key: key,
                child: overrideHome ?? const HomeScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await _capture(tester, key, filename);
    }

    // 1. Intro
    await pumpState(
      'v2_01_intro',
      const PaymentState(initialized: true),
      overrideHome: const IntroScreen(),
    );

    // 2. Home / Amount entered
    await pumpState(
      'v2_02_home_amount',
      PaymentState(
        initialized: true,
        stage: StageKind.amount,
        amountInput: '250',
        recentOrders: sampleOrders,
      ),
    );

    // 3. QR Moment
    final qrOrder = PaymentOrder(
      orderId: 'ab12cd34-5678-90ef-ghij-klmnopqrstuv',
      rupees: 250,
      amountPaise: 25001,
      status: OrderStatus.waiting,
      createdAt: nowMs - 40 * 1000,
      expiresAt: nowMs + 260 * 1000,
    );
    await pumpState(
      'v2_03_qr_waiting',
      PaymentState(
        initialized: true,
        stage: StageKind.qrWaiting,
        activeOrder: qrOrder,
        secondsRemaining: 260,
        recentOrders: sampleOrders,
      ),
    );

    // 4. Success / Received
    final paidOrder = qrOrder.copyWith(
      status: OrderStatus.paid,
      paidAt: nowMs,
      payerName: 'Arun Prakash',
      bankRef: '635788991122',
    );
    await pumpState(
      'v2_04_received',
      PaymentState(
        initialized: true,
        stage: StageKind.success,
        activeOrder: paidOrder,
        recentOrders: [paidOrder, ...sampleOrders],
      ),
    );

    // 5. Not confirmed yet
    await pumpState(
      'v2_05_not_confirmed',
      PaymentState(
        initialized: true,
        stage: StageKind.notConfirmed,
        activeOrder: qrOrder,
        secondsRemaining: 0,
        recentOrders: sampleOrders,
      ),
    );

    // 6. Offline / error
    await pumpState(
      'v2_06_offline',
      PaymentState(
        initialized: true,
        stage: StageKind.error,
        errorIsOffline: true,
        isOffline: true,
        errorMessage: 'Check your mobile data or Wi-Fi and try again.',
        recentOrders: sampleOrders,
      ),
    );
  });
}

class _SeededController extends PaymentController {
  _SeededController(this._seed);
  final PaymentState _seed;

  @override
  PaymentState build() {
    ref.onDispose(() {});
    return _seed;
  }

  @override
  Future<void> warmUpHealth() async {}

  @override
  Future<void> pruneOldRecords() async {}
}
