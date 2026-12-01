/// The one place categories are defined.
enum Need { need, want }

class ExpenseCategory {
  final String name;
  final Need kind;
  const ExpenseCategory(this.name, this.kind);
}

class Categories {
  Categories._();

  static const expense = [
    ExpenseCategory('Family', Need.need),
    ExpenseCategory('Food & groceries', Need.need),
    ExpenseCategory('Transport', Need.need),
    ExpenseCategory('Recharge & bills', Need.need),
    ExpenseCategory('Health', Need.need),
    ExpenseCategory('Shopping', Need.want),
    ExpenseCategory('Cloud', Need.want),
    ExpenseCategory('Outing', Need.want),
    ExpenseCategory('Other', Need.want),
  ];

  static const income = ['Salary', 'AU', 'Business', 'Gift', 'Family', 'Other'];

  static const investment = [
    'Mutual fund SIP',
    'Emergency fund',
    'Stocks',
    'PPF',
    'FD / RD',
    'Digital gold',
    'NPS',
    'Other',
  ];

  static const emergencyFund = 'Emergency fund';

  static List<String> get expenseNames => [for (final c in expense) c.name];

  static Need needOf(String category) =>
      expense.firstWhere((c) => c.name == category, orElse: () => const ExpenseCategory('', Need.want)).kind;
}
