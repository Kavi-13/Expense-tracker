import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/bulk_split.dart';
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/entry.dart';

import 'fixtures.dart';

/// A realistic dataset for backup tests: the sample month, two bulk salary batches,
/// every master type (archived + obligation + liquidity), unicode names, a large
/// amount, budgets in two months and a few settings.
Future<void> seedBackupData(BudgetRepository repo) async {
  await seedSample(repo);
  await repo.addCategory('Salary', Need.want, type: MasterType.income);
  await repo.addCategory('AU', Need.want, type: MasterType.income);
  await repo.addCategory('Mutual fund SIP', Need.want, type: MasterType.investment, liquidity: Liquidity.growth);
  await repo.addCategory('Emergency fund', Need.want, type: MasterType.investment, liquidity: Liquidity.liquid);
  final emi = await repo.addCategory('Home loan EMI', Need.need);
  await repo.updateCategory(emi.copyWith(isObligation: true));
  final old = await repo.addCategory('Old hobby', Need.want);
  await repo.updateCategory(old.copyWith(archived: true));
  await repo.addCategory('चाय & नाश्ता', Need.want); // unicode name
  await repo.saveEntries([
    ...BulkSplit.entries(totalPaise: rs(28350), month: DateTime(2026, 10), kind: EntryKind.income, category: 'Salary', batchId: 1700000000000001),
    ...BulkSplit.entries(totalPaise: rs(28350), month: DateTime(2026, 11), kind: EntryKind.income, category: 'Salary', batchId: 1700000000000002),
    Entry(kind: EntryKind.expense, amountPaise: 9007199254740000, day: nov(3), category: 'Home loan EMI', note: 'big one'),
    Entry(kind: EntryKind.expense, amountPaise: 4550, day: nov(3), category: 'चाय & नाश्ता', note: 'Ünïcødé "quotes" \\ back\nnew line 😀'),
    e(EntryKind.borrowed, 1200, n(4), person: -1),
    e(EntryKind.paidBack, 200, n(6), person: -1),
  ], newPeople: const [Person(name: 'Zoë Ñandú 李', phone: '+91 98765 43210')]);
  await repo.setBudget(202610, 'Outing', rs(8000));
  await repo.setBudget(202611, 'चाय & नाश्ता', rs(500));
  await repo.setInt(SettingKeys.investGoal, rs(7500));
  await repo.setInt(SettingKeys.payday, 7);
  await repo.setInt(SettingKeys.themePref, 2);
}
