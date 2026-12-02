// A4 Lifestyle creep, A5 Wants drift, A6 the "Enough" check.
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:budget_tracker/models/mindset/score.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

final asOf = DateTime(2026, 12, 1);

/// One usable month per (income, need spend) pair, oldest first, ending last month.
Fx series(List<(num, num)> months) {
  final fx = Fx(asOf);
  final ms = fx.pastMonths(months.length);
  for (var i = 0; i < months.length; i++) {
    fx.month(ms[i], income: months[i].$1, need: months[i].$2);
  }
  return fx;
}

/// 3 prior months at (ip, sp) and 3 recent months at (ir, sr).
Fx halves(num ip, num sp, num ir, num sr) => series([for (var i = 0; i < 6; i++) i < 3 ? (ip, sp) : (ir, sr)]);

LifestyleCreepResult a4(Fx fx) => MindsetMetrics.lifestyleCreep(fx.history());
EnoughResult a6(Fx fx) {
  final h = fx.history();
  return MindsetMetrics.enough(h, creep: MindsetMetrics.lifestyleCreep(h));
}

void main() {
  group('A4 lifestyle creep', () {
    test('needs 4 usable months', () {
      final r = a4(series([(100000, 50000), (100000, 50000), (100000, 60000)]));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
      expect(a4(series([for (var i = 0; i < 4; i++) (100000, 50000)])).available, isTrue);
    });

    test('key numbers and risk: spending +15%, gap 15 points', () {
      final r = a4(halves(100000, 50000, 100000, 57500));
      expect(r.k, 3);
      expect(r.months, 6);
      expect(r.incomePrior, rp(100000));
      expect(r.spendRecent, rp(57500));
      expect(r.incomeGrowth, 0);
      expect(r.spendGrowth, 0.15);
      expect(r.creepGap, 0.15);
      expect(r.absorption, isNull, reason: 'no raise → no absorption');
      expect(r.monthsToZero, 17); // (1,00,000 − 57,500) / (7,500 / 3)
      expect(r.level, InsightLevel.risk);
      expect(r.body, contains('15 points faster'));
      expect(r.body, contains('₹50,000 → ₹57,500'));
      expect(r.body, contains('about 17 months'));
    });

    test('risk needs gS ≥ 15%', () {
      expect(a4(halves(100000, 50000, 100000, 57490)).level, InsightLevel.watch); // gS 14.98%
    });

    test('risk needs creepGap ≥ 10 points', () {
      expect(a4(halves(100000, 50000, 105000, 57500)).level, InsightLevel.risk); // gap 0.10
      final r = a4(halves(100000, 50000, 105010, 57500)); // gap 0.0999
      expect(r.creepGap, 0.0999);
      expect(r.level, InsightLevel.watch);
    });

    test('watch: gS ≥ 8% and gap ≥ 5 points', () {
      final w = a4(halves(100000, 50000, 100000, 54000));
      expect(w.level, InsightLevel.watch);
      expect(w.body, contains('rose 8% over the last 3 months while income moved 0%'));
      expect(a4(halves(100000, 50000, 100000, 53995)).level, isNull); // gS 7.99%
      // gS 10% but income grew as fast (gap 0, absorption 0.5) → nothing
      expect(a4(halves(100000, 50000, 110000, 55000)).level, isNull);
    });

    test('watch: absorption ≥ 0.8 of a raise was spent', () {
      final r = a4(halves(100000, 80000, 102000, 81600));
      expect(r.absorption, 0.8);
      expect(r.level, InsightLevel.watch);
      expect(a4(halves(100000, 80000, 102000, 81590)).level, isNull); // 0.795
    });

    test('minimum effect: Sr − Sp must be ≥ ₹1,000/month', () {
      expect(a4(halves(100000, 5000, 100000, 5999)).level, isNull); // +20% but ₹999
      expect(a4(halves(100000, 5000, 100000, 6000)).level, InsightLevel.risk);
    });

    test('a raise mostly kept is not reported by A4 (A6 owns the win)', () {
      final r = a4(halves(100000, 50000, 110000, 51000));
      expect(r.absorption, 0.1);
      expect(r.level, isNull);
    });

    test('5 usable months → k = 2; the middle month is ignored', () {
      final a = a4(series([(100000, 50000), (100000, 50000), (100000, 10000), (100000, 57500), (100000, 57500)]));
      final b = a4(series([(100000, 50000), (100000, 50000), (100000, 90000), (100000, 57500), (100000, 57500)]));
      expect(a.k, 2);
      expect(a.spendGrowth, 0.15);
      expect(b.spendGrowth, a.spendGrowth);
      expect(b.level, a.level);
    });

    test('missing-months fixture: gaps never trigger creep or a win', () {
      final fx = Fx(asOf);
      final ms = fx.pastMonths(6);
      for (var i = 0; i < 6; i++) {
        if (i == 2 || i == 5) {
          fx.month(ms[i], income: 100000, need: 2000, logged: 5); // barely logged
        } else {
          fx.month(ms[i], income: 100000, need: 50000);
        }
      }
      final r = a4(fx);
      expect(r.months, 4);
      expect(r.spendGrowth, 0);
      expect(r.level, isNull);
      expect(a6(fx).level, isNot(InsightLevel.win));
      expect(MindsetMetrics.wantsDrift(fx.history()).level, isNull);
    });
  });

  group('A6 enough', () {
    test('win: income +10%, spending flat, CV ≤ 20%', () {
      final r = a6(halves(100000, 50000, 110000, 50000));
      expect(r.enough, isTrue);
      expect(r.cvSpend, 0);
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('Income rose 10%'));
      expect(r.body, contains('kept 100% of the increase'));
    });

    test('gS edge: +5% is still enough, +5.02% is not', () {
      expect(a6(halves(100000, 50000, 110000, 52500)).level, InsightLevel.win);
      final r = a6(halves(100000, 50000, 110000, 52510));
      expect(r.enough, isFalse);
      expect(r.level, isNull);
    });

    test('gI just under 5% with steady spending → stableNoRaise tip', () {
      final r = a6(halves(100000, 50000, 104990, 50000));
      expect(r.enough, isFalse);
      expect(r.stableNoRaise, isTrue);
      expect(r.level, InsightLevel.tip);
      expect(r.body, contains('steady (±0%) for 6 months'));
    });

    test('CV thresholds: 20% for enough, 15% for stableNoRaise', () {
      // spending 40k/50k/60k in both halves: CV 16.33%
      Fx wobble(num ir) => series([
            for (var i = 0; i < 6; i++) (i < 3 ? 100000 : ir, [40000, 50000, 60000][i % 3]),
          ]);
      final raise = a6(wobble(110000));
      expect(raise.cvSpend, 0.1633);
      expect(raise.level, InsightLevel.win);
      final flat = a6(wobble(100000));
      expect(flat.stableNoRaise, isFalse);
      expect(flat.level, isNull);
      // 30k/50k/70k: CV 32.66% → not enough even with a raise
      final wild = a6(series([for (var i = 0; i < 6; i++) (i < 3 ? 100000 : 110000, [30000, 50000, 70000][i % 3])]));
      expect(wild.enough, isFalse);
      expect(wild.level, isNull);
    });

    test('raiseRetained < 0.5 → A6 stays silent', () {
      final fx = halves(100000, 100000, 108000, 105000); // gS 5%, absorption 0.625
      expect(a6(fx).level, isNull);
      // Spec gap: A4 only fires at absorption ≥ 0.8, so retained 0.2–0.5 is reported by nobody.
      expect(a4(fx).level, isNull);
    });

    test('unavailable when A4 is', () {
      final r = a6(series([(100000, 50000), (100000, 50000), (100000, 50000)]));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
    });
  });

  group('A5 wants drift', () {
    /// (income, need, want) per month, oldest first.
    Fx wants(List<(num, num, num)> ms, {String wantCat = shopping}) {
      final fx = Fx(asOf);
      final months = fx.pastMonths(ms.length);
      for (var i = 0; i < ms.length; i++) {
        fx.month(months[i], income: ms[i].$1, need: ms[i].$2, want: ms[i].$3, wantCat: wantCat);
      }
      return fx;
    }

    WantsDriftResult a5(Fx fx) {
      final h = fx.history();
      return MindsetMetrics.wantsDrift(h, savingsRate: MindsetMetrics.savingsRate(h).rate);
    }

    test('needs 4 usable months', () {
      final r = a5(wants([for (var i = 0; i < 3; i++) (200000, 75000, 25000)]));
      expect(r.available, isFalse);
      expect(r.note, isNotEmpty);
    });

    test('watch at drift = +5 points; nothing at 4.99', () {
      final r = a5(wants([for (var i = 0; i < 6; i++) i < 4 ? (200000, 80000, 20000) : (200000, 75000, 25000)]));
      expect(r.baseline, 0.2);
      expect(r.recent, 0.25);
      expect(r.drift, 0.05);
      expect(r.wantsOfIncome, 0.125);
      expect(r.level, InsightLevel.watch);
      expect(r.body, contains('Wants were 25% of spending recently, up from a usual 20%'));
      final q = a5(wants([for (var i = 0; i < 6; i++) i < 4 ? (200000, 80000, 20000) : (200000, 75010, 24990)]));
      expect(q.drift, 0.0499);
      expect(q.level, isNull);
    });

    test('risk: drift ≥ 10 points AND wants ≥ 35% of income', () {
      List<(num, num, num)> base(num recentIncome) =>
          [for (var i = 0; i < 6; i++) i < 4 ? (100000, 60000, 40000) : (recentIncome, 35000, 35000)];
      final r = a5(wants(base(100000)));
      expect(r.drift, 0.10);
      expect(r.wantsOfIncome, 0.35);
      expect(r.level, InsightLevel.risk);
      final w = a5(wants(base(100100)));
      expect(w.wantsOfIncome, 0.3497);
      expect(w.level, InsightLevel.watch);
    });

    test('baseline is the median of the earlier months (robust to one odd month)', () {
      final r = a5(wants([
        (200000, 90000, 10000), // 0.1
        (200000, 80000, 20000), // 0.2
        (200000, 70000, 30000), // 0.3
        (200000, 10000, 90000), // 0.9
        (200000, 75000, 25000),
        (200000, 75000, 25000),
      ]));
      expect(r.baseline, 0.25);
      expect(r.drift, 0);
      expect(r.level, isNull);
    });

    group('new normal: a Want category over budget 3 usable months running', () {
      Fx overBudget({required num income, num? lastSpend, num budget = 5000, String cat = outing}) {
        final fx = wants([for (var i = 0; i < 6; i++) (income, 85000, 6000)], wantCat: cat);
        final ms = fx.pastMonths(6);
        for (var i = 3; i < 6; i++) {
          fx.budget(ms[i], cat, budget);
        }
        if (lastSpend != null) fx.expense(DateTime(ms[5].year, ms[5].month, 2), lastSpend - 6000, cat);
        return fx;
      }

      test('kept < 20% → watch', () {
        final r = a5(overBudget(income: 100000)); // s = 9%
        expect(r.newNormal, [outing]);
        expect(r.level, InsightLevel.watch);
        expect(r.body, contains('Outing has been over budget 3 months running'));
      });

      test('kept ≥ 20% → tip: raise the limit on purpose', () {
        final r = a5(overBudget(income: 120000)); // s = 24%
        expect(r.newNormal, [outing]);
        expect(r.level, InsightLevel.tip);
        expect(r.body, contains('raise the limit on purpose'));
      });

      test('spend equal to budget, or no budget, is not "over"', () {
        expect(a5(overBudget(income: 100000, budget: 6000)).newNormal, isEmpty);
        expect(a5(overBudget(income: 100000, budget: 0)).newNormal, isEmpty);
      });

      test('Need categories never count', () {
        final fx = wants([for (var i = 0; i < 6; i++) (100000, 85000, 6000)]);
        for (final m in fx.pastMonths(3)) {
          fx.budget(m, food, 1000);
        }
        expect(a5(fx).newNormal, isEmpty);
      });
    });

    test('win: wants fell ≥ 5 points and the kept rate did not fall', () {
      final r = a5(wants([for (var i = 0; i < 6; i++) i < 4 ? (120000, 70000, 30000) : (120000, 70000, 17500)]));
      expect(r.drift, -0.1);
      expect(r.level, InsightLevel.win);
      expect(r.body, contains('Wants fell from 30% to 20%'));
      final fell = a5(wants([for (var i = 0; i < 6; i++) i < 4 ? (120000, 70000, 30000) : (80000, 70000, 17500)]));
      expect(fell.level, isNull, reason: 'kept rate fell, so trimming wants is not a win');
    });
  });
}
