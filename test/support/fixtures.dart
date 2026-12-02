import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/entry.dart';

/// Rupees → paise.
int rs(num rupees) => (rupees * 100).round();

int nov(int d) => dayKey(DateTime(2026, 11, d));

Entry e(EntryKind kind, num rupees, DateTime day, {String? cat, int? person, int? id}) =>
    Entry(id: id, kind: kind, amountPaise: rs(rupees), day: dayKey(day), category: cat, personId: person);

Entry exp(num rupees, DateTime day, [String cat = 'Food & groceries']) => e(EntryKind.expense, rupees, day, cat: cat);
Entry inc(num rupees, DateTime day, [String cat = 'Salary']) => e(EntryKind.income, rupees, day, cat: cat);
Entry inv(num rupees, DateTime day, [String cat = 'Mutual fund SIP']) => e(EntryKind.investment, rupees, day, cat: cat);

final today = DateTime(2026, 11, 24);
DateTime n(int d) => DateTime(2026, 11, d);

/// The design canvas' sample month: November 2026, today = 24th.
class SampleMonth {
  static const ravi = Person(id: 1, name: 'Ravi Kumar');

  /// monthKey of November 2026, the month the sample budgets belong to.
  static const monthKey = 202611;

  /// The user-created expense categories the sample uses, with their Need/Want tag.
  static const categoryKinds = <String, Need>{
    'Family': Need.need,
    'Food & groceries': Need.need,
    'Recharge & bills': Need.need,
    'Transport': Need.need,
    'Outing': Need.want,
    'Shopping': Need.want,
  };

  static const budgets = <String, int>{
    'Food & groceries': 600000,
    'Recharge & bills': 150000,
    'Outing': 1000000,
    'Transport': 200000,
    'Shopping': 500000,
  };

  /// Saturdays 7/14/21 are big; other logged days are small.
  /// Days 3, 10 and 17 (Tuesdays) are left unlogged; day 12 is a no-spend day.
  static List<Entry> entries() => [
        exp(5200, n(7), 'Outing'),
        exp(2650, n(14), 'Outing'),
        exp(3100, n(21), 'Shopping'),
        // smaller days
        for (final d in [1, 2, 4, 5, 6, 8, 9, 11, 13, 15, 16, 18, 19, 20, 22, 23, 24]) exp(300, n(d)),
        exp(1540, n(5), 'Recharge & bills'),
        exp(800, n(9), 'Transport'),
        exp(2000, n(16), 'Family'),
        inc(28350, n(1), 'Salary'),
        inc(15000, n(2), 'AU'),
        inv(7500, n(2), 'Mutual fund SIP'),
        inv(1000, n(15), 'Emergency fund'),
      ];

  static Set<int> noSpend() => {nov(12)};

  /// Lent 3,500 on 17 Oct, 2,000 repaid on 10 Nov.
  static List<Entry> ledgerEntries() => [
        e(EntryKind.lent, 3500, DateTime(2026, 10, 17), person: 1),
        e(EntryKind.repayment, 2000, n(10), person: 1),
      ];
}

/// Writes the whole sample into [repo]: categories, people + entries, no-spend
/// days and November's budgets. Ravi gets id 1, as the fixtures expect.
Future<void> seedSample(BudgetRepository repo) async {
  for (final c in SampleMonth.categoryKinds.entries) {
    await repo.addCategory(c.key, c.value);
  }
  await repo.saveEntries(
    [...SampleMonth.entries(), ...SampleMonth.ledgerEntries()],
    newPeople: const [Person(name: 'Ravi Kumar')],
  );
  for (final d in SampleMonth.noSpend()) {
    await repo.setNoSpend(d, true);
  }
  for (final b in SampleMonth.budgets.entries) {
    await repo.setBudget(SampleMonth.monthKey, b.key, b.value);
  }
}
