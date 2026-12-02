import '../insights.dart';
import 'month_history.dart';

/// The 14 money-mindset algorithms of docs/money_mindset_algorithms.md.
enum MindsetMetric {
  savingsRate, // A1
  runway, // A2
  roomForError, // A3
  lifestyleCreep, // A4
  wantsDrift, // A5
  enough, // A6
  impulseDays, // A7
  incomeConcentration, // A8
  payYourselfFirst, // A9
  debtPressure, // A10
  compounding, // A11
  consciousSplit, // A12
  barbell, // A13
  wealthScore, // A14
}

/// The thinker and principle behind a metric, for a "Why this matters" line.
class MindsetPrinciple {
  final String thinker;
  final String principle;
  final String source;
  const MindsetPrinciple(this.thinker, this.principle, this.source);

  /// "Savings rate beats returns. (Morgan Housel)"
  String get line => '$principle ($thinker)';
}

extension MindsetMetricX on MindsetMetric {
  /// Spec code: "A1" … "A14".
  String get code => 'A${index + 1}';

  /// Stable id, used as [Insight.id] and in settings keys.
  String get id => 'a${index + 1}';

  /// Short display name.
  String get label => const [
        'Savings rate',
        'Freedom runway',
        'Room for error',
        'Lifestyle creep',
        'Wants drift',
        'Enough',
        'Impulse days',
        'Income sources',
        'Pay yourself first',
        'Debt and lending',
        'Compounding streak',
        'Conscious spending',
        'Barbell balance',
        'Wealth mindset score',
      ][index];

  /// How it is calculated, in plain words (1–2 sentences, from the spec).
  String get method => const [
        'Adds up your income and spending over the last 3 complete months and shows the share you did not spend. '
            'Years to freedom estimate how long that saving takes to cover 25 to 30 years of your current spending.',
        'Takes the money you have put into safe, easy-to-withdraw investments, subtracts what you owe, '
            'and divides it by what your essentials cost in an average month.',
        'Combines four cushions into one score out of 100: months of runway (45), savings rate (25), '
            'low debt (20) and income from more than one place (10).',
        'Compares your average monthly income and spending in your older months with your recent ones. '
            'It flags spending that grows clearly faster than income, ignoring changes under ₹1,000 a month.',
        'Looks at what share of your spending went to Wants in the last 2 months against your usual share, '
            'and at Want budgets that went over 3 months in a row.',
        'Checks whether your income went up while monthly spending stayed close to where it was, '
            'and how steady your spending has been across the last 6 months.',
        'Looks at the last 60 days you logged and finds days far above your usual day. '
            'Big days that were mostly Wants count as impulse days; big days of essentials do not.',
        'Shows what share of the last 6 months of income came from each source, '
            'and whether your main source alone covers essentials plus investing.',
        'Checks each month whether you invested at least half your goal within a week of payday, '
            'and counts how many months in a row you did.',
        'Compares fixed payments like EMIs with your monthly income, and totals what you owe and what others owe you, '
            'including how long it has been open.',
        'Counts the months you invested something since your first investment, '
            'and the longest and current run of months without a gap.',
        'Splits the last 3 months of income into Needs, Wants and what you kept, '
            'and compares each with a balanced plan: Needs up to 60%, Wants 20–35%, kept 20% or more.',
        'Groups everything you have invested into safe money, locked savings and growth, '
            'and checks that the safe base comes first and no single category holds almost everything.',
        'A weighted average of eight habit scores built from the checks above. '
            'It uses only what you logged, never market prices, and leaves out checks without enough data.',
      ][index];

  MindsetPrinciple get principle => const [
        MindsetPrinciple('Morgan Housel, Mr Money Mustache', 'Your savings rate matters more than returns or income',
            'mrmoneymustache.com/2012/01/13/the-shockingly-simple-math-behind-early-retirement/'),
        MindsetPrinciple('Morgan Housel, Nassim Taleb', 'Months of runway are control over your own time',
            'nism.ac.in/investor-education/save-for-emergencies'),
        MindsetPrinciple('Morgan Housel, Warren Buffett, Charlie Munger', 'Leave a margin of safety: plan on the plan not going to plan',
            'grahammann.net/book-notes/the-psychology-of-money-morgan-housel'),
        MindsetPrinciple('Naval Ravikant, Thaler and Benartzi', 'Avoid lifestyle inflation; commit raises before they are spent',
            'nav.al/rich'),
        MindsetPrinciple('Hedonic adaptation research, Ramit Sethi', 'New comforts quickly feel normal; spend on purpose',
            'en.wikipedia.org/wiki/Hedonic_treadmill'),
        MindsetPrinciple('Morgan Housel', 'The hardest financial skill is getting the goalpost to stop moving',
            'grahammann.net/book-notes/the-psychology-of-money-morgan-housel'),
        MindsetPrinciple('Prelec and Loewenstein, Morgan Housel', 'Easy payments dull the pain of paying; a few days drive the total',
            'pubsonline.informs.org/doi/10.1287/mksc.17.1.4'),
        MindsetPrinciple('Nassim Taleb, Naval Ravikant', 'Avoid a single point of failure; build a second engine',
            'nav.al/rich'),
        MindsetPrinciple('Ramit Sethi, John Bogle, Thaler and Benartzi', 'Pay yourself first and automate it',
            'journals.uchicago.edu/doi/10.1086/380085'),
        MindsetPrinciple('Warren Buffett, Charlie Munger', 'Avoid leverage; invert and remove what could ruin you',
            'bankbazaar.com/personal-loan/fixed-obligations-to-income-ratio-foir.html'),
        MindsetPrinciple('Charlie Munger, Morgan Housel, John Bogle', 'Never interrupt compounding unnecessarily',
            'matt-rickard.com/on-compounding'),
        MindsetPrinciple('Ramit Sethi', 'Spend extravagantly on what you love, cut mercilessly on what you don\'t',
            'iwillteachyoutoberich.com/conscious-spending/'),
        MindsetPrinciple('Nassim Taleb, Warren Buffett, John Bogle', 'A big safe base first, then bounded bets',
            'en.wikipedia.org/wiki/Antifragile_(book)'),
        MindsetPrinciple('Morgan Housel', 'Reasonable beats rational: reward habits, not market luck',
            'docs/money_mindset_algorithms.md#a14'),
      ][index];
}

/// Common shape of every metric result.
///
/// * [available] — enough data to compute the numbers. When false, the values are
///   null and [note] says what is missing.
/// * [level] — the feed level, or null when the metric has values but nothing to
///   say (spec "hide"). [title]/[body] are empty then.
abstract class MetricResult {
  final MindsetMetric metric;
  final bool available;
  final InsightLevel? level;
  final String title;
  final String body;

  /// Why it is unavailable ("Needs 2 months with most days logged"), else ''.
  final String note;

  const MetricResult(this.metric,
      {required this.available, this.level, this.title = '', this.body = '', this.note = ''});

  MindsetPrinciple get why => metric.principle;
  bool get hasMessage => available && level != null && title.isNotEmpty;
}

/// A1 — kept rate and years to financial independence.
class SavingsRateResult extends MetricResult {
  final int months;
  final int income, spent; // summed over [months]
  final double? rate; // (income − spent) / income, basis points
  final double? classicYears; // 5% real, 25× (null = never at this pace)
  final double? conservativeYears; // 3% real, 30×
  final double? yearsSavedByFivePoints; // classic(s) − classic(s + 0.05)

  const SavingsRateResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.months = 0,
    this.income = 0,
    this.spent = 0,
    this.rate,
    this.classicYears,
    this.conservativeYears,
    this.yearsSavedByFivePoints,
  }) : super(MindsetMetric.savingsRate);
}

/// A2 — months of essentials covered by safe money.
class RunwayResult extends MetricResult {
  final int liquid, growth, locked; // cumulative principal by class
  final int netOwed; // payables minus recent receivables, ≥ 0
  final int coreBuffer; // liquid − netOwed, ≥ 0
  final int needMonthly, spendMonthly;
  final double? coreRunway; // months
  final double? fullRunway; // months, growth at a 30% haircut
  final double winBar; // 6, or 9 when income is irregular

  const RunwayResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.liquid = 0,
    this.growth = 0,
    this.locked = 0,
    this.netOwed = 0,
    this.coreBuffer = 0,
    this.needMonthly = 0,
    this.spendMonthly = 0,
    this.coreRunway,
    this.fullRunway,
    this.winBar = 6,
  }) : super(MindsetMetric.runway);
}

/// A3 — 0–100 margin of safety with its four components.
class RoomForErrorResult extends MetricResult {
  final int? score;
  final double runwayPts, savingsPts, debtPts, incomePts; // of 45 / 25 / 20 / 10
  final String weakest; // component label

  const RoomForErrorResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.score,
    this.runwayPts = 0,
    this.savingsPts = 0,
    this.debtPts = 0,
    this.incomePts = 0,
    this.weakest = '',
  }) : super(MindsetMetric.roomForError);
}

/// A4 — spending growing faster than income. A6 reuses its split.
class LifestyleCreepResult extends MetricResult {
  final int months, k;
  final int incomePrior, incomeRecent, spendPrior, spendRecent; // monthly averages
  final double? incomeGrowth, spendGrowth, creepGap;
  final double? absorption; // share of a raise that was spent; null without a raise
  final int? monthsToZero;

  const LifestyleCreepResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.months = 0,
    this.k = 0,
    this.incomePrior = 0,
    this.incomeRecent = 0,
    this.spendPrior = 0,
    this.spendRecent = 0,
    this.incomeGrowth,
    this.spendGrowth,
    this.creepGap,
    this.absorption,
    this.monthsToZero,
  }) : super(MindsetMetric.lifestyleCreep);

  double? get raiseRetained => absorption == null ? null : 1 - absorption!;
}

/// A5 — Want share of spending drifting up; Want budgets over 3 months running.
class WantsDriftResult extends MetricResult {
  final double? baseline, recent, drift, wantsOfIncome;
  final List<String> newNormal;

  const WantsDriftResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.baseline,
    this.recent,
    this.drift,
    this.wantsOfIncome,
    this.newNormal = const [],
  }) : super(MindsetMetric.wantsDrift);
}

/// A6 — income rose, lifestyle held steady.
class EnoughResult extends MetricResult {
  final int months;
  final double? cvSpend;
  final bool enough, stableNoRaise;

  const EnoughResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.months = 0,
    this.cvSpend,
    this.enough = false,
    this.stableNoRaise = false,
  }) : super(MindsetMetric.enough);
}

/// A7 — outsized Want days and week-to-week volatility over the last 60 days.
class ImpulseResult extends MetricResult {
  final int loggedDays;
  final int median; // paise per logged day
  final double threshold; // paise
  final List<DaySpend> impulseDays; // Want-dominated outliers
  final List<DaySpend> tailDays; // Need-dominated outliers (not impulses)
  final double? impulseShare;
  final double? cvWeek;
  final String topWantCategory;

  const ImpulseResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.loggedDays = 0,
    this.median = 0,
    this.threshold = 0,
    this.impulseDays = const [],
    this.tailDays = const [],
    this.impulseShare,
    this.cvWeek,
    this.topWantCategory = '',
  }) : super(MindsetMetric.impulseDays);
}

/// A8 — how much rests on one income source.
class IncomeConcentrationResult extends MetricResult {
  final int months;
  final String topSource;
  final String sideSource; // largest non-top source, '' if none
  final Map<String, double> shares;
  final double? topShare, hhi, effectiveSources;
  final bool covers; // top source alone covers needs + investing
  final double? cvSide;
  final int sideRecent, sidePrior;

  const IncomeConcentrationResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.months = 0,
    this.topSource = '',
    this.sideSource = '',
    this.shares = const {},
    this.topShare,
    this.hhi,
    this.effectiveSources,
    this.covers = true,
    this.cvSide,
    this.sideRecent = 0,
    this.sidePrior = 0,
  }) : super(MindsetMetric.incomeConcentration);

  bool get singleSource => (topShare ?? 0) >= 0.95;
  bool get volatileSide => (cvSide ?? 0) >= 0.5;
}

/// Pay-yourself-first state of one month.
enum PyfState { yes, no, pending }

/// A9 — invested at least half the goal within a week of payday.
class PayYourselfFirstResult extends MetricResult {
  final int goal; // paise (the setting, or 10% of income)
  final int payday;
  final Map<DateTime, PyfState> byMonth; // oldest first, last 12 months + current
  final int streak;
  final double? rate6;
  final int? medianFirstDay;

  const PayYourselfFirstResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.goal = 0,
    this.payday = 1,
    this.byMonth = const {},
    this.streak = 0,
    this.rate6,
    this.medianFirstDay,
  }) : super(MindsetMetric.payYourselfFirst);
}

/// A10 — fixed obligations, payables and receivables against income.
class DebtPressureResult extends MetricResult {
  final int monthlyIncome, obligationMonthly;
  final double? foir, debtLoad, recLoad;
  final int payTotal, recTotal, recAged;
  final int? oldestPayableDays;

  const DebtPressureResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.monthlyIncome = 0,
    this.obligationMonthly = 0,
    this.foir,
    this.debtLoad,
    this.recLoad,
    this.payTotal = 0,
    this.recTotal = 0,
    this.recAged = 0,
    this.oldestPayableDays,
  }) : super(MindsetMetric.debtPressure);
}

/// A11 — uninterrupted investing months.
class CompoundingResult extends MetricResult {
  final int months; // calendar months since the first investment (to the last completed one)
  final int currentRun, longestRun, interruptions;
  final double? consistency, cvAmount;
  final double yearsInvested;

  /// Fixed educational line (no prices): Housel's "year 20 adds more than years 1–10".
  static const illustration =
      'At the same monthly amount and 8% a year, year 20 alone adds more than years 1 to 10 combined.';

  const CompoundingResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.months = 0,
    this.currentRun = 0,
    this.longestRun = 0,
    this.interruptions = 0,
    this.consistency,
    this.cvAmount,
    this.yearsInvested = 0,
  }) : super(MindsetMetric.compounding);
}

/// A12 — Need / Want / Kept split against the conscious spending plan.
class ConsciousSplitResult extends MetricResult {
  final int months;
  final double? needPct, wantPct, keptPct, investedPct, idle;
  final bool needsOk, wantsOk, keptOk, idleOk;

  const ConsciousSplitResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.months = 0,
    this.needPct,
    this.wantPct,
    this.keptPct,
    this.investedPct,
    this.idle,
    this.needsOk = true,
    this.wantsOk = true,
    this.keptOk = true,
    this.idleOk = true,
  }) : super(MindsetMetric.consciousSplit);
}

/// A13 — safe base versus growth bets.
class BarbellResult extends MetricResult {
  final int total;
  final double? safeShare, growthShare, catHhi, topCatShare;
  final String topCat;
  final int growthLast3, liquidLast3;

  const BarbellResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.total = 0,
    this.safeShare,
    this.growthShare,
    this.catHhi,
    this.topCatShare,
    this.topCat = '',
    this.growthLast3 = 0,
    this.liquidLast3 = 0,
  }) : super(MindsetMetric.barbell);
}

/// One bar of the Wealth Mindset Score breakdown.
class ScoreComponent {
  final String label;
  final MindsetMetric source; // primary metric behind it
  final int weight;
  final double? sub; // 0–100, null when its metric is hidden
  const ScoreComponent(this.label, this.source, this.weight, this.sub);

  bool get available => sub != null;

  /// How many score points closing this gap would add (w × (100 − sub)).
  double get lever => sub == null ? 0 : weight * (100 - sub!);
}

/// A14 — composite 0–100 score of habits (never prices).
class WealthScoreResult extends MetricResult {
  final int? score;
  final String band; // "Building the base" …
  final List<ScoreComponent> components;
  final int availableWeight;
  final int? delta; // vs last month-end, null when unknown
  final bool provisional; // the month is still running
  final String strongest, lever; // component labels
  final int monthsToScore; // when hidden: about how many more usable months are needed

  const WealthScoreResult({
    required super.available,
    super.level,
    super.title,
    super.body,
    super.note,
    this.score,
    this.band = '',
    this.components = const [],
    this.availableWeight = 0,
    this.delta,
    this.provisional = false,
    this.strongest = '',
    this.lever = '',
    this.monthsToScore = 0,
  }) : super(MindsetMetric.wealthScore);
}
