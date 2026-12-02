// A11 Compounding consistency, A12 Conscious spending split, A13 Barbell balance.
import 'package:budget_tracker/models/categories.dart';
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:budget_tracker/models/mindset/score.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

final asOf = DateTime(2026, 12, 15); // December is still running

void main() {
  group('A11 compounding', () {
    /// One amount per calendar month (0 = nothing), oldest first, ending last month.
    /// No expenses are logged at all: A11 uses calendar months, not usable months.
    Fx invested(List<num> amounts, {num current = 0}) {
      final fx = Fx(asOf);
      final ms = fx.pastMonths(amounts.length);
      for (var i = 0; i < amounts.length; i++) {
        if (amounts[i] > 0) fx.invest(DateTime(ms[i].year, ms[i].month, 5), amounts[i]);
      }
      if (current > 0) fx.invest(DateTime(2026, 12, 2), current);
      return fx;
    }

    CompoundingResult a11(Fx fx) => MindsetMetrics.compounding(fx.history());

    test('hidden with fewer than 3 finished months since the first investment', () {
      final r = a11(invested([1000, 1000], current: 1000));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
      final ok = a11(invested([1000, 0, 0]));
      expect(ok.available, isTrue);
      expect(ok.months, 3);
    });

    test('win: currentRun ≥ 6', () {
      final r = a11(invested([for (var i = 0; i < 6; i++) 1000]));
      expect(r.currentRun, 6);
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('6 months of uninterrupted investing'));
    });

    test('currentRun gets +1 when the current month already has an investment', () {
      expect(a11(invested([for (var i = 0; i < 5; i++) 1000])).currentRun, 5);
      expect(a11(invested([for (var i = 0; i < 5; i++) 1000], current: 500)).currentRun, 6);
    });

    test('win: currentRun == longestRun ≥ 3; a shorter current run is not a win', () {
      final r = a11(invested([1000, 1000, 0, 1000, 1000, 1000]));
      expect(r.currentRun, 3);
      expect(r.longestRun, 3);
      expect(r.level, InsightLevel.win);
      final shorter = a11(invested([1000, 1000, 1000, 1000, 0, 1000, 1000, 1000]));
      expect(shorter.longestRun, 4);
      expect(shorter.currentRun, 3);
      expect(shorter.level, isNull);
    });

    test('watch: last finished month inactive after a run of ≥ 3', () {
      final r = a11(invested([1000, 1000, 1000, 1000, 1000, 0]));
      expect(r.currentRun, 0);
      expect(r.longestRun, 5);
      expect(r.level, InsightLevel.watch);
      expect(r.body, contains('after a 5-month run'));
      expect(a11(invested([1000, 1000, 0])).level, isNull, reason: 'a 2-month run is not "a run was interrupted"');
    });

    test('deviation (kept): no "paused" watch once the current month already has an investment', () {
      // Spec says watch; the implementation stays quiet because the chain is already alive again.
      final r = a11(invested([1000, 1000, 1000, 1000, 1000, 0], current: 1000));
      expect(r.currentRun, 1);
      expect(r.level, isNull);
    });

    test('tip: invests most months (≥ 75%) but the amount swings (CV ≥ 0.6)', () {
      final lumpy = a11(invested([1000, 10000, 1000, 10000, 1000, 0, 1000, 10000]));
      expect(lumpy.consistency, 0.875);
      expect(lumpy.cvAmount, greaterThanOrEqualTo(0.6));
      expect(lumpy.level, InsightLevel.tip);
      expect(lumpy.body, contains('fixed SIP amount'));
      expect(a11(invested([1000, 1000, 1000, 1000, 1000, 0, 1000, 1000])).level, isNull);
    });

    test('key numbers: interruptions, consistency, years invested', () {
      final r = a11(invested([1000, 0, 0, 1000, 0, 1000]));
      expect(r.interruptions, 2);
      expect(r.consistency, 0.5);
      expect(r.longestRun, 1);
      expect(r.yearsInvested, 0.5);
      expect(CompoundingResult.illustration, contains('year 20'));
    });
  });

  group('A12 conscious spending split', () {
    /// 3 usable months of ₹1,00,000 income.
    ConsciousSplitResult a12({required num need, required num want, num invest = 0, double? coreRunway, int months = 3}) {
      final fx = Fx(asOf);
      for (final m in fx.pastMonths(months)) {
        fx.month(m, income: 100000, need: need, want: want, invest: invest);
      }
      return MindsetMetrics.consciousSplit(fx.history(), coreRunway: coreRunway);
    }

    test('needs 2 usable months', () {
      final r = a12(need: 50000, want: 25000, months: 1);
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
    });

    test('win: everything in range; key numbers', () {
      final r = a12(need: 50000, want: 25000, invest: 20000);
      expect(r.needPct, 0.5);
      expect(r.wantPct, 0.25);
      expect(r.keptPct, 0.25);
      expect(r.investedPct, 0.2);
      expect(r.idle, 0.05);
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('Needs 50%, wants 25%, kept 25%'));
    });

    test('needs: ≤ 60% ok, above → tip; above 70% → watch', () {
      expect(a12(need: 60000, want: 20000).level, InsightLevel.win);
      final over = a12(need: 60010, want: 20000);
      expect(over.needsOk, isFalse);
      expect(over.level, InsightLevel.tip);
      expect(a12(need: 70000, want: 10000).level, InsightLevel.tip);
      final w = a12(need: 70010, want: 10000);
      expect(w.level, InsightLevel.watch);
      expect(w.body, contains('Essentials take 70% of income'));
    });

    test('wants: 20–35% ok; outside → tip; under 10% → "allow some joy" tip', () {
      expect(a12(need: 50000, want: 20000).level, InsightLevel.win);
      final low = a12(need: 50000, want: 19990);
      expect(low.wantsOk, isFalse);
      expect(low.level, InsightLevel.tip);
      expect(a12(need: 40000, want: 35000).level, InsightLevel.win);
      expect(a12(need: 40000, want: 35010).wantsOk, isFalse);
      final joy = a12(need: 50000, want: 5000);
      expect(joy.level, InsightLevel.tip);
      expect(joy.body, contains('Wants are only 5% of income'));
    });

    test('kept: ≥ 20% ok, below → tip', () {
      expect(a12(need: 55000, want: 25000).keptOk, isTrue);
      final r = a12(need: 55000, want: 25010);
      expect(r.keptOk, isFalse);
      expect(r.level, InsightLevel.tip);
    });

    test('idle: kept-not-invested ≥ 15% with a full (≥ 6 month) runway → tip', () {
      final r = a12(need: 40000, want: 30000, invest: 15000, coreRunway: 6);
      expect(r.idle, 0.15);
      expect(r.idleOk, isFalse);
      expect(r.level, InsightLevel.tip);
      expect(r.body, contains('15% of income was kept but not invested'));
      expect(a12(need: 40000, want: 30000, invest: 15000, coreRunway: 5.99).level, InsightLevel.win);
      expect(a12(need: 40000, want: 30000, invest: 15010, coreRunway: 6).level, InsightLevel.win);
      expect(a12(need: 40000, want: 30000, invest: 15000).idleOk, isTrue, reason: 'no runway known');
    });
  });

  group('A13 barbell', () {
    RunwayResult runway(double core, {num need = 10000}) =>
        RunwayResult(available: true, coreRunway: core, needMonthly: rp(need));

    BarbellResult a13(Fx fx, double core, {num need = 10000}) =>
        MindsetMetrics.barbell(fx.history(), runway: runway(core, need: need));

    test('hidden with nothing invested or only one investment month', () {
      expect(a13(Fx(asOf), 6).available, isFalse);
      final one = Fx(asOf)
        ..invest(DateTime(2026, 11, 2), 1000, ef)
        ..invest(DateTime(2026, 11, 3), 1000, sip);
      final r = a13(one, 6);
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
    });

    test('key numbers by liquidity class', () {
      final fx = Fx(asOf)
        ..invest(DateTime(2026, 9, 2), 60000, ef)
        ..invest(DateTime(2026, 10, 2), 30000, sip)
        ..invest(DateTime(2026, 11, 2), 10000, ppf);
      final r = a13(fx, 4);
      expect(r.total, rp(100000));
      expect(r.safeShare, 0.7);
      expect(r.growthShare, 0.3);
      expect(r.catHhi, 0.46);
      expect(r.topCat, ef);
      expect(r.topCatShare, 0.6);
    });

    test('watch: growth added recently, no liquid added, and runway < 3', () {
      Fx fx({bool liquidToo = false}) {
        final f = Fx(asOf)
          ..invest(DateTime(2026, 6, 2), 20000, ef)
          ..invest(DateTime(2026, 10, 2), 5000, sip)
          ..invest(DateTime(2026, 11, 2), 5000, sip);
        if (liquidToo) f.invest(DateTime(2026, 11, 3), 1000, fd);
        return f;
      }

      final r = a13(fx(), 2.9);
      expect(r.growthLast3, rp(10000));
      expect(r.liquidLast3, 0);
      expect(r.level, InsightLevel.watch);
      expect(r.body, contains('Mutual fund SIP'));
      expect(r.body, contains('2.9 months'));
      expect(a13(fx(), 3).level, isNot(InsightLevel.watch));
      expect(a13(fx(liquidToo: true), 2.9).level, isNot(InsightLevel.watch));
    });

    test('tip: ≥ 80% in one category once total ≥ 6 months of needs', () {
      Fx fx(num sipRs, num efRs) => Fx(asOf)
        ..invest(DateTime(2026, 10, 2), efRs, ef)
        ..invest(DateTime(2026, 11, 2), sipRs, sip);
      final r = a13(fx(80000, 20000), 4);
      expect(r.topCatShare, 0.8);
      expect(r.level, InsightLevel.tip);
      expect(r.body, contains('80% of everything invested is in Mutual fund SIP'));
      expect(a13(fx(80000, 20000), 4, need: 20000).level, isNull); // 1,00,000 < 6 × 20,000
      expect(a13(fx(79990, 20010), 4).level, isNull);
    });

    test('tip: very safe barbell (growth < 20%, runway ≥ 6, investing ≥ 12 months)', () {
      Fx fx(int firstMonth) {
        final f = Fx(asOf);
        for (var mo = firstMonth; mo <= 11; mo++) {
          f.invest(DateTime(2026, mo, 2), 4500, ef);
          f.invest(DateTime(2026, mo, 3), 4500, fd);
          f.invest(DateTime(2026, mo, 4), 1000, sip);
        }
        return f;
      }

      final r = a13(fx(1), 6);
      expect(r.growthShare, 0.1);
      expect(r.level, InsightLevel.tip);
      expect(r.title, 'A very safe barbell');
      expect(a13(fx(2), 6).level, isNull, reason: 'only 11 months of investing');
    });

    test('win: runway ≥ 6 and growth share 30–80%', () {
      Fx fx(num efRs, num fdRs, num sipRs, [num stocksRs = 0]) {
        final f = Fx(asOf)
          ..invest(DateTime(2026, 10, 2), efRs, ef)
          ..invest(DateTime(2026, 10, 3), fdRs, fd)
          ..invest(DateTime(2026, 11, 2), sipRs, sip);
        if (stocksRs > 0) f.invest(DateTime(2026, 11, 3), stocksRs, stocks);
        return f;
      }

      final r = a13(fx(35000, 35000, 30000), 6);
      expect(r.growthShare, 0.3);
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('A safe base of 6 months with 30% in growth'));
      expect(a13(fx(35000, 35010, 29990), 6).level, isNull);
      expect(a13(fx(35000, 35000, 30000), 5.9).level, isNull);
      expect(a13(fx(10000, 10000, 40000, 40000), 6).level, InsightLevel.win); // 80%
      expect(a13(fx(10000, 9990, 40010, 40000), 6).level, isNull); // 80.01%
    });

    test("an investment type's own liquidity record overrides the suggestion default", () {
      final fx = Fx(asOf)
        ..invest(DateTime(2026, 10, 2), 10000, 'Liquid fund')
        ..invest(DateTime(2026, 11, 2), 10000, 'Liquid fund');
      expect(fx.history().position.growth, rp(20000), reason: 'unknown names default to growth');
      fx.categories = [
        ...mindsetCategories,
        const BudgetCategory(type: MasterType.investment, name: 'Liquid fund', liquidity: Liquidity.liquid),
      ];
      final h = fx.history();
      expect(h.position.liquid, rp(20000));
      expect(h.position.growth, 0);
    });
  });
}
