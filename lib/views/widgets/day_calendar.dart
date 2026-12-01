import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../models/month_summary.dart';

/// Month grid (S M T W T F S) with each day's spend and logging state.
/// Tapping a non-future day calls [onDay] with that date.
class DayCalendar extends StatelessWidget {
  final MonthSummary summary;
  final ValueChanged<DateTime> onDay;
  const DayCalendar({super.key, required this.summary, required this.onDay});

  static const _weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  static const _gap = AppSpace.xs;

  @override
  Widget build(BuildContext context) {
    final m = summary.month;
    final offset = DateTime(m.year, m.month, 1).weekday % 7; // Sunday first
    final days = summary.daysInThisMonth;
    final cells = <Widget>[
      for (var i = 0; i < offset; i++) const SizedBox.shrink(),
      for (var d = 1; d <= days; d++) _DayCell(summary: summary, day: d, onDay: onDay),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      final week = cells.sublist(i, (i + 7).clamp(0, cells.length));
      rows.add(Padding(
        padding: const EdgeInsets.only(top: _gap),
        child: Row(children: [
          for (var j = 0; j < 7; j++) ...[
            if (j > 0) const SizedBox(width: _gap),
            Expanded(child: j < week.length ? week[j] : const SizedBox.shrink()),
          ],
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExcludeSemantics(
        child: Row(children: [
          for (var j = 0; j < 7; j++) ...[
            if (j > 0) const SizedBox(width: _gap),
            Expanded(child: Text(_weekdays[j], textAlign: TextAlign.center, style: AppText.label)),
          ],
        ]),
      ),
      ...rows,
    ]);
  }
}

class _DayCell extends StatelessWidget {
  final MonthSummary summary;
  final int day;
  final ValueChanged<DateTime> onDay;
  const _DayCell({required this.summary, required this.day, required this.onDay});

  @override
  Widget build(BuildContext context) {
    final date = DateTime(summary.month.year, summary.month.month, day);
    final state = summary.dayState(day);
    final isToday = date == summary.today;
    final future = state == DayState.future;
    final missed = state == DayState.missed;
    final spent = summary.dailySpent[day] ?? 0;

    final (String amount, Color amountColor) = switch (state) {
      DayState.future => ('', AppColors.faint),
      DayState.missed => ('Add', AppColors.expense),
      DayState.noSpend => (inrShort(0), AppColors.income),
      DayState.logged => (inrShort(spent), AppColors.muted),
    };
    final label = '${dayShort.format(date)}${switch (state) {
      DayState.future => '',
      DayState.missed => ', missed, add entries',
      DayState.noSpend => ', no-spend day',
      DayState.logged => ', spent ${inr(spent)}',
    }}${isToday ? ', today' : ''}';

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpace.fieldRadius),
      side: isToday
          ? const BorderSide(color: AppColors.accent, width: 2)
          : BorderSide(color: missed ? AppColors.expense : Colors.transparent),
    );
    return Semantics(
      button: !future,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: missed ? AppColors.expense.withValues(alpha: 0.16) : (isToday ? AppColors.surfaceHigh : Colors.transparent),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: future ? null : () => onDay(date),
          child: SizedBox(
            height: 54,
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Column(children: [
                Text(
                  '$day',
                  style: AppText.num.copyWith(
                    fontWeight: FontWeight.w500,
                    color: future ? AppColors.faint : (missed ? AppColors.expense : AppColors.text),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(amount, style: AppText.label.copyWith(fontSize: 11, fontWeight: FontWeight.w500, color: amountColor)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
