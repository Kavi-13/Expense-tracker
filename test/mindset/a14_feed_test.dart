// A14 Wealth Mindset Score and Part 4 feed ordering / de-duplication.
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:budget_tracker/models/mindset/mindset_insights.dart';
import 'package:budget_tracker/models/mindset/score.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

/// Only Oct + Nov 2026 are usable (19 logged days each, kept 30%); nothing logged
/// in the 60 days before 25 Jan 2027, so A4–A8 and A11 are hidden.
/// With [invest], ₹10,000 goes to the emergency fund on 1 Dec and 1 Jan (A9 appears).
Fx twoMonths({bool invest = false, DateTime? asOf}) {
  final fx = Fx(asOf ?? DateTime(2027, 1, 25), investGoal: 10000);
  for (final m in [DateTime(2026, 10), DateTime(2026, 11)]) {
    fx.month(m, income: 100000, need: 70000, logged: 19);
  }
  if (invest) {
    fx.invest(DateTime(2026, 12, 1), 10000, ef);
    fx.invest(DateTime(2027, 1, 1), 10000, ef);
  }
  return fx;
}

/// 6 usable months where everything that can go wrong does: no buffer, EMI = 50% of
/// income, spending above income.
Fx risky() {
  final fx = Fx(DateTime(2026, 12, 1));
  for (final m in fx.pastMonths(6)) {
    fx.month(m, income: 100000, need: 60000, obligation: 50000);
  }
  return fx;
}

List<String> ids(List<Insight> feed) => [for (final i in feed) i.id];

void main() {
  group('A14 wealth mindset score', () {
    test('hidden below 60 weight, with a "keep logging" note', () {
      final r = twoMonths().report();
      expect(r.score.availableWeight, 50); // A1 20 + A3 20 + A10 10
      expect(r.score.available, isFalse);
      expect(r.score.score, isNull);
      expect(r.score.monthsToScore, 2);
      expect(r.score.note, 'Keep logging, score appears after 2 more months.');
      expect(r.score.hasMessage, isFalse);
    });

    test('renormalised over the available components (exactly 60 weight)', () {
      final r = twoMonths(invest: true).report();
      final s = r.score;
      expect(s.availableWeight, 60);
      expect(s.available, isTrue);
      final subs = {for (final c in s.components) c.label: c.sub};
      expect(subs['Savings rate'], 100);
      expect(r.roomForError.score, 53);
      expect(subs['Pay yourself first'], closeTo(33.33, 0.01));
      expect(subs['Debt freedom'], 100);
      for (final missing in ['Compounding', 'Lifestyle discipline', 'Spending awareness', 'Income resilience']) {
        expect(subs[missing], isNull, reason: '$missing must be left out, not counted as 0');
      }
      // (20·100 + 20·53 + 10·33.33 + 10·100) / 60 = 73.2
      expect(s.score, 73);
      expect(s.band, 'Steady');
      expect(s.level, InsightLevel.tip);
      expect(s.lever, 'Room for error'); // 20 × 47 = 940 beats 10 × 66.7
      expect(s.strongest, anyOf('Savings rate', 'Debt freedom'));
      expect(s.title, 'Wealth mindset: 73/100');
      expect(s.body, contains('The biggest lever right now is room for error'));
    });

    test('weights total 100 and match the spec table', () {
      final s = twoMonths(invest: true).report().score;
      expect({for (final c in s.components) c.label: c.weight}, {
        'Savings rate': 20,
        'Room for error': 20,
        'Pay yourself first': 10,
        'Compounding': 10,
        'Lifestyle discipline': 15,
        'Spending awareness': 10,
        'Debt freedom': 10,
        'Income resilience': 5,
      });
    });

    test('lever is the component with the highest w × (100 − sub)', () {
      final s = twoMonths(invest: true).report().score;
      final best = s.components.where((c) => c.available).reduce((a, b) => b.lever > a.lever ? b : a);
      expect(s.lever, best.label);
      expect(best.lever, closeTo(20 * (100 - 53), 1e-9));
    });

    test('delta vs last month-end; "Up" only when positive', () {
      final up = twoMonths(invest: true).report(previousScore: 70).score;
      expect(up.delta, 3);
      expect(up.body, contains('Up 3 since last month.'));
      final down = twoMonths(invest: true).report(previousScore: 80).score;
      expect(down.delta, -7);
      expect(down.body, isNot(contains('Up')));
      expect(twoMonths(invest: true).report().score.delta, isNull);
    });

    test('provisional while the month is running, final on its last day', () {
      expect(twoMonths(invest: true).report().score.provisional, isTrue);
      final eom = twoMonths(invest: true, asOf: DateTime(2027, 1, 31)).report().score;
      expect(eom.provisional, isFalse);
    });

    test('bands: 0–39 / 40–59 / 60–79 / 80–100', () {
      const edges = [40.0, 60.0, 80.0];
      expect([for (final v in [0, 39, 40, 59, 60, 79, 80, 100]) MindsetMetrics.band(v.toDouble(), edges)],
          [0, 0, 1, 1, 2, 2, 3, 3]);
      expect(WealthScore.bands, ['Building the base', 'Finding footing', 'Steady', 'Compounding quietly']);
    });

    test('sub-scores follow the spec mapping', () {
      for (final r in [twoMonths(invest: true).report(), risky().report()]) {
        final spec = specSubScores(r);
        for (final c in r.score.components) {
          final want = spec[c.label];
          if (want == null) continue;
          expect(c.sub, closeTo(want, 1e-6), reason: c.label);
        }
      }
    });

    test('spending awareness with only A7 available is renormalised (not zero-filled)', () {
      // Two usable months logged every day → A7 has 60 days, A5 needs 4 months.
      final fx = Fx(DateTime(2026, 12, 1));
      for (final m in fx.pastMonths(2)) {
        fx.month(m, income: 100000, need: 60000);
      }
      final r = fx.report();
      expect(r.wantsDrift.available, isFalse);
      expect(r.impulseDays.available, isTrue);
      final sub = r.score.components.firstWhere((c) => c.label == 'Spending awareness').sub;
      expect(sub, 100 - 100 * (r.impulseDays.impulseShare! / 0.40).clamp(0, 1));
    });

    test('a risky but steady history: habits still count (score 42, "Finding footing")', () {
      // savings 0·20 + room 26·20 + lifestyle 100·15 + awareness 100·10 + debt 0·10 + income 60·5
      // = 3,320 / 80 = 41.5 → 42. Steady habits lift a ruin-risk profile above the risk band.
      final s = risky().report().score;
      expect(s.available, isTrue);
      expect(s.availableWeight, 80);
      expect(s.score, 42);
      expect(s.band, 'Finding footing');
      expect(s.level, InsightLevel.watch);
      expect(s.lever, 'Savings rate'); // 20 × 100 = 2,000 beats room 20 × 74 = 1,480
    });
  });

  group('feed (Part 4)', () {
    test('risks first in the order A2, A10, A1; at most 5; one per algorithm; no score card', () {
      final feed = MindsetInsights.feed(report: risky().report(), legacy: const []);
      expect(feed.length, 5);
      expect(ids(feed).take(3), ['a2', 'a10', 'a1']);
      expect(feed.take(3).every((i) => i.level == InsightLevel.risk), isTrue);
      for (var i = 1; i < feed.length; i++) {
        expect(feed[i].level.index, greaterThanOrEqualTo(feed[i - 1].level.index));
      }
      expect(ids(feed).toSet().length, feed.length);
      expect(ids(feed), isNot(contains('a14')));
      expect(feed.every((i) => i.why.isNotEmpty), isTrue);
    });

    test('A3 is dropped when it has the same level as A2', () {
      final r = risky().report();
      expect(r.runway.level, InsightLevel.risk);
      expect(r.roomForError.level, InsightLevel.risk);
      expect(ids(MindsetInsights.feed(report: r, legacy: const [], max: 50)), isNot(contains('a3')));
    });

    test('A3 stays when its level differs from A2', () {
      final fx = Fx(DateTime(2026, 12, 1));
      for (final m in fx.pastMonths(3)) {
        fx.month(m, income: 100000, need: 95000);
      }
      fx.invest(DateTime(2025, 6, 1), 570000, ef);
      final r = fx.report();
      expect(r.runway.level, InsightLevel.win);
      expect(r.roomForError.level, InsightLevel.tip);
      expect(ids(MindsetInsights.feed(report: r, legacy: const [], max: 50)), contains('a3'));
    });

    test('A4 and A6 share the raise maths: only A4 shows when both speak', () {
      Fx halves(num ip, num sp, num ir, num sr) {
        final fx = Fx(DateTime(2026, 12, 1));
        final ms = fx.pastMonths(6);
        for (var i = 0; i < 6; i++) {
          fx.month(ms[i], income: i < 3 ? ip : ir, need: i < 3 ? sp : sr);
        }
        return fx;
      }

      final both = halves(100000, 80000, 102000, 81600).report();
      expect(both.lifestyleCreep.level, InsightLevel.watch);
      expect(both.enough.level, InsightLevel.tip);
      final f = ids(MindsetInsights.feed(report: both, legacy: const [], max: 50));
      expect(f, contains('a4'));
      expect(f, isNot(contains('a6')));

      final onlyA6 = halves(100000, 50000, 110000, 50000).report();
      expect(onlyA6.lifestyleCreep.hasMessage, isFalse);
      expect(ids(MindsetInsights.feed(report: onlyA6, legacy: const [], max: 50)), contains('a6'));
    });

    test('legacy merge: rules the mindset metrics cover are dropped, others kept', () {
      final r = risky().report();
      expect(r.incomeConcentration.available, isTrue);
      expect(r.impulseDays.hasMessage, isTrue);
      final legacyFeed = [
        legacy(InsightLevel.risk, InsightIds.incomeConcentration),
        legacy(InsightLevel.risk, InsightIds.overspent),
        legacy(InsightLevel.win, InsightIds.keptTarget),
        legacy(InsightLevel.tip, InsightIds.weekday),
        legacy(InsightLevel.watch, InsightIds.missedDays),
        legacy(InsightLevel.win, InsightIds.investGoalMet), // A9 is not a win here → kept
        legacy(InsightLevel.watch, InsightIds.receivable),
      ];
      final f = ids(MindsetInsights.feed(report: r, legacy: legacyFeed, max: 50));
      for (final dropped in [InsightIds.incomeConcentration, InsightIds.overspent, InsightIds.keptTarget, InsightIds.weekday]) {
        expect(f, isNot(contains(dropped)));
      }
      for (final kept in [InsightIds.missedDays, InsightIds.investGoalMet, InsightIds.receivable]) {
        expect(f, contains(kept));
      }
    });

    test('legacy rules survive when the metric that replaces them is unavailable', () {
      final r = twoMonths().report(); // A8 hidden (2 usable months)
      final f = ids(MindsetInsights.feed(
          report: r, legacy: [legacy(InsightLevel.watch, InsightIds.incomeConcentration)], max: 50));
      expect(f, contains(InsightIds.incomeConcentration));
    });

    test('per-person "owes you" lines collapse into one A10 summary only when more than 3 qualify', () {
      final fx = risky();
      for (final name in ['A', 'B', 'C', 'D']) {
        fx.lend(fx.person(name), fx.ago(40), 1000);
      }
      final r = fx.report();
      List<Insight> lines(int n) => [for (var i = 0; i < n; i++) legacy(InsightLevel.watch, InsightIds.receivable, 'p$i')];

      final three = MindsetInsights.feed(report: r, legacy: lines(3), max: 50);
      expect(ids(three).where((i) => i == InsightIds.receivable).length, 3);
      expect(ids(three), isNot(contains(InsightIds.receivablesSummary)));

      final four = MindsetInsights.feed(report: r, legacy: lines(4), max: 50);
      expect(ids(four), isNot(contains(InsightIds.receivable)));
      final summary = four.singleWhere((i) => i.id == InsightIds.receivablesSummary);
      expect(summary.level, InsightLevel.watch);
      expect(summary.title, '4 people owe you for over 30 days');
      expect(summary.body, contains('₹4,000'));
    });

    test('legacy risks still come after the A2/A10/A1 risks', () {
      final f = MindsetInsights.feed(
          report: risky().report(), legacy: [legacy(InsightLevel.risk, InsightIds.budgetsFull)], max: 50);
      expect(ids(f).take(4), ['a2', 'a10', 'a1', InsightIds.budgetsFull]);
    });

    test('tone: no "bad", "fail" or "you should" anywhere', () {
      for (final r in [risky().report(), twoMonths(invest: true).report()]) {
        expect(toneViolations([for (final m in r.all) ...[m.title, m.body, m.note]]), isEmpty);
      }
    });
  });
}
