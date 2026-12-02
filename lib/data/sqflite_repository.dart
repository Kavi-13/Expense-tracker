import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/format.dart';
import '../models/categories.dart';
import '../models/entry.dart';
import 'repository.dart';

class SqfliteRepository implements BudgetRepository {
  final Database _db;
  SqfliteRepository._(this._db);

  static const schemaVersion = 4;

  /// [now] decides which month old (v1, month-less) budgets are moved into.
  static Future<SqfliteRepository> open({String name = 'budget.db', DateTime? now}) async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), name),
      version: schemaVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE people(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT)');
        await db.execute('''CREATE TABLE entries(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kind TEXT NOT NULL,
          amount INTEGER NOT NULL CHECK(amount > 0),
          day INTEGER NOT NULL,
          category TEXT,
          person_id INTEGER REFERENCES people(id),
          note TEXT NOT NULL DEFAULT '',
          batch_id INTEGER)''');
        await db.execute('CREATE INDEX idx_entries_day ON entries(day)');
        await db.execute('CREATE INDEX idx_entries_batch ON entries(batch_id)');
        await db.execute('CREATE TABLE no_spend(day INTEGER PRIMARY KEY)');
        await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value INTEGER NOT NULL)');
        await _createV2Tables(db);
        await _addV4Columns(db);
      },
      onUpgrade: (db, from, to) async {
        if (from < 2) await _migrateV1toV2(db, monthKey(now ?? DateTime.now()));
        if (from < 3) {
          await db.execute('ALTER TABLE entries ADD COLUMN batch_id INTEGER');
          await db.execute('CREATE INDEX idx_entries_batch ON entries(batch_id)');
        }
        if (from < 4) await _addV4Columns(db);
      },
    );
    return SqfliteRepository._(db);
  }

  static Future<void> _createV2Tables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE categories(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE COLLATE NOCASE,
      kind TEXT NOT NULL,
      archived INTEGER NOT NULL DEFAULT 0)''');
    await db.execute('''CREATE TABLE budgets(
      month INTEGER NOT NULL,
      category TEXT NOT NULL,
      limit_amount INTEGER NOT NULL CHECK(limit_amount > 0),
      PRIMARY KEY(month, category))''');
  }

  /// v4: expense categories can be marked as fixed obligations (EMI, loan) for FOIR.
  static Future<void> _addV4Columns(DatabaseExecutor db) =>
      db.execute('ALTER TABLE categories ADD COLUMN obligation INTEGER NOT NULL DEFAULT 0');

  /// v1 had fixed categories and one budget per category with no month.
  /// Keep every category the user actually used, and move old limits into [currentMonth].
  static Future<void> _migrateV1toV2(Database db, int currentMonth) async {
    const v1Needs = {'Family', 'Food & groceries', 'Transport', 'Recharge & bills', 'Health'};
    await db.transaction((txn) async {
      await txn.execute('ALTER TABLE budgets RENAME TO budgets_v1');
      await _createV2Tables(txn);
      final names = <String>{
        for (final r in await txn.rawQuery("SELECT DISTINCT category FROM entries WHERE kind = 'expense' AND category IS NOT NULL"))
          r['category'] as String,
        for (final r in await txn.query('budgets_v1')) r['category'] as String,
      };
      for (final n in names) {
        await txn.insert('categories', {'name': n, 'kind': (v1Needs.contains(n) ? Need.need : Need.want).name},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await txn.execute(
          'INSERT INTO budgets(month, category, limit_amount) SELECT ?, category, limit_amount FROM budgets_v1 WHERE limit_amount > 0',
          [currentMonth]);
      // Same name in different case ("outing" vs "Outing") → one category; point everything at its spelling.
      const canonical = '(SELECT c.name FROM categories c WHERE c.name = category COLLATE NOCASE)';
      await txn.execute("UPDATE budgets SET category = $canonical WHERE category NOT IN (SELECT name FROM categories)");
      await txn.execute("UPDATE entries SET category = $canonical WHERE kind = 'expense' AND category IS NOT NULL "
          'AND category NOT IN (SELECT name FROM categories)');
      await txn.execute('DROP TABLE budgets_v1');
    });
  }

  @override
  Future<List<Entry>> entriesBetween(int fromDay, int toDay) async {
    final rows = await _db.query('entries',
        where: 'day BETWEEN ? AND ?', whereArgs: [fromDay, toDay], orderBy: 'day DESC, id DESC');
    return rows.map(Entry.fromMap).toList();
  }

  @override
  Future<List<Entry>> entriesOfKinds(Set<EntryKind> kinds) async {
    if (kinds.isEmpty) return [];
    final marks = List.filled(kinds.length, '?').join(',');
    final rows = await _db.query('entries',
        where: 'kind IN ($marks)', whereArgs: [for (final k in kinds) k.name], orderBy: 'day, id');
    return rows.map(Entry.fromMap).toList();
  }

  @override
  Future<void> saveEntries(List<Entry> entries, {List<Person> newPeople = const [], List<int> replaceBatches = const []}) {
    return _db.transaction((txn) async {
      for (final b in replaceBatches) {
        await txn.delete('entries', where: 'batch_id = ?', whereArgs: [b]);
      }
      final ids = <int>[];
      for (final person in newPeople) {
        ids.add(await txn.insert('people', person.toMap()..remove('id')));
      }
      for (final e in entries) {
        final pid = e.personId;
        final resolved = pid != null && pid < 0 ? e.copyWith(personId: ids[-pid - 1]) : e;
        await txn.insert('entries', resolved.toMap()..remove('id'));
      }
    });
  }

  @override
  Future<void> deleteEntry(int id) => _db.delete('entries', where: 'id = ?', whereArgs: [id]);

  @override
  Future<int> deleteBatch(int batchId) => _db.delete('entries', where: 'batch_id = ?', whereArgs: [batchId]);

  @override
  Future<List<Person>> people() async =>
      (await _db.query('people', orderBy: 'name COLLATE NOCASE')).map(Person.fromMap).toList();

  // ---- categories ----

  @override
  Future<List<BudgetCategory>> categories() async =>
      (await _db.query('categories', orderBy: 'name COLLATE NOCASE')).map(BudgetCategory.fromMap).toList();

  @override
  Future<BudgetCategory> addCategory(String name, Need kind) async {
    try {
      final id = await _db.insert('categories', {'name': name, 'kind': kind.name, 'archived': 0});
      return BudgetCategory(id: id, name: name, kind: kind);
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw DuplicateCategoryError(name);
      rethrow;
    }
  }

  @override
  Future<void> updateCategory(BudgetCategory c) async {
    try {
      await _db.transaction((txn) async {
        final old = (await txn.query('categories', where: 'id = ?', whereArgs: [c.id])).firstOrNull;
        if (old == null) throw StateError('No category with id ${c.id}');
        final oldName = old['name'] as String;
        await txn.update('categories', c.toMap()..remove('id'), where: 'id = ?', whereArgs: [c.id]);
        if (oldName != c.name) {
          await txn.update('entries', {'category': c.name},
              where: "kind = 'expense' AND category = ?", whereArgs: [oldName]);
          await txn.update('budgets', {'category': c.name}, where: 'category = ?', whereArgs: [oldName]);
        }
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw DuplicateCategoryError(c.name);
      rethrow;
    }
  }

  // ---- monthly budgets ----

  @override
  Future<Map<String, int>> budgets(int monthKey) async => {
        for (final r in await _db.query('budgets', where: 'month = ?', whereArgs: [monthKey]))
          r['category'] as String: r['limit_amount'] as int,
      };

  @override
  Future<Map<int, Map<String, int>>> budgetsBetween(int fromMonth, int toMonth) async {
    final out = <int, Map<String, int>>{};
    for (final r in await _db.query('budgets', where: 'month BETWEEN ? AND ?', whereArgs: [fromMonth, toMonth])) {
      out.putIfAbsent(r['month'] as int, () => {})[r['category'] as String] = r['limit_amount'] as int;
    }
    return out;
  }

  @override
  Future<void> setBudget(int monthKey, String category, int limitPaise) async {
    if (limitPaise <= 0) {
      await _db.delete('budgets', where: 'month = ? AND category = ?', whereArgs: [monthKey, category]);
    } else {
      await _db.insert('budgets', {'month': monthKey, 'category': category, 'limit_amount': limitPaise},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<int?> latestBudgetMonthBefore(int monthKey) async {
    final r = await _db.rawQuery('SELECT MAX(month) AS m FROM budgets WHERE month < ?', [monthKey]);
    return r.first['m'] as int?;
  }

  @override
  Future<int> copyBudgets(int fromMonth, int toMonth) => _db.transaction((txn) async {
        Future<int> count() async =>
            (await txn.rawQuery('SELECT COUNT(*) AS n FROM budgets WHERE month = ?', [toMonth])).first['n'] as int;
        final before = await count();
        await txn.rawInsert(
          'INSERT OR IGNORE INTO budgets(month, category, limit_amount) '
          'SELECT ?, category, limit_amount FROM budgets WHERE month = ?',
          [toMonth, fromMonth],
        );
        return await count() - before;
      });

  @override
  Future<Set<int>> noSpendDays(int fromDay, int toDay) async => {
        for (final r in await _db.query('no_spend', where: 'day BETWEEN ? AND ?', whereArgs: [fromDay, toDay]))
          r['day'] as int,
      };

  @override
  Future<void> setNoSpend(int day, bool value) async {
    if (value) {
      await _db.insert('no_spend', {'day': day}, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await _db.delete('no_spend', where: 'day = ?', whereArgs: [day]);
    }
  }

  @override
  Future<int> getInt(String key, {int fallback = 0}) async {
    final r = await _db.query('settings', where: 'key = ?', whereArgs: [key]);
    return r.isEmpty ? fallback : r.first['value'] as int;
  }

  @override
  Future<void> setInt(String key, int value) =>
      _db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
}
