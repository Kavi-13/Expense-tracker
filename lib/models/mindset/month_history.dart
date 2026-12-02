import '../../core/format.dart';
import '../categories.dart';
import '../entry.dart';
import '../ledger.dart';
import '../month_summary.dart';
import 'stats.dart';

/// Spend on one logged calendar day (spec A7 `d[t]`): non-bulk expenses only,
/// obligation categories (EMI, rent…) left out because they are planned.
class DaySpend {
  final DateTime date;
  final int total;
  final int want;
  final Map<String, int> byCategory;
  const DaySpend(this.date, this.total, this.want, this.byCategory);

  double get wantFraction => total == 0 ? 0 : want / total;
}

/// Investment principal of one calendar month (A9, A11). Principal only: no prices.
class InvestMonth {
  final DateTime month;
  final int invested;
  final Map<int, int> byDay; // day of month → paise
  final Map<String, int> byCategory;
  const InvestMonth(this.month, this.invested, this.byDay, this.byCategory);

  bool get active => invested > 0;
  int? get firstDay => byDay.isEmpty ? null : byDay.keys.reduce((a, b) => a < b ? a : b);
}

/// Cumulative principal by liquidity class (spec §2.3). Locked money is kept
/// apart: it is for compounding, not emergencies.
class InvestmentPosition {
  final Map<String, int> byCategory; // largest first
  final int liquid, growth, locked;
  const InvestmentPosition(this.byCategory, this.liquid, this.growth, this.locked);

  int get total => liquid + growth + locked;

  factory InvestmentPosition.of(Iterable<Entry> investments, [Liquidity Function(String)? liquidityOf]) {
    final classOf = liquidityOf ?? Categories.liquidityOf;
    final m = <String, int>{};
    var liquid = 0, growth = 0, locked = 0;
    for (final e in investments) {
      final c = e.category ?? 'Other';
      m[c] = (m[c] ?? 0) + e.amountPaise;
      switch (classOf(c)) {
        case Liquidity.liquid:
          liquid += e.amountPaise;
        case Liquidity.growth:
          growth += e.amountPaise;
        case Liquidity.locked:
          locked += e.amountPaise;
      }
    }
    final sorted = Map.fromEntries(m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
    return InvestmentPosition(sorted, liquid, growth, locked);
  }
}

/// Everything the mindset metrics read: a calendar series of [MonthSummary]s
/// ending at [asOf]'s month, all-time investments and the people ledger.
/// Pure: built from entries, never reads storage.
class MindsetHistory {
  /// The day the analysis is "as of": today for the current month, or the last
  /// day of a past month being viewed.
  final DateTime asOf;

  /// Calendar months, oldest first; the last one is [asOf]'s month.
  final List<MonthSummary> months;

  final Map<String, Need> categoryKinds;
  final Set<String> obligationCategories;

  /// Every investment entry up to [asOf], oldest first.
  final List<Entry> investments;
  final Ledger ledger;

  /// Monthly investment goal (paise); 0 when not set.
  final int investGoal;

  /// Day of month the salary arrives (1–31).
  final int payday;

  final List<Entry> _entries;

  MindsetHistory._(this.asOf, this.months, this.categoryKinds, this.obligationCategories, this.investments,
      this.ledger, this.investGoal, this.payday, this._entries, this.liquidityByCategory);

  /// Investment type → liquidity, from the user's investment-type records.
  final Map<String, Liquidity> liquidityByCategory;

  /// [entries] should cover at least the [monthCount] calendar months ending at
  /// [asOf] (all kinds). [budgets] is monthKey → category → paise.
  factory MindsetHistory({
    required DateTime asOf,
    required List<Entry> entries,
    required Set<int> noSpendDays,
    required Map<int, Map<String, int>> budgets,
    required List<BudgetCategory> categories,
    required List<Entry> investments,
    required Ledger ledger,
    int investGoal = 0,
    int payday = 1,
    int monthCount = 13,
  }) {
    final day = dateOnly(asOf);
    final last = dayKey(day);
    final expense = categories.where((c) => c.type == MasterType.expense).toList();
    final kinds = {for (final c in expense) c.name: c.kind};
    final liquidity = {
      for (final c in categories)
        if (c.type == MasterType.investment && c.liquidity != null) c.name: c.liquidity!,
    };
    final inRange = entries.where((e) => e.day <= last).toList();
    final months = <MonthSummary>[
      for (var i = monthCount - 1; i >= 0; i--)
        () {
          final m = addMonths(monthStart(day), -i);
          final from = dayKey(m), to = dayKey(DateTime(m.year, m.month, daysInMonth(m)));
          return MonthSummary(
            month: m,
            today: day,
            entries: inRange.where((e) => e.day >= from && e.day <= to).toList(),
            budgets: budgets[monthKey(m)] ?? const {},
            categoryKinds: kinds,
            noSpendDays: noSpendDays,
          );
        }(),
    ];
    return MindsetHistory._(
      day,
      months,
      kinds,
      {for (final c in expense) if (c.isObligation) c.name},
      [...investments.where((e) => e.kind == EntryKind.investment && e.day <= last)]
        ..sort((a, b) => a.day.compareTo(b.day)),
      ledger,
      investGoal,
      payday.clamp(1, 31),
      inRange,
      liquidity,
    );
  }

  int get todayKey => dayKey(asOf);

  /// True when [m] is a finished calendar month as of [asOf] (the asOf month
  /// counts once its last day is reached, so a past month viewed is complete).
  bool isComplete(MonthSummary m) =>
      m.month.isBefore(monthStart(asOf)) || asOf.day == daysInMonth(asOf);

  /// The month still in progress, or null when [asOf] is a month's last day.
  MonthSummary? get current => isComplete(months.last) ? null : months.last;

  final Map<DateTime, Set<int>> _loggedCache = {};

  /// Spec §2.2: a logged day has a non-bulk EXPENSE entry or a "no spend" mark.
  /// (Stricter than the Home calendar, where any manual entry clears the red day:
  /// a day with only income or an investment says nothing about spending.)
  Set<int> loggedDaysOf(MonthSummary m) => _loggedCache.putIfAbsent(m.month, () {
        final spendDays = {
          for (final e in m.entries)
            if (e.kind == EntryKind.expense && !e.isBulk) fromDayKey(e.day).day,
        };
        return {
          for (var d = 1; d <= m.lastLoggableDay; d++)
            if (spendDays.contains(d) || m.dayState(d) == DayState.noSpend) d,
        };
      });

  /// Spec §2.2: complete, ≥ 60% of days logged (expense or "no spend"), and income > 0.
  bool isUsable(MonthSummary m) =>
      isComplete(m) && loggedDaysOf(m).length * 5 >= m.daysInThisMonth * 3 && m.income > 0;

  /// Spec A4: the month's spend without tail-event days — a single day ≥ 10% of the
  /// month's income and ≥ 3× its median logged day, mostly Need spend (≥ 50%).
  /// One-off shocks (a hospital bill) are not lifestyle.
  int spentWithoutTailEvents(MonthSummary m) {
    final days = loggedDaysOf(m);
    if (days.isEmpty || m.income <= 0) return m.spent;
    final perDay = <int, int>{}, needPerDay = <int, int>{};
    for (final e in m.entries.where((e) => e.kind == EntryKind.expense && !e.isBulk)) {
      final d = fromDayKey(e.day).day;
      perDay[d] = (perDay[d] ?? 0) + e.amountPaise;
      if ((categoryKinds[e.category] ?? Need.want) == Need.need) needPerDay[d] = (needPerDay[d] ?? 0) + e.amountPaise;
    }
    final median = Stats.median([for (final d in days) (perDay[d] ?? 0).toDouble()]);
    var tails = 0;
    perDay.forEach((d, v) {
      if (v * 10 >= m.income && v >= 3 * median && (needPerDay[d] ?? 0) * 2 >= v) tails += v;
    });
    return m.spent - tails;
  }

  late final List<MonthSummary> _usable = months.where(isUsable).toList();

  /// Number of usable months in the loaded window.
  int get usableCount => _usable.length;

  /// The last [n] usable months, oldest first (fewer if not enough). Gaps are skipped.
  List<MonthSummary> lastUsable(int n) => _usable.length <= n ? _usable : _usable.sublist(_usable.length - n);

  int obligationSpent(MonthSummary m) =>
      Stats.sum([for (final c in obligationCategories) m.spentByCategory[c] ?? 0]);

  /// Average monthly real income over the last 3 usable months (0 if none).
  int get recentMonthlyIncome => Stats.avg([for (final m in lastUsable(3)) m.income]);

  // ---- investments ----

  late final InvestmentPosition position = InvestmentPosition.of(investments, liquidityOf);

  /// Liquidity of an investment type: the user's record, else the suggestion default.
  Liquidity liquidityOf(String category) => liquidityByCategory[category] ?? Categories.liquidityOf(category);

  /// Calendar months from the first investment month to [asOf]'s month (empty if never invested).
  late final List<InvestMonth> investMonths = () {
    if (investments.isEmpty) return <InvestMonth>[];
    final first = monthStart(fromDayKey(investments.first.day));
    final out = <InvestMonth>[];
    for (var m = first; !m.isAfter(monthStart(asOf)); m = addMonths(m, 1)) {
      final from = dayKey(m), to = dayKey(DateTime(m.year, m.month, daysInMonth(m)));
      final byDay = <int, int>{};
      final byCat = <String, int>{};
      var total = 0;
      for (final e in investments.where((e) => e.day >= from && e.day <= to)) {
        final d = fromDayKey(e.day).day;
        byDay[d] = (byDay[d] ?? 0) + e.amountPaise;
        final c = e.category ?? 'Other';
        byCat[c] = (byCat[c] ?? 0) + e.amountPaise;
        total += e.amountPaise;
      }
      out.add(InvestMonth(m, total, byDay, byCat));
    }
    return out;
  }();

  // ---- daily spend (A7) ----

  /// Logged days among the last [days] calendar days ending at [asOf], oldest first.
  /// Bulk entries never count, and obligation categories are left out.
  List<DaySpend> loggedDays({int days = 60}) {
    final byMonth = {for (final m in months) monthKey(m.month): m};
    final from = todayKey - days + 1;
    final perDay = <int, List<Entry>>{};
    for (final e in _entries) {
      if (e.kind == EntryKind.expense && !e.isBulk && e.day >= from && !obligationCategories.contains(e.category)) {
        perDay.putIfAbsent(e.day, () => []).add(e);
      }
    }
    final out = <DaySpend>[];
    for (var k = from; k <= todayKey; k++) {
      final date = fromDayKey(k);
      final m = byMonth[monthKey(date)];
      if (m == null) continue;
      if (!loggedDaysOf(m).contains(date.day)) continue; // spec §2.2 logged day
      var total = 0, want = 0;
      final byCat = <String, int>{};
      for (final e in perDay[k] ?? const <Entry>[]) {
        final c = e.category ?? 'Other';
        total += e.amountPaise;
        byCat[c] = (byCat[c] ?? 0) + e.amountPaise;
        if ((categoryKinds[c] ?? Need.want) == Need.want) want += e.amountPaise;
      }
      out.add(DaySpend(date, total, want, byCat));
    }
    return out;
  }
}
