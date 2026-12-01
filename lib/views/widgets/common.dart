import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../models/entry.dart';
import '../../models/insights.dart';

/// The one card style used everywhere.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlight;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(AppSpace.lg), this.onTap, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpace.radius),
      side: BorderSide(color: highlight ? const Color(0x5960A5FA) : AppColors.hairline),
    );
    return Material(
      color: AppColors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Card title row with optional trailing widget (link, total…).
class CardTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const CardTitle(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(title, style: AppText.cardTitle)),
          ?trailing,
        ],
      );
}

/// Shared text styles (DRY: no ad-hoc TextStyles in views).
class AppText {
  AppText._();
  static const cardTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text);
  static const label = TextStyle(fontSize: 12, color: AppColors.muted);
  static const body = TextStyle(fontSize: 14, color: AppColors.textSoft, height: 1.45);
  static const small = TextStyle(fontSize: 13, color: AppColors.muted);
  static const value = TextStyle(fontSize: 20, fontWeight: FontWeight.w600, fontFeatures: tabular);
  static const hero = TextStyle(fontSize: 44, fontWeight: FontWeight.w600, letterSpacing: -0.5, fontFeatures: tabular);
  static const num = TextStyle(fontSize: 14, fontFeatures: tabular);
}

/// Label + big number tile (Income / Spent / Invested / Kept, KPIs).
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final String? caption;
  final VoidCallback? onTap;
  const StatTile({super.key, required this.label, required this.value, this.valueColor, this.caption, this.onTap});

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppText.label),
            const SizedBox(height: 4),
            Text(value, style: AppText.value.copyWith(color: valueColor ?? AppColors.text)),
            if (caption != null) ...[
              const SizedBox(height: 2),
              Text(caption!, style: AppText.label),
            ],
          ],
        ),
      );
}

/// Two widgets side by side with a gap (tile rows).
class PairRow extends StatelessWidget {
  final Widget left, right;
  const PairRow(this.left, this.right, {super.key});
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: left),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: right),
        ]),
      );
}

/// Thin rounded progress bar.
class ThinBar extends StatelessWidget {
  final double ratio;
  final Color color;
  final double height;
  const ThinBar({super.key, required this.ratio, this.color = AppColors.bar, this.height = 6});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: LinearProgressIndicator(
            value: ratio.clamp(0, 1).toDouble(),
            backgroundColor: AppColors.surfaceHigh,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      );
}

/// Colour for a spent/limit ratio: blue normal, amber at ≥95%, red over.
Color budgetColor(double ratio) =>
    ratio > 1 ? AppColors.expense : (ratio >= 0.95 ? AppColors.warn : AppColors.bar);

/// "Category      ₹spent / ₹limit" + bar + optional caption. Used on Home and Budgets.
class ProgressRow extends StatelessWidget {
  final String label;
  final String figures;
  final double ratio;
  final String? caption;
  final Widget? tag;
  final VoidCallback? onTap;
  const ProgressRow({super.key, required this.label, required this.figures, required this.ratio, this.caption, this.tag, this.onTap});

  @override
  Widget build(BuildContext context) {
    final over = ratio > 1;
    final textColor = over ? AppColors.expense : AppColors.muted;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Flexible(child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis)),
          if (tag != null) ...[const SizedBox(width: 8), tag!],
          const Spacer(),
          Text(figures, style: AppText.num.copyWith(color: textColor)),
        ]),
        const SizedBox(height: 6),
        ThinBar(ratio: ratio, color: budgetColor(ratio)),
        if (caption != null) ...[
          const SizedBox(height: 5),
          Text(caption!, style: AppText.label.copyWith(color: textColor)),
        ],
      ],
    );
    return onTap == null
        ? content
        : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: content));
  }
}

/// Small coloured label. Status meaning always comes with text (never colour alone).
class Tag extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Tag(this.text, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

/// Insight level → label, colour, icon (one mapping for the whole app).
extension InsightLevelStyle on InsightLevel {
  String get label => const ['Risk', 'Watch', 'Tip', 'Win'][index];
  Color get color => const [AppColors.expense, AppColors.warn, AppColors.accent, AppColors.income][index];
  IconData get icon => const [Icons.warning_amber_rounded, Icons.visibility_outlined, Icons.lightbulb_outline, Icons.check_rounded][index];
  Tag get tag => Tag(label, color: color, icon: icon);
}

/// Entry kind → colour and short label.
extension EntryKindStyle on EntryKind {
  Color get color => switch (this) {
        EntryKind.expense => AppColors.expense,
        EntryKind.income || EntryKind.repayment => AppColors.income,
        EntryKind.investment => AppColors.invest,
        EntryKind.lent => AppColors.receivable,
        EntryKind.borrowed || EntryKind.paidBack => AppColors.warn,
      };
  String get label => const ['Expense', 'Income', 'Repayment', 'Investment', 'Lent', 'Borrowed', 'Paid back'][index];
}

/// Colour dot used in section headers and legends.
class Dot extends StatelessWidget {
  final Color color;
  final double size;
  const Dot(this.color, {super.key, this.size = 8});
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size / 4)));
}

/// Chart legend: always present for ≥2 series.
class Legend extends StatelessWidget {
  final List<(String, Color)> items;
  const Legend(this.items, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final (label, color) in items)
            Row(mainAxisSize: MainAxisSize.min, children: [Dot(color, size: 10), const SizedBox(width: 6), Text(label, style: AppText.label.copyWith(color: AppColors.textSoft))]),
        ],
      );
}

/// Circle with initials for a person.
class Avatar extends StatelessWidget {
  final String initials;
  final double size;
  const Avatar(this.initials, {super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: const Color(0xFF1E3A8A),
        child: Text(initials, style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w700, color: const Color(0xFFDBEAFE))),
      );
}

/// Muted one-line message for empty lists.
class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: Text(text, style: AppText.small, textAlign: TextAlign.center)));
}

/// Vertical list of children with the standard gap (screen bodies).
class Gap extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const Gap(this.children, {super.key, this.gap = AppSpace.md});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
        ],
      );
}

/// Standard scrollable screen body with pull-to-refresh.
class ScreenList extends StatelessWidget {
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  const ScreenList({super.key, required this.children, this.onRefresh});
  @override
  Widget build(BuildContext context) {
    final list = ListView(padding: AppSpace.page, children: [Gap(children)]);
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Shows a snackbar (one helper for feedback messages).
void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(message)));
