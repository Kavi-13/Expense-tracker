/// Every money movement is one [Entry]. [kind] decides how it counts.
enum EntryKind {
  expense, // spent
  income, // real income
  repayment, // someone paid back what they owed you (settles receivable, not income)
  investment, // kept, not spent
  lent, // receivable: you gave money, to get back
  borrowed, // payable: you took money, to pay back
  paidBack, // you paid back what you owed (settles payable)
}

extension EntryKindX on EntryKind {
  bool get needsPerson => const {EntryKind.repayment, EntryKind.lent, EntryKind.borrowed, EntryKind.paidBack}.contains(this);
  bool get needsCategory => const {EntryKind.expense, EntryKind.income, EntryKind.investment}.contains(this);
}

class Entry {
  final int? id;
  final EntryKind kind;
  final int amountPaise;
  final int day; // days since epoch
  final String? category;
  final int? personId;
  final String note;

  /// Set on entries created together by a bulk split (e.g. monthly salary spread over
  /// every day). Lets the batch be shown, replaced or undone as one, and keeps these
  /// auto-entries from counting as "logged" days.
  final int? batchId;

  const Entry({
    this.id,
    required this.kind,
    required this.amountPaise,
    required this.day,
    this.category,
    this.personId,
    this.note = '',
    this.batchId,
  });

  bool get isBulk => batchId != null;

  Entry copyWith({int? id, int? personId, String? category}) => Entry(
        id: id ?? this.id,
        kind: kind,
        amountPaise: amountPaise,
        day: day,
        category: category ?? this.category,
        personId: personId ?? this.personId,
        note: note,
        batchId: batchId,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'kind': kind.name,
        'amount': amountPaise,
        'day': day,
        'category': category,
        'person_id': personId,
        'note': note,
        'batch_id': batchId,
      };

  factory Entry.fromMap(Map<String, Object?> m) => Entry(
        id: m['id'] as int?,
        kind: EntryKind.values.byName(m['kind'] as String),
        amountPaise: m['amount'] as int,
        day: m['day'] as int,
        category: m['category'] as String?,
        personId: m['person_id'] as int?,
        note: (m['note'] as String?) ?? '',
        batchId: m['batch_id'] as int?,
      );
}

class Person {
  final int? id;
  final String name;
  final String? phone;
  const Person({this.id, required this.name, this.phone});

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'phone': phone};
  factory Person.fromMap(Map<String, Object?> m) =>
      Person(id: m['id'] as int?, name: m['name'] as String, phone: m['phone'] as String?);
}
