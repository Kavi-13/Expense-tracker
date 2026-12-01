import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/controllers/nav_controller.dart';
import 'package:budget_tracker/controllers/quick_entry_controller.dart';
import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/insights.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

DateTime clock() => DateTime(2026, 11, 24);

Future<AppController> loaded([MemoryRepository? repo]) async {
  final app = AppController(repo ?? MemoryRepository(), clock: clock);
  await app.load();
  return app;
}

void main() {
  group('AppController', () {
    test('load computes summary for the clock month', () async {
      final repo = MemoryRepository();
      await repo.saveEntries([exp(500, n(3)), inc(1000, n(1)), exp(99, DateTime(2026, 10, 31))]);
      final app = AppController(repo, clock: clock);
      expect(app.loading, isTrue);
      await app.load();
      expect(app.loading, isFalse);
      expect(app.month, DateTime(2026, 11));
      expect(app.summary.isCurrentMonth, isTrue);
      expect(app.summary.spent, rs(500));
      expect(app.summary.income, rs(1000));
      expect(app.trend.length, 6);
      expect(app.trend[4].spent, rs(99));
      expect(app.canGoForward, isFalse);
    });

    test('changeMonth(-1) then canGoForward; cannot go past current month', () async {
      final repo = MemoryRepository();
      await repo.saveEntries([exp(99, DateTime(2026, 10, 31))]);
      final app = await loaded(repo);
      await app.changeMonth(-1);
      expect(app.month, DateTime(2026, 10));
      expect(app.canGoForward, isTrue);
      expect(app.summary.spent, rs(99));
      expect(app.summary.isPastMonth, isTrue);
      await app.changeMonth(1);
      expect(app.month, DateTime(2026, 11));
      expect(app.canGoForward, isFalse);
      var notified = 0;
      app.addListener(() => notified++);
      await app.changeMonth(1);
      expect(app.month, DateTime(2026, 11));
      expect(notified, 0);
    });

    test('changeMonth across a year boundary', () async {
      final app = await loaded();
      await app.changeMonth(-11);
      expect(app.month, DateTime(2025, 12));
      await app.changeMonth(-1);
      expect(app.month, DateTime(2025, 11));
    });

    test('setBudget / setInvestGoal persist and reload', () async {
      final repo = MemoryRepository();
      final app = await loaded(repo);
      await app.setBudget('Outing', rs(2000));
      await app.setInvestGoal(rs(7500));
      expect(app.budgets, {'Outing': rs(2000)});
      expect(app.summary.budgetTotal, rs(2000));
      expect(app.investGoal, rs(7500));
      final fresh = await loaded(repo);
      expect(fresh.budgets, {'Outing': rs(2000)});
      expect(fresh.investGoal, rs(7500));
      expect(await repo.getInt(SettingKeys.investGoal), rs(7500));
      await app.setBudget('Outing', 0);
      expect(app.budgets, isEmpty);
    });

    test('saveEntries clears no-spend for that day', () async {
      final app = await loaded();
      await app.setNoSpend(n(20), true);
      expect(app.isNoSpend(n(20)), isTrue);
      expect(app.summary.noSpendDayList, [20]);
      await app.saveEntries([exp(120, n(20))], []);
      expect(app.isNoSpend(n(20)), isFalse);
      expect(app.entriesOn(n(20)).single.amountPaise, rs(120));
      expect(app.summary.dayState(20).name, 'logged');
    });

    test('deleteEntry reloads', () async {
      final app = await loaded();
      await app.saveEntries([exp(120, n(20))], []);
      await app.deleteEntry(app.entriesOn(n(20)).single.id!);
      expect(app.summary.spent, 0);
    });

    test('ledger and investments load from all time', () async {
      final repo = MemoryRepository();
      await repo.saveEntries([
        e(EntryKind.lent, 3500, DateTime(2025, 1, 17), person: -1),
        inv(1000, DateTime(2024, 3, 1)),
      ], newPeople: [const Person(name: 'Ravi')]);
      final app = await loaded(repo);
      expect(app.people.single.name, 'Ravi');
      expect(app.ledger.totalOwedToYou, rs(3500));
      expect(app.investment.total, rs(1000));
      expect(app.personById(app.people.single.id)!.name, 'Ravi');
    });
  });

  group('QuickEntryController', () {
    late MemoryRepository repo;
    late AppController app;
    late QuickEntryController q;

    setUp(() async {
      repo = MemoryRepository();
      await repo.saveEntries([e(EntryKind.lent, 3500, DateTime(2026, 10, 17), person: -1)],
          newPeople: [const Person(name: 'Ravi Kumar')]);
      app = await loaded(repo);
      q = QuickEntryController(app, DateTime(2026, 11, 24, 18, 30));
    });

    test('starts with one blank row per section; blank rows ignored', () {
      for (final s in EntrySection.values) {
        expect(q.rows[s]!.length, 1);
        expect(q.rows[s]!.single.kind, s.kinds.first);
      }
      q.addRow(EntrySection.expense);
      q.setCategory(EntrySection.expense, 1, 'Outing'); // category alone is still blank
      expect(q.totalCount, 0);
      expect(q.hasErrors, isFalse);
      expect(q.canSave, isFalse);
    });

    test('row errors', () {
      q.setAmount(EntrySection.expense, 0, '100');
      expect(q.rows[EntrySection.expense]![0].error, 'Pick a category');

      q.setAmount(EntrySection.income, 0, 'abc');
      q.setCategory(EntrySection.income, 0, 'Salary');
      expect(q.rows[EntrySection.income]![0].error, 'Enter an amount');

      q.setPerson(EntrySection.receivable, 0, const PersonRef(name: 'Asha'));
      expect(q.rows[EntrySection.receivable]![0].error, 'Enter an amount');

      q.setAmount(EntrySection.payable, 0, '50');
      expect(q.rows[EntrySection.payable]![0].error, 'Pick a person');

      q.setAmount(EntrySection.income, 0, '0');
      expect(q.rows[EntrySection.income]![0].error, 'Enter an amount');
      expect(q.hasErrors, isTrue);
    });

    test('save() with errors returns null and expands error sections', () async {
      q.setAmount(EntrySection.investment, 0, '500');
      q.setAmount(EntrySection.payable, 0, '50');
      expect(q.expanded, {EntrySection.expense});
      final r = await q.save();
      expect(r, isNull);
      expect(q.showErrors, isTrue);
      expect(q.expanded, containsAll([EntrySection.investment, EntrySection.payable]));
      expect(q.expanded.contains(EntrySection.income), isFalse);
      expect(app.summary.entries, isEmpty);
    });

    test('setKind clears fields the new kind does not use', () {
      q.setCategory(EntrySection.income, 0, 'Salary');
      q.setKind(EntrySection.income, 0, EntryKind.repayment);
      expect(q.rows[EntrySection.income]![0].category, isNull);
      q.setPerson(EntrySection.income, 0, const PersonRef(id: 1, name: 'Ravi Kumar'));
      q.setKind(EntrySection.income, 0, EntryKind.income);
      expect(q.rows[EntrySection.income]![0].person, isNull);
    });

    test('same new person in two rows (case-insensitive) creates one person', () async {
      q.setPerson(EntrySection.receivable, 0, const PersonRef(name: 'Asha'));
      q.setAmount(EntrySection.receivable, 0, '300');
      q.addRow(EntrySection.payable);
      q.setKind(EntrySection.payable, 0, EntryKind.borrowed);
      q.setPerson(EntrySection.payable, 0, const PersonRef(name: 'asha'));
      q.setAmount(EntrySection.payable, 0, '200');
      expect(await q.save(), 2);
      final people = await repo.people();
      expect(people.map((p) => p.name), ['Asha', 'Ravi Kumar']);
      final asha = app.ledger.balances.firstWhere((b) => b.person.name == 'Asha');
      expect(asha.owesYou, rs(300));
      expect(asha.youOwe, rs(200));
    });

    test('repayment against an existing person reduces owesYou', () async {
      final ravi = app.people.single;
      expect(app.ledger.of(ravi.id)!.owesYou, rs(3500));
      expect(q.openReceivable(PersonRef(id: ravi.id, name: ravi.name)), rs(3500));
      q.setKind(EntrySection.income, 0, EntryKind.repayment);
      q.setPerson(EntrySection.income, 0, PersonRef(id: ravi.id, name: ravi.name));
      q.setAmount(EntrySection.income, 0, '2000');
      expect(await q.save(), 1);
      expect(app.ledger.of(ravi.id)!.owesYou, rs(1500));
      expect(app.summary.income, 0, reason: 'repayment is not income');
      expect((await repo.people()).length, 1);
    });

    test('totals per section, save, rows reset', () async {
      q.setCategory(EntrySection.expense, 0, 'Outing');
      q.setAmount(EntrySection.expense, 0, '1,250.5');
      q.addRow(EntrySection.expense);
      q.setCategory(EntrySection.expense, 1, 'Transport');
      q.setAmount(EntrySection.expense, 1, '100');
      q.addRow(EntrySection.expense); // blank
      q.setCategory(EntrySection.investment, 0, 'Stocks');
      q.setAmount(EntrySection.investment, 0, '500');

      expect(q.sectionTotal(EntrySection.expense), 135050);
      expect(q.filledCount(EntrySection.expense), 2);
      expect(q.sectionTotal(EntrySection.investment), rs(500));
      expect(q.sectionTotal(EntrySection.income), 0);
      expect(q.totalCount, 3);
      expect(q.canSave, isTrue);

      expect(await q.save(), 3);
      expect(q.saving, isFalse);
      expect(q.showErrors, isFalse);
      for (final s in EntrySection.values) {
        expect(q.rows[s]!.length, 1);
        expect(q.rows[s]!.single.isBlank, isTrue);
      }
      expect(q.totalCount, 0);
      expect(app.summary.spent, 135050);
      expect(app.summary.invested, rs(500));
      expect(q.saved.length, 3);
      expect(q.saved.every((x) => x.day == dayKey(DateTime(2026, 11, 24))), isTrue);
    });

    test('removeRow keeps at least one row', () {
      q.removeRow(EntrySection.expense, 0);
      expect(q.rows[EntrySection.expense]!.length, 1);
    });

    test('markNoSpend', () async {
      await q.markNoSpend();
      expect(q.isNoSpend, isTrue);
    });
  });

  group('NavController', () {
    test('go and handle', () {
      final nav = NavController();
      var count = 0;
      nav.addListener(() => count++);
      nav.go(AppTab.home);
      expect(count, 0);
      expect(nav.handle(InsightAction.budgets), isFalse);
      expect(nav.tab, AppTab.budgets);
      expect(nav.handle(InsightAction.invest), isFalse);
      expect(nav.tab, AppTab.invest);
      expect(nav.handle(InsightAction.people), isTrue);
      expect(nav.tab, AppTab.invest);
      expect(nav.handle(InsightAction.home), isFalse);
      expect(nav.tab, AppTab.home);
      expect(nav.handle(InsightAction.none), isFalse);
      expect(count, 3);
    });
  });
}
