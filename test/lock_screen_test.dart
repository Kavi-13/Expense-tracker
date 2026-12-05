import 'package:budget_tracker/app.dart';
import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/controllers/lock_controller.dart';
import 'package:budget_tracker/controllers/nav_controller.dart';
import 'package:budget_tracker/data/biometric_auth.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/secure_store.dart';
import 'package:budget_tracker/views/lock_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/fixtures.dart';

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1236, 2745)
      ..devicePixelRatio = 3;
  });
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.views.first
    ..resetPhysicalSize()
    ..resetDevicePixelRatio());

  Future<(LockController, Widget)> setup(WidgetTester tester, {bool biometrics = false}) async {
    late LockController lock;
    late AppController app;
    await tester.runAsync(() async {
      final repo = MemoryRepository();
      await seedSample(repo);
      app = AppController(repo, clock: () => DateTime(2026, 11, 24));
      await app.load();
      lock = LockController(MemorySecureStore(), FakeBiometricAuth(), iterations: 10, hashInBackground: false);
      await lock.init();
      await lock.setPin('2580', confirm: '2580');
      if (biometrics) await lock.setBiometricsEnabled(true);
      lock.lock();
    });
    return (
      lock,
      MultiProvider(providers: [
        ChangeNotifierProvider.value(value: app),
        ChangeNotifierProvider(create: (_) => NavController()),
        ChangeNotifierProvider.value(value: lock),
      ], child: const BudgetApp()),
    );
  }

  Future<void> enter(WidgetTester tester, String pin) async {
    for (final d in pin.split('')) {
      await tester.tap(find.bySemanticsLabel(d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('locked: the lock screen covers the app; the right PIN opens it', (tester) async {
    final (lock, app) = await setup(tester);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.text('Safe to spend'), findsNothing, reason: 'app content is not shown');
    expect(find.bySemanticsLabel('Use fingerprint'), findsNothing);

    await enter(tester, '1111');
    expect(find.textContaining('Wrong PIN'), findsOneWidget);
    expect(lock.locked, isTrue);

    await enter(tester, '2580');
    expect(lock.locked, isFalse);
    expect(find.byType(LockScreen), findsNothing);
    expect(find.text('Safe to spend'), findsOneWidget);
  });

  testWidgets('going to the background locks again', (tester) async {
    final (lock, app) = await setup(tester);
    await tester.pumpWidget(app);
    await enter(tester, '2580');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(lock.locked, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
  });

  testWidgets('fingerprint button unlocks', (tester) async {
    final (lock, app) = await setup(tester, biometrics: true);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    if (lock.locked) {
      await tester.tap(find.text('Use fingerprint'));
      await tester.pumpAndSettle();
    }
    expect(lock.locked, isFalse);
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('cooldown message after 5 wrong PINs', (tester) async {
    final (lock, app) = await setup(tester);
    await tester.pumpWidget(app);
    for (var i = 0; i < 5; i++) {
      await enter(tester, '0000');
    }
    expect(lock.coolingDown, isTrue);
    expect(find.textContaining('Too many wrong tries'), findsOneWidget);
    // let the 30 s countdown timer finish so the test ends cleanly
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(seconds: 31));
  });
}
