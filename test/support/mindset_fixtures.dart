// Fixtures for the money-mindset tests (docs/money_mindset_algorithms.md).
//
// Everything is built straight into MindsetHistory, so the tests never touch the
// repository / controller layer. Amounts in helper arguments are rupees; the
// models get integer paise.
import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/models/bulk_split.dart';
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/ledger.dart';
import 'package:budget_tracker/models/mindset/score.dart';

/// Rupees → paise.
int rp(num rupees) => (rupees * 100).round();

// Category names from the spec / Categories lists.
const food = 'Food & groceries';
const rent = 'Rent';
const transport = 'Transport';
const health = 'Health';
const shopping = 'Shopping';
const outing = 'Outing';
const emi = 'Car loan EMI';
const salary = 'Salary';
const au = 'AU';
const sip = 'Mutual fund SIP';
const ef = 'Emergency fund';
const ppf = 'PPF';
const fd = 'FD / RD';
const stocks = 'Stocks';

const mindsetCategories = <BudgetCategory>[
  BudgetCategory(name: food, kind: Need.need),
  BudgetCategory(name: rent, kind: Need.need),
  BudgetCategory(name: transport, kind: Need.need),
  BudgetCategory(name: health, kind: Need.need),
  BudgetCategory(name: shopping, kind: Need.want),
  BudgetCategory(name: outing, kind: Need.want),
  BudgetCategory(name: emi, kind: Need.need, isObligation: true),
];

/// Builder for one user's history as of [asOf].
class Fx {
  Fx(this.asOf, {this.investGoal = 0, this.payday = 1});

  final DateTime asOf;
  num investGoal; // rupees, 0 = not set
  int payday;
  List<BudgetCategory> categories = mindsetCategories;
  final entries = <Entry>[];
  final noSpend = <int>{};
  final budgets = <int, Map<String, int>>{};
  final people = <Person>[];
  final ledgerEntries = <Entry>[];
  var _batch = 1;

  DateTime get thisMonth => monthStart(asOf);

  /// The [n] calendar months before [asOf]'s month, oldest first.
  List<DateTime> pastMonths(int n) => [for (var i = n; i >= 1; i--) addMonths(thisMonth, -i)];

  /// [days] days before [asOf].
  DateTime ago(int days) => fromDayKey(dayKey(asOf) - days);

  Entry _e(EntryKind k, DateTime d, num rupees, String? cat, {int? person, int? batch}) =>
      Entry(kind: k, amountPaise: rp(rupees), day: dayKey(d), category: cat, personId: person, batchId: batch);

  void expense(DateTime d, num rupees, [String cat = food]) => entries.add(_e(EntryKind.expense, d, rupees, cat));
  void income(DateTime d, num rupees, [String cat = salary]) => entries.add(_e(EntryKind.income, d, rupees, cat));
  void invest(DateTime d, num rupees, [String cat = sip]) => entries.add(_e(EntryKind.investment, d, rupees, cat));
  void repayment(DateTime d, num rupees) => entries.add(_e(EntryKind.repayment, d, rupees, null, person: 99));

  /// A bulk split (like salary ÷ days), exact to the paisa.
  void bulk(DateTime month, EntryKind kind, num rupees, String cat, {int fromDay = 1, int? toDay}) =>
      entries.addAll(BulkSplit.entries(
          totalPaise: rp(rupees), month: month, kind: kind, category: cat, batchId: _batch++, fromDay: fromDay, toDay: toDay));

  void markNoSpend(DateTime d) => noSpend.add(dayKey(d));
  void budget(DateTime month, String cat, num rupees) => (budgets[monthKey(month)] ??= {})[cat] = rp(rupees);

  Person person(String name) {
    final p = Person(id: people.length + 1, name: name);
    people.add(p);
    return p;
  }

  void lend(Person p, DateTime d, num rupees) => ledgerEntries.add(_e(EntryKind.lent, d, rupees, null, person: p.id));
  void borrow(Person p, DateTime d, num rupees) =>
      ledgerEntries.add(_e(EntryKind.borrowed, d, rupees, null, person: p.id));

  /// One synthetic month:
  /// * [income] is a bulk split over the whole month (never a logged day),
  /// * [side] incomes are bulk single-day entries on day 1 (never logged days),
  /// * [need] / [want] are spread as hand entries over days 1..[logged],
  ///   (no spend at all → those days are marked "no spend"),
  /// * [obligation] is one hand entry on day 1, [invest] one on [investDay].
  void month(
    DateTime m, {
    num income = 0,
    String incomeCat = salary,
    Map<String, num> side = const {},
    num need = 0,
    num want = 0,
    String needCat = food,
    String wantCat = shopping,
    num obligation = 0,
    int? logged,
    num invest = 0,
    String investCat = sip,
    int investDay = 1,
  }) {
    final days = logged ?? daysInMonth(m);
    if (income > 0) bulk(m, EntryKind.income, income, incomeCat);
    side.forEach((c, v) {
      if (v > 0) bulk(m, EntryKind.income, v, c, fromDay: 1, toDay: 1);
    });
    void spread(num total, String cat) {
      if (total <= 0 || days == 0) return;
      final per = BulkSplit.amounts(rp(total), days);
      for (var i = 0; i < days; i++) {
        entries.add(Entry(kind: EntryKind.expense, amountPaise: per[i], day: dayKey(DateTime(m.year, m.month, i + 1)), category: cat));
      }
    }

    spread(need, needCat);
    spread(want, wantCat);
    if (need <= 0 && want <= 0) {
      for (var d = 1; d <= days; d++) {
        markNoSpend(DateTime(m.year, m.month, d));
      }
    }
    if (obligation > 0) expense(DateTime(m.year, m.month, 1), obligation, emi);
    if (invest > 0) this.invest(DateTime(m.year, m.month, investDay), invest, investCat);
  }

  MindsetHistory history({int monthCount = 13}) => MindsetHistory(
        asOf: asOf,
        entries: entries,
        noSpendDays: noSpend,
        budgets: budgets,
        categories: categories,
        investments: entries.where((e) => e.kind == EntryKind.investment).toList(),
        ledger: Ledger.from(people, ledgerEntries),
        investGoal: rp(investGoal),
        payday: payday,
        monthCount: monthCount,
      );

  MindsetReport report({Map<MindsetMetric, InsightLevel> previousLevels = const {}, int? previousScore}) =>
      MindsetReport.compute(history(), previousLevels: previousLevels, previousScore: previousScore);
}

/// A plain feed item as the legacy InsightEngine would produce it.
Insight legacy(InsightLevel level, String id, [String title = 'legacy']) => Insight(level, title, 'body', id: id);

double _c01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

/// A14 sub-scores computed straight from the spec table (Part 3 §A14), from the
/// metric results' public numbers. Null = component unavailable or (for income
/// resilience) a case the spec table does not define.
Map<String, double?> specSubScores(MindsetReport r) {
  final s = r.savingsRate, room = r.roomForError, pyf = r.payYourselfFirst, comp = r.compounding;
  final creep = r.lifestyleCreep, drift = r.wantsDrift, imp = r.impulseDays, debt = r.debtPressure;
  final inc = r.incomeConcentration;
  double? lifestyle() {
    if (!creep.available) return null;
    final gap = creep.creepGap! < 0 ? 0.0 : creep.creepGap!;
    final base = 100 * _c01(1 - gap / 0.15);
    // "if a raise happened": read as income up ≥ 5% (the A6 meaning of "income rose").
    if ((creep.incomeGrowth ?? 0) >= 0.05 && creep.raiseRetained != null) {
      return (base + 100 * _c01(creep.raiseRetained!)) / 2;
    }
    return base;
  }

  double? awareness() {
    if (!drift.available || !imp.available) return null; // spec defines only the full formula
    final v = 100 - 40 * _c01(drift.drift! / 0.10) - 60 * _c01(imp.impulseShare! / 0.40);
    return v < 0 ? 0 : v;
  }

  double? income() {
    if (!inc.available) return null;
    if (inc.covers) return 100;
    if (inc.singleSource) return 60;
    if (inc.volatileSide) return 40;
    return null;
  }

  double max(double a, double b) => a > b ? a : b;
  return {
    'Savings rate': s.available ? 100 * _c01(s.rate! / 0.30) : null,
    'Room for error': room.available ? room.score!.toDouble() : null,
    'Pay yourself first': pyf.available ? 100 * pyf.rate6! : null,
    'Compounding': comp.available ? 100 * (0.6 * comp.consistency! + 0.4 * _c01(comp.currentRun / 12)) : null,
    'Lifestyle discipline': lifestyle(),
    'Spending awareness': awareness(),
    'Debt freedom': debt.available ? 100 * (1 - _c01(max(debt.foir! / 0.5, debt.debtLoad! / 1.0))) : null,
    'Income resilience': income(),
  };
}

/// Every title/body in [r] and [feed] that breaks the spec's tone rules.
List<String> toneViolations(Iterable<String> texts) => [
      for (final t in texts)
        if (RegExp(r'\bbad\b|\bfail|you should', caseSensitive: false).hasMatch(t)) t,
    ];
