import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../models/bulk_split.dart';
import '../models/categories.dart';
import '../models/entry.dart';
import 'app_controller.dart';

/// Which days a bulk amount is spread over.
enum SplitRange { wholeMonth, fromDay }

/// Form state for the bulk-entry screen: "enter my monthly salary, spread it
/// over every day of the month". Always targets the month AppController is viewing.
class BulkEntryController extends ChangeNotifier {
  final AppController app;
  BulkEntryController(this.app);

  EntryKind kind = EntryKind.income; // income only in the UI for now
  String category = 'Salary';
  String amountText = '';
  SplitRange range = SplitRange.wholeMonth;
  int fromDay = 1;
  bool saving = false;
  bool _disposed = false;

  DateTime get month => app.month;
  int get daysInThisMonth => daysInMonth(month);
  /// Income sources the user has created; "Salary" is offered (and created on save) if missing.
  List<String> get categories {
    final names = app.activeMasterNames(kind == EntryKind.income ? MasterType.income : MasterType.expense);
    return names.contains(category) ? names : [category, ...names];
  }

  int? get amount => parsePaise(amountText);
  int get firstDay => range == SplitRange.wholeMonth ? 1 : fromDay.clamp(1, daysInThisMonth);
  int get dayCount => daysInThisMonth - firstDay + 1;

  /// Null when the form is OK; a short message otherwise.
  String? get error {
    final a = amount;
    if (amountText.trim().isEmpty) return null; // nothing typed yet: no nagging
    if (a == null) return 'Enter an amount';
    if (a < dayCount) return 'Too small to split over $dayCount days';
    return null;
  }

  bool get canSave => !saving && amount != null && error == null;

  /// Per-day amounts for the preview ("₹945 × 30 days"). Empty until valid.
  List<int> get preview => amount != null && error == null ? BulkSplit.amounts(amount!, dayCount) : const [];

  /// "₹945 × 30 days" or "₹933.34 × 10 days + ₹933.33 × 20 days".
  String get previewText {
    final p = preview;
    if (p.isEmpty) return '';
    final hi = p.first, lo = p.last;
    if (hi == lo) return '${inr(hi)} × ${p.length} days';
    final nHi = p.where((v) => v == hi).length;
    return '${inr(hi)} × $nHi days + ${inr(lo)} × ${p.length - nHi} days';
  }

  String get rangeText {
    final m = monthShort.format(month);
    return '$firstDay–$daysInThisMonth $m';
  }

  /// Existing splits in this month with the same kind + category (saving replaces them).
  List<Batch> get sameBatches =>
      app.batchesInMonth.where((b) => b.kind == kind && b.category == category).toList();

  void setCategory(String c) => _set(() => category = c);
  void setAmount(String t) => _set(() => amountText = t);
  void setRange(SplitRange r) => _set(() => range = r);
  void setFromDay(int d) => _set(() => fromDay = d.clamp(1, daysInThisMonth));

  /// Saves the split (replacing [sameBatches]). Returns the number of entries, or null if invalid.
  Future<int?> save() async {
    if (!canSave) return null;
    final master = await app.ensureMaster(kind == EntryKind.income ? MasterType.income : MasterType.expense, category);
    if (_disposed) return null;
    category = master.name; // link to the record's spelling ("salary" vs "Salary")
    final entries = BulkSplit.entries(
      totalPaise: amount!,
      month: month,
      kind: kind,
      category: category,
      batchId: app.newBatchId(),
      fromDay: firstDay,
    );
    _set(() => saving = true);
    try {
      await app.saveBulk(entries, replace: [for (final b in sameBatches) b.id]);
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
    _set(() => amountText = '');
    return entries.length;
  }

  Future<int> deleteBatch(int id) => app.deleteBatch(id);

  void _set(void Function() f) {
    f();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
