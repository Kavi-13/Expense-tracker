import 'package:budget_tracker/models/categories.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Categories.cleanName', () {
    test('trims and collapses inner whitespace', () {
      expect(Categories.cleanName('  Pet  care '), 'Pet care');
      expect(Categories.cleanName('Gym\t\n fees'), 'Gym fees');
      expect(Categories.cleanName('Food & groceries'), 'Food & groceries');
    });

    test('empty or whitespace-only is null', () {
      expect(Categories.cleanName(''), isNull);
      expect(Categories.cleanName('   '), isNull);
    });

    test('max length counts the cleaned name', () {
      final thirty = 'a' * Categories.maxNameLength;
      expect(Categories.maxNameLength, 30);
      expect(Categories.cleanName(thirty), thirty);
      expect(Categories.cleanName('  $thirty  '), thirty);
      expect(Categories.cleanName('${thirty}b'), isNull);
      // 31 chars only because of double spaces → fine after collapsing
      expect(Categories.cleanName('${'a' * 14}  ${'b' * 15}'), '${'a' * 14} ${'b' * 15}');
    });
  });

  test('BudgetCategory map round trip', () {
    const c = BudgetCategory(id: 3, name: 'Outing', kind: Need.want, archived: true);
    final back = BudgetCategory.fromMap(c.toMap());
    expect((back.id, back.name, back.kind, back.archived), (3, 'Outing', Need.want, true));
    final renamed = c.copyWith(name: 'Fun', archived: false);
    expect((renamed.id, renamed.name, renamed.kind, renamed.archived), (3, 'Fun', Need.want, false));
  });

  test('typed record map round trip; copyWith keeps type and liquidity', () {
    const c = BudgetCategory(id: 4, type: MasterType.investment, name: 'PPF', liquidity: Liquidity.locked);
    expect(c.toMap()['type'], 'investment');
    expect(c.toMap()['liquidity'], 'locked');
    final back = BudgetCategory.fromMap(c.toMap());
    expect((back.id, back.type, back.name, back.liquidity), (4, MasterType.investment, 'PPF', Liquidity.locked));
    final moved = c.copyWith(name: 'Public PF', liquidity: Liquidity.growth);
    expect((moved.id, moved.type, moved.liquidity), (4, MasterType.investment, Liquidity.growth));
    expect(c.copyWith(archived: true).liquidity, Liquidity.locked);
    const inc = BudgetCategory(type: MasterType.income, name: 'Salary');
    expect(BudgetCategory.fromMap(inc.toMap()).liquidity, isNull);
    expect(BudgetCategory.fromMap(inc.toMap()).type, MasterType.income);
  });

  test('a row without type/liquidity (pre-v5) reads as an expense category', () {
    final c = BudgetCategory.fromMap({'id': 1, 'name': 'Rent', 'kind': 'need', 'archived': 0});
    expect((c.type, c.liquidity, c.isObligation), (MasterType.expense, null, false));
  });

  test('MasterType labels and DuplicateCategoryError message', () {
    expect(MasterType.values.map((t) => t.label), ['Category', 'Income source', 'Investment type']);
    expect(const DuplicateCategoryError('Outing').toString(), 'A category called "Outing" already exists');
    expect(const DuplicateCategoryError('Outing').type, MasterType.expense);
    expect(const DuplicateCategoryError('AU', MasterType.income).toString(), 'An income source called "AU" already exists');
    expect(const DuplicateCategoryError('PPF', MasterType.investment).toString(),
        'An investment type called "PPF" already exists');
  });

  test('liquidityOf: suggestion defaults, unknown and null are growth; every suggestion has one', () {
    expect(Categories.liquidityOf('Emergency fund'), Liquidity.liquid);
    expect(Categories.liquidityOf('PPF'), Liquidity.locked);
    expect(Categories.liquidityOf('Crypto'), Liquidity.growth);
    expect(Categories.liquidityOf(null), Liquidity.growth);
    expect(Categories.investmentLiquidity.keys.toSet(), Categories.investment.toSet());
  });

  test('suggestions have unique names', () {
    final names = Categories.suggestions.map((s) => s.$1.toLowerCase());
    expect(names.toSet().length, names.length);
  });
}
