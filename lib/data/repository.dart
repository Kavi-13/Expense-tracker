import '../models/categories.dart';

export '../models/categories.dart' show DuplicateCategoryError;
import '../models/entry.dart';

/// Storage contract. Views never see this; controllers do.
/// A future Google Sheets sync is another implementation or a decorator of this.
abstract class BudgetRepository {
  Future<List<Entry>> entriesBetween(int fromDay, int toDay);
  Future<List<Entry>> entriesOfKinds(Set<EntryKind> kinds);

  /// Saves [entries] in one transaction. An entry whose personId is negative refers
  /// to `newPeople[-personId - 1]`, which is created first.
  /// Also deletes every entry of [replaceBatches] in the same transaction (bulk re-split).
  Future<void> saveEntries(List<Entry> entries, {List<Person> newPeople = const [], List<int> replaceBatches = const []});
  Future<void> deleteEntry(int id);

  /// Deletes every entry of one bulk split. Returns how many were removed.
  Future<int> deleteBatch(int batchId);

  Future<List<Person>> people();

  // ---- master data: expense categories, income sources, investment types ----
  /// All master records of every type, archived included, ordered by name.
  Future<List<BudgetCategory>> categories();

  /// Creates a master record. Names are unique per [type], ignoring case:
  /// throws [DuplicateCategoryError] on a clash.
  Future<BudgetCategory> addCategory(String name, Need kind,
      {MasterType type = MasterType.expense, Liquidity? liquidity});

  /// Renames / re-tags a category (Need/Want, archived, isObligation). A rename also
  /// updates past entries and budgets in one transaction. Throws [DuplicateCategoryError] on a name clash.
  Future<void> updateCategory(BudgetCategory category);

  // ---- budgets are per month (monthKey = yyyymm) ----
  Future<Map<String, int>> budgets(int monthKey);

  /// Limits of every month in [fromMonth]..[toMonth] (monthKeys, inclusive):
  /// monthKey → category → paise. Months without limits are left out.
  Future<Map<int, Map<String, int>>> budgetsBetween(int fromMonth, int toMonth);
  Future<void> setBudget(int monthKey, String category, int limitPaise); // <= 0 removes it

  /// Latest month before [monthKey] that has any budget, or null.
  Future<int?> latestBudgetMonthBefore(int monthKey);

  /// Copies all limits of [fromMonth] into [toMonth], skipping categories that
  /// already have a limit there. Returns how many were copied.
  Future<int> copyBudgets(int fromMonth, int toMonth);

  Future<Set<int>> noSpendDays(int fromDay, int toDay);
  Future<void> setNoSpend(int day, bool value);

  Future<int> getInt(String key, {int fallback = 0});
  Future<void> setInt(String key, int value);
}

class SettingKeys {
  SettingKeys._();
  static const investGoal = 'invest_goal_paise';

  /// Appearance: ThemePref.index (0 system, 1 light, 2 dark). Default light (brand look).
  static const themePref = 'theme_pref';

  /// Daily reminder (see models/reminder_plan.dart). Booleans stored as 0/1.
  static const reminderEnabled = 'reminder_enabled';
  static const reminderMinute = 'reminder_minute'; // minute of day, default 21:00
  static const reminderDays = 'reminder_days'; // weekday bitmask, bit0 = Monday
  static const reminderMissed = 'reminder_missed';
  static const reminderBatteryTipShown = 'reminder_battery_tip';

  /// Day of the month the salary arrives (1–31, default 1). Used by pay-yourself-first (A9).
  static const payday = 'payday';
  static const paydayDefault = 1;

  /// Last level shown for a banded mindset metric (InsightLevel.index + 1; 0 = none),
  /// so the feed does not flicker around a band edge (hysteresis, spec Part 4).
  static String mindsetLevel(String metricId) => 'mindset_level_$metricId';
}
