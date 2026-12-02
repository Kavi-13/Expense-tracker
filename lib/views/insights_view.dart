import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/nav_controller.dart';
import '../controllers/view_models.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/insights.dart';
import 'dashboard_view.dart';
import 'people_view.dart';
import 'widgets/common.dart';
import 'widgets/mindset_metric_card.dart';
import 'widgets/mindset_score_card.dart';

/// Rule-based notes on the viewed month, most urgent first.
class InsightsView extends StatelessWidget {
  const InsightsView({super.key});

  static String _countLabel(InsightLevel l, int n) => switch (l) {
        InsightLevel.risk => n == 1 ? '1 risk' : '$n risks',
        InsightLevel.watch => '$n to watch',
        InsightLevel.tip => n == 1 ? '1 tip' : '$n tips',
        InsightLevel.win => n == 1 ? '1 win' : '$n wins',
      };

  void _act(BuildContext context, InsightAction a) {
    if (context.read<NavController>().handle(a)) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PeopleView()));
    }
  }

  Future<void> _pickPayday(BuildContext context, AppController app) async {
    final d = await showPaydayPicker(context, app.payday);
    if (d != null) await app.setPayday(d);
  }

  void _seeAllChecks(BuildContext context) {
    DashboardView.section.value = 1;
    context.read<NavController>().go(AppTab.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final s = app.summary;
    final subtitle = s.isCurrentMonth
        ? '${monthTitle.format(s.month)} · ${s.today.day} ${s.today.day == 1 ? 'day' : 'days'}'
        : monthTitle.format(s.month);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Insights'),
          Text(subtitle, style: AppText.label),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: Tooltip(
              message: 'Used to check if you invest before spending',
              child: ActionChip(
                avatar: Icon(Icons.event_outlined, size: 16, color: AppColors.textSoft),
                label: Text('Payday: ${app.payday}'),
                onPressed: () => _pickPayday(context, app),
              ),
            ),
          ),
        ],
      ),
      body: ScreenList(
        onRefresh: app.load,
        children: app.insights.isEmpty
            ? const [EmptyNote('Add a few days of entries to see insights.')]
            : [
                MindsetScoreCard(score: app.mindset.score, compact: true, onMore: () => _seeAllChecks(context)),
                AppCard(
                  highlight: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Your month in one line'),
                    const SizedBox(height: AppSpace.sm),
                    Text(app.monthInOneLine, style: AppText.body),
                    const SizedBox(height: AppSpace.md),
                    Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                      for (final e in app.insightCounts.entries) Tag(_countLabel(e.key, e.value), color: e.key.color),
                    ]),
                  ]),
                ),
                for (final i in app.insights)
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Align(alignment: Alignment.centerLeft, child: i.level.tag),
                      const SizedBox(height: AppSpace.sm),
                      Text(i.title, style: AppText.cardTitle),
                      const SizedBox(height: AppSpace.xs),
                      Text(i.body, style: AppText.body),
                      if (i.why.isNotEmpty || i.actionLabel.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.md),
                        WhyExpander(
                          i.why,
                          action: i.actionLabel.isEmpty
                              ? null
                              : OutlinedButton(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                                  onPressed: () => _act(context, i.action),
                                  child: Text(i.actionLabel),
                                ),
                        ),
                      ],
                    ]),
                  ),
                Center(
                  child: TextButton.icon(
                    onPressed: () => _seeAllChecks(context),
                    icon: const Icon(Icons.insights_outlined, size: 18),
                    label: const Text('See all 14 checks in Dashboard'),
                  ),
                ),
              ],
      ),
    );
  }
}
