import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// One horizontal bar split into proportional segments with 2px gaps
/// (50/30/20 check, where investments sit). Empty track when all weights are 0.
class SplitBar extends StatelessWidget {
  final List<(double, Color)> segments; // weight, colour
  final double height;
  const SplitBar(this.segments, {super.key, this.height = 10});

  @override
  Widget build(BuildContext context) {
    final parts = [for (final s in segments) if (s.$1 > 0) s];
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: parts.isEmpty
            ? const ColoredBox(color: AppColors.surfaceHigh)
            : Row(children: [
                for (var i = 0; i < parts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: (parts[i].$1 * 1000).round().clamp(1, 1 << 30),
                    child: ColoredBox(color: parts[i].$2),
                  ),
                ],
              ]),
      ),
    );
  }
}
