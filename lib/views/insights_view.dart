import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/nav_controller.dart';
import '../controllers/view_models.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/insights.dart';
import 'people_view.dart';
import 'widgets/common.dart';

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
      ),
      body: ScreenList(
        onRefresh: app.load,
        children: app.insights.isEmpty
            ? const [EmptyNote('Add a few days of entries to see insights.')]
            : [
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
                      if (i.actionLabel.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.md),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                          onPressed: () => _act(context, i.action),
                          child: Text(i.actionLabel),
                        ),
                      ],
                    ]),
                  ),
              ],
      ),
    );
  }
}
