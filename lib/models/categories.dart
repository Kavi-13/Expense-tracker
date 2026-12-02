/// Category definitions. Expense categories are created by the user (stored in the
/// database as [BudgetCategory]); only income/investment lists and suggestions live here.
enum Need { need, want }

/// How quickly invested money can be reached in an emergency (spec §2.3).
/// liquid: safe and at hand · growth: sellable but volatile · locked: long lock-in.
enum Liquidity { liquid, growth, locked }

/// A user-created expense category with its Need/Want tag.
class BudgetCategory {
  final int? id;
  final String name;
  final Need kind;
  final bool archived; // hidden from pickers; history keeps it

  /// A fixed obligation (EMI, loan repayment, rent if the user chooses).
  /// Drives FOIR (A10) and is left out of impulse-day detection (A7).
  final bool isObligation;

  const BudgetCategory({
    this.id,
    required this.name,
    required this.kind,
    this.archived = false,
    this.isObligation = false,
  });

  BudgetCategory copyWith({String? name, Need? kind, bool? archived, bool? isObligation}) => BudgetCategory(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        archived: archived ?? this.archived,
        isObligation: isObligation ?? this.isObligation,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'archived': archived ? 1 : 0,
        'obligation': isObligation ? 1 : 0,
      };
  factory BudgetCategory.fromMap(Map<String, Object?> m) => BudgetCategory(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: Need.values.byName(m['kind'] as String),
        archived: (m['archived'] as int? ?? 0) == 1,
        isObligation: (m['obligation'] as int? ?? 0) == 1,
      );
}

class Categories {
  Categories._();

  /// One-tap suggestions shown when the user has few categories. Not created automatically.
  static const suggestions = <(String, Need)>[
    ('Family', Need.need),
    ('Food & groceries', Need.need),
    ('Rent', Need.need),
    ('Transport', Need.need),
    ('Recharge & bills', Need.need),
    ('Health', Need.need),
    ('Shopping', Need.want),
    ('Outing', Need.want),
    ('Subscriptions', Need.want),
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

  /// Liquidity class of each investment category (spec §2.3). The single source
  /// for the runway (A2) and barbell (A13) maths.
  static const investmentLiquidity = <String, Liquidity>{
    'Mutual fund SIP': Liquidity.growth,
    'Emergency fund': Liquidity.liquid,
    'Stocks': Liquidity.growth,
    'PPF': Liquidity.locked,
    'FD / RD': Liquidity.liquid,
    'Digital gold': Liquidity.growth,
    'NPS': Liquidity.locked,
    'Other': Liquidity.growth,
  };

  /// Liquidity of an investment category; unknown names count as growth (like "Other").
  static Liquidity liquidityOf(String? category) => investmentLiquidity[category] ?? Liquidity.growth;

  static const maxNameLength = 30;

  /// Trimmed, single-spaced name; null if empty or too long.
  static String? cleanName(String raw) {
    final n = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (n.isEmpty || n.length > maxNameLength) return null;
    return n;
  }
}

/// Thrown when a category name is already used (names are case-insensitive).
class DuplicateCategoryError implements Exception {
  final String name;
  const DuplicateCategoryError(this.name);
  @override
  String toString() => 'A category called "$name" already exists';
}
