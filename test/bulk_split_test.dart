import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/models/bulk_split.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

int sum(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);

List<Entry> split(int total, DateTime month, {int fromDay = 1, int? toDay, int batchId = 7, String cat = 'Salary'}) =>
    BulkSplit.entries(
      totalPaise: total,
      month: month,
      kind: EntryKind.income,
      category: cat,
      batchId: batchId,
      fromDay: fromDay,
      toDay: toDay,
    );

void main() {
  group('BulkSplit.amounts', () {
    test('sums exactly, max-min ≤ 1 paisa, extras on the first days (property loop)', () {
      const primes = [7, 101, 997, 7919, 104729, 1299709];
      var checked = 0;
      for (final step in primes) {
        for (var total = 100; total <= 10000000; total = total * 3 ~/ 2 + step) {
          for (var days = 1; days <= 31; days++) {
            if (total < days) continue;
            final a = BulkSplit.amounts(total, days);
            expect(a.length, days);
            expect(sum(a), total, reason: '$total / $days');
            final hi = a.first, lo = a.last;
            expect(hi - lo, lessThanOrEqualTo(1), reason: '$total / $days');
            expect(a.every((v) => v == hi || v == lo), isTrue);
            // non-increasing: extras first
            var sorted = true;
            for (var i = 1; i < a.length; i++) {
              if (a[i] > a[i - 1]) sorted = false;
            }
            expect(sorted, isTrue, reason: '$total / $days: extras must come first');
            expect(a.where((v) => v == lo + 1).length, total % days == 0 ? 0 : total % days);
            expect(lo, total ~/ days);
            checked++;
          }
        }
      }
      expect(checked, greaterThan(3000));
      expect(BulkSplit.amounts(10000000, 31).fold(0, (a, b) => a + b), 10000000);
    });

    test('edge totals: equal to days, one more than days, large', () {
      expect(BulkSplit.amounts(30, 30), List.filled(30, 1));
      expect(BulkSplit.amounts(31, 30), [2, ...List.filled(29, 1)]);
      expect(sum(BulkSplit.amounts(999999999, 31)), 999999999);
      expect(BulkSplit.amounts(5, 1), [5]);
    });

    test('₹28,350 / 30 = ₹945 each', () {
      expect(BulkSplit.amounts(rs(28350), 30), List.filled(30, rs(945)));
    });

    test('₹28,000 / 30 = 10 × ₹933.34 + 20 × ₹933.33', () {
      final a = BulkSplit.amounts(rs(28000), 30);
      expect(a.take(10), everyElement(93334));
      expect(a.skip(10), everyElement(93333));
    });

    test('invalid args throw', () {
      expect(() => BulkSplit.amounts(100, 0), throwsArgumentError);
      expect(() => BulkSplit.amounts(100, -1), throwsArgumentError);
      expect(() => BulkSplit.amounts(29, 30), throwsArgumentError);
      expect(() => BulkSplit.amounts(0, 1), throwsArgumentError);
    });
  });

  group('BulkSplit.entries', () {
    test('November 2026: 30 entries, one per day, note/batch/kind/category set', () {
      final es = split(rs(28350), DateTime(2026, 11));
      expect(es.length, 30);
      expect(es.map((x) => x.day), [for (var d = 1; d <= 30; d++) nov(d)]);
      expect(sum(es.map((x) => x.amountPaise)), rs(28350));
      for (final x in es) {
        expect(x.kind, EntryKind.income);
        expect(x.category, 'Salary');
        expect(x.batchId, 7);
        expect(x.isBulk, isTrue);
        expect(x.note, 'Monthly split');
        expect(x.id, isNull);
        expect(x.personId, isNull);
      }
    });

    test('February 2028 (leap) has 29 days; February 2027 has 28', () {
      final leap = split(rs(29000), DateTime(2028, 2));
      expect(leap.length, 29);
      expect(leap.last.day, dayKey(DateTime(2028, 2, 29)));
      expect(leap.every((x) => x.amountPaise == rs(1000)), isTrue);
      expect(split(rs(28000), DateTime(2027, 2)).length, 28);
    });

    test('31-day months', () {
      for (final m in [DateTime(2026, 1), DateTime(2026, 3), DateTime(2026, 7), DateTime(2026, 8), DateTime(2026, 12)]) {
        final es = split(rs(31000), m);
        expect(es.length, 31, reason: '$m');
        expect(es.first.day, dayKey(m));
        expect(es.last.day, dayKey(DateTime(m.year, m.month, 31)));
        expect(sum(es.map((x) => x.amountPaise)), rs(31000));
      }
    });

    test('a month value mid-month still targets that month', () {
      final es = split(rs(3000), DateTime(2026, 11, 24));
      expect(es.first.day, nov(1));
      expect(es.length, 30);
    });

    test('fromDay / toDay ranges', () {
      final from15 = split(rs(1600), DateTime(2026, 11), fromDay: 15);
      expect(from15.length, 16);
      expect(from15.first.day, nov(15));
      expect(from15.last.day, nov(30));
      expect(from15.every((x) => x.amountPaise == rs(100)), isTrue);

      final mid = split(rs(1000), DateTime(2026, 11), fromDay: 5, toDay: 14);
      expect(mid.map((x) => x.day), [for (var d = 5; d <= 14; d++) nov(d)]);

      final one = split(rs(500), DateTime(2026, 11), fromDay: 30);
      expect(one.single.day, nov(30));
      expect(one.single.amountPaise, rs(500));

      final single = split(rs(500), DateTime(2026, 11), fromDay: 1, toDay: 1);
      expect(single.single.day, nov(1));
    });

    test('invalid ranges throw', () {
      final m = DateTime(2026, 11);
      expect(() => split(rs(100), m, fromDay: 0), throwsArgumentError);
      expect(() => split(rs(100), m, fromDay: 31), throwsArgumentError);
      expect(() => split(rs(100), m, toDay: 31), throwsArgumentError);
      expect(() => split(rs(100), m, fromDay: 10, toDay: 9), throwsArgumentError);
      expect(() => split(rs(100), DateTime(2027, 2), toDay: 29), throwsArgumentError);
      expect(() => split(29, m), throwsArgumentError, reason: 'total smaller than day count');
    });
  });

  group('Batch.from', () {
    test('groups bulk entries by batch, newest (largest id) first; ignores manual entries', () {
      final salary = split(rs(28350), DateTime(2026, 11), batchId: 100);
      final au = split(rs(1600), DateTime(2026, 11), batchId: 200, cat: 'AU', fromDay: 15);
      final manual = [exp(50, n(3)), inc(1000, n(4))];
      final batches = Batch.from([...manual, ...au.reversed, ...salary.take(5), ...salary.skip(5)]);
      expect(batches.map((b) => b.id), [200, 100]);

      final b2 = batches.first;
      expect((b2.kind, b2.category, b2.total, b2.days, b2.firstDay, b2.lastDay),
          (EntryKind.income, 'AU', rs(1600), 16, nov(15), nov(30)));
      expect(b2.perDay, rs(100));

      final b1 = batches.last;
      expect((b1.category, b1.total, b1.days, b1.firstDay, b1.lastDay), ('Salary', rs(28350), 30, nov(1), nov(30)));
      expect(b1.perDay, rs(945));
    });

    test('empty / no bulk entries → empty', () {
      expect(Batch.from(const []), isEmpty);
      expect(Batch.from([exp(1, n(1))]), isEmpty);
    });

    test('perDay with uneven split is the floor; null category → Other', () {
      final b = Batch.from([
        const Entry(kind: EntryKind.income, amountPaise: 3, day: 1, batchId: 1),
        const Entry(kind: EntryKind.income, amountPaise: 2, day: 2, batchId: 1),
      ]).single;
      expect(b.category, 'Other');
      expect(b.perDay, 2);
      expect(const Batch(1, EntryKind.income, 'x', 0, 0, 0, 0).perDay, 0);
    });
  });

  group('Entry', () {
    test('batchId round-trips through toMap/fromMap and copyWith', () {
      final x = split(rs(300), DateTime(2026, 11), batchId: 42).first;
      expect(x.toMap()['batch_id'], 42);
      final back = Entry.fromMap({...x.toMap(), 'id': 9});
      expect(back.batchId, 42);
      expect(back.isBulk, isTrue);
      expect(back.copyWith(id: 10).batchId, 42);
      expect(back.copyWith(category: 'AU').batchId, 42);
      expect(back.copyWith(category: 'AU').category, 'AU');
      expect(exp(1, n(1)).isBulk, isFalse);
      expect(Entry.fromMap({...exp(1, n(1)).toMap()..remove('batch_id'), 'id': 1}).batchId, isNull,
          reason: 'rows without the column (old data) read as manual');
    });
  });
}
