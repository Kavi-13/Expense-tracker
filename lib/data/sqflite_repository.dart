import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/entry.dart';
import 'repository.dart';

class SqfliteRepository implements BudgetRepository {
  final Database _db;
  SqfliteRepository._(this._db);

  static Future<SqfliteRepository> open({String name = 'budget.db'}) async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), name),
      version: 1,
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
          note TEXT NOT NULL DEFAULT '')''');
        await db.execute('CREATE INDEX idx_entries_day ON entries(day)');
        await db.execute('CREATE TABLE budgets(category TEXT PRIMARY KEY, limit_amount INTEGER NOT NULL)');
        await db.execute('CREATE TABLE no_spend(day INTEGER PRIMARY KEY)');
        await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value INTEGER NOT NULL)');
      },
    );
    return SqfliteRepository._(db);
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
  Future<void> saveEntries(List<Entry> entries, {List<Person> newPeople = const []}) {
    return _db.transaction((txn) async {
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
  Future<List<Person>> people() async =>
      (await _db.query('people', orderBy: 'name COLLATE NOCASE')).map(Person.fromMap).toList();

  @override
  Future<Map<String, int>> budgets() async => {
        for (final r in await _db.query('budgets')) r['category'] as String: r['limit_amount'] as int,
      };

  @override
  Future<void> setBudget(String category, int limitPaise) async {
    if (limitPaise <= 0) {
      await _db.delete('budgets', where: 'category = ?', whereArgs: [category]);
    } else {
      await _db.insert('budgets', {'category': category, 'limit_amount': limitPaise},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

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
