import 'package:budget_tracker/core/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('inr', () {
    test('Indian grouping', () {
      expect(inr(0), '₹0');
      expect(inr(95000), '₹950');
      expect(inr(100000), '₹1,000');
      expect(inr(10000000), '₹1,00,000');
      expect(inr(1234567800), '₹1,23,45,678');
    });

    test('paise only when non-zero', () {
      expect(inr(125000), '₹1,250');
      expect(inr(125005), '₹1,250.05');
      expect(inr(12345), '₹123.45');
      expect(inr(5), '₹0.05');
    });

    // BUG in lib/core/format.dart (not owned by QA): pattern '#,##,##0.##' drops the
    // trailing zero, so 125050 paise renders as '₹1,250.5'. Fix: use '#,##,##0.00'.
    test('paise keep two digits', () {
      expect(inr(125050), '₹1,250.50');
      expect(inr(10000050), '₹1,00,000.50');
      expect(inr(-10000050), '−₹1,00,000.50');
    });

    test('signed and negative', () {
      expect(inr(5000, signed: true), '+₹50');
      expect(inr(0, signed: true), '₹0');
      expect(inr(-5000), '−₹50');
      expect(inr(-5000, signed: true), '−₹50');
      expect(inr(-12345), '−₹123.45');
    });
  });

  group('inrShort', () {
    test('ranges', () {
      expect(inrShort(95000), '₹950');
      expect(inrShort(240000), '₹2.4k');
      expect(inrShort(200000), '₹2k');
      expect(inrShort(12000000), '₹1.2L');
      expect(inrShort(10000000), '₹1L');
      expect(inrShort(-240000), '−₹2.4k');
    });
  });

  group('parsePaise', () {
    test('valid', () {
      expect(parsePaise('1250'), 125000);
      expect(parsePaise('1250.5'), 125050);
      expect(parsePaise('1250.05'), 125005);
      expect(parsePaise('1,250'), 125000);
      expect(parsePaise(' 12 '), 1200);
      expect(parsePaise('0.01'), 1);
    });

    test('rejects', () {
      for (final s in ['', ' ', '0', '0.00', 'abc', '1.234', '-5', '-0.5', '1e3', '.']) {
        expect(parsePaise(s), isNull, reason: s);
      }
    });
  });

  group('dayKey', () {
    test('round trip across month ends, leap days and year ends', () {
      final dates = [
        DateTime(2026, 1, 1),
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 28),
        DateTime(2026, 3, 1),
        DateTime(2026, 3, 29),
        DateTime(2026, 10, 25),
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 1),
        DateTime(2028, 2, 29),
        DateTime(1999, 12, 31),
      ];
      for (final d in dates) {
        expect(fromDayKey(dayKey(d)), d, reason: '$d');
      }
    });

    test('ignores time of day and is consecutive', () {
      expect(dayKey(DateTime(2026, 11, 24, 23, 59)), dayKey(DateTime(2026, 11, 24)));
      var k = dayKey(DateTime(2026, 1, 1));
      for (var d = DateTime(2026, 1, 1); d.year == 2026; d = DateTime(d.year, d.month, d.day + 1)) {
        expect(dayKey(d), k++, reason: '$d');
      }
      expect(dayKey(DateTime(1970, 1, 1)), 0);
    });
  });

  test('daysInMonth', () {
    expect(daysInMonth(DateTime(2028, 2)), 29);
    expect(daysInMonth(DateTime(2026, 2)), 28);
    expect(daysInMonth(DateTime(2100, 2)), 28);
    expect(daysInMonth(DateTime(2000, 2)), 29);
    expect(daysInMonth(DateTime(2026, 11, 24)), 30);
    expect(daysInMonth(DateTime(2026, 12)), 31);
  });

  test('month helpers', () {
    expect(monthStart(DateTime(2026, 11, 24, 10)), DateTime(2026, 11));
    expect(addMonths(DateTime(2026, 1), -1), DateTime(2025, 12));
    expect(addMonths(DateTime(2026, 11), 2), DateTime(2027, 1));
  });

  group('monthKey', () {
    test('yyyymm, ignoring day and time', () {
      expect(monthKey(DateTime(2026, 11, 24, 18)), 202611);
      expect(monthKey(DateTime(2026, 1, 1)), 202601);
      expect(monthKey(DateTime(2026, 12, 31)), 202612);
    });

    test('round trip incl. December and January', () {
      for (final m in [DateTime(2025, 12), DateTime(2026, 1), DateTime(2026, 11), DateTime(2026, 12), DateTime(2027, 1)]) {
        expect(fromMonthKey(monthKey(m)), m);
      }
      expect(fromMonthKey(202612), DateTime(2026, 12));
      expect(fromMonthKey(202701), DateTime(2027, 1));
      expect(monthKey(addMonths(fromMonthKey(202612), 1)), 202701);
      expect(monthKey(addMonths(fromMonthKey(202601), -1)), 202512);
    });

    test('keys order like months', () {
      expect(monthKey(DateTime(2025, 12)) < monthKey(DateTime(2026, 1)), isTrue);
    });
  });
}
