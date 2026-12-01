import '../models/entry.dart';
import 'repository.dart';

/// In-memory implementation for tests and previews. Same behaviour as SQLite.
class MemoryRepository implements BudgetRepository {
  final List<Entry> _entries = [];
  final List<Person> _people = [];
  final Map<String, int> _budgets = {};
  final Set<int> _noSpend = {};
  final Map<String, int> _settings = {};
  int _nextEntry = 1, _nextPerson = 1;

  @override
  Future<List<Entry>> entriesBetween(int fromDay, int toDay) async =>
      _entries.where((e) => e.day >= fromDay && e.day <= toDay).toList()
        ..sort((a, b) => b.day != a.day ? b.day.compareTo(a.day) : b.id!.compareTo(a.id!));

  @override
  Future<List<Entry>> entriesOfKinds(Set<EntryKind> kinds) async =>
      _entries.where((e) => kinds.contains(e.kind)).toList()..sort((a, b) => a.day.compareTo(b.day));

  @override
  Future<void> saveEntries(List<Entry> entries, {List<Person> newPeople = const []}) async {
    if (entries.any((e) => e.amountPaise <= 0)) throw ArgumentError('amount must be > 0');
    final ids = <int>[];
    for (final p in newPeople) {
      final id = _nextPerson++;
      _people.add(Person(id: id, name: p.name, phone: p.phone));
      ids.add(id);
    }
    for (final e in entries) {
      final pid = e.personId;
      _entries.add(Entry(
        id: _nextEntry++,
        kind: e.kind,
        amountPaise: e.amountPaise,
        day: e.day,
        category: e.category,
        personId: pid != null && pid < 0 ? ids[-pid - 1] : pid,
        note: e.note,
      ));
    }
  }

  @override
  Future<void> deleteEntry(int id) async => _entries.removeWhere((e) => e.id == id);

  @override
  Future<List<Person>> people() async =>
      [..._people]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  @override
  Future<Map<String, int>> budgets() async => Map.of(_budgets);

  @override
  Future<void> setBudget(String category, int limitPaise) async =>
      limitPaise <= 0 ? _budgets.remove(category) : _budgets[category] = limitPaise;

  @override
  Future<Set<int>> noSpendDays(int fromDay, int toDay) async =>
      _noSpend.where((d) => d >= fromDay && d <= toDay).toSet();

  @override
  Future<void> setNoSpend(int day, bool value) async => value ? _noSpend.add(day) : _noSpend.remove(day);

  @override
  Future<int> getInt(String key, {int fallback = 0}) async => _settings[key] ?? fallback;

  @override
  Future<void> setInt(String key, int value) async => _settings[key] = value;
}
