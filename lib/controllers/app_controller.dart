import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../data/repository.dart';
import '../models/entry.dart';
import '../models/insights.dart';
import '../models/investment_summary.dart';
import '../models/ledger.dart';
import '../models/month_summary.dart';

/// Owns the month being viewed and everything derived from storage.
/// Views read the getters and call the methods; they never touch the repository.
class AppController extends ChangeNotifier {
  final BudgetRepository repo;
  final DateTime Function() clock;

  AppController(this.repo, {DateTime Function()? clock}) : clock = clock ?? DateTime.now {
    month = monthStart(this.clock());
  }

  late DateTime month;
  bool loading = true;

  /// True once the first load finished. Later month switches keep showing the
  /// previous data until the new month arrives (screens stay mounted).
  bool hasData = false;

  List<Entry> _trendEntries = [];
  List<Entry> _ledgerEntries = [];
  List<Entry> _investments = [];
  List<Person> people = [];
  Map<String, int> budgets = {};
  Set<int> _noSpend = {};
  int investGoal = 0;

  // ---- derived, rebuilt after every load ----
  late MonthSummary summary;
  late List<MonthTotal> trend; // 6 months ending at [month]
  late Ledger ledger;
  late InvestmentSummary investment;
  late List<Insight> insights;

  DateTime get today => dateOnly(clock());
  bool get canGoForward => month.isBefore(monthStart(today));

  Future<void> load() async {
    final m = month;
    final first = dayKey(addMonths(m, -5));
    final last = dayKey(DateTime(m.year, m.month, daysInMonth(m)));
    final results = await Future.wait([
      repo.entriesBetween(first, last),
      repo.entriesOfKinds({EntryKind.lent, EntryKind.repayment, EntryKind.borrowed, EntryKind.paidBack}),
      repo.entriesOfKinds({EntryKind.investment}),
      repo.people(),
      repo.budgets(),
      repo.noSpendDays(dayKey(m), last),
      repo.getInt(SettingKeys.investGoal),
    ]);
    if (m != month) return; // user moved on while loading
    _trendEntries = results[0] as List<Entry>;
    _ledgerEntries = results[1] as List<Entry>;
    _investments = results[2] as List<Entry>;
    people = results[3] as List<Person>;
    budgets = results[4] as Map<String, int>;
    _noSpend = results[5] as Set<int>;
    investGoal = results[6] as int;
    _derive();
    loading = false;
    hasData = true;
    notifyListeners();
  }

  void _derive() {
    final from = dayKey(month);
    summary = MonthSummary(
      month: month,
      today: today,
      entries: _trendEntries.where((e) => e.day >= from).toList(),
      budgets: budgets,
      noSpendDays: _noSpend,
    );
    trend = MonthTotal.lastMonths(_trendEntries, month, 6);
    ledger = Ledger.from(people, _ledgerEntries);
    final spentMonths = trend.reversed.skip(summary.isCurrentMonth ? 1 : 0).where((t) => t.spent > 0).take(3).toList();
    final avgSpend = spentMonths.isEmpty
        ? (summary.isCurrentMonth && summary.lastLoggableDay > 0
            ? summary.spent * summary.daysInThisMonth ~/ summary.lastLoggableDay
            : summary.spent)
        : spentMonths.fold(0, (a, t) => a + t.spent) ~/ spentMonths.length;
    investment = InvestmentSummary(
      investments: _investments,
      currentMonth: month,
      monthlyGoal: investGoal,
      averageMonthlySpend: avgSpend,
    );
    insights = InsightEngine.build(
      month: summary,
      ledger: ledger,
      investGoal: investGoal,
      investedThisMonth: investment.thisMonth,
      investStreak: investment.streak,
    );
  }

  Future<void> changeMonth(int delta) => _goTo(addMonths(month, delta));

  /// Switches to the month containing [day] (if not already viewed) and loads it,
  /// so [entriesOn] / [isNoSpend] cover that day. Used before opening quick entry.
  Future<void> showMonthOf(DateTime day) => _goTo(monthStart(day));

  Future<void> _goTo(DateTime next) async {
    if (next == month || next.isAfter(monthStart(today))) return;
    month = next;
    loading = true;
    notifyListeners();
    await load();
  }

  /// Entries saved on one calendar day (for the quick-entry sheet).
  /// Only days in the viewed month are loaded: call [showMonthOf] first.
  List<Entry> entriesOn(DateTime day) {
    final k = dayKey(day);
    return _trendEntries.where((e) => e.day == k).toList();
  }

  bool isNoSpend(DateTime day) => _noSpend.contains(dayKey(day));

  Person? personById(int? id) => id == null ? null : people.where((p) => p.id == id).firstOrNull;

  Future<void> saveEntries(List<Entry> entries, List<Person> newPeople) async {
    await repo.saveEntries(entries, newPeople: newPeople);
    if (entries.isNotEmpty) await repo.setNoSpend(entries.first.day, false);
    await load();
  }

  Future<void> deleteEntry(int id) async {
    await repo.deleteEntry(id);
    await load();
  }

  Future<void> setNoSpend(DateTime day, bool value) async {
    await repo.setNoSpend(dayKey(day), value);
    await load();
  }

  Future<void> setBudget(String category, int limitPaise) async {
    await repo.setBudget(category, limitPaise);
    await load();
  }

  Future<void> setInvestGoal(int paise) async {
    await repo.setInt(SettingKeys.investGoal, paise);
    await load();
  }
}
