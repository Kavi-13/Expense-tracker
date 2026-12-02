import '../insights.dart';
import 'metrics.dart';
import 'month_history.dart';
import 'results.dart';
import 'stats.dart';

export 'month_history.dart' show MindsetHistory, DaySpend, InvestMonth, InvestmentPosition;
export 'results.dart';

/// A14: the Wealth Mindset Score (spec Part 3 §A14). Habits only, never prices.
class WealthScore {
  WealthScore._();

  static const bands = ['Building the base', 'Finding footing', 'Steady', 'Compounding quietly'];
  static const minWeight = 60;

  static WealthScoreResult compute(
    MindsetReport r, {
    int? previousScore,
    bool provisional = false,
    InsightLevel? previous,
  }) {
    final s = r.savingsRate, room = r.roomForError, pyf = r.payYourselfFirst, comp = r.compounding;
    final creep = r.lifestyleCreep, drift = r.wantsDrift, imp = r.impulseDays, debt = r.debtPressure;
    final inc = r.incomeConcentration;

    double? lifestyle() {
      if (!creep.available) return null;
      final gap = creep.creepGap! < 0 ? 0.0 : creep.creepGap!;
      final base = 100 * Stats.clamp01(1 - gap / 0.15);
      final raised = (creep.incomeGrowth ?? 0) >= 0.05 && creep.raiseRetained != null;
      return raised ? (base + 100 * Stats.clamp01(creep.raiseRetained!)) / 2 : base;
    }

    double? awareness() {
      // Missing halves are renormalised, never counted as zero.
      final d = drift.available ? Stats.clamp01(drift.drift! / 0.10) : null;
      final i = imp.available ? Stats.clamp01(imp.impulseShare! / 0.40) : null;
      if (d == null && i == null) return null;
      if (d != null && i != null) return (100 - 40 * d - 60 * i).clamp(0, 100).toDouble();
      return 100 - 100 * (d ?? i!);
    }

    double? income() {
      if (!inc.available) return null;
      if (inc.covers) return 100;
      if (inc.singleSource) return 60;
      if (inc.volatileSide) return 40;
      return 70; // needs the second source, but it is steady (not in the spec table)
    }

    final components = [
      ScoreComponent('Savings rate', MindsetMetric.savingsRate, 20,
          s.available ? 100 * Stats.clamp01(s.rate! / 0.30) : null),
      ScoreComponent('Room for error', MindsetMetric.roomForError, 20, room.available ? room.score!.toDouble() : null),
      ScoreComponent('Pay yourself first', MindsetMetric.payYourselfFirst, 10, pyf.available ? 100 * pyf.rate6! : null),
      ScoreComponent('Compounding', MindsetMetric.compounding, 10,
          comp.available ? 100 * (0.6 * comp.consistency! + 0.4 * Stats.clamp01(comp.currentRun / 12)) : null),
      ScoreComponent('Lifestyle discipline', MindsetMetric.lifestyleCreep, 15, lifestyle()),
      ScoreComponent('Spending awareness', MindsetMetric.impulseDays, 10, awareness()),
      ScoreComponent('Debt freedom', MindsetMetric.debtPressure, 10,
          debt.available ? 100 * (1 - Stats.clamp01(_max(debt.foir! / 0.5, debt.debtLoad! / 1.0))) : null),
      ScoreComponent('Income resilience', MindsetMetric.incomeConcentration, 5, income()),
    ];
    final avail = components.where((c) => c.available).toList();
    final weight = avail.fold(0, (a, c) => a + c.weight);
    if (weight < minWeight) {
      final usable = r.history.usableCount;
      final more = usable < 2 ? 2 - usable : (usable < 4 ? 4 - usable : 1);
      return WealthScoreResult(
        available: false,
        components: components,
        availableWeight: weight,
        provisional: provisional,
        monthsToScore: more,
        note: 'Keep logging, score appears after $more more ${more == 1 ? 'month' : 'months'}.',
      );
    }
    final score = (avail.fold<double>(0, (a, c) => a + c.weight * c.sub!) / weight).round();
    final b = MindsetMetrics.band(score.toDouble(), const [40, 60, 80], previous: previous?.index, margin: 3);
    final rawBand = MindsetMetrics.band(score.toDouble(), const [40, 60, 80]);
    final best = avail.reduce((a, c) => c.sub! > a.sub! ? c : a);
    final lever = avail.reduce((a, c) => c.lever > a.lever ? c : a);
    final delta = previousScore == null ? null : score - previousScore;
    final up = delta != null && delta > 0 ? ' Up $delta since last month.' : '';
    return WealthScoreResult(
      available: true,
      level: InsightLevel.values[b],
      title: 'Wealth mindset: $score/100',
      body: '${bands[rawBand]}.$up Your strongest habit is ${best.label.toLowerCase()}. '
          'The biggest lever right now is ${lever.label.toLowerCase()}.',
      score: score,
      band: bands[rawBand],
      components: components,
      availableWeight: weight,
      delta: delta,
      provisional: provisional,
      strongest: best.label,
      lever: lever.label,
    );
  }

  static double _max(double a, double b) => a > b ? a : b;
}

/// Every mindset metric for one point in time, ready to render. Build with [MindsetReport.compute].
class MindsetReport {
  final MindsetHistory history;
  final SavingsRateResult savingsRate; // A1
  final RunwayResult runway; // A2
  final RoomForErrorResult roomForError; // A3
  final LifestyleCreepResult lifestyleCreep; // A4
  final WantsDriftResult wantsDrift; // A5
  final EnoughResult enough; // A6
  final ImpulseResult impulseDays; // A7
  final IncomeConcentrationResult incomeConcentration; // A8
  final PayYourselfFirstResult payYourselfFirst; // A9
  final DebtPressureResult debtPressure; // A10
  final CompoundingResult compounding; // A11
  final ConsciousSplitResult consciousSplit; // A12
  final BarbellResult barbell; // A13
  late final WealthScoreResult score; // A14

  MindsetReport._(
    this.history,
    this.savingsRate,
    this.runway,
    this.roomForError,
    this.lifestyleCreep,
    this.wantsDrift,
    this.enough,
    this.impulseDays,
    this.incomeConcentration,
    this.payYourselfFirst,
    this.debtPressure,
    this.compounding,
    this.consciousSplit,
    this.barbell,
  );

  /// Metrics whose level is sticky around band edges (spec Part 4 hysteresis).
  static const banded = {
    MindsetMetric.savingsRate,
    MindsetMetric.runway,
    MindsetMetric.roomForError,
    MindsetMetric.wealthScore,
  };

  /// Runs A1–A14. [previousLevels] are the last levels shown for [banded]
  /// metrics (hysteresis); [previousScore] is the score at last month-end (for the delta).
  factory MindsetReport.compute(
    MindsetHistory h, {
    Map<MindsetMetric, InsightLevel> previousLevels = const {},
    int? previousScore,
  }) {
    final a8 = MindsetMetrics.incomeConcentration(h);
    final a1 = MindsetMetrics.savingsRate(h, previous: previousLevels[MindsetMetric.savingsRate]);
    final a2 = MindsetMetrics.runway(h, topShare: a8.topShare, previous: previousLevels[MindsetMetric.runway]);
    final a10 = MindsetMetrics.debtPressure(h);
    final a3 = MindsetMetrics.roomForError(h,
        runway: a2,
        savings: a1,
        debt: a10,
        topShare: a8.topShare,
        previous: previousLevels[MindsetMetric.roomForError]);
    final a4 = MindsetMetrics.lifestyleCreep(h);
    final a6 = MindsetMetrics.enough(h, creep: a4);
    final a5 = MindsetMetrics.wantsDrift(h, savingsRate: a1.rate);
    final a7 = MindsetMetrics.impulseDays(h);
    final a9 = MindsetMetrics.payYourselfFirst(h);
    final a11 = MindsetMetrics.compounding(h);
    final a12 = MindsetMetrics.consciousSplit(h, coreRunway: a2.coreRunway);
    final a13 = MindsetMetrics.barbell(h, runway: a2);
    final r = MindsetReport._(h, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13);
    r.score = WealthScore.compute(r,
        previousScore: previousScore,
        provisional: h.current != null,
        previous: previousLevels[MindsetMetric.wealthScore]);
    return r;
  }

  /// A1–A14 in spec order.
  List<MetricResult> get all => [
        savingsRate,
        runway,
        roomForError,
        lifestyleCreep,
        wantsDrift,
        enough,
        impulseDays,
        incomeConcentration,
        payYourselfFirst,
        debtPressure,
        compounding,
        consciousSplit,
        barbell,
        score,
      ];

  MetricResult of(MindsetMetric m) => all[m.index];

  /// Current levels of the [banded] metrics, to persist for hysteresis.
  Map<MindsetMetric, InsightLevel?> get bandedLevels => {
        for (final m in banded) m: of(m).available ? of(m).level : null,
      };
}
