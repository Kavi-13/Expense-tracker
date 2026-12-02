import '../core/format.dart';
import '../models/bulk_split.dart';
import '../models/categories.dart';
import '../models/insights.dart';
import '../models/ledger.dart';
import 'app_controller.dart';
import 'bulk_entry_controller.dart';

/// Ready-to-render values derived from [AppController], shared by every screen.
/// The one place for budget/goal ratios, budget status rules and chart slices,
/// so views never compute money totals or ratios themselves.

/// Income / spending / investing summed over the last [months] months.
typedef PeriodTotals = ({int months, int income, int spent, int invested});

/// One expense category's spend against its monthly limit (0 = no limit).
typedef BudgetLine = ({BudgetCategory category, int spent, int limit});

/// One slice of "where the investments sit".
typedef Holding = ({String name, int amount, double share});

/// One category of "where the money went": share of the month's spending and
/// size relative to the largest category (for the bar length).
typedef SpendShare = ({String name, int amount, double share, double ofTop});

/// Budget state of a spent/limit pair. Colour and caption both follow this.
enum BudgetStatus { noLimit, ok, nearLimit, over }

/// Share of a limit at which a budget counts as "limit reached".
const budgetWarnRatio = 0.95;

/// 50/30/20 rule: needs at most 50% of income, wants at most 30%, keep at least 20%.
const splitNeedsLimit = 0.5;
const splitWantsLimit = 0.3;
const splitKeptGoal = 0.2;

/// The single rule: over when spent > limit, near at ≥95%, else ok.
BudgetStatus budgetStatusOf(int spent, int limit) {
  if (limit <= 0) return BudgetStatus.noLimit;
  if (spent > limit) return BudgetStatus.over;
  if (spent >= limit * budgetWarnRatio) return BudgetStatus.nearLimit;
  return BudgetStatus.ok;
}

extension PeriodTotalsX on PeriodTotals {
  /// Net cash flow before investing.
  int get net => income - spent;
  double? get keptRatio => income == 0 ? null : (income - spent) / income;
  int get spentPerMonth => months == 0 ? 0 : spent ~/ months;
}

extension BudgetLineX on BudgetLine {
  bool get hasLimit => limit > 0;
  double get ratio => limit == 0 ? 0 : spent / limit;
  int get left => limit - spent;
  BudgetStatus get status => budgetStatusOf(spent, limit);

  /// "Over by ₹x" · "Limit reached" (≥95%) · "₹x left" · "No limit".
  String get caption => switch (status) {
        BudgetStatus.noLimit => 'No limit',
        BudgetStatus.over => 'Over by ${inr(-left)}',
        BudgetStatus.nearLimit => 'Limit reached',
        BudgetStatus.ok => '${inr(left)} left',
      };

  /// "₹spent / ₹limit", or just "₹spent" without a limit.
  String get figures => hasLimit ? '${inr(spent)} / ${inr(limit)}' : inr(spent);
}

extension BatchX on Batch {
  /// "₹945 × 30 days" (≈ when the split was uneven, e.g. ₹933.34 / ₹933.33).
  String get figures => '${total % days == 0 ? '' : '≈'}${inr(perDay)} × $days ${days == 1 ? 'day' : 'days'}';

  /// "1 Nov – 30 Nov" (one date when the split covers a single day).
  String get range {
    final a = dayShort.format(fromDayKey(firstDay)), b = dayShort.format(fromDayKey(lastDay));
    return a == b ? a : '$a – $b';
  }
}

extension BulkEntryViewModel on BulkEntryController {
  /// Total of the splits that saving will replace (0 when none).
  int get replacedTotal => sameBatches.fold(0, (a, b) => a + b.total);

  /// The higher per-day amount of the preview (₹945), or 0 before the form is valid.
  int get perDay => preview.isEmpty ? 0 : preview.first;
}

extension ViewModels on AppController {
  /// "November" — month name only, from the shared month title format.
  String get monthName => monthTitle.format(month).split(' ').first;

  /// Suggest "Add monthly salary" on Home: no income and no bulk split yet this month.
  bool get suggestMonthlySalary => summary.income == 0 && batchesInMonth.isEmpty;

  /// The saved bulk split with [id] in the viewed month, if any.
  Batch? batchById(int id) => batchesInMonth.where((b) => b.id == id).firstOrNull;

  // ---- budgets ----

  bool get hasBudget => summary.budgetTotal > 0;

  /// Spent / total budget (0 when there is no budget).
  double get budgetRatio => hasBudget ? summary.spent / summary.budgetTotal : 0;

  /// Whole-month budget status (same rule as each category).
  BudgetStatus get budgetStatus => budgetStatusOf(summary.spent, summary.budgetTotal);

  /// Every active category with this month's spend and limit (Budgets screen), in name order.
  /// Archived or deleted categories still appear while they have spend or a limit this month,
  /// so totals always add up.
  List<BudgetLine> get budgetLines {
    final seen = <String>{};
    final lines = <BudgetLine>[];
    for (final c in categories) {
      final spent = summary.spentByCategory[c.name] ?? 0;
      final limit = summary.budgets[c.name] ?? 0;
      if (c.archived && spent == 0 && limit == 0) continue;
      seen.add(c.name);
      lines.add((category: c, spent: spent, limit: limit));
    }
    // spend/limits under a name with no category record (e.g. old data)
    for (final name in {...summary.spentByCategory.keys, ...summary.budgets.keys}) {
      if (seen.contains(name)) continue;
      lines.add((
        category: BudgetCategory(name: name, kind: Need.want),
        spent: summary.spentByCategory[name] ?? 0,
        limit: summary.budgets[name] ?? 0,
      ));
    }
    return lines;
  }

  /// True when the viewed month has no limits yet but an earlier month does.
  bool get canCopyBudgets => summary.budgets.isEmpty && previousBudgetMonth != null;

  /// "October" (or "December 2025" when in another year) for "Copy from …"; null if none.
  String? get previousBudgetMonthName {
    final p = previousBudgetMonth;
    if (p == null) return null;
    return p.year == month.year ? monthTitle.format(p).split(' ').first : monthTitle.format(p);
  }

  /// True when the user has not created any (non-archived) category yet.
  bool get hasNoCategories => activeCategories.isEmpty;

  /// Archived categories, for the "Archived categories" section.
  List<BudgetCategory> get archivedCategories => categories.where((c) => c.archived).toList();

  /// One-tap suggestions whose name is not already taken (archived included).
  List<(String, Need)> get categorySuggestions =>
      [for (final s in Categories.suggestions) if (categoryNamed(s.$1) == null) s];

  // ---- 50/30/20 check (each category's own Need/Want tag) ----

  bool get needsOverLimit => summary.needsRatio > splitNeedsLimit;
  bool get wantsOverLimit => summary.wantsRatio > splitWantsLimit;
  bool get keptBelowGoal => (summary.keptRatio ?? 0) < splitKeptGoal;

  /// Only categories with a limit, most spent first (Home).
  List<BudgetLine> get budgetedLines => budgetLines.where((l) => l.hasLimit).toList()
    ..sort((a, b) => b.spent.compareTo(a.spent));

  /// This month's spend per category, largest first.
  List<SpendShare> get spendShares {
    final cats = summary.spentByCategory; // already sorted, largest first
    final total = summary.spent;
    if (cats.isEmpty || total <= 0) return const [];
    final top = cats.values.first;
    return [
      for (final e in cats.entries) (name: e.key, amount: e.value, share: e.value / total, ofTop: e.value / top),
    ];
  }

  // ---- investing ----

  /// This month's investment against the monthly goal (0 when no goal).
  double get investGoalRatio => investGoal <= 0 ? 0 : investment.thisMonth / investGoal;

  bool get investGoalMet => investGoal > 0 && investGoalRatio >= 1;

  /// Totals of the last [months] (1–6) months ending at the viewed month.
  PeriodTotals periodTotals(int months) {
    final n = months.clamp(1, trend.length);
    final ts = trend.skip(trend.length - n);
    return (
      months: n,
      income: ts.fold(0, (a, t) => a + t.income),
      spent: ts.fold(0, (a, t) => a + t.spent),
      invested: ts.fold(0, (a, t) => a + t.invested),
    );
  }

  /// Investment totals by category, largest first. Beyond [maxSlices] the
  /// smallest are folded into "Other" so the chart never needs more colours.
  List<Holding> investHoldings({int maxSlices = 6}) {
    final total = investment.total;
    if (total <= 0) return const [];
    final all = investment.byCategory.entries.toList();
    final out = <String, int>{};
    if (all.length <= maxSlices) {
      for (final e in all) {
        out[e.key] = e.value;
      }
    } else {
      final keep = all.where((e) => e.key != 'Other').take(maxSlices - 1);
      for (final e in keep) {
        out[e.key] = e.value;
      }
      out['Other'] = total - out.values.fold(0, (a, b) => a + b);
    }
    return [for (final e in out.entries) (name: e.key, amount: e.value, share: e.value / total)];
  }

  // ---- people ----

  /// People with any history, open balances first (already sorted by the ledger).
  List<PersonBalance> get peopleBalances => ledger.balances;

  // ---- insights ----

  /// How many insights there are of each level (levels with none are left out).
  Map<InsightLevel, int> get insightCounts {
    final m = <InsightLevel, int>{};
    for (final i in insights) {
      m[i.level] = (m[i.level] ?? 0) + 1;
    }
    return {for (final l in InsightLevel.values) if (m[l] != null) l: m[l]!};
  }

  /// Short summary sentence for the top of Insights.
  String get monthInOneLine {
    final s = summary;
    final kept = s.keptRatio;
    final first = kept == null
        ? 'No income logged yet'
        : (kept < 0 ? 'You spent more than you earned' : 'You kept ${pct(kept)}');
    String pace = '';
    if (s.budgetTotal > 0 && s.isCurrentMonth) {
      pace = s.spent <= s.pacePerDay * s.lastLoggableDay ? ' and spending is on pace' : ' and spending is ahead of pace';
    } else if (s.budgetTotal > 0 && s.isPastMonth) {
      pace = s.spent <= s.budgetTotal ? ' and stayed within budget' : ' and went over budget';
    }
    final urgent = [for (final i in insights) if (i.level == InsightLevel.risk || i.level == InsightLevel.watch) i.title];
    final String next;
    if (urgent.isEmpty) {
      next = 'Nothing needs you right now.';
    } else if (urgent.length == 1) {
      next = 'One thing needs you: ${urgent.first}.';
    } else {
      next = '${urgent.length} things need you. Start with “${urgent[0]}” and “${urgent[1]}”.';
    }
    return '$first$pace. $next';
  }
}
