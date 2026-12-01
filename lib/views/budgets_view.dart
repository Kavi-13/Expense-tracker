import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/view_models.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/categories.dart';
import 'widgets/amount_field.dart';
import 'widgets/common.dart';
import 'widgets/month_bar.dart';
import 'widgets/split_bar.dart';

/// Investment goal, 50/30/20 check and per-category monthly limits.
class BudgetsView extends StatelessWidget {
  const BudgetsView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Scaffold(
      appBar: const MonthAppBar(prefix: 'Budgets ·'),
      body: ScreenList(
        onRefresh: app.load,
        children: [
          _PayYourselfCard(app: app),
          _SplitCard(app: app),
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.sm),
            child: Text('Monthly limits. Tap a category to change it.', style: AppText.small),
          ),
          for (final b in app.budgetLines) _BudgetCard(line: b, app: app),
        ],
      ),
    );
  }
}

class _PayYourselfCard extends StatelessWidget {
  final AppController app;
  const _PayYourselfCard({required this.app});

  @override
  Widget build(BuildContext context) {
    final goal = app.investGoal;
    return AppCard(
      highlight: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(
          'Pay yourself first',
          trailing: goal == 0
              ? null
              : (app.investGoalMet ? const Tag('Done', color: AppColors.income) : const Tag('Not yet', color: AppColors.warn)),
        ),
        const SizedBox(height: AppSpace.sm),
        Text('${inr(app.investment.thisMonth)} invested', style: AppText.value.copyWith(color: AppColors.invest)),
        const SizedBox(height: 2),
        Text(
          goal == 0
              ? 'No goal yet. Set one and invest on salary day, before spending.'
              : 'Goal ${inr(goal)}, set aside on salary day before spending.',
          style: AppText.small,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () async {
              final v = await askAmount(context, title: 'Monthly investment goal', current: goal);
              if (v != null) await app.setInvestGoal(v);
            },
            child: Text(goal == 0 ? 'Set goal' : 'Change goal'),
          ),
        ),
      ]),
    );
  }
}

class _SplitCard extends StatelessWidget {
  final AppController app;
  const _SplitCard({required this.app});

  @override
  Widget build(BuildContext context) {
    final s = app.summary;
    final kept = s.keptRatio;
    final has = kept != null;
    String v(double r) => has ? pct(r) : '—';
    Widget cell(String name, Color dot, double r, String limit, bool off) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Dot(dot),
              const SizedBox(width: 6),
              Flexible(child: Text('$name ${v(r)}', style: AppText.num.copyWith(fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 2),
            Text(has && off ? '$limit · off' : limit, style: AppText.label.copyWith(color: has && off ? AppColors.warn : null)),
          ],
        );
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('50 / 30 / 20 check'),
        const SizedBox(height: AppSpace.md),
        SplitBar(has
            ? [
                (s.needsRatio, AppColors.chartExpense),
                (s.wantsRatio, AppColors.warn),
                (kept < 0 ? 0 : kept, AppColors.chartIncome),
              ]
            : const []),
        const SizedBox(height: AppSpace.md),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: cell('Needs', AppColors.chartExpense, s.needsRatio, 'limit 50%', s.needsRatio > 0.5)),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: cell('Wants', AppColors.warn, s.wantsRatio, 'limit 30%', s.wantsRatio > 0.3)),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: cell('Kept', AppColors.chartIncome, kept ?? 0, 'goal 20%+', (kept ?? 0) < 0.2)),
        ]),
        if (!has) ...[
          const SizedBox(height: AppSpace.sm),
          const Text('Log income this month to see the split.', style: AppText.label),
        ],
      ]),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final BudgetLine line;
  final AppController app;
  const _BudgetCard({required this.line, required this.app});

  @override
  Widget build(BuildContext context) {
    final b = line;
    final name = b.category.name;
    return AppCard(
      onTap: () async {
        final v = await askAmount(context, title: '$name budget', current: b.limit);
        if (v != null) await app.setBudget(name, v);
      },
      child: ProgressRow.budget(
        b,
        tag: b.category.kind == Need.need ? const Tag('Need', color: AppColors.accent) : const Tag('Want', color: AppColors.warn),
      ),
    );
  }
}
