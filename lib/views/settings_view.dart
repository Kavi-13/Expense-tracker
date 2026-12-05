import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/reminder_controller.dart';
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
    final reminders = context.watch<ReminderController?>();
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
        if (reminders != null) _ReminderCard(reminders),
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

/// Settings → Daily reminder: on/off, time, weekdays, next-morning nudge.
class _ReminderCard extends StatelessWidget {
  final ReminderController reminders;
  const _ReminderCard(this.reminders);

  Future<void> _toggle(BuildContext context, bool on) async {
    final ok = await reminders.setEnabled(on);
    if (!context.mounted) return;
    if (!ok) {
      toast(context, 'Notifications are blocked. Allow them in Android settings.');
    } else if (on && !reminders.batteryTipShown) {
      await _batteryTip(context);
    }
  }

  Future<void> _batteryTip(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keep reminders on time'),
        content: const Text('Some phones (Xiaomi, Oppo, Vivo, Realme, Samsung) stop reminders to save battery. '
            'Allow Budget Tracker to run in background: Settings → Battery → No restrictions.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              reminders.openBatterySettings();
            },
            child: const Text('Open settings'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
    await reminders.markBatteryTipShown();
  }

  Future<void> _pickTime(BuildContext context) async {
    final m = reminders.settings.minuteOfDay;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (t != null) await reminders.setTime(t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final s = reminders.settings;
    final next = reminders.nextLabel;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: const Text('Daily reminder'),
          subtitle: const Text("A nudge to log the day's spends. Skipped on days you already logged."),
          value: s.enabled,
          onChanged: (on) => _toggle(context, on),
        ),
        if (s.enabled) ...[
          Divider(height: 1, color: AppColors.hairline),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Time'),
            trailing: Text(reminders.timeLabel, style: AppText.num),
            onTap: () => _pickTime(context),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.sm),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(weekdayLetters[d - 1]),
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                  labelPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                  tooltip: weekdayNames[d - 1],
                  showCheckmark: false,
                  selected: s.weekdays.contains(d),
                  onSelected: (on) => reminders.setWeekdays(on ? {...s.weekdays, d} : ({...s.weekdays}..remove(d))),
                ),
            ]),
          ),
          Divider(height: 1, color: AppColors.hairline),
          SwitchListTile(
            secondary: const Icon(Icons.wb_sunny_outlined),
            title: const Text('Remind me the next morning if I missed a day'),
            value: s.missedNudge,
            onChanged: reminders.setMissedNudge,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
            child: Text(next ?? (s.weekdays.isEmpty ? 'Pick at least one day.' : 'No reminder planned yet.'),
                style: AppText.small),
          ),
        ],
      ]),
    );
  }
}
