import '../models/entry.dart';

/// Storage contract. Views never see this; controllers do.
/// A future Google Sheets sync is another implementation or a decorator of this.
abstract class BudgetRepository {
  Future<List<Entry>> entriesBetween(int fromDay, int toDay);
  Future<List<Entry>> entriesOfKinds(Set<EntryKind> kinds);

  /// Saves [entries] in one transaction. An entry whose personId is negative refers
  /// to `newPeople[-personId - 1]`, which is created first.
  Future<void> saveEntries(List<Entry> entries, {List<Person> newPeople = const []});
  Future<void> deleteEntry(int id);

  Future<List<Person>> people();

  Future<Map<String, int>> budgets();
  Future<void> setBudget(String category, int limitPaise); // <= 0 removes it

  Future<Set<int>> noSpendDays(int fromDay, int toDay);
  Future<void> setNoSpend(int day, bool value);

  Future<int> getInt(String key, {int fallback = 0});
  Future<void> setInt(String key, int value);
}

class SettingKeys {
  SettingKeys._();
  static const investGoal = 'invest_goal_paise';
}
