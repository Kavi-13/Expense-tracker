import 'dart:io';

import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/data/sqflite_repository.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fixtures.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late SqfliteRepository repo;
  late Directory dir;
  var dbCount = 0;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('budget_db_test');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  tearDownAll(() => dir.delete(recursive: true));
  // A fresh database file per test.
  setUp(() async => repo = await SqfliteRepository.open(name: 'test_${dbCount++}.db'));

  test('saveEntries resolves negative person ids in one transaction', () async {
    await repo.saveEntries([
      e(EntryKind.lent, 500, n(1), person: -1),
      e(EntryKind.borrowed, 200, n(1), person: -2),
      e(EntryKind.repayment, 100, n(2), person: -1),
      exp(50, n(2), 'Outing'),
    ], newPeople: [const Person(name: 'Ravi', phone: '98'), const Person(name: 'asha')]);
    final people = await repo.people();
    expect(people.map((p) => p.name), ['asha', 'Ravi']); // NOCASE order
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

  test('saveEntries rolls back on a bad row', () async {
    await expectLater(
      repo.saveEntries([
        e(EntryKind.lent, 500, n(1), person: -1),
        const Entry(kind: EntryKind.expense, amountPaise: 0, day: 1), // CHECK(amount > 0)
      ], newPeople: [const Person(name: 'Ravi')]),
      throwsA(anything),
    );
    expect(await repo.people(), isEmpty);
    expect(await repo.entriesBetween(0, 1 << 30), isEmpty);
  });

  test('entriesBetween bounds and deleteEntry', () async {
    await repo.saveEntries([exp(1, DateTime(2026, 10, 31)), exp(2, n(1)), exp(3, n(30)), exp(4, DateTime(2026, 12, 1))]);
    final nov2026 = await repo.entriesBetween(nov(1), nov(30));
    expect(nov2026.map((x) => x.amountPaise), [rs(3), rs(2)]);
    await repo.deleteEntry(nov2026.first.id!);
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

  test('budgets upsert and delete', () async {
    await repo.setBudget('Outing', 100);
    await repo.setBudget('Outing', 250);
    await repo.setBudget('Transport', 50);
    expect(await repo.budgets(), {'Outing': 250, 'Transport': 50});
    await repo.setBudget('Outing', 0);
    await repo.setBudget('Nope', -1);
    expect(await repo.budgets(), {'Transport': 50});
  });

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
}
