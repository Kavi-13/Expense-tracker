import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/split.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('equal split: leftover paise stay with you; always adds up', () {
    final (a, b) = Split.equal(120000, 2);
    expect(a, 40000);
    expect(b, [40000, 40000]);
    final (m, o) = Split.equal(100, 2); // ₹1 between 3
    expect(m, 34);
    expect(o, [33, 33]);
    for (final total in [1, 7, 99, 100001]) {
      for (final n in [1, 2, 3, 7]) {
        final (mine, others) = Split.equal(total, n);
        expect(mine + others.fold(0, (a, b) => a + b), total);
        expect(others.every((x) => x <= mine), isTrue);
      }
    }
    final (z, none) = Split.equal(500, 0);
    expect(z, 500);
    expect(none, isEmpty);
  });

  test('check: custom shares must add up exactly and be positive', () {
    expect(Split.check(1200, 400, [400, 400]), isNull);
    expect(Split.check(1200, 0, [1200]), contains('yourself'), reason: 'fully for someone else = money lent, not a split');
    expect(Split.check(1200, 400, [400, 300]), contains('less'));
    expect(Split.check(1200, 500, [400, 400]), contains('more'));
    expect(Split.check(1200, 400, [800, 0]), isNotNull);
    expect(Split.check(1200, 1200, []), isNotNull);
    expect(Split.check(0, 0, [0]), 'Enter an amount');
  });

  test('receivables copy day, note, UPI details, pending and group', () {
    const base = Entry(kind: EntryKind.expense, amountPaise: 40000, day: 100, category: 'Food', note: 'Dinner', upiRef: 'R', payee: 'Shop', vpa: 's@b', pending: true);
    final r = Split.receivables(base, const [SplitShare(5, 40000), SplitShare(-1, 40000)], 77);
    expect(r.map((e) => e.kind), everyElement(EntryKind.lent));
    expect(r.map((e) => e.personId), [5, -1]);
    expect(r.every((e) => e.day == 100 && e.note == 'Dinner' && e.upiRef == 'R' && e.pending && e.splitGroup == 77), isTrue);
  });

  test('originalTotal adds back the shares of the same group only', () {
    const exp = Entry(id: 1, kind: EntryKind.expense, amountPaise: 400, day: 1, splitGroup: 9);
    final all = [
      exp,
      const Entry(id: 2, kind: EntryKind.lent, amountPaise: 400, day: 1, splitGroup: 9),
      const Entry(id: 3, kind: EntryKind.lent, amountPaise: 400, day: 1, splitGroup: 9),
      const Entry(id: 4, kind: EntryKind.lent, amountPaise: 999, day: 1, splitGroup: 8),
      const Entry(id: 5, kind: EntryKind.repayment, amountPaise: 400, day: 1, splitGroup: 9),
    ];
    expect(Split.originalTotal(exp, all), 1200);
  });
}
