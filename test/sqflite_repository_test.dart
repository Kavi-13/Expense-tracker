import 'package:budget_tracker/data/sqflite_repository.dart';
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fixtures.dart';
import 'support/sqlite.dart';

// Behaviour shared with MemoryRepository lives in support/repository_contract.dart.
// This file covers what only SQLite has: the schema and the v1 → v2 migration.

/// Builds a database file with the v1 schema (budgets without a month) at [name].
Future<void> createV1(String name, {required List<Entry> entries, required Map<String, int> budgets}) async {
  final path = p.join(await getDatabasesPath(), name);
  final db = await databaseFactoryFfi.openDatabase(path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('CREATE TABLE people(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT)');
          await db.execute('''CREATE TABLE entries(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            amount INTEGER NOT NULL CHECK(amount > 0),
            day INTEGER NOT NULL,
            category TEXT,
            person_id INTEGER REFERENCES people(id),
            note TEXT NOT NULL DEFAULT '')''');
          await db.execute('CREATE INDEX idx_entries_day ON entries(day)');
          await db.execute('CREATE TABLE budgets(category TEXT PRIMARY KEY, limit_amount INTEGER NOT NULL)');
          await db.execute('CREATE TABLE no_spend(day INTEGER PRIMARY KEY)');
          await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value INTEGER NOT NULL)');
        },
      ));
  for (final e in entries) {
    await db.insert('entries', e.toMap()..remove('id'));
  }
  for (final b in budgets.entries) {
    await db.insert('budgets', {'category': b.key, 'limit_amount': b.value});
  }
  await db.close();
}

/// sqflite keeps one instance per path; closing it lets the next open read the file afresh.
Future<void> closeDb(String name) async =>
    (await databaseFactoryFfi.openDatabase(p.join(await getDatabasesPath(), name))).close();

Future<List<String>> tables(String name) async {
  final db = await databaseFactoryFfi.openDatabase(p.join(await getDatabasesPath(), name));
  final rows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name");
  return [for (final r in rows) r['name'] as String];
}

Future<int> userVersion(String name) async {
  final db = await databaseFactoryFfi.openDatabase(p.join(await getDatabasesPath(), name));
  return db.getVersion();
}

void main() {
  final freshDb = useTempSqlite();

  test('a new database is created at schema v2', () async {
    final name = freshDb();
    final repo = await SqfliteRepository.open(name: name);
    expect(await userVersion(name), SqfliteRepository.schemaVersion);
    expect(await tables(name), ['budgets', 'categories', 'entries', 'no_spend', 'people', 'settings']);
    expect(await repo.categories(), isEmpty, reason: 'no predefined expense categories');
  });

  test('budgets table rejects a zero limit (CHECK)', () async {
    final name = freshDb();
    await SqfliteRepository.open(name: name);
    final db = await databaseFactoryFfi.openDatabase(p.join(await getDatabasesPath(), name));
    await expectLater(
      db.insert('budgets', {'month': 202611, 'category': 'X', 'limit_amount': 0}),
      throwsA(isA<DatabaseException>()),
    );
  });

  group('migration v1 → v2', () {
    late String name;
    late SqfliteRepository repo;
    final v1Entries = [
      exp(100, n(3), 'Food & groceries'),
      exp(200, n(4), 'Outing'),
      exp(300, n(5), 'Transport'),
      exp(50, n(6), 'Health'),
      exp(70, n(7), 'Gym'), // user-ish name: want
      exp(80, n(8), 'Food & groceries'),
      inc(5000, n(1), 'Salary'), // income categories are not expense categories
      inc(1000, n(2), 'Gift'),
      inv(700, n(2), 'Stocks'),
      const Entry(kind: EntryKind.expense, amountPaise: 900, day: 20000), // no category
    ];
    const v1Budgets = {
      'Food & groceries': 600000,
      'Recharge & bills': 150000, // budget only, never spent
      'Shopping': 500000, // budget only, want
      'Family': 0, // a zero limit is not carried over
    };

    setUp(() async {
      name = freshDb();
      await createV1(name, entries: v1Entries, budgets: v1Budgets);
      repo = await SqfliteRepository.open(name: name, now: DateTime(2026, 12, 2));
    });

    test('creates categories from expense entries and old budgets with Need/Want', () async {
      final kinds = {for (final c in await repo.categories()) c.name: c.kind};
      expect(kinds, {
        'Family': Need.need,
        'Food & groceries': Need.need,
        'Gym': Need.want,
        'Health': Need.need,
        'Outing': Need.want,
        'Recharge & bills': Need.need,
        'Shopping': Need.want,
        'Transport': Need.need,
      });
      expect((await repo.categories()).every((c) => !c.archived), isTrue);
    });

    test('moves old budgets into the current month (202612) only', () async {
      expect(await repo.budgets(202612), {
        'Food & groceries': 600000,
        'Recharge & bills': 150000,
        'Shopping': 500000,
      });
      expect(await repo.budgets(202611), isEmpty);
      expect(await repo.latestBudgetMonthBefore(202612), isNull);
      expect(await repo.latestBudgetMonthBefore(202701), 202612);
    });

    test('entries are untouched', () async {
      final all = await repo.entriesBetween(0, 1 << 30);
      expect(all.length, v1Entries.length);
      String key(Entry e) => '${e.kind.name}|${e.amountPaise}|${e.day}|${e.category}';
      expect(all.map(key).toSet(), v1Entries.map(key).toSet());
    });

    test('schema is v2 and no budgets_v1 table is left', () async {
      expect(await userVersion(name), 2);
      expect(await tables(name), ['budgets', 'categories', 'entries', 'no_spend', 'people', 'settings']);
    });

    test('the migrated database works with the v2 API', () async {
      final food = (await repo.categories()).firstWhere((c) => c.name == 'Food & groceries');
      await repo.updateCategory(food.copyWith(name: 'Groceries'));
      expect((await repo.budgets(202612))['Groceries'], 600000);
      await expectLater(repo.addCategory('gym', Need.need), throwsA(isA<DuplicateCategoryError>()));
    });

    test('opening again is a no-op', () async {
      await closeDb(name);
      final again = await SqfliteRepository.open(name: name, now: DateTime(2027, 3, 1));
      expect((await again.categories()).length, 8);
      expect(await again.budgets(202612), hasLength(3));
      expect(await again.budgets(202703), isEmpty);
      expect((await again.entriesBetween(0, 1 << 30)).length, v1Entries.length);
      expect(await userVersion(name), 2);
    });
  });
}
