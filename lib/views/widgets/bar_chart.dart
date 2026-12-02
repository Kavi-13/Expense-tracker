import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// One x-axis slot: one or more bars (grouped), with tooltip text.
class BarGroup {
  final String label; // axis label ('' to hide)
  final List<int> values;
  final String tooltip;
  final bool marker; // e.g. missed day ring
  const BarGroup(this.label, this.values, {this.tooltip = '', this.marker = false});
}

/// Simple vertical bar chart built from Containers (no chart package).
/// Thin bars, 4px rounded tops, 2px gap between grouped bars, optional
/// dashed reference line, tap/long-press a bar for its tooltip.
class BarChart extends StatelessWidget {
  final List<BarGroup> groups;
  final List<Color> colors; // one per series
  final double height;
  final double barWidth; // 0 = fill the slot
  final int? referenceValue;
  final Color? markerColor; // default: expense colour

  const BarChart({
    super.key,
    required this.groups,
    required this.colors,
    this.height = 150,
    this.barWidth = 14,
    this.referenceValue,
    this.markerColor,
  });

  @override
  Widget build(BuildContext context) {
    final maxV = [
      for (final g in groups) ...g.values,
      referenceValue ?? 0,
    ].fold<int>(1, (a, b) => b > a ? b : a);
    double h(int v) => v <= 0 ? 0 : (v / maxV * (height - 8)).clamp(2, height).toDouble();
    final showLabels = groups.any((g) => g.label.isNotEmpty);

    return Column(children: [
      SizedBox(
        height: height,
        child: Stack(children: [
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final g in groups)
                  Expanded(
                    child: Tooltip(
                      message: g.tooltip,
                      triggerMode: TooltipTriggerMode.tap,
                      child: Container(
                        color: Colors.transparent, // whole slot is the hit target
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          if (g.marker)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(bottom: 3),
                              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: markerColor ?? AppColors.expense, width: 2)),
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < g.values.length; i++) ...[
                                if (i > 0) const SizedBox(width: 2),
                                _bar(h(g.values[i]), colors[i % colors.length]),
                              ],
                            ],
                          ),
                        ]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (referenceValue != null && referenceValue! > 0)
            Positioned(left: 0, right: 0, bottom: h(referenceValue!), child: const _DashedLine()),
        ]),
      ),
      Container(height: 1, color: AppColors.outline),
      if (showLabels) ...[
        const SizedBox(height: 6),
        Row(children: [
          // Labels never wrap: a wide label ("29") on a narrow slot overflows evenly to both sides.
          for (final g in groups)
            Expanded(
              child: SizedBox(
                height: 16,
                child: OverflowBox(
                  maxWidth: double.infinity,
                  child: Text(g.label, maxLines: 1, softWrap: false, textAlign: TextAlign.center, style: AppText.label),
                ),
              ),
            ),
        ]),
      ],
    ]);
  }

  Widget _bar(double height, Color color) {
    final bar = Container(
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
    );
    return barWidth == 0 ? Expanded(child: bar) : SizedBox(width: barWidth, child: bar);
  }
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Row(
          children: List.generate(
            (c.maxWidth / 8).floor(),
            (_) => Container(width: 4, height: 2, margin: const EdgeInsets.only(right: 4), color: AppColors.textSoft),
          ),
        ),
      );
}
