import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../core/format.dart';
import '../core/theme.dart';
import 'widgets/amount_field.dart';
import 'widgets/common.dart';
import 'widgets/mindset_metric_card.dart' show showPaydayPicker;

Future<void> openSettings(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsView()));

/// Appearance, payday and investment goal. Every value is saved on the phone.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ScreenList(children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle('Appearance'),
            const SizedBox(height: AppSpace.xs),
            Text('Light is the TechInsight AI look. System follows your phone\'s dark mode.',
                style: AppText.small),
            const SizedBox(height: AppSpace.md),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemePref>(
                style: segmentedStyle,
                showSelectedIcon: false,
                segments: [
                  for (final p in [ThemePref.light, ThemePref.dark, ThemePref.system])
                    ButtonSegment(
                      value: p,
                      icon: Icon(switch (p) {
                        ThemePref.light => Icons.light_mode_outlined,
                        ThemePref.dark => Icons.dark_mode_outlined,
                        ThemePref.system => Icons.phone_android,
                      }),
                      label: Text(p.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                ],
                selected: {app.themePref},
                onSelectionChanged: (s) => app.setThemePref(s.first),
              ),
            ),
          ]),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.event_available_outlined),
              title: const Text('Payday'),
              subtitle: const Text('Used to check if you invest before spending'),
              trailing: Text('Day ${app.payday}', style: AppText.num),
              onTap: () async {
                final d = await showPaydayPicker(context, app.payday);
                if (d != null) await app.setPayday(d);
              },
            ),
            Divider(height: 1, color: AppColors.hairline),
            ListTile(
              leading: const Icon(Icons.savings_outlined),
              title: const Text('Monthly investment goal'),
              subtitle: const Text('Pay yourself first, before spending'),
              trailing: Text(app.investGoal > 0 ? inr(app.investGoal) : 'Not set', style: AppText.num),
              onTap: () async {
                final v = await askAmount(context, title: 'Monthly investment goal', current: app.investGoal);
                if (v != null) await app.setInvestGoal(v);
              },
            ),
          ]),
        ),
        AppCard(
          child: Row(children: [
            Image.asset('assets/brand/ta_mark.png', width: 44, height: 44, semanticLabel: 'Techinsight AI logo'),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Made by Techinsight AI', style: AppText.cardTitle),
                Text('Your data stays on this phone.', style: AppText.small),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}
