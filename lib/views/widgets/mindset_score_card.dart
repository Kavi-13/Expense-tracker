import 'package:material_ui/material_ui.dart';

import '../../controllers/view_models.dart';
import '../../core/theme.dart';
import '../../models/mindset/score.dart';
import 'common.dart';

/// Wealth Mindset Score (A14): the score, its band, change since last month and
/// the breakdown bars. Used on Dashboard and Insights.
class MindsetScoreCard extends StatelessWidget {
  final WealthScoreResult score;

  /// Leave out the breakdown bars (Insights); [onMore] then links to the full view.
  final bool compact;
  final VoidCallback? onMore;
  const MindsetScoreCard({super.key, required this.score, this.compact = false, this.onMore});

  @override
  Widget build(BuildContext context) {
    final s = score;
    final level = s.level;
    return AppCard(
      highlight: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('Wealth mindset score', trailing: level == null || !s.available ? null : Tag(s.band, color: level.color)),
        const SizedBox(height: AppSpace.sm),
        if (!s.available) ...[
          Text(s.waitText, style: AppText.body),
          const SizedBox(height: AppSpace.xs),
          Text('It needs a few full months so one odd month does not swing it.', style: AppText.label),
        ] else ...[
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${s.score}', style: AppText.hero.copyWith(color: AppColors.text)),
            const SizedBox(width: AppSpace.xs),
            Text('/100', style: AppText.small),
            const Spacer(),
            if (s.deltaText != null)
              Text(s.deltaText!,
                  style: AppText.small.copyWith(
                      color: (s.delta ?? 0) > 0 ? AppColors.income : ((s.delta ?? 0) < 0 ? AppColors.warn : AppColors.muted))),
          ]),
          if (s.provisional) Text('Provisional: this month is still running.', style: AppText.label),
          const SizedBox(height: AppSpace.md),
          _Facts(lever: s.lever, strongest: s.strongest),
        ],
        if (!compact) ...[
          const SizedBox(height: AppSpace.md),
          Text('What makes it up', style: AppText.label),
          const SizedBox(height: AppSpace.sm),
          Gap(gap: AppSpace.sm, [for (final c in s.components) _ComponentRow(c, isLever: s.available && c.label == s.lever)]),
          const SizedBox(height: AppSpace.sm),
          Text('Habits only. Market prices are never used.', style: AppText.label),
        ],
        if (onMore != null) ...[
          const SizedBox(height: AppSpace.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
              onPressed: onMore,
              child: const Text('See the breakdown and all 14 checks'),
            ),
          ),
        ],
      ]),
    );
  }
}

class _Facts extends StatelessWidget {
  final String lever, strongest;
  const _Facts({required this.lever, required this.strongest});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _line(Icons.trending_up, 'Biggest lever: ', lever, AppColors.warn),
        const SizedBox(height: AppSpace.xs),
        _line(Icons.check_rounded, 'Strongest: ', strongest, AppColors.income),
      ]);

  Widget _line(IconData icon, String label, String value, Color color) => Row(children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: label, style: AppText.body),
            TextSpan(text: value, style: AppText.body.copyWith(fontWeight: FontWeight.w600, color: AppColors.text)),
          ])),
        ),
      ]);
}

class _ComponentRow extends StatelessWidget {
  final ScoreComponent c;
  final bool isLever;
  const _ComponentRow(this.c, {required this.isLever});

  @override
  Widget build(BuildContext context) {
    final muted = !c.available;
    return Semantics(
      label: '${c.label}, weight ${c.weight}: ${c.figures}',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: c.label, style: AppText.rowLabel.copyWith(color: muted ? AppColors.muted : AppColors.text)),
                TextSpan(text: '  · weight ${c.weight}', style: AppText.label),
              ]),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(c.figures, style: AppText.num.copyWith(color: muted ? AppColors.faint : AppColors.textSoft)),
        ]),
        const SizedBox(height: 4),
        ThinBar(ratio: (c.sub ?? 0) / 100, color: isLever ? AppColors.warn : null),
      ]),
    );
  }
}
