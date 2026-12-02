import 'entry.dart';

/// What one person owes you and what you owe them. Both are always ≥ 0:
/// overpaying one side moves the excess to the other side (see [Ledger.from]).
class PersonBalance {
  final Person person;
  final int owesYou; // receivable still open
  final int youOwe; // payable still open
  final int? openSinceDay; // day the current receivable started
  final int? youOweSinceDay; // day the current payable started
  const PersonBalance(this.person, this.owesYou, this.youOwe, this.openSinceDay, [this.youOweSinceDay]);
  int get net => owesYou - youOwe;
}

/// Receivable / payable balances across all time.
class Ledger {
  final List<PersonBalance> balances;
  Ledger._(this.balances);

  factory Ledger.from(List<Person> people, List<Entry> entries) {
    final sorted = [...entries]..sort((a, b) => a.day.compareTo(b.day));
    final out = <PersonBalance>[];
    for (final p in people) {
      var rec = 0, pay = 0;
      int? since, paySince;
      for (final e in sorted.where((e) => e.personId == p.id)) {
        switch (e.kind) {
          case EntryKind.lent:
            if (rec <= 0) since = e.day;
            rec += e.amountPaise;
          case EntryKind.repayment:
            rec -= e.amountPaise;
            if (rec <= 0) since = null;
          case EntryKind.borrowed:
            if (pay <= 0) paySince = e.day;
            pay += e.amountPaise;
          case EntryKind.paidBack:
            pay -= e.amountPaise;
            if (pay <= 0) paySince = null;
          default:
            break;
        }
        // Net overpayments: a repayment beyond what they owed means you now owe
        // them the excess, and vice versa. Balances never go negative.
        if (rec < 0) {
          if (pay <= 0) paySince = e.day;
          pay -= rec;
          rec = 0;
          since = null;
        }
        if (pay < 0) {
          if (rec <= 0) since = e.day;
          rec -= pay;
          pay = 0;
          paySince = null;
        }
      }
      out.add(PersonBalance(p, rec, pay, rec > 0 ? since : null, pay > 0 ? paySince : null));
    }
    out.sort((a, b) => b.net.abs().compareTo(a.net.abs()));
    return Ledger._(out);
  }

  int get totalOwedToYou => balances.fold(0, (a, b) => a + b.owesYou);
  int get totalYouOwe => balances.fold(0, (a, b) => a + b.youOwe);
  int get peopleOwingYou => balances.where((b) => b.owesYou > 0).length;
  int get peopleYouOwe => balances.where((b) => b.youOwe > 0).length;
  PersonBalance? of(int? personId) =>
      personId == null ? null : balances.where((b) => b.person.id == personId).firstOrNull;
}
