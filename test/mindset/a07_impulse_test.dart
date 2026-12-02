// A7 Impulse days and spending volatility (last 60 days, logged days only).
import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:budget_tracker/models/mindset/score.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

final asOf = DateTime(2026, 11, 30); // window: 2 Oct – 30 Nov

/// [amounts][i] is the hand-logged spend (rupees) on day `59 − i` days ago (oldest first).
/// 0 → a "no spend" day; null → not logged. [monthlyIncome] is bulk salary for Sep–Nov.
Fx days(List<num?> amounts, {String cat = food, num monthlyIncome = 0}) {
  final fx = Fx(asOf);
  for (var i = 0; i < amounts.length; i++) {
    final d = fx.ago(amounts.length - 1 - i);
    final a = amounts[i];
    if (a == null) continue;
    if (a == 0) {
      fx.markNoSpend(d);
    } else {
      fx.expense(d, a, cat);
    }
  }
  if (monthlyIncome > 0) {
    for (final m in [DateTime(2026, 9), DateTime(2026, 10), DateTime(2026, 11)]) {
      fx.bulk(m, EntryKind.income, monthlyIncome, salary);
    }
  }
  return fx;
}

ImpulseResult a7(Fx fx) => MindsetMetrics.impulseDays(fx.history());

void main() {
  test('needs 20 logged days in the last 60', () {
    final r = a7(days([for (var i = 0; i < 60; i++) i < 41 ? null : 200]));
    expect(r.loggedDays, 19);
    expect(r.available, isFalse);
    expect(r.note, contains('20 logged days'));
    expect(a7(days([for (var i = 0; i < 60; i++) i < 40 ? null : 200])).available, isTrue);
  });

  test('older than 60 days is ignored', () {
    final fx = days([for (var i = 0; i < 60; i++) 200]);
    fx.expense(fx.ago(60), 50000, shopping);
    final r = a7(fx);
    expect(r.loggedDays, 60);
    expect(r.impulseDays, isEmpty);
  });

  test('MAD = 0 → threshold max(3·median, 2·median, ₹500 floor); strictly above counts', () {
    final at = days([for (var i = 0; i < 60; i++) 200])..expense(asOf, 400, shopping); // day = ₹600
    final r = a7(at);
    expect(r.median, rp(200));
    expect(r.threshold, rp(600));
    expect(r.impulseDays, isEmpty);
    final over = days([for (var i = 0; i < 60; i++) 200])..expense(asOf, 400.01, shopping);
    expect(a7(over).impulseDays, hasLength(1));
  });

  test('floor = max(₹500, 2% of average monthly income)', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200], monthlyIncome: 100000));
    expect(r.threshold, rp(2000));
  });

  test('MAD path: median + 3 × 1.4826 × MAD', () {
    // 30 × ₹100 and 29 × ₹300 (median 200, MAD 100) plus one Want day.
    List<num?> base(num x) => [for (var i = 0; i < 59; i++) i.isEven ? 100 : 300, x];
    Fx build(num x) {
      final fx = Fx(asOf);
      final xs = base(x);
      for (var i = 0; i < 60; i++) {
        fx.expense(fx.ago(59 - i), xs[i]!, i == 59 ? shopping : food);
      }
      return fx;
    }

    // 59 values: i even (30) → 100, odd (29) → 300
    final r = a7(build(644.78));
    expect(r.median, rp(200));
    expect(r.threshold, closeTo(20000 + 3 * 1.4826 * 10000, 1e-6)); // 64,478 paise
    expect(r.impulseDays, isEmpty);
    final hit = a7(build(644.79));
    expect(hit.impulseDays, hasLength(1));
    expect(hit.level, InsightLevel.tip);
    expect(hit.title, 'One big day for wants');
  });

  test('watch: ≥ 3 impulse days making ≥ 25% of spending', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200])
      ..expense(asOf, 2800, shopping)
      ..expense(fromDayKey(dayKey(asOf) - 10), 2800, shopping)
      ..expense(fromDayKey(dayKey(asOf) - 20), 2800, outing));
    expect(r.impulseDays, hasLength(3));
    expect(r.impulseShare, 0.4412); // 9,000 / 20,400
    expect(r.topWantCategory, shopping);
    expect(r.level, InsightLevel.watch);
    expect(r.body, contains('3 days in the last 60 made up 44% of your spending, mostly on Shopping'));
  });

  test('1–2 impulse days → tip', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200])
      ..expense(asOf, 2800, shopping)
      ..expense(fromDayKey(dayKey(asOf) - 10), 2800, shopping));
    expect(r.impulseDays, hasLength(2));
    expect(r.level, InsightLevel.tip);
  });

  test('3 impulse days under 25% share is not a watch', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200])
      ..expense(asOf, 500, shopping)
      ..expense(fromDayKey(dayKey(asOf) - 10), 500, shopping)
      ..expense(fromDayKey(dayKey(asOf) - 20), 500, shopping));
    expect(r.impulseDays, hasLength(3));
    expect(r.impulseShare, lessThan(0.25));
    expect(r.level, isNot(InsightLevel.watch));
  });

  test('a Need-dominated spike is a tail event, not an impulse', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200])..expense(asOf, 8000, health));
    expect(r.impulseDays, isEmpty);
    expect(r.tailDays, hasLength(1));
    expect(r.impulseShare, 0);
    expect(r.level, InsightLevel.tip);
    expect(r.body, contains('30 Nov was a large essentials day (₹8,200)'));
    expect(r.body, contains('why a buffer exists'));
  });

  test('wantFraction exactly 0.5 counts as an impulse day', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200])
      ..expense(asOf, 1300, food)
      ..expense(asOf, 1500, shopping)); // 1,500 food / 1,500 want
    expect(r.impulseDays, hasLength(1));
    expect(r.impulseDays.single.wantFraction, 0.5);
  });

  test('"no spend" days are logged zero days', () {
    final r = a7(days([for (var i = 0; i < 60; i++) i.isEven ? 0 : 200]));
    expect(r.loggedDays, 60);
    expect(r.median, rp(100));
  });

  test('bulk expenses never count as logged days or as impulse spending', () {
    final fx = Fx(asOf)
      ..bulk(DateTime(2026, 10), EntryKind.expense, 31000, shopping)
      ..bulk(DateTime(2026, 11), EntryKind.expense, 300000, shopping);
    expect(a7(fx).loggedDays, 0);
    final logged = days([for (var i = 0; i < 60; i++) 200])
      ..bulk(DateTime(2026, 11), EntryKind.expense, 300000, shopping); // ₹10,000/day bulk
    final r = a7(logged);
    expect(r.median, rp(200));
    expect(r.impulseDays, isEmpty);
    expect(r.level, InsightLevel.win);
  });

  test(
    'spec 2.1/2.2: a day with only an income or investment entry is not a logged (zero-spend) day',
    () {
      final fx = days([for (var i = 0; i < 60; i++) i < 40 ? null : 200]); // 20 logged days
      fx.invest(fx.ago(50), 5000, sip);
      fx.income(fx.ago(45), 3000, au);
      final r = a7(fx);
      expect(r.loggedDays, 20);
      expect(r.median, rp(200));
    },
  );

  test('obligation categories (EMI) are left out of the daily series', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200])..expense(asOf, 25000, emi));
    expect(r.impulseDays, isEmpty);
    expect(r.tailDays, isEmpty);
    expect(r.loggedDays, 60);
  });

  test('win: no outsized days and calm weeks over ≥ 30 logged days', () {
    final r = a7(days([for (var i = 0; i < 60; i++) 200]));
    expect(r.cvWeek, 0);
    expect(r.level, InsightLevel.win);
    expect(r.body, contains('No outsized spending days in 60 logged days'));
    final few = a7(days([for (var i = 0; i < 60; i++) i < 35 ? null : 200])); // 25 logged days
    expect(few.available, isTrue);
    expect(few.level, isNull);
  });

  test('tip: weekly CV ≥ 0.6 (spending comes in waves)', () {
    final fx = Fx(asOf);
    for (var k = 0; k < 60; k++) {
      fx.expense(fx.ago(k), (k ~/ 7).isEven ? 900 : 100);
    }
    final r = a7(fx);
    expect(r.impulseDays, isEmpty);
    expect(r.tailDays, isEmpty);
    expect(r.cvWeek, 0.8);
    expect(r.level, InsightLevel.tip);
  });
}
