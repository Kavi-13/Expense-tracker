import 'package:budget_tracker/app.dart';
import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/controllers/nav_controller.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/fixtures.dart';

Future<AppController> _seededApp() async {
  final repo = MemoryRepository();
  await repo.saveEntries(
    [...SampleMonth.entries(), ...SampleMonth.ledgerEntries()],
    newPeople: const [Person(name: 'Ravi Kumar')], // gets id 1, as the fixtures expect
  );
  for (final d in SampleMonth.noSpend()) {
    await repo.setNoSpend(d, true);
  }
  for (final b in SampleMonth.budgets.entries) {
    await repo.setBudget(b.key, b.value);
  }
  await repo.setInt(SettingKeys.investGoal, rs(10000));
  final app = AppController(repo, clock: () => DateTime(2026, 11, 24));
  await app.load();
  return app;
}

/// Same provider tree as main.dart, with an in-memory repository.
Widget _shell(AppController app) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: app),
        ChangeNotifierProvider(create: (_) => NavController()),
      ],
      child: const BudgetApp(),
    );

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    // A common Android phone: 412 × 915 logical pixels. (The test font draws every
    // glyph as a full square, ~1.6× wider than the app font, so narrower sizes
    // report overflows that don't happen on a device.)
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1236, 2745)
      ..devicePixelRatio = 3;
  });
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.views.first
    ..resetPhysicalSize()
    ..resetDevicePixelRatio());

  Finder tab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  testWidgets('every tab renders and quick entry opens and closes', (tester) async {
    final app = await _seededApp();
    await tester.pumpWidget(_shell(app));
    await tester.pumpAndSettle();
    expect(find.text('Safe to spend'), findsOneWidget);

    for (final label in ['Dashboard', 'Insights', 'Budgets', 'Invest', 'Home']) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'tab $label');
    }

    await tester.tap(find.byTooltip('Quick entry for today'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget); // the 24th already has an entry
    expect(find.text('Expenses'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Expenses'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Today from an earlier month switches back so today\'s entries show', (tester) async {
    final app = await _seededApp();
    await tester.pumpWidget(_shell(app));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(app.month, DateTime(2026, 10));
    expect(find.text('October 2026'), findsOneWidget);

    await tester.tap(find.byTooltip('Quick entry for today'));
    await tester.pumpAndSettle();
    expect(app.month, DateTime(2026, 11));
    expect(find.text('Saved'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
