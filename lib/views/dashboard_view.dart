import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/view_models.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/month_summary.dart';
import 'widgets/bar_chart.dart';
import 'widgets/common.dart';
import 'widgets/data_table_sheet.dart';
import 'widgets/mindset_metric_card.dart';
import 'widgets/mindset_score_card.dart';
import 'widgets/month_bar.dart';

/// Two tabs for the viewed month: "Overview" (KPIs and charts for the month and the
/// 3 / 6 months ending at it) and "Mindset analysis" (the 14 money-mindset checks).
class DashboardView extends StatefulWidget {
  const DashboardView({super.key});

  /// Selected inner tab (0 Overview, 1 Mindset analysis). Other screens set it to
  /// deep-link, e.g. Insights → "See all 14 checks".
  static final section = ValueNotifier<int>(0);

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> with SingleTickerProviderStateMixin {
  static const _periods = [(1, 'Month'), (3, '3 months'), (6, '6 months')];
  int _months = 1;
  MindsetFilter _filter = MindsetFilter.all;
  late final TabController _tabs =
      TabController(length: 2, vsync: this, initialIndex: DashboardView.section.value.clamp(0, 1));

  @override
  void initState() {
    super.initState();
    DashboardView.section.addListener(_fromOutside);
    _tabs.addListener(() => DashboardView.section.value = _tabs.index);
  }

  void _fromOutside() {
    final i = DashboardView.section.value.clamp(0, 1);
    if (_tabs.index != i) _tabs.animateTo(i);
  }

  @override
  void dispose() {
    DashboardView.section.removeListener(_fromOutside);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Scaffold(
      appBar: const MonthAppBar(),
      body: Column(children: [
        TabBar(
          controller: _tabs,
          labelColor: AppColors.text,
          unselectedLabelColor: AppColors.muted,
          indicatorColor: AppColors.accent,
          dividerColor: AppColors.hairline,
          labelStyle: AppText.rowLabel.copyWith(fontWeight: FontWeight.w600),
          unselectedLabelStyle: AppText.rowLabel,
          tabs: const [Tab(text: 'Overview'), Tab(text: 'Mindset analysis')],
        ),
        Expanded(
          child: TabBarView(controller: _tabs, children: [_overview(app), _mindset(app)]),
        ),
      ]),
    );
  }

  Widget _overview(AppController app) {
    final s = app.summary;
    final p = app.periodTotals(_months);
    final kept = p.keptRatio;
    return ScreenList(
      onRefresh: app.load,
      children: [
        const SizedBox(height: AppSpace.xs),
        Wrap(spacing: AppSpace.sm, children: [
          for (final (n, label) in _periods)
            ChoiceChip(
              label: Text(label),
              selected: _months == n,
              onSelected: (_) => setState(() => _months = n),
            ),
        ]),
        PairRow(
          StatTile(label: 'Real income', value: inr(p.income), caption: _months == 1 ? null : 'Last $_months months'),
          StatTile(
            label: 'Real expenses',
            value: inr(p.spent),
            caption: _months == 1 ? '${inr(s.averagePerLoggedDay)}/day average' : '${inr(p.spentPerMonth)}/month average',
          ),
        ),
        PairRow(
          StatTile(
            label: 'Net cash flow',
            value: inr(p.net, signed: true),
            valueColor: p.net < 0 ? AppColors.expense : null,
            caption: 'Before investing',
          ),
          StatTile(
            label: 'Savings rate',
            value: kept == null ? '—' : pct(kept),
            valueColor: kept != null && kept < 0 ? AppColors.expense : null,
            caption: 'Goal 20%+',
          ),
        ),
        _TrendCard(trend: app.trend, summary: s),
        _CategoryCard(total: s.spent, shares: app.spendShares),
        _DailyCard(summary: s),
      ],
    );
  }

  Widget _mindset(AppController app) {
    final checks = [for (final r in app.mindsetChecks) if (_filter.matches(r)) r];
    return ScreenList(
      onRefresh: app.load,
      children: [
        const SizedBox(height: AppSpace.xs),
        Text(
          '14 checks based on Housel, Naval, Buffett & Munger, Bogle, Taleb and behavioural finance. '
          'Calculated on your phone from your own entries.',
          style: AppText.small,
        ),
        MindsetScoreCard(score: app.mindset.score),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            for (final f in MindsetFilter.values) ...[
              if (f.index > 0) const SizedBox(width: AppSpace.sm),
              ChoiceChip(
                label: Text(f.label),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              ),
            ],
          ]),
        ),
        if (checks.isEmpty)
          const EmptyNote('No checks match this filter.')
        else
          for (final r in checks) MindsetMetricCard(key: ValueKey(r.metric), result: r),
        Text('Tap a check to see why it says this, how it is worked out and your numbers.',
            style: AppText.label, textAlign: TextAlign.center),
      ],
    );
  }
}

class _TrendCard extends StatelessWidget {
  final List<MonthTotal> trend;
  final MonthSummary summary;
  const _TrendCard({required this.trend, required this.summary});

  @override
  Widget build(BuildContext context) {
    String tip(MonthTotal t) => '${monthShort.format(t.month)}: income ${inr(t.income)} · spent ${inr(t.spent)}';
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Income vs expense, 6 months'),
        const SizedBox(height: AppSpace.sm),
        Legend([('Income', AppColors.chartIncome), ('Expense', AppColors.chartExpense)]),
        const SizedBox(height: AppSpace.md),
        BarChart(
          colors: [AppColors.chartIncome, AppColors.chartExpense],
          groups: [for (final t in trend) BarGroup(monthShort.format(t.month), [t.income, t.spent], tooltip: tip(t))],
        ),
        if (summary.isCurrentMonth) ...[
          const SizedBox(height: AppSpace.sm),
          Text(
            '${monthShort.format(summary.month)} is to date (${summary.today.day} ${summary.today.day == 1 ? 'day' : 'days'})',
            style: AppText.label,
          ),
        ],
        ViewAsTable(
          title: 'Income vs expense, 6 months',
          columns: const ['Month', 'Income', 'Spent'],
          rows: [for (final t in trend) [monthTitle.format(t.month), inr(t.income), inr(t.spent)]],
        ),
      ]),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final int total;
  final List<SpendShare> shares;
  const _CategoryCard({required this.total, required this.shares});

  @override
  Widget build(BuildContext context) {
    final cats = shares;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('Where the money went', trailing: Text(inr(total), style: AppText.small)),
        const SizedBox(height: AppSpace.md),
        if (cats.isEmpty)
          const EmptyNote('No spending logged this month.')
        else
          Gap(gap: AppSpace.sm, [
            for (final e in cats)
              Semantics(
                label: '${e.name}: ${inr(e.amount)}, ${pct(e.share)}',
                excludeSemantics: true,
                child: Row(children: [
                  SizedBox(width: 112, child: Text(e.name, style: AppText.num, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: e.ofTop.clamp(0.02, 1).toDouble(),
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppColors.chartExpense,
                            borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: inr(e.amount)),
                      TextSpan(text: ' ${pct(e.share)}', style: AppText.num.copyWith(color: AppColors.muted)),
                    ]),
                    style: AppText.num,
                  ),
                ]),
              ),
          ]),
      ]),
    );
  }
}

class _DailyCard extends StatelessWidget {
  final MonthSummary summary;
  const _DailyCard({required this.summary});

  static const _labelDays = {1, 8, 15, 22, 29};

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final mon = monthShort.format(s.month);
    final pace = s.pacePerDay;
    String status(DayState d) => switch (d) {
          DayState.missed => 'Missed',
          DayState.noSpend => 'No spend',
          DayState.logged => 'Logged',
          DayState.future => '—',
        };
    final days = [for (var d = 1; d <= s.daysInThisMonth; d++) d];
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Daily spend vs budget pace'),
        const SizedBox(height: AppSpace.sm),
        Legend([
          ('Spent', AppColors.chartExpense),
          if (pace > 0) ('Pace ${inr(pace)}/day', AppColors.textSoft),
          ('Missed', AppColors.expense),
        ]),
        const SizedBox(height: AppSpace.md),
        BarChart(
          barWidth: 0,
          colors: [AppColors.chartExpense],
          referenceValue: pace > 0 ? pace : null,
          groups: [
            for (final d in days)
              BarGroup(
                _labelDays.contains(d) ? '$d' : '',
                [s.dailySpent[d] ?? 0],
                marker: s.dayState(d) == DayState.missed,
                tooltip: s.dayState(d) == DayState.missed ? '$d $mon · not logged' : '$d $mon · ${inr(s.dailySpent[d] ?? 0)}',
              ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Text('Average ${inr(s.averagePerLoggedDay)}/day on logged days', style: AppText.label),
        ViewAsTable(
          title: 'Daily spend, ${monthTitle.format(s.month)}',
          columns: const ['Day', 'Spent', 'Status'],
          rows: [
            for (final d in days)
              if (s.dayState(d) != DayState.future) ['$d $mon', inr(s.dailySpent[d] ?? 0), status(s.dayState(d))],
          ],
        ),
      ]),
    );
  }
}
