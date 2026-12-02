import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/view_models.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/categories.dart';
import 'widgets/amount_field.dart';
import 'widgets/category_editor.dart';
import 'widgets/collapsible_section.dart';
import 'widgets/common.dart';
import 'widgets/copy_limits_button.dart';
import 'widgets/month_bar.dart';
import 'widgets/split_bar.dart';

/// Investment goal, 50/30/20 check, and the viewed month's limits for the
/// user's own categories (create, edit, archive, copy last month's limits).
class BudgetsView extends StatefulWidget {
  const BudgetsView({super.key});

  @override
  State<BudgetsView> createState() => _BudgetsViewState();
}

class _BudgetsViewState extends State<BudgetsView> {
  /// Months where the user chose "Start fresh" (copy card hidden for this session).
  final Set<DateTime> _fresh = {};

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final month = app.monthName;
    final lines = app.budgetLines;
    final archived = app.archivedCategories;
    final suggestions = app.categorySuggestions;
    return Scaffold(
      appBar: const MonthAppBar(prefix: 'Budgets ·'),
      body: ScreenList(
        onRefresh: app.load,
        children: [
          _PayYourselfCard(app: app),
          _SplitCard(app: app),
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('$month limits', style: AppText.cardTitle)),
                TextButton.icon(
                  onPressed: () => showCategoryEditor(context),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Category'),
                ),
              ]),
              Text(
                'Limits are set per month. Changes here only affect $month. '
                'Tap a category to set its limit.',
                style: AppText.small,
              ),
            ]),
          ),
          if (app.hasNoCategories)
            _NoCategoriesCard(suggestions: suggestions)
          else if (app.canCopyBudgets && !_fresh.contains(app.month))
            _CopyCard(month: month, onFresh: () => setState(() => _fresh.add(app.month))),
          for (final b in lines) _BudgetCard(line: b, app: app),
          if (!app.hasNoCategories && suggestions.isNotEmpty && app.activeCategories.length < 5)
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Suggestions', style: AppText.label),
              const SizedBox(height: AppSpace.xs),
              CategorySuggestions(suggestions),
            ]),
          if (archived.isNotEmpty) _ArchivedSection(archived),
        ],
      ),
    );
  }
}

/// First run: no categories yet.
class _NoCategoriesCard extends StatelessWidget {
  final List<(String, Need)> suggestions;
  const _NoCategoriesCard({required this.suggestions});

  @override
  Widget build(BuildContext context) => AppCard(
        highlight: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle('Create your own spending categories'),
          const SizedBox(height: AppSpace.xs),
          const Text(
            'Make the categories you actually spend on, tag each as a Need or a Want, '
            'then set a limit for this month.',
            style: AppText.body,
          ),
          const SizedBox(height: AppSpace.md),
          FilledButton.icon(
            onPressed: () => showCategoryEditor(context),
            icon: const Icon(Icons.add),
            label: const Text('Create category'),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            const Text('Or tap to add a common one', style: AppText.label),
            const SizedBox(height: AppSpace.xs),
            CategorySuggestions(suggestions),
          ],
        ]),
      );
}

/// "No limits for December yet" with Copy / Start fresh.
class _CopyCard extends StatelessWidget {
  final String month;
  final VoidCallback onFresh;
  const _CopyCard({required this.month, required this.onFresh});

  @override
  Widget build(BuildContext context) => AppCard(
        highlight: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle('No limits for $month yet'),
          const SizedBox(height: AppSpace.xs),
          const Text('Start from last time and adjust, or set each limit yourself.', style: AppText.body),
          const SizedBox(height: AppSpace.md),
          const CopyLimitsButton(filled: true),
          const SizedBox(height: AppSpace.xs),
          TextButton(onPressed: onFresh, child: const Text('Start fresh')),
        ]),
      );
}

/// Collapsed list of archived categories, each with Unarchive.
class _ArchivedSection extends StatefulWidget {
  final List<BudgetCategory> archived;
  const _ArchivedSection(this.archived);

  @override
  State<_ArchivedSection> createState() => _ArchivedSectionState();
}

class _ArchivedSectionState extends State<_ArchivedSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    return CollapsibleSection(
      color: AppColors.muted,
      title: 'Archived categories',
      subtitle: 'Hidden from pickers; history kept',
      summary: '${widget.archived.length}',
      expanded: _open,
      onToggle: () => setState(() => _open = !_open),
      child: Column(children: [
        for (final c in widget.archived)
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.xs),
            child: Row(children: [
              Flexible(child: Text(c.name, style: AppText.rowLabel, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: AppSpace.sm),
              c.kind.tag,
              const Spacer(),
              IconButton(
                tooltip: 'Edit category',
                icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.muted),
                onPressed: () => showCategoryEditor(context, category: c),
              ),
              TextButton(
                onPressed: () => app.updateCategory(c.copyWith(archived: false)),
                child: const Text('Unarchive'),
              ),
            ]),
          ),
      ]),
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
          Expanded(child: cell('Needs', AppColors.chartExpense, s.needsRatio, 'limit ${pct(splitNeedsLimit)}', app.needsOverLimit)),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: cell('Wants', AppColors.warn, s.wantsRatio, 'limit ${pct(splitWantsLimit)}', app.wantsOverLimit)),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: cell('Kept', AppColors.chartIncome, kept ?? 0, 'goal ${pct(splitKeptGoal)}+', app.keptBelowGoal)),
        ]),
        const SizedBox(height: AppSpace.sm),
        Text(
          has ? 'Needs and Wants follow the tag on each of your categories.' : 'Log income this month to see the split.',
          style: AppText.label,
        ),
      ]),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final BudgetLine line;
  final AppController app;
  const _BudgetCard({required this.line, required this.app});

  Future<void> _setLimit(BuildContext context) async {
    final month = app.monthName;
    final v = await askAmount(
      context,
      title: '${line.category.name} limit for $month',
      current: line.limit,
      helper: 'Only changes $month. Leave empty to remove.',
    );
    if (v != null) await app.setBudget(line.category.name, v);
  }

  /// Lines with no saved category record (old data) open the editor in create mode.
  Future<void> _edit(BuildContext context) => showCategoryEditor(
        context,
        category: line.category,
        initialName: line.category.name,
        initialKind: line.category.kind,
      );

  @override
  Widget build(BuildContext context) {
    final c = line.category;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.xs, AppSpace.md),
      onTap: () => _setLimit(context),
      onLongPress: () => _edit(context),
      child: Row(children: [
        Expanded(
          child: ProgressRow.budget(
            line,
            tag: Row(mainAxisSize: MainAxisSize.min, children: [
              c.kind.tag,
              if (c.archived) ...[const SizedBox(width: AppSpace.xs), archivedTag],
            ]),
          ),
        ),
        IconButton(
          tooltip: 'Edit category',
          icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.muted),
          onPressed: () => _edit(context),
        ),
      ]),
    );
  }
}
