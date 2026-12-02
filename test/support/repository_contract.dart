import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

const octK = 202610, novK = 202611, decK = 202612;

/// The behaviour every [BudgetRepository] must share. Run against each implementation
/// so the in-memory one used by controller tests can't drift from SQLite.
void repositoryContract(Future<BudgetRepository> Function() open) {
  late BudgetRepository repo;
  setUp(() async => repo = await open());

  group('entries', () {
    test('saveEntries resolves negative person ids', () async {
      await repo.saveEntries([
        e(EntryKind.lent, 500, n(1), person: -1),
        e(EntryKind.borrowed, 200, n(1), person: -2),
        e(EntryKind.repayment, 100, n(2), person: -1),
        exp(50, n(2), 'Outing'),
      ], newPeople: [const Person(name: 'Ravi', phone: '98'), const Person(name: 'asha')]);
      final people = await repo.people();
      expect(people.map((p) => p.name), ['asha', 'Ravi'], reason: 'case-insensitive order');
      final ravi = people.firstWhere((p) => p.name == 'Ravi');
      final asha = people.firstWhere((p) => p.name == 'asha');
      expect(ravi.phone, '98');
      final all = await repo.entriesBetween(nov(1), nov(30));
      expect(all.length, 4);
      expect(all.where((x) => x.kind == EntryKind.lent).single.personId, ravi.id);
      expect(all.where((x) => x.kind == EntryKind.repayment).single.personId, ravi.id);
      expect(all.where((x) => x.kind == EntryKind.borrowed).single.personId, asha.id);
      expect(all.first.day, nov(2), reason: 'day DESC');
      final ex = all.firstWhere((x) => x.kind == EntryKind.expense);
      expect(ex.category, 'Outing');
      expect(ex.amountPaise, rs(50));
      expect(ex.note, '');
      expect(ex.id, isNotNull);
    });

    test('saveEntries writes nothing when a row is bad', () async {
      await expectLater(
        repo.saveEntries([
          e(EntryKind.lent, 500, n(1), person: -1),
          const Entry(kind: EntryKind.expense, amountPaise: 0, day: 1),
        ], newPeople: [const Person(name: 'Ravi')]),
        throwsA(anything),
      );
      expect(await repo.people(), isEmpty);
      expect(await repo.entriesBetween(0, 1 << 30), isEmpty);
    });

    test('entriesBetween bounds and deleteEntry', () async {
      await repo.saveEntries([exp(1, DateTime(2026, 10, 31)), exp(2, n(1)), exp(3, n(30)), exp(4, DateTime(2026, 12, 1))]);
      final month = await repo.entriesBetween(nov(1), nov(30));
      expect(month.map((x) => x.amountPaise), [rs(3), rs(2)]);
      await repo.deleteEntry(month.first.id!);
      expect((await repo.entriesBetween(nov(1), nov(30))).single.amountPaise, rs(2));
    });

    test('entriesOfKinds', () async {
      await repo.saveEntries([
        inv(100, n(5)),
        exp(1, n(1)),
        inv(200, n(1)),
        e(EntryKind.lent, 5, n(3), person: -1),
      ], newPeople: [const Person(name: 'X')]);
      final invs = await repo.entriesOfKinds({EntryKind.investment});
      expect(invs.map((x) => x.amountPaise), [rs(200), rs(100)], reason: 'ascending day');
      final ledger = await repo.entriesOfKinds({EntryKind.lent, EntryKind.repayment});
      expect(ledger.single.kind, EntryKind.lent);
      expect(await repo.entriesOfKinds({}), isEmpty);
    });
  });

  group('bulk splits (batchId)', () {
    List<Entry> batch(int id, int rupees, List<int> days, {EntryKind kind = EntryKind.income, String cat = 'Salary'}) => [
          for (final d in days)
            Entry(kind: kind, amountPaise: rs(rupees), day: nov(d), category: cat, batchId: id, note: 'Monthly split'),
        ];

    test('batchId round-trips; manual entries read back with null batchId', () async {
      await repo.saveEntries([...batch(1700000000000001, 945, [1, 2, 3]), exp(50, n(2))]);
      final all = await repo.entriesBetween(nov(1), nov(30));
      expect(all.length, 4);
      final bulk = all.where((x) => x.isBulk).toList();
      expect(bulk.length, 3);
      expect(bulk.every((x) => x.batchId == 1700000000000001), isTrue, reason: 'large (µs epoch) ids survive');
      expect(bulk.every((x) => x.note == 'Monthly split' && x.category == 'Salary'), isTrue);
      expect(all.where((x) => !x.isBulk).single.batchId, isNull);
      final viaKinds = await repo.entriesOfKinds({EntryKind.income});
      expect(viaKinds.every((x) => x.batchId == 1700000000000001), isTrue);
    });

    test('deleteBatch removes only that batch and returns the count', () async {
      await repo.saveEntries([
        ...batch(11, 945, [1, 2, 3, 4]),
        ...batch(22, 100, [1, 2], cat: 'AU'),
        exp(50, n(1)),
        inc(1000, n(1)),
      ]);
      expect(await repo.deleteBatch(11), 4);
      final left = await repo.entriesBetween(0, 1 << 30);
      expect(left.length, 4);
      expect(left.where((x) => x.batchId == 11), isEmpty);
      expect(left.where((x) => x.batchId == 22).length, 2);
      expect(left.where((x) => !x.isBulk).length, 2, reason: 'manual entries untouched');
      expect(await repo.deleteBatch(11), 0, reason: 'already gone');
      expect(await repo.deleteBatch(999), 0, reason: 'unknown id');
      expect(await repo.deleteBatch(22), 2);
      expect((await repo.entriesBetween(0, 1 << 30)).length, 2);
    });

    test('renaming a category keeps batchId on its bulk expense entries', () async {
      final rent = await repo.addCategory('Rent', Need.need);
      await repo.saveEntries([...batch(33, 500, [1, 2, 3], kind: EntryKind.expense, cat: 'Rent'), exp(10, n(4), 'Rent')]);
      await repo.updateCategory(rent.copyWith(name: 'Home rent'));
      final all = await repo.entriesBetween(0, 1 << 30);
      expect(all.every((x) => x.category == 'Home rent'), isTrue);
      expect(all.where((x) => x.batchId == 33).length, 3);
      expect(all.where((x) => !x.isBulk).length, 1);
      expect(await repo.deleteBatch(33), 3);
    });
  });

  group('categories', () {
    test('addCategory returns the saved category; list is by name, case-insensitive', () async {
      final outing = await repo.addCategory('Outing', Need.want);
      await repo.addCategory('food & groceries', Need.need);
      await repo.addCategory('Bills', Need.need);
      expect(outing.id, isNotNull);
      expect((outing.name, outing.kind, outing.archived), ('Outing', Need.want, false));
      final all = await repo.categories();
      expect(all.map((c) => c.name), ['Bills', 'food & groceries', 'Outing']);
      expect(all.map((c) => c.id).toSet().length, 3);
      expect(all.firstWhere((c) => c.name == 'Outing').id, outing.id);
    });

    test('duplicate name (any case) throws DuplicateCategoryError and adds nothing', () async {
      await repo.addCategory('Outing', Need.want);
      await expectLater(repo.addCategory('outing', Need.need), throwsA(isA<DuplicateCategoryError>()));
      await expectLater(repo.addCategory('OUTING', Need.want), throwsA(isA<DuplicateCategoryError>()));
      expect((await repo.categories()).single.name, 'Outing');
    });

    test('rename moves expense entries and budgets in every month, not income', () async {
      final fam = await repo.addCategory('Family', Need.need);
      await repo.addCategory('Outing', Need.want);
      await repo.saveEntries([
        exp(100, DateTime(2026, 10, 3), 'Family'),
        exp(200, n(4), 'Family'),
        exp(300, n(4), 'Outing'),
        inc(5000, n(5), 'Family'), // income category with the same text
      ]);
      await repo.setBudget(octK, 'Family', rs(1000));
      await repo.setBudget(novK, 'Family', rs(2000));
      await repo.setBudget(novK, 'Outing', rs(500));

      await repo.updateCategory(fam.copyWith(name: 'Home & family'));

      final cats = await repo.categories();
      expect(cats.map((c) => c.name), ['Home & family', 'Outing']);
      expect(cats.first.id, fam.id);
      expect(cats.first.kind, Need.need);
      final all = await repo.entriesBetween(0, 1 << 30);
      String? catOf(EntryKind k, int rupees) =>
          all.firstWhere((x) => x.kind == k && x.amountPaise == rs(rupees)).category;
      expect(catOf(EntryKind.expense, 100), 'Home & family');
      expect(catOf(EntryKind.expense, 200), 'Home & family');
      expect(catOf(EntryKind.expense, 300), 'Outing');
      expect(catOf(EntryKind.income, 5000), 'Family');
      expect(await repo.budgets(octK), {'Home & family': rs(1000)});
      expect(await repo.budgets(novK), {'Home & family': rs(2000), 'Outing': rs(500)});
    });

    test('rename onto another category (any case) throws and changes nothing', () async {
      final a = await repo.addCategory('Outing', Need.want);
      await repo.addCategory('Shopping', Need.want);
      await repo.saveEntries([exp(10, n(1), 'Outing')]);
      await repo.setBudget(novK, 'Outing', rs(100));
      await expectLater(repo.updateCategory(a.copyWith(name: 'shopping')), throwsA(isA<DuplicateCategoryError>()));
      expect((await repo.categories()).map((c) => c.name), ['Outing', 'Shopping']);
      expect((await repo.entriesBetween(0, 1 << 30)).single.category, 'Outing');
      expect(await repo.budgets(novK), {'Outing': rs(100)});
    });

    test('case-only rename of the same category is allowed', () async {
      final a = await repo.addCategory('outing', Need.want);
      await repo.saveEntries([exp(10, n(1), 'outing')]);
      await repo.updateCategory(a.copyWith(name: 'Outing'));
      expect((await repo.categories()).single.name, 'Outing');
      expect((await repo.entriesBetween(0, 1 << 30)).single.category, 'Outing');
    });

    test('re-tag keeps the name, entries and budgets', () async {
      final a = await repo.addCategory('Gym', Need.want);
      await repo.saveEntries([exp(10, n(1), 'Gym')]);
      await repo.setBudget(novK, 'Gym', rs(100));
      await repo.updateCategory(a.copyWith(kind: Need.need));
      final c = (await repo.categories()).single;
      expect((c.id, c.name, c.kind, c.archived), (a.id, 'Gym', Need.need, false));
      expect((await repo.entriesBetween(0, 1 << 30)).single.category, 'Gym');
      expect(await repo.budgets(novK), {'Gym': rs(100)});
    });

    test('archive and unarchive; archived stay listed', () async {
      final a = await repo.addCategory('Gym', Need.want);
      await repo.addCategory('Food', Need.need);
      await repo.updateCategory(a.copyWith(archived: true));
      var cats = await repo.categories();
      expect(cats.length, 2);
      expect(cats.firstWhere((c) => c.name == 'Gym').archived, isTrue);
      expect(cats.firstWhere((c) => c.name == 'Food').archived, isFalse);
      await repo.updateCategory(a.copyWith(archived: false));
      cats = await repo.categories();
      expect(cats.firstWhere((c) => c.name == 'Gym').archived, isFalse);
    });

    test('updating an unknown id throws StateError', () async {
      await expectLater(
        repo.updateCategory(const BudgetCategory(id: 999, name: 'X', kind: Need.want)),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('monthly budgets', () {
    test('each month has its own limits; upsert', () async {
      await repo.setBudget(novK, 'Outing', 100);
      await repo.setBudget(novK, 'Outing', 250);
      await repo.setBudget(novK, 'Transport', 50);
      await repo.setBudget(octK, 'Outing', 999);
      expect(await repo.budgets(novK), {'Outing': 250, 'Transport': 50});
      expect(await repo.budgets(octK), {'Outing': 999});
      expect(await repo.budgets(decK), isEmpty);
    });

    test('setBudget with 0 or less removes only that month\'s limit', () async {
      await repo.setBudget(octK, 'Outing', 100);
      await repo.setBudget(novK, 'Outing', 100);
      await repo.setBudget(novK, 'Transport', 50);
      await repo.setBudget(novK, 'Outing', 0);
      await repo.setBudget(novK, 'Nope', -1);
      expect(await repo.budgets(novK), {'Transport': 50});
      expect(await repo.budgets(octK), {'Outing': 100});
    });

    test('the returned map is a copy', () async {
      await repo.setBudget(novK, 'Outing', 100);
      final m = await repo.budgets(novK);
      m['Outing'] = 1;
      expect(await repo.budgets(novK), {'Outing': 100});
    });

    test('latestBudgetMonthBefore skips emptied and later months', () async {
      expect(await repo.latestBudgetMonthBefore(novK), isNull);
      await repo.setBudget(202608, 'Outing', 100);
      await repo.setBudget(202609, 'Outing', 100);
      await repo.setBudget(octK, 'Outing', 100);
      await repo.setBudget(octK, 'Outing', 0); // October emptied again
      await repo.setBudget(novK, 'Outing', 100); // the month itself doesn't count
      await repo.setBudget(decK, 'Outing', 100); // later
      expect(await repo.latestBudgetMonthBefore(novK), 202609);
      expect(await repo.latestBudgetMonthBefore(decK), novK);
      expect(await repo.latestBudgetMonthBefore(202701), decK);
      expect(await repo.latestBudgetMonthBefore(202608), isNull);
    });

    test('latestBudgetMonthBefore across a year boundary', () async {
      await repo.setBudget(202512, 'Outing', 100);
      expect(await repo.latestBudgetMonthBefore(202601), 202512);
    });

    test('copyBudgets copies, keeps existing limits, returns count, is idempotent', () async {
      await repo.setBudget(octK, 'Outing', 100);
      await repo.setBudget(octK, 'Transport', 200);
      await repo.setBudget(octK, 'Food', 300);
      await repo.setBudget(novK, 'Transport', 999); // already set: kept
      expect(await repo.copyBudgets(octK, novK), 2);
      expect(await repo.budgets(novK), {'Outing': 100, 'Transport': 999, 'Food': 300});
      expect(await repo.budgets(octK), {'Outing': 100, 'Transport': 200, 'Food': 300}, reason: 'source untouched');
      expect(await repo.copyBudgets(octK, novK), 0);
      expect(await repo.budgets(novK), {'Outing': 100, 'Transport': 999, 'Food': 300});
    });

    test('copyBudgets from an empty month copies nothing', () async {
      await repo.setBudget(novK, 'Outing', 100);
      expect(await repo.copyBudgets(octK, novK), 0);
      expect(await repo.budgets(novK), {'Outing': 100});
      expect(await repo.copyBudgets(octK, decK), 0);
      expect(await repo.budgets(decK), isEmpty);
      expect(await repo.latestBudgetMonthBefore(202701), novK);
    });
  });

  group('misc', () {
    test('noSpend days', () async {
      await repo.setNoSpend(nov(3), true);
      await repo.setNoSpend(nov(3), true); // idempotent
      await repo.setNoSpend(nov(4), true);
      await repo.setNoSpend(nov(30) + 1, true);
      expect(await repo.noSpendDays(nov(1), nov(30)), {nov(3), nov(4)});
      await repo.setNoSpend(nov(3), false);
      expect(await repo.noSpendDays(nov(1), nov(30)), {nov(4)});
    });

    test('settings', () async {
      expect(await repo.getInt(SettingKeys.investGoal), 0);
      expect(await repo.getInt('x', fallback: 7), 7);
      await repo.setInt(SettingKeys.investGoal, 750000);
      await repo.setInt(SettingKeys.investGoal, 800000);
      expect(await repo.getInt(SettingKeys.investGoal), 800000);
    });
  });
}
