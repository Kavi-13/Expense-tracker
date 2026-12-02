// Spec Part 2.2: usable months, and the "bulk salary" fixture of Part 6.
import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

void main() {
  final asOf = DateTime(2026, 12, 1);
  final nov = DateTime(2026, 11); // 30 days
  final oct = DateTime(2026, 10); // 31 days

  bool usable(Fx fx, DateTime m) {
    final h = fx.history();
    return h.isUsable(h.months.firstWhere((x) => x.month == m));
  }

  test('30-day month: 18 logged days (60%) is usable, 17 is not', () {
    final a = Fx(asOf)..month(nov, income: 50000, need: 18000, logged: 18);
    final b = Fx(asOf)..month(nov, income: 50000, need: 17000, logged: 17);
    expect(usable(a, nov), isTrue);
    expect(usable(b, nov), isFalse);
  });

  test('31-day month: 19 logged days is usable, 18 (58%) is not', () {
    expect(usable(Fx(asOf)..month(oct, income: 50000, need: 19000, logged: 19), oct), isTrue);
    expect(usable(Fx(asOf)..month(oct, income: 50000, need: 18000, logged: 18), oct), isFalse);
  });

  test('"no spend" days count as logged', () {
    final fx = Fx(asOf)..month(nov, income: 50000, need: 10000, logged: 10);
    for (var d = 11; d <= 18; d++) {
      fx.markNoSpend(DateTime(2026, 11, d));
    }
    expect(usable(fx, nov), isTrue);
  });

  test('income must be > 0', () {
    expect(usable(Fx(asOf)..month(nov, need: 20000), nov), isFalse);
  });

  test('repayments are not income: a month with only a repayment is not usable', () {
    final fx = Fx(asOf)..month(nov, need: 20000);
    fx.repayment(DateTime(2026, 11, 5), 30000);
    expect(usable(fx, nov), isFalse);
  });

  test('the current month is never usable before its last day; a finished asOf month is', () {
    final running = Fx(DateTime(2026, 11, 29))..month(nov, income: 50000, need: 20000, logged: 29);
    expect(usable(running, nov), isFalse);
    final ended = Fx(DateTime(2026, 11, 30))..month(nov, income: 50000, need: 20000);
    expect(usable(ended, nov), isTrue);
  });

  group('bulk salary fixture', () {
    test('bulk-split income and expenses never make a day "logged"', () {
      final fx = Fx(asOf)
        ..bulk(nov, EntryKind.income, 85000, salary)
        ..bulk(nov, EntryKind.expense, 30000, rent);
      final h = fx.history();
      final m = h.months.firstWhere((x) => x.month == nov);
      expect(m.loggedDayCount, 0);
      expect(m.income, rp(85000), reason: 'bulk income still counts as income');
      expect(h.isUsable(m), isFalse);
    });

    test('bulk salary + 18 hand-logged days is usable', () {
      final fx = Fx(asOf)..month(nov, income: 85000, need: 9000, logged: 18);
      expect(usable(fx, nov), isTrue);
    });
  });

  test('missing months are skipped, never zeroed: lastUsable jumps over the gap', () {
    final fx = Fx(asOf);
    final ms = fx.pastMonths(4); // Aug, Sep, Oct, Nov
    fx.month(ms[0], income: 50000, need: 30000);
    fx.month(ms[1], income: 50000, need: 30000);
    fx.month(ms[2], income: 50000, need: 1000, logged: 5); // gap: barely logged
    fx.month(ms[3], income: 50000, need: 30000);
    final h = fx.history();
    expect(h.usableCount, 3);
    expect([for (final m in h.lastUsable(3)) m.month], [ms[0], ms[1], ms[3]]);
    final a1 = MindsetMetrics.savingsRate(h);
    expect(a1.months, 3);
    expect(a1.rate, 0.4, reason: 'the unlogged October must not look like frugality');
  });

  test(
    'spec 2.2: only a non-bulk EXPENSE entry (or "no spend") makes a day logged',
    () {
      // 17 expense days (56.7%) + one day with only a hand-logged investment.
      final fx = Fx(asOf)..month(nov, income: 50000, need: 17000, logged: 17);
      fx.invest(DateTime(2026, 11, 25), 5000, sip);
      expect(usable(fx, nov), isFalse);
    },
  );
}
