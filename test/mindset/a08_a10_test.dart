// A8 Income concentration, A9 Pay-yourself-first, A10 Debt & people-ledger pressure.
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:budget_tracker/models/mindset/score.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

void main() {
  group('A8 income concentration', () {
    final asOf = DateTime(2026, 12, 1);

    /// Per month: (salary, AU side income); same need/invest every month.
    Fx incomes(List<(num, num)> ms, {num need = 30000, num invest = 0}) {
      final fx = Fx(asOf);
      final months = fx.pastMonths(ms.length);
      for (var i = 0; i < ms.length; i++) {
        fx.month(months[i], income: ms[i].$1, side: {au: ms[i].$2}, need: need, invest: invest);
      }
      return fx;
    }

    IncomeConcentrationResult a8(Fx fx) => MindsetMetrics.incomeConcentration(fx.history());

    test('needs 3 usable months', () {
      final r = a8(incomes([(100000, 0), (100000, 0)]));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
      expect(a8(incomes([for (var i = 0; i < 3; i++) (100000, 0)])).available, isTrue);
    });

    test('single source for 6 months → tip; HHI 1, one effective source', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (100000, 0)]));
      expect(r.topSource, salary);
      expect(r.topShare, 1);
      expect(r.hhi, 1);
      expect(r.effectiveSources, 1);
      expect(r.level, InsightLevel.tip);
      expect(r.body, contains('All your income comes from Salary'));
      expect(r.body, contains('one more leg to stand on'));
    });

    test('the single-source tip needs 6 usable months', () {
      final r = a8(incomes([for (var i = 0; i < 5; i++) (100000, 0)]));
      expect(r.available, isTrue);
      expect(r.level, isNull);
    });

    test('topShare 95% is still "single"; 94.9% is not', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (95000, 5000)]));
      expect(r.topShare, 0.95);
      expect(r.level, InsightLevel.tip);
      expect(r.body, contains('Almost all'));
      expect(a8(incomes([for (var i = 0; i < 6; i++) (94900, 5100)])).level, isNull);
    });

    test('two equal sources: HHI 0.5, two effective sources', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (50000, 50000)]));
      expect(r.hhi, 0.5);
      expect(r.effectiveSources, 2);
      expect(r.covers, isTrue);
    });

    test('watch: top < 70% and it does not cover needs + investing', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (60000, 40000)], need: 60000, invest: 10000));
      expect(r.topShare, 0.6);
      expect(r.covers, isFalse);
      expect(r.cvSide, 0);
      expect(r.level, InsightLevel.watch);
      expect(r.body, contains('Salary alone (₹60,000) doesn\'t cover essentials plus investing (₹70,000)'));
      expect(r.body, contains('AU'));
    });

    test('covers: top source exactly equal to needs + investing counts as covering', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (60000, 40000)], need: 50000, invest: 10000));
      expect(r.covers, isTrue);
      expect(r.level, isNull);
    });

    test('risk: essentials depend on a volatile side income (CV ≥ 0.5)', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (60000, i.isOdd ? 80000 : 0)], need: 60000, invest: 10000));
      expect(r.topShare, 0.6);
      expect(r.cvSide, 1.0);
      expect(r.level, InsightLevel.risk);
    });

    test('win: side income grew > 20% and is ≥ 5% of recent income', () {
      final r = a8(incomes([for (var i = 0; i < 6; i++) (100000, i < 3 ? 5000 : 6100)]));
      expect(r.sidePrior, rp(15000));
      expect(r.sideRecent, rp(18300));
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('grew to 6% of your income'));
      // exactly +20% is not "> 1.2×"
      expect(a8(incomes([for (var i = 0; i < 6; i++) (100000, i < 3 ? 5000 : 6000)])).level, isNot(InsightLevel.win));
      // growing but under 5% of income
      expect(a8(incomes([for (var i = 0; i < 6; i++) (200000, i < 3 ? 5000 : 6100)])).level, isNot(InsightLevel.win));
    });

    test('repayments are never income', () {
      final fx = incomes([for (var i = 0; i < 6; i++) (100000, 0)]);
      for (final m in fx.pastMonths(6)) {
        fx.repayment(DateTime(m.year, m.month, 3), 40000);
      }
      final r = a8(fx);
      expect(r.shares.keys, [salary]);
      expect(r.topShare, 1);
    });
  });

  group('A9 pay yourself first', () {
    /// Invest [amount] on [day] of each of the last [n] months (goal ₹10,000 unless given).
    Fx monthly(DateTime asOf, {int n = 3, num amount = 5000, int day = 7, num goal = 10000, int payday = 1}) {
      final fx = Fx(asOf, investGoal: goal, payday: payday);
      for (final m in fx.pastMonths(n)) {
        fx.invest(DateTime(m.year, m.month, day), amount);
      }
      return fx;
    }

    PayYourselfFirstResult a9(Fx fx) => MindsetMetrics.payYourselfFirst(fx.history());
    final dec3 = DateTime(2026, 12, 3);

    test('half the goal on the last day of the window counts; a pending month does not break the streak', () {
      final r = a9(monthly(dec3));
      expect(r.byMonth[DateTime(2026, 12)], PyfState.pending);
      expect(r.byMonth[DateTime(2026, 11)], PyfState.yes);
      expect(r.streak, 3);
      expect(r.rate6, 0.5);
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('3 months in a row you invested first'));
    });

    test('day 8 (outside payday..payday+6) or less than half the goal is not PYF', () {
      final fx = Fx(dec3, investGoal: 10000);
      fx.invest(DateTime(2026, 9, 7), 5000);
      fx.invest(DateTime(2026, 10, 7), 5000);
      fx.invest(DateTime(2026, 11, 8), 5000);
      final r = a9(fx);
      expect(r.byMonth[DateTime(2026, 11)], PyfState.no);
      expect(r.streak, 0);
      expect(a9(monthly(dec3, amount: 4999)).byMonth[DateTime(2026, 11)], PyfState.no);
    });

    test('window ends at payday + 6: pending before that day, decided on it', () {
      expect(a9(monthly(DateTime(2026, 12, 6))).byMonth[DateTime(2026, 12)], PyfState.pending);
      final on7 = a9(monthly(DateTime(2026, 12, 7)));
      expect(on7.byMonth[DateTime(2026, 12)], PyfState.no);
      expect(on7.streak, 0);
    });

    test('tip: rate6 ≥ 0.5 but the streak just broke', () {
      final r = a9(monthly(DateTime(2026, 12, 8), n: 6)); // Jun–Nov yes, Dec no
      expect(r.streak, 0);
      expect(r.rate6, 0.8333);
      expect(r.level, InsightLevel.tip);
      expect(r.body, contains('5 of the last 6 months'));
    });

    test('window is clamped to the month: payday 25 → 25..30 in November', () {
      final fx = Fx(dec3, investGoal: 10000, payday: 25);
      fx.invest(DateTime(2026, 10, 31), 5000);
      fx.invest(DateTime(2026, 11, 30), 5000);
      final r = a9(fx);
      expect(r.byMonth[DateTime(2026, 10)], PyfState.yes); // 25..31
      expect(r.byMonth[DateTime(2026, 11)], PyfState.yes); // 25..30
    });

    test('payday 31 in February → the window is just the 28th', () {
      final fx = Fx(DateTime(2026, 3, 10), investGoal: 10000, payday: 31);
      fx.invest(DateTime(2026, 1, 31), 5000);
      fx.invest(DateTime(2026, 2, 28), 5000);
      expect(a9(fx).byMonth[DateTime(2026, 2)], PyfState.yes);
      final early = Fx(DateTime(2026, 3, 10), investGoal: 10000, payday: 31);
      early.invest(DateTime(2026, 1, 31), 5000);
      early.invest(DateTime(2026, 2, 27), 5000);
      expect(a9(early).byMonth[DateTime(2026, 2)], PyfState.no);
    });

    test('watch: mostly not PYF and the median first-invest day is ≥ 20', () {
      final r = a9(monthly(dec3, n: 6, day: 20));
      expect(r.rate6, 0);
      expect(r.medianFirstDay, 20);
      expect(r.level, InsightLevel.watch);
      expect(r.body, contains('around day 20'));
      expect(a9(monthly(dec3, n: 6, day: 19)).level, isNull);
    });

    test('hidden with fewer than 2 months with any investment', () {
      final r = a9(monthly(dec3, n: 1));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
      expect(a9(monthly(dec3, n: 2)).available, isTrue);
    });

    test('goal falls back to 10% of average income', () {
      Fx fx(num amount) {
        final f = Fx(dec3);
        for (final m in f.pastMonths(3)) {
          f.month(m, income: 50000, need: 20000, invest: amount);
        }
        return f;
      }

      final ok = a9(fx(2500));
      expect(ok.goal, rp(5000));
      expect(ok.byMonth[DateTime(2026, 11)], PyfState.yes);
      expect(a9(fx(2499)).byMonth[DateTime(2026, 11)], PyfState.no);
    });
  });

  group('A10 debt and people-ledger pressure', () {
    final asOf = DateTime(2026, 12, 1);

    /// 3 usable months of ₹1,00,000 income with [obligation] EMI each month.
    Fx base({num obligation = 0, num liquid = 0}) {
      final fx = Fx(asOf);
      for (final m in fx.pastMonths(3)) {
        fx.month(m, income: 100000, need: 40000, obligation: obligation);
      }
      if (liquid > 0) fx.invest(DateTime(2025, 6, 1), liquid, ef);
      return fx;
    }

    DebtPressureResult a10(Fx fx) => MindsetMetrics.debtPressure(fx.history());

    test('hidden without a usable month', () {
      final r = a10(Fx(asOf));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
    });

    test('FOIR edges: 50% risk, 40% watch, < 20% with no debt win', () {
      expect(a10(base(obligation: 50000)).level, InsightLevel.risk);
      final w = a10(base(obligation: 49990));
      expect(w.foir, 0.4999);
      expect(w.level, InsightLevel.watch);
      expect(a10(base(obligation: 40000)).level, InsightLevel.watch);
      expect(a10(base(obligation: 39990)).level, isNull);
      expect(a10(base(obligation: 20000)).level, isNull);
      final win = a10(base(obligation: 19990));
      expect(win.level, InsightLevel.win);
      expect(win.body, contains('Nobody else has a claim on your next salary'));
      final risk = a10(base(obligation: 50000));
      expect(risk.foir, 0.5);
      expect(risk.obligationMonthly, rp(50000));
      expect(risk.body, contains('take 50% of income'));
    });

    test('FOIR averages obligation spend over usable months only', () {
      final fx = base(obligation: 10000);
      fx.month(DateTime(2026, 8), income: 100000, obligation: 90000, logged: 3); // unusable gap
      expect(a10(fx).foir, 0.1);
    });

    test('debtLoad edges: ≥ 1.0 risk, ≥ 0.3 watch', () {
      Fx fx(num rupees) {
        final f = base();
        f.borrow(f.person('Ravi'), f.ago(10), rupees);
        return f;
      }

      expect(a10(fx(100000)).level, InsightLevel.risk);
      expect(a10(fx(99990)).level, InsightLevel.watch);
      final w = a10(fx(30000));
      expect(w.debtLoad, 0.3);
      expect(w.level, InsightLevel.watch);
      expect(w.body, contains('about 9 days of income, oldest 10 days'));
      expect(a10(fx(29990)).level, isNull);
    });

    test('risk: payables above the safe buffer and older than 60 days', () {
      Fx fx(int age, {num liquid = 0}) {
        final f = base(liquid: liquid);
        f.borrow(f.person('Ravi'), f.ago(age), 10000);
        return f;
      }

      final r = a10(fx(61));
      expect(r.oldestPayableDays, 61);
      expect(r.level, InsightLevel.risk);
      expect(a10(fx(60)).level, isNull);
      expect(a10(fx(61, liquid: 50000)).level, isNull); // buffer 40,000 covers it
      // Amended spec: compare the debt with liquid money (not coreBuffer, which already
      // subtracts it). ₹15,000 liquid covers a ₹10,000 debt → not a risk; ₹9,000 does not.
      expect(a10(fx(61, liquid: 15000)).level, isNot(InsightLevel.risk));
      expect(a10(fx(61, liquid: 9000)).level, InsightLevel.risk);
    });

    test('receivables: recLoad ≥ 0.5 or any receivable older than 90 days → watch', () {
      Fx lent(num rupees, int age) {
        final f = base();
        f.lend(f.person('Ravi'), f.ago(age), rupees);
        return f;
      }

      final r = a10(lent(50000, 10));
      expect(r.recLoad, 0.5);
      expect(r.level, InsightLevel.watch);
      expect(r.body, contains('₹50,000 is with friends'));
      expect(a10(lent(49990, 10)).level, InsightLevel.win);
      final aged = a10(lent(1000, 91));
      expect(aged.recAged, rp(1000));
      expect(aged.level, InsightLevel.watch);
      expect(aged.body, contains('₹1,000 of it for over 3 months'));
      expect(a10(lent(1000, 90)).level, InsightLevel.win);
    });
  });
}
