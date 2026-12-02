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

  test('suggestions have unique names', () {
    final names = Categories.suggestions.map((s) => s.$1.toLowerCase());
    expect(names.toSet().length, names.length);
  });
}
