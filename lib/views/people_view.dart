import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/view_models.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/ledger.dart';
import 'widgets/common.dart';

/// Who owes you and whom you owe (pushed full screen from Home / Insights).
class PeopleView extends StatelessWidget {
  const PeopleView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final ledger = app.ledger;
    final people = app.peopleBalances;
    return Scaffold(
      appBar: AppBar(title: const Text('People')),
      body: ScreenList(
        onRefresh: app.load,
        children: [
          PairRow(
            StatTile(label: 'Others owe you', value: inr(ledger.totalOwedToYou), valueColor: AppColors.receivable),
            StatTile(label: 'You owe', value: inr(ledger.totalYouOwe), valueColor: AppColors.warn),
          ),
          if (people.isEmpty)
            const EmptyNote('Nobody yet. Add a person when you lend, borrow or get paid back.')
          else
            for (final b in people) _PersonCard(b),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  final PersonBalance b;
  const _PersonCard(this.b);

  @override
  Widget build(BuildContext context) {
    final lines = <(String, Color)>[
      if (b.owesYou > 0) ('Owes you ${inr(b.owesYou)}', AppColors.receivable),
      if (b.youOwe > 0) ('You owe ${inr(b.youOwe)}', AppColors.warn),
      if (b.owesYou <= 0 && b.youOwe <= 0) ('Settled', AppColors.muted),
    ];
    final since = b.openSinceDay;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
      child: Row(children: [
        Avatar(b.person.initials, size: 40),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.person.name, style: AppText.cardTitle, overflow: TextOverflow.ellipsis),
            if (since != null) Text('since ${dayShort.format(fromDayKey(since))}', style: AppText.label),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (text, color) in lines) Text(text, style: AppText.num.copyWith(fontWeight: FontWeight.w600, color: color)),
        ]),
      ]),
    );
  }
}
