import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'common.dart';

/// Card with a tappable header (dot, title, subtitle, summary, chevron) that
/// shows or hides its body. Used by the quick-entry sheet.
class CollapsibleSection extends StatelessWidget {
  final Color color;
  final String title;
  final String subtitle;
  final String summary;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  const CollapsibleSection({
    super.key,
    required this.color,
    required this.title,
    this.subtitle = '',
    required this.summary,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => AppCard(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: subtitle.isEmpty ? 56 : 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
                  child: Row(children: [
                    Dot(color),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(title, style: AppText.cardTitle),
                        if (subtitle.isNotEmpty) Text(subtitle, style: AppText.label),
                      ]),
                    ),
                    Text(summary, style: AppText.num.copyWith(color: AppColors.muted)),
                    const SizedBox(width: AppSpace.xs),
                    Icon(expanded ? Icons.expand_less : Icons.expand_more, color: AppColors.muted),
                  ]),
                ),
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.sm),
              child: child,
            ),
        ]),
      );
}
