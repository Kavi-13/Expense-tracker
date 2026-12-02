import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/app_controller.dart';
import '../controllers/quick_entry_controller.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../controllers/view_models.dart';
import '../models/entry.dart';
import 'bulk_entry_view.dart';
import 'widgets/amount_field.dart';
import 'widgets/category_editor.dart';
import 'widgets/collapsible_section.dart';
import 'widgets/common.dart';
import 'widgets/person_picker.dart';

/// Opens the quick-entry sheet for [day], first switching to that day's month
/// so its saved entries and no-spend mark are loaded.
Future<void> showQuickEntry(BuildContext context, DateTime day) async {
  final app = context.read<AppController>();
  await app.showMonthOf(day);
  if (!context.mounted) return;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => ChangeNotifierProvider(
      create: (_) => QuickEntryController(app, day),
      child: _QuickEntrySheet(host: context),
    ),
  );
}

class _QuickEntrySheet extends StatelessWidget {
  /// Context under the sheet: toasts shown after the sheet closes go there.
  final BuildContext host;
  const _QuickEntrySheet({required this.host});

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
        heightFactor: 1,
        // Own messenger so "Fix the highlighted rows" shows above the sheet.
        child: ScaffoldMessenger(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Builder(builder: (context) => _SheetBody(host: host)),
          ),
        ),
      );
}

class _SheetBody extends StatelessWidget {
  final BuildContext host;
  const _SheetBody({required this.host});

  void _closeWith(BuildContext context, String message) {
    Navigator.of(context).pop();
    if (host.mounted) toast(host, message);
  }

  Future<void> _save(BuildContext context, QuickEntryController c) async {
    final int? n;
    try {
      n = await c.save();
    } catch (_) {
      if (context.mounted) toast(context, 'Could not save. Try again.');
      return;
    }
    if (!context.mounted) return;
    if (n == null) {
      toast(context, 'Fix the highlighted rows');
    } else {
      _closeWith(context, n == 1 ? 'Saved 1 entry' : 'Saved $n entries');
    }
  }

  Future<void> _noSpend(BuildContext context, QuickEntryController c) async {
    await c.markNoSpend();
    if (context.mounted) _closeWith(context, 'Marked as a no-spend day');
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppController>(); // saved list follows reloads
    final c = context.watch<QuickEntryController>();
    final saved = c.saved;
    final summary = c.headerSummary;
    final n = c.totalCount;
    final isToday = c.day == c.app.today;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Header
      Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.xl, 0, AppSpace.sm, 0),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dayTitle.format(c.day), style: AppText.value.copyWith(fontSize: 22)),
              const SizedBox(height: 2),
              Text(summary.isEmpty ? 'Nothing added yet' : summary, style: AppText.small),
            ]),
          ),
          IconButton(
            tooltip: 'Close',
            iconSize: 24,
            icon: const Icon(Icons.close, color: AppColors.textSoft),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.lg),
          children: [
            if (saved.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: c.isNoSpend
                    ? Tag('Marked as a no-spend day', color: AppColors.income, icon: Icons.check_rounded)
                    : OutlinedButton.icon(
                        onPressed: () => _noSpend(context, c),
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: Text(isToday ? 'Nothing spent today' : 'Nothing spent this day'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.text,
                          side: const BorderSide(color: AppColors.outline),
                          shape: const StadiumBorder(),
                        ),
                      ),
              )
            else
              _SavedCard(saved),
            const SizedBox(height: AppSpace.md),
            Gap(gap: 10, [
              for (final s in EntrySection.values)
                CollapsibleSection(
                  color: s.kinds.first.color,
                  title: s.title,
                  subtitle: s.subtitle,
                  summary: c.filledCount(s) == 0 ? 'None' : '${c.filledCount(s)} · ${inr(c.sectionTotal(s))}',
                  expanded: c.expanded.contains(s),
                  onToggle: () => c.toggle(s),
                  child: _SectionBody(s),
                ),
            ]),
          ],
        ),
      ),
      // Footer
      Container(
        padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.xl),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.hairline))),
        child: FilledButton(
          onPressed: c.canSave ? () => _save(context, c) : null,
          child: Text(c.saving ? 'Saving…' : (n == 1 ? 'Save 1 entry' : 'Save $n entries')),
        ),
      ),
    ]);
  }
}

/// Entries already saved on this day, each deletable.
class _SavedCard extends StatelessWidget {
  final List<Entry> saved;
  const _SavedCard(this.saved);

  Future<void> _delete(BuildContext context, QuickEntryController c, Entry e) async {
    if (e.isBulk) return _deleteBulk(context, c, e);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: Text('${e.kind.label} · ${c.savedLabel(e)} · ${inr(e.amountPaise)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && e.id != null) await c.deleteSaved(e.id!);
  }

  /// A split entry: delete just this day, or undo the whole monthly split.
  Future<void> _deleteBulk(BuildContext context, QuickEntryController c, Entry e) async {
    final batch = c.app.batchById(e.batchId!);
    final whole = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete just this day, or the whole split?'),
        content: Text(batch == null
            ? '${c.savedLabel(e)} · ${inr(e.amountPaise)} is part of a monthly split.'
            : '${c.savedLabel(e)} · ${inr(e.amountPaise)} is part of a split of ${inr(batch.total)} '
                'over ${batch.days} days (${batch.range}).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Just this day')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: const Text('Whole split'),
          ),
        ],
      ),
    );
    if (whole == null) return;
    if (whole) {
      final n = await c.deleteBatch(e.batchId!);
      if (context.mounted) toast(context, 'Removed the split from $n ${n == 1 ? 'day' : 'days'}');
    } else if (e.id != null) {
      await c.deleteSaved(e.id!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.read<QuickEntryController>();
    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.xs, AppSpace.xs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const CardTitle('Saved'),
        for (final e in saved)
          Row(children: [
            Dot(e.kind.color),
            const SizedBox(width: AppSpace.sm),
            Text(e.kind.label, style: AppText.body.copyWith(color: AppColors.text)),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Row(children: [
                Flexible(child: Text(c.savedLabel(e), style: AppText.small, overflow: TextOverflow.ellipsis)),
                if (e.isBulk) ...[const SizedBox(width: AppSpace.xs), const Tag('Split', color: AppColors.accent)],
              ]),
            ),
            Text(inr(e.amountPaise), style: AppText.num),
            IconButton(
              tooltip: 'Delete entry',
              icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.muted),
              onPressed: () => _delete(context, c, e),
            ),
          ]),
      ]),
    );
  }
}

/// Rows of one section plus "Add row".
class _SectionBody extends StatelessWidget {
  final EntrySection section;
  const _SectionBody(this.section);

  String? get _leftHeader => section.hasModes
      ? null
      : switch (section) {
          EntrySection.expense => 'Category',
          EntrySection.investment => 'Where',
          _ => 'Name',
        };

  @override
  Widget build(BuildContext context) {
    final c = context.watch<QuickEntryController>();
    final rows = c.rows[section]!;
    final header = _leftHeader;
    return Gap(gap: AppSpace.sm, [
      if (header != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: _RowLayout(
            left: Text(header, style: AppText.label),
            right: const Text('Amount (₹)', style: AppText.label),
            trailing: const SizedBox(width: 48),
          ),
        ),
      for (var i = 0; i < rows.length; i++) _RowEditor(key: ObjectKey(rows[i]), section: section, index: i),
      Wrap(spacing: AppSpace.sm, children: [
        TextButton.icon(
          onPressed: () => c.addRow(section),
          icon: const Icon(Icons.add, size: 20),
          label: const Text('Add row'),
        ),
        if (section == EntrySection.income)
          TextButton.icon(
            onPressed: () {
              // Close the sheet, then open Bulk entry on the same navigator (same month).
              final nav = Navigator.of(context);
              nav.pop();
              nav.push(MaterialPageRoute<void>(builder: (_) => const BulkEntryView()));
            },
            icon: const Icon(Icons.event_repeat, size: 20),
            label: const Text('Monthly split…'),
          ),
      ]),
    ]);
  }
}

/// Left field (flex 1.4) · amount (flex 1) · trailing button — same columns as the header.
class _RowLayout extends StatelessWidget {
  final Widget left, right, trailing;
  const _RowLayout({required this.left, required this.right, required this.trailing});
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(flex: 14, child: left),
        const SizedBox(width: AppSpace.sm),
        Expanded(flex: 10, child: right),
        trailing,
      ]);
}

class _RowEditor extends StatelessWidget {
  final EntrySection section;
  final int index;
  const _RowEditor({super.key, required this.section, required this.index});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<QuickEntryController>();
    final s = section, i = index;
    final row = c.rows[s]![i];
    final error = c.showErrors ? row.error : null;
    final settle = c.settlement(row);

    return LayoutBuilder(
      builder: (context, box) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.hasModes) ...[
          SegmentedButton<EntryKind>(
            segments: [for (final k in s.kinds) ButtonSegment(value: k, label: Text(modeLabel(k)))],
            selected: {row.kind},
            onSelectionChanged: (v) => c.setKind(s, i, v.first),
            style: segmentedStyle,
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        _RowLayout(
          left: row.kind.needsCategory
              ? _CategoryDropdown(section: s, index: i)
              : PersonPicker(
                  value: row.person,
                  onChanged: (p) => c.setPerson(s, i, p),
                  onClear: () => c.clearPerson(s, i),
                  optionsWidth: box.maxWidth - 48,
                ),
          right: AmountField(initial: row.amountText, onChanged: (v) => c.setAmount(s, i, v)),
          trailing: IconButton(
            tooltip: 'Remove row',
            icon: const Icon(Icons.close, color: AppColors.muted),
            onPressed: () => c.removeRow(s, i),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs, left: AppSpace.xs),
            child: Text(error, style: AppText.label.copyWith(color: AppColors.expense)),
          ),
        if (settle != null)
          Container(
            margin: const EdgeInsets.only(top: AppSpace.sm),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppSpace.fieldRadius),
            ),
            child: Text(
              settle.receivable
                  ? "Settles ${settle.firstName}'s receivable: ${inr(settle.before)} → ${inr(settle.after)}. Not counted as real income."
                  : 'Settles what you owe ${settle.firstName}: ${inr(settle.before)} → ${inr(settle.after)}. Not counted as spending.',
              style: AppText.body.copyWith(fontSize: 13),
            ),
          ),
      ]),
    );
  }
}

/// Category picker for one row. Expense rows end with "+ New category…", which opens
/// the shared category editor and selects the new category on save.
class _CategoryDropdown extends StatefulWidget {
  final EntrySection section;
  final int index;
  const _CategoryDropdown({required this.section, required this.index});

  @override
  State<_CategoryDropdown> createState() => _CategoryDropdownState();
}

class _CategoryDropdownState extends State<_CategoryDropdown> {
  static const _newValue = '\u0000new';

  /// Bumped after the editor closes so the field drops the "+ New category…" pick.
  int _resets = 0;

  Future<void> _createNew(QuickEntryController c) async {
    await showCategoryEditor(
      context,
      onCreate: (name, kind) => c.createCategoryForRow(widget.index, name, kind),
    );
    if (mounted) setState(() => _resets++);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<QuickEntryController>();
    final s = widget.section, i = widget.index;
    final row = c.rows[s]![i];
    final cats = c.categoriesFor(s);
    final canCreate = s == EntrySection.expense;
    final value = cats.contains(row.category) ? row.category : null;
    return DropdownButtonFormField<String>(
      key: ValueKey('$value#$_resets'),
      initialValue: value,
      isExpanded: true,
      hint: Text(canCreate && cats.isEmpty ? 'Create a category' : 'Pick', overflow: TextOverflow.ellipsis),
      dropdownColor: AppColors.surfaceHigh,
      items: [
        for (final cat in cats) DropdownMenuItem(value: cat, child: Text(cat, overflow: TextOverflow.ellipsis)),
        if (canCreate)
          DropdownMenuItem(
            value: _newValue,
            child: Text('+ New category…', style: AppText.rowLabel.copyWith(color: AppColors.accent), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        v == _newValue ? _createNew(c) : c.setCategory(s, i, v);
      },
    );
  }
}
