// A realistic 12-month Indian salaried user, end to end through MindsetReport.
//
// * Salary ₹85,000 split daily by a bulk entry every month.
// * Side income "AU" ₹6,000–12,000 on the 15th, slowly growing.
// * Payday 1: SIP ₹15,000 + emergency fund ₹5,000 on the 3rd, PPF ₹2,000 on the 4th.
// * Rent ₹22,000 on the 2nd, car-loan EMI ₹9,500 (obligation) on the 5th.
// * Groceries ₹350 every logged day, transport ₹120 on even days, an outing
//   ₹1,500 every 7th day, shopping ₹2,500 on the 20th. Every 9th day is not logged.
// * June 2026 was barely logged (10 days): it must be skipped, not zeroed.
// * A ₹18,000 hospital day in November (a Need tail event, not an impulse).
// * ₹1,50,000 already in the emergency fund before the window; ₹10,000 lent to a
//   friend 120 days ago and not repaid.
import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/insights.dart';
import 'package:budget_tracker/models/mindset/mindset_insights.dart';
import 'package:budget_tracker/models/mindset/score.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mindset_fixtures.dart';

final asOf = DateTime(2026, 12, 10);
const sideIncome = [6000, 8000, 7000, 12000, 6000, 9000, 7500, 10000, 8000, 11000, 9000, 12000];

Fx salaried({bool hospital = true}) {
  final fx = Fx(asOf, investGoal: 20000, payday: 1);
  fx.invest(DateTime(2025, 11, 20), 150000, ef);
  final months = [...fx.pastMonths(12), fx.thisMonth];
  for (var i = 0; i < months.length; i++) {
    final m = months[i];
    final current = m == fx.thisMonth;
    final lastDay = current ? asOf.day : daysInMonth(m);
    final sparse = m == DateTime(2026, 6);
    DateTime d(int day) => DateTime(m.year, m.month, day);

    fx.bulk(m, EntryKind.income, 85000, salary);
    if (!current) fx.income(d(15), sideIncome[i], au);
    fx.expense(d(2), 22000, rent);
    fx.invest(d(3), 15000, sip);
    fx.invest(d(3), 5000, ef);
    fx.invest(d(4), 2000, ppf);
    fx.expense(d(5), 9500, emi);
    for (var day = 1; day <= lastDay; day++) {
      if (day % 9 == 0) continue;
      if (sparse && day > 10) continue;
      fx.expense(d(day), 350, food);
      if (day.isEven) fx.expense(d(day), 120, transport);
      if (day % 7 == 6) fx.expense(d(day), 1500, outing);
      if (day == 20) fx.expense(d(day), 2500, shopping);
    }
  }
  if (hospital) fx.expense(DateTime(2026, 11, 12), 18000, health);
  fx.lend(fx.person('Ravi'), fx.ago(120), 10000);
  return fx;
}

void main() {
  final fx = salaried();
  final r = fx.report(previousScore: 80);
  final h = r.history;

  test('usable months: 11 of 12 (sparse June skipped, current month not used)', () {
    expect(h.usableCount, 11);
    expect(h.lastUsable(12).map((m) => m.month), isNot(contains(DateTime(2026, 6))));
    expect(h.current, isNotNull);
    expect(r.lifestyleCreep.months, 6);
  });

  test('A1: a healthy kept rate with a believable freedom range', () {
    final a1 = r.savingsRate;
    expect(a1.months, 3);
    expect(a1.rate, inInclusiveRange(0.30, 0.55));
    expect(a1.level, InsightLevel.win);
    expect(a1.classicYears, inInclusiveRange(5, 30));
    expect(a1.conservativeYears!, greaterThan(a1.classicYears!));
    expect(a1.yearsSavedByFivePoints, greaterThan(0));
  });

  test('A2: emergency fund only; growth and PPF stay out of the core runway', () {
    final a2 = r.runway;
    expect(a2.liquid, rp(150000 + 13 * 5000));
    expect(a2.growth, rp(13 * 15000));
    expect(a2.locked, rp(13 * 2000));
    expect(a2.netOwed, 0, reason: 'nothing owed; the aged receivable does not add to the buffer');
    expect(a2.coreRunway, closeTo(a2.coreBuffer / a2.needMonthly, 0.001));
    expect(a2.coreRunway, inInclusiveRange(3, 6));
    expect(a2.fullRunway!, greaterThan(a2.coreRunway! * a2.needMonthly / a2.spendMonthly));
    expect(a2.level, InsightLevel.tip);
  });

  test('A3: a solid margin of safety', () {
    expect(r.roomForError.score, inInclusiveRange(65, 100));
    expect(r.roomForError.incomePts, 10, reason: 'AU keeps the salary share under 95%');
  });

  test('A7: the hospital day is a tail event, never an impulse', () {
    final a7 = r.impulseDays;
    expect(a7.available, isTrue);
    expect(a7.loggedDays, inInclusiveRange(50, 56));
    expect(a7.tailDays.map((d) => d.date), contains(DateTime(2026, 11, 12)));
    expect(a7.impulseDays.map((d) => d.date), isNot(contains(DateTime(2026, 11, 12))));
    for (final d in a7.impulseDays) {
      expect(d.byCategory.keys, isNot(contains(emi)), reason: 'EMI is planned, not impulsive');
    }
  });

  test('A8: salary dominant but not single; AU covers nothing essential', () {
    final a8 = r.incomeConcentration;
    expect(a8.topSource, salary);
    expect(a8.sideSource, au);
    expect(a8.topShare, inInclusiveRange(0.85, 0.95));
    expect(a8.covers, isTrue);
    expect(a8.level, isNot(InsightLevel.risk));
  });

  test('A9: SIP on payday every month → long streak, win', () {
    final a9 = r.payYourselfFirst;
    expect(a9.goal, rp(20000));
    expect(a9.byMonth[DateTime(2026, 12)], PyfState.yes);
    expect(a9.streak, 13);
    expect(a9.rate6, 1);
    expect(a9.medianFirstDay, 3);
    expect(a9.level, InsightLevel.win);
  });

  test('A10: EMI ≈ 10% of income; the old friend loan is the watch', () {
    final a10 = r.debtPressure;
    expect(a10.foir, inInclusiveRange(0.08, 0.12));
    expect(a10.payTotal, 0);
    expect(a10.recTotal, rp(10000));
    expect(a10.recAged, rp(10000));
    expect(a10.level, InsightLevel.watch);
    expect(a10.body, contains('₹10,000 of it for over 3 months'));
  });

  test('A11: uninterrupted since the first emergency-fund deposit', () {
    final a11 = r.compounding;
    expect(a11.months, 13); // Nov 2025 – Nov 2026
    expect(a11.consistency, 1);
    expect(a11.currentRun, 14); // + December, already invested
    expect(a11.interruptions, 0);
    expect(a11.level, InsightLevel.win);
  });

  test('A12/A13 are computed', () {
    expect(r.consciousSplit.available, isTrue);
    expect(r.consciousSplit.needPct! + r.consciousSplit.wantPct! + r.consciousSplit.keptPct!, closeTo(1, 0.0003));
    expect(r.barbell.available, isTrue);
    expect(r.barbell.topCat, ef);
    expect(r.barbell.growthShare, inInclusiveRange(0.3, 0.6));
  });

  test('A14: every component available, provisional, high score, follows the spec mapping', () {
    final s = r.score;
    expect(s.available, isTrue);
    expect(s.availableWeight, 100);
    expect(s.provisional, isTrue);
    expect(s.score, inInclusiveRange(70, 100));
    expect(s.band, anyOf('Steady', 'Compounding quietly'));
    expect(s.delta, s.score! - 80);
    final spec = specSubScores(r);
    var sum = 0.0;
    for (final c in s.components) {
      expect(c.sub, isNotNull, reason: c.label);
      if (spec[c.label] != null) expect(c.sub, closeTo(spec[c.label]!, 1e-6), reason: c.label);
      sum += c.weight * c.sub!;
    }
    expect(s.score, (sum / 100).round());
  });

  test('feed: no risks, at most 5, one per algorithm, the friend loan is visible', () {
    final legacyFeed = [
      legacy(InsightLevel.win, InsightIds.investGoalMet),
      legacy(InsightLevel.win, InsightIds.keptTarget),
      legacy(InsightLevel.watch, InsightIds.receivable),
    ];
    final feed = MindsetInsights.feed(report: r, legacy: legacyFeed);
    expect(feed.length, 5);
    expect(feed.where((i) => i.level == InsightLevel.risk), isEmpty);
    expect(ids(feed).toSet().length, feed.length);
    expect(ids(feed), contains('a10'));
    final all = ids(MindsetInsights.feed(report: r, legacy: legacyFeed, max: 50));
    expect(all, isNot(contains(InsightIds.investGoalMet)), reason: 'A9 win already says it');
    expect(all, isNot(contains(InsightIds.keptTarget)), reason: 'A1 covers it');
    expect(all, contains(InsightIds.receivable));
  });

  test('amended spec A4: a one-off Need tail event (the hospital day) is not lifestyle creep', () {
    // Spec A4 now excludes tail-event days (≥10% of income, ≥3× the median day, mostly Need).
    // The ₹18,000 hospital bill no longer reads as creep or costs score points.
    final calm = salaried(hospital: false).report();
    expect(r.lifestyleCreep.level, calm.lifestyleCreep.level);
    expect(r.lifestyleCreep.spendGrowth, closeTo(calm.lifestyleCreep.spendGrowth!, 0.02));
    expect(r.score.lever, isNot('Lifestyle discipline'));
    expect((r.score.score! - calm.score.score!).abs(), lessThanOrEqualTo(1));
  });

  test('tone rules hold for every message', () {
    expect(toneViolations([for (final m in r.all) ...[m.title, m.body, m.note]]), isEmpty);
  });
}

List<String> ids(List<Insight> feed) => [for (final i in feed) i.id];
