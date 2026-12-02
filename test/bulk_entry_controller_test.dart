import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/controllers/bulk_entry_controller.dart';
import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

DateTime clock() => DateTime(2026, 11, 24);

void main() {
  late MemoryRepository repo;
  late AppController app;
  late BulkEntryController b;

  Future<List<Entry>> all() => repo.entriesBetween(0, 1 << 30);
  Future<List<Entry>> bulk() async => (await all()).where((x) => x.isBulk).toList();

  setUp(() async {
    repo = MemoryRepository();
    await repo.saveEntries([exp(300, n(2)), exp(150, n(10))]); // two hand-logged days
    app = AppController(repo, clock: clock);
    await app.load();
    b = BulkEntryController(app);
  });

  tearDown(() => b.dispose());

  group('defaults and form rules', () {
    test('defaults: income, Salary, whole month of the viewed month', () {
      expect(b.kind, EntryKind.income);
      expect(b.category, 'Salary');
      expect(b.categories, ['Salary'], reason: 'no income sources yet: only the default is offered');
      expect(app.mastersOf(MasterType.income), isEmpty, reason: 'offering Salary does not create it');
      expect(b.range, SplitRange.wholeMonth);
      expect(b.month, DateTime(2026, 11));
      expect(b.daysInThisMonth, 30);
      expect((b.firstDay, b.dayCount), (1, 30));
      expect(b.rangeText, '1–30 Nov');
      expect(b.amountText, '');
      expect(b.error, isNull, reason: 'blank: no nagging');
      expect(b.canSave, isFalse);
      expect(b.preview, isEmpty);
      expect(b.previewText, '');
      expect(b.sameBatches, isEmpty);
    });

    test('invalid → "Enter an amount"; too small → message; valid → preview', () {
      for (final bad in ['abc', '0', '-5', '1.234', '   x']) {
        b.setAmount(bad);
        expect(b.error, 'Enter an amount', reason: bad);
        expect(b.canSave, isFalse);
        expect(b.previewText, '');
      }
      b.setAmount('   ');
      expect(b.error, isNull);
      b.setAmount('0.29');
      expect(b.error, 'Too small to split over 30 days');
      expect(b.canSave, isFalse);
      b.setAmount('0.30');
      expect(b.error, isNull);
      expect(b.previewText, '₹0.01 × 30 days');
      b.setAmount('28,350');
      expect(b.amount, rs(28350));
      expect(b.canSave, isTrue);
      expect(b.preview, List.filled(30, rs(945)));
      expect(b.previewText, '₹945 × 30 days');
    });

    test('mixed previewText', () {
      b.setAmount('28000');
      expect(b.previewText, '₹933.34 × 10 days + ₹933.33 × 20 days');
      b.setRange(SplitRange.fromDay);
      b.setFromDay(21); // 10 days
      b.setAmount('1000.05');
      expect(b.previewText, '₹100.01 × 5 days + ₹100 × 5 days');
    });

    test('fromDay range and clamp', () {
      b.setRange(SplitRange.fromDay);
      b.setFromDay(15);
      expect((b.firstDay, b.dayCount), (15, 16));
      expect(b.rangeText, '15–30 Nov');
      b.setFromDay(0);
      expect(b.fromDay, 1);
      b.setFromDay(45);
      expect(b.fromDay, 30);
      expect(b.dayCount, 1);
      b.setRange(SplitRange.wholeMonth);
      expect((b.firstDay, b.dayCount), (1, 30), reason: 'whole month ignores fromDay');
    });

    test('categories are the active income sources; Salary prepended only when missing', () async {
      await app.addCategory('AU', Need.want, type: MasterType.income);
      final old = await app.addCategory('Old job', Need.want, type: MasterType.income);
      await app.updateCategory(old.copyWith(archived: true));
      await app.addCategory('Zomato', Need.want); // expense category: not an income source
      expect(b.categories, ['Salary', 'AU']);
      await app.addCategory('Salary', Need.want, type: MasterType.income);
      expect(b.categories, ['AU', 'Salary'], reason: 'an existing Salary is not listed twice');
      b.setCategory('AU');
      expect(b.categories, ['AU', 'Salary']);
    });

    test('notifies listeners on changes', () {
      var n = 0;
      b.addListener(() => n++);
      b.setAmount('1');
      b.setCategory('AU');
      b.setRange(SplitRange.fromDay);
      b.setFromDay(3);
      expect(n, 4);
    });
  });

  group('save', () {
    test('salary 28,350 → 30 entries, income 28,350, missed days unchanged', () async {
      final missedBefore = app.summary.missedDays;
      expect(missedBefore.length, 22);
      b.setAmount('28350');
      expect(await b.save(), 30);
      expect(b.amountText, '', reason: 'amount cleared');
      expect(b.saving, isFalse);
      final es = await bulk();
      expect(es.length, 30);
      expect(es.every((x) => x.amountPaise == rs(945) && x.category == 'Salary' && x.kind == EntryKind.income), isTrue);
      expect(app.summary.income, rs(28350));
      expect(app.summary.missedDays, missedBefore);
      expect(app.batchesInMonth.length, 1);
      expect(app.batchesInMonth.single.total, rs(28350));
      expect(b.sameBatches.length, 1);
    });

    test('saving again for the same category replaces it (no double counting)', () async {
      b.setAmount('28350');
      await b.save();
      b.setAmount('30000');
      expect(await b.save(), 30);
      expect((await bulk()).length, 30);
      expect(app.summary.income, rs(30000));
      expect(app.batchesInMonth.single.total, rs(30000));
      expect((await all()).where((x) => !x.isBulk).length, 2, reason: 'manual entries untouched');
    });

    test('different category adds a second batch; replacing one leaves the other', () async {
      b.setAmount('28350');
      await b.save();
      b.setCategory('AU');
      b.setAmount('15000');
      expect(await b.save(), 30);
      expect((await bulk()).length, 60);
      expect(app.summary.income, rs(43350));
      expect(app.batchesInMonth.map((x) => x.category).toSet(), {'Salary', 'AU'});
      expect(app.batchesInMonth.map((x) => x.id).toSet().length, 2, reason: 'distinct batch ids');

      b.setCategory('Salary');
      b.setAmount('20000');
      await b.save();
      expect(app.summary.income, rs(35000));
      expect((await bulk()).length, 60);
      expect(app.summary.incomeByCategory, {'Salary': rs(20000), 'AU': rs(15000)});
      expect(app.activeMasterNames(MasterType.income), ['AU', 'Salary'], reason: 'both sources created once');
    });

    test('save creates the Salary income source when missing, and never twice', () async {
      expect(app.masterNamed(MasterType.income, 'Salary'), isNull);
      b.setAmount('28350');
      await b.save();
      final salary = app.masterNamed(MasterType.income, 'Salary');
      expect(salary, isNotNull);
      expect(salary!.type, MasterType.income);
      expect(app.categoryNamed('Salary'), isNull, reason: 'not an expense category');
      b.setAmount('30000');
      await b.save();
      await app.changeMonth(-1);
      b.setAmount('31000');
      await b.save();
      final incomeRecords = (await repo.categories()).where((c) => c.type == MasterType.income).toList();
      expect(incomeRecords.map((c) => c.name), ['Salary']);
      expect(incomeRecords.single.id, salary.id);
    });

    test('save reuses an existing source of another case (no duplicate error)', () async {
      await app.addCategory('salary', Need.want, type: MasterType.income);
      b.setAmount('28350');
      expect(await b.save(), 30);
      expect((await repo.categories()).where((c) => c.type == MasterType.income).length, 1);
      expect((await bulk()).every((x) => x.category == 'salary'), isTrue,
          reason: 'entries link to the record, so a rename of it carries them along');
      expect(b.category, 'salary');
      b.setAmount('30000');
      await b.save();
      expect((await bulk()).length, 30, reason: 'replaces the same batch');
    });

    test('an expense category called Salary does not count as the income source', () async {
      await app.addCategory('Salary', Need.want);
      b.setAmount('28350');
      await b.save();
      final all = await repo.categories();
      expect(all.where((c) => c.name == 'Salary').map((c) => c.type).toSet(), {MasterType.expense, MasterType.income});
    });

    test('fromDay 15 → 16 days', () async {
      b.setRange(SplitRange.fromDay);
      b.setFromDay(15);
      b.setAmount('1600');
      expect(await b.save(), 16);
      final es = await bulk();
      expect(es.map((x) => x.day).toSet(), {for (var d = 15; d <= 30; d++) nov(d)});
      expect(app.batchesInMonth.single.days, 16);
      expect(app.batchesInMonth.single.firstDay, nov(15));
    });

    test('deleteBatch restores the month', () async {
      final before = app.summary.income;
      b.setAmount('28350');
      await b.save();
      final id = app.batchesInMonth.single.id;
      expect(await b.deleteBatch(id), 30);
      expect(await bulk(), isEmpty);
      expect(app.summary.income, before);
      expect(app.batchesInMonth, isEmpty);
      expect((await all()).length, 2);
    });

    test('invalid form returns null and saves nothing', () async {
      expect(await b.save(), isNull, reason: 'blank');
      b.setAmount('abc');
      expect(await b.save(), isNull);
      b.setAmount('0.10');
      expect(await b.save(), isNull);
      expect(await bulk(), isEmpty);
      expect(b.amountText, '0.10', reason: 'kept for the user to fix');
    });

    test('viewing October saves into October (31 days)', () async {
      await app.changeMonth(-1);
      expect(b.month, DateTime(2026, 10));
      expect(b.dayCount, 31);
      b.setAmount('31000');
      expect(await b.save(), 31);
      final es = await bulk();
      expect(es.every((x) => x.day >= dayKey(DateTime(2026, 10, 1)) && x.day <= dayKey(DateTime(2026, 10, 31))), isTrue);
      expect(app.summary.income, rs(31000));
      await app.changeMonth(1);
      expect(app.batchesInMonth, isEmpty, reason: 'November untouched');
    });

    test('a batch in another month is not replaced, and ids do not collide across months', () async {
      b.setAmount('28350');
      await b.save(); // November
      await app.changeMonth(-1);
      b.setAmount('31000');
      await b.save(); // October, same frozen clock
      expect((await bulk()).length, 61);
      await b.deleteBatch(app.batchesInMonth.single.id);
      expect((await bulk()).length, 30, reason: 'deleting October must not delete November');
      await app.changeMonth(1);
      expect(app.summary.income, rs(28350));
    });

    test('newBatchId stays above stored batches even after a restart with the same clock', () async {
      b.setAmount('28350');
      await b.save();
      final first = app.batchesInMonth.single.id;
      final app2 = AppController(repo, clock: clock); // "next launch", clock not moved on
      await app2.load();
      final id = app2.newBatchId();
      expect(id, greaterThan(first));
      expect(app2.newBatchId(), greaterThan(id));
      expect(id, greaterThanOrEqualTo(clock().microsecondsSinceEpoch));
    });
  });
}
