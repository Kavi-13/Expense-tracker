import 'package:material_ui/material_ui.dart';

import '../../controllers/view_models.dart';
import '../../core/theme.dart';
import '../../models/mindset/score.dart';
import 'common.dart';

/// One money-mindset check (A1–A13): what it says, and on tap why it says it,
/// how it is calculated, the numbers behind it and its source.
class MindsetMetricCard extends StatefulWidget {
  final MetricResult result;
  const MindsetMetricCard({super.key, required this.result});

  @override
  State<MindsetMetricCard> createState() => _MindsetMetricCardState();
}

class _MindsetMetricCardState extends State<MindsetMetricCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final m = r.metric;
    final level = r.level;
    final Widget tag = !r.available
        ? Tag('Not enough data', color: AppColors.muted)
        : (level == null ? Tag('Nothing to flag', color: AppColors.muted) : level.tag);
    return Semantics(
      button: true,
      expanded: _open,
      child: AppCard(
        onTap: () => setState(() => _open = !_open),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(m.code, style: AppText.label.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(width: AppSpace.sm),
                Expanded(child: Text(m.label, style: AppText.cardTitle)),
                if (r.keyValue.isNotEmpty) ...[
                  const SizedBox(width: AppSpace.sm),
                  Text(r.keyValue, style: AppText.num.copyWith(fontWeight: FontWeight.w600, color: AppColors.text)),
                ],
              ]),
            ),
            const SizedBox(width: AppSpace.xs),
            Icon(_open ? Icons.expand_less : Icons.expand_more, size: 20, color: AppColors.muted),
          ]),
          const SizedBox(height: AppSpace.sm),
          tag,
          const SizedBox(height: AppSpace.sm),
          if (!r.available)
            Text(r.note, style: AppText.body)
          else if (r.hasMessage) ...[
            Text(r.title, style: AppText.rowLabel.copyWith(color: AppColors.text)),
            const SizedBox(height: 2),
            Text(r.body, style: AppText.body),
          ] else
            Text('Within a healthy range. Tap to see your numbers.', style: AppText.body),
          if (_open) _Details(r),
        ]),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  final MetricResult r;
  const _Details(this.r);

  @override
  Widget build(BuildContext context) {
    final why = r.why;
    final nums = r.numbers;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: AppSpace.md),
      Divider(height: 1),
      _Section('Why it suggests this', [
        Text(why.principle, style: AppText.body.copyWith(color: AppColors.text)),
        Text('— ${why.thinker}', style: AppText.small),
      ]),
      _Section('How it’s calculated', [Text(r.metric.method, style: AppText.body)]),
      if (nums.isNotEmpty)
        _Section('Your numbers', [
          for (final (label, value) in nums)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(label, style: AppText.small)),
                const SizedBox(width: AppSpace.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(value, style: AppText.num.copyWith(color: AppColors.text), textAlign: TextAlign.right),
                ),
              ]),
            ),
        ]),
      _Section('Source', [SelectableText(r.sourceLink, style: AppText.small.copyWith(color: AppColors.accent))]),
    ]);
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section(this.title, this.children);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(), style: AppText.label.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6)),
          const SizedBox(height: AppSpace.xs),
          ...children,
        ]),
      );
}

/// "Why?" link that reveals the principle behind an insight. An optional [action]
/// button sits on the same row, so the card stays short.
class WhyExpander extends StatefulWidget {
  final String why;
  final Widget? action;
  const WhyExpander(this.why, {super.key, this.action});

  @override
  State<WhyExpander> createState() => _WhyExpanderState();
}

class _WhyExpanderState extends State<WhyExpander> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (widget.action != null) widget.action!,
          const Spacer(),
          if (widget.why.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _open = !_open),
              icon: Icon(_open ? Icons.expand_less : Icons.help_outline, size: 18),
              label: Text(_open ? 'Hide why' : 'Why?'),
            ),
        ]),
        if (_open) ...[
          const SizedBox(height: AppSpace.xs),
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(AppSpace.fieldRadius)),
            child: Text(widget.why, style: AppText.body),
          ),
        ],
      ]);
}

/// Bottom sheet to pick the payday (1–31). Returns the chosen day, or null.
Future<int?> showPaydayPicker(BuildContext context, int current) => showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Payday', style: AppText.cardTitle),
            const SizedBox(height: AppSpace.xs),
            Text('Used to check if you invest before spending: within a week of this day each month.', style: AppText.body),
            const SizedBox(height: AppSpace.md),
            Wrap(spacing: AppSpace.xs, runSpacing: AppSpace.xs, children: [
              for (var d = 1; d <= 31; d++)
                SizedBox(
                  width: 44,
                  height: 44,
                  child: ChoiceChip(
                    label: Text('$d'),
                    showCheckmark: false,
                    padding: EdgeInsets.zero,
                    labelPadding: EdgeInsets.zero,
                    selected: d == current,
                    onSelected: (_) => Navigator.of(context).pop(d),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
