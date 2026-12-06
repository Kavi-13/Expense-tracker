import 'entry.dart';

/// Splitting one payment between you and other people. Pure Dart.
///
/// Your share is an expense in the chosen category; each other share is a receivable
/// (`lent`) to that person. All of them share one `splitGroup`, so the split can be
/// changed or removed later. Shares always add up to the total exactly (paise).
class SplitShare {
  /// Person id, or a negative placeholder for a new person (see `saveEntries`).
  final int personId;
  final int amountPaise;
  const SplitShare(this.personId, this.amountPaise);
}

class Split {
  Split._();

  /// Equal shares for [people] others plus you. The leftover paise go to you, so
  /// others never owe more than an equal part.
  static (int mine, List<int> others) equal(int totalPaise, int people) {
    if (people <= 0) return (totalPaise, const []);
    final each = totalPaise ~/ (people + 1);
    return (totalPaise - each * people, List.filled(people, each));
  }

  /// Why a custom split can't be saved, or null when it is fine.
  static String? check(int totalPaise, int minePaise, List<int> others) {
    if (totalPaise <= 0) return 'Enter an amount';
    if (others.isEmpty) return 'Add at least one person to split with';
    if (minePaise <= 0) return 'Keep a share for yourself (or log it as money lent)';
    if (others.any((a) => a <= 0)) return 'Every person needs a share above zero';
    final sum = minePaise + others.fold(0, (a, b) => a + b);
    if (sum != totalPaise) return 'Shares add up to ${sum < totalPaise ? 'less' : 'more'} than the total';
    return null;
  }

  /// The "owes you" entries for the other people's shares. [base] carries the day,
  /// note, UPI details and pending flag of the payment.
  static List<Entry> receivables(Entry base, List<SplitShare> others, int group) => [
        for (final s in others)
          Entry(
            kind: EntryKind.lent,
            amountPaise: s.amountPaise,
            day: base.day,
            personId: s.personId,
            note: base.note.isEmpty ? 'Split: ${base.payee ?? base.category ?? ''}'.trim() : base.note,
            upiRef: base.upiRef,
            payee: base.payee,
            vpa: base.vpa,
            pending: base.pending,
            splitGroup: group,
          ),
      ];

  /// The amount before a split: your expense plus every share split from it.
  static int originalTotal(Entry expense, Iterable<Entry> group) =>
      expense.amountPaise +
      group.where((e) => e.kind == EntryKind.lent && e.splitGroup == expense.splitGroup && e.id != expense.id).fold(0, (a, e) => a + e.amountPaise);
}
