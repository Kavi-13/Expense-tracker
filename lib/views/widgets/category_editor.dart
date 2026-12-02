import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/app_controller.dart';
import '../../core/theme.dart';
import '../../models/categories.dart';
import 'common.dart';

/// Create or edit one expense category (name + Need/Want; edit also archives).
/// Shared by Budgets and the quick-entry sheet.
///
/// Pass a saved [category] (with an id) to edit it. Otherwise a new category is
/// created, prefilled with [initialName] / [initialKind], via [onCreate] (defaults
/// to [AppController.addCategory]; quick entry passes one that also selects it).
/// Returns true when something was saved.
Future<bool> showCategoryEditor(
  BuildContext context, {
  BudgetCategory? category,
  String initialName = '',
  Need initialKind = Need.need,
  Future<void> Function(String name, Need kind)? onCreate,
}) async {
  final app = context.read<AppController>();
  final editing = category?.id != null ? category : null;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _CategoryEditorDialog(
      existing: editing,
      initialName: editing?.name ?? initialName,
      initialKind: editing?.kind ?? initialKind,
      create: onCreate ?? (name, kind) => app.addCategory(name, kind),
      update: app.updateCategory,
    ),
  );
  return saved == true;
}

class _CategoryEditorDialog extends StatefulWidget {
  final BudgetCategory? existing;
  final String initialName;
  final Need initialKind;
  final Future<void> Function(String name, Need kind) create;
  final Future<void> Function(BudgetCategory c) update;
  const _CategoryEditorDialog({
    required this.existing,
    required this.initialName,
    required this.initialKind,
    required this.create,
    required this.update,
  });

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  late Need _kind = widget.initialKind;
  bool _touched = false;
  bool _busy = false;
  String? _serverError;

  BudgetCategory? get _existing => widget.existing;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Inline validation; shown once the user has typed or tried to save.
  String? get _localError {
    if (Categories.cleanName(_name.text) != null) return null;
    return _name.text.trim().isEmpty ? 'Enter a name' : 'Keep it to ${Categories.maxNameLength} characters';
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _serverError = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context, true);
    } on DuplicateCategoryError catch (e) {
      if (mounted) setState(() => _serverError = e.toString());
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _serverError = '${e.message}');
    } catch (_) {
      if (mounted) setState(() => _serverError = 'Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    setState(() => _touched = true);
    if (_localError != null) return;
    final e = _existing;
    _run(() => e == null ? widget.create(_name.text, _kind) : widget.update(e.copyWith(name: _name.text, kind: _kind)));
  }

  void _toggleArchive() {
    final e = _existing!;
    _run(() => widget.update(e.copyWith(archived: !e.archived)));
  }

  @override
  Widget build(BuildContext context) {
    final e = _existing;
    final error = _serverError ?? (_touched ? _localError : null);
    return AlertDialog(
      title: Text(e == null ? 'New category' : 'Edit category'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _name,
            autofocus: e == null,
            maxLength: Categories.maxNameLength,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            enabled: !_busy,
            decoration: InputDecoration(labelText: 'Name', hintText: 'e.g. Food & groceries', errorText: error),
            onChanged: (_) => setState(() {
              _touched = true;
              _serverError = null;
            }),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: AppSpace.sm),
          const Text('Counts as', style: AppText.label),
          const SizedBox(height: AppSpace.xs),
          SegmentedButton<Need>(
            segments: [for (final n in Need.values) ButtonSegment(value: n, label: Text(n.label))],
            selected: {_kind},
            onSelectionChanged: _busy ? null : (v) => setState(() => _kind = v.first),
            style: segmentedStyle,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            _kind == Need.need ? 'Needs: things you must pay for (rent, groceries, bills).' : 'Wants: nice to have (outings, shopping).',
            style: AppText.label,
          ),
          if (e != null) ...[
            const SizedBox(height: AppSpace.md),
            Text(
              e.archived
                  ? 'Archived: hidden from pickers. Unarchive to use it again.'
                  : 'Renaming keeps past entries and limits. Archive hides it from pickers; history stays.',
              style: AppText.label,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _toggleArchive,
                icon: Icon(e.archived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 20),
                label: Text(e.archived ? 'Unarchive' : 'Archive'),
              ),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : (e == null ? 'Create' : 'Save'))),
      ],
    );
  }
}

/// One-tap chips for [suggestions] (name, Need/Want). Tapping creates the category.
class CategorySuggestions extends StatelessWidget {
  final List<(String, Need)> suggestions;
  const CategorySuggestions(this.suggestions, {super.key});

  Future<void> _add(BuildContext context, String name, Need kind) async {
    final app = context.read<AppController>();
    try {
      await app.addCategory(name, kind);
      if (context.mounted) toast(context, 'Added $name');
    } on DuplicateCategoryError catch (e) {
      if (context.mounted) toast(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.xs,
        children: [
          for (final (name, kind) in suggestions)
            ActionChip(
              avatar: Icon(Icons.add, size: 18, color: kind.color),
              label: Text('$name · ${kind.label}'),
              tooltip: 'Create $name (${kind.label})',
              materialTapTargetSize: MaterialTapTargetSize.padded,
              backgroundColor: AppColors.surfaceHigh,
              side: const BorderSide(color: AppColors.outline),
              labelStyle: AppText.small.copyWith(color: AppColors.text),
              onPressed: () => _add(context, name, kind),
            ),
        ],
      );
}
