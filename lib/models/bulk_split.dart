import '../core/format.dart';
import 'entry.dart';

/// Splits one monthly amount into equal daily entries, exact to the paisa.
/// ₹28,350 over 30 days → ₹945 every day. ₹28,000 over 30 days → 10 days of
/// ₹933.34 and 20 days of ₹933.33 (the extra paise go to the first days).
class BulkSplit {
  BulkSplit._();

  /// Per-day amounts for [days] days that add up to exactly [totalPaise].
  static List<int> amounts(int totalPaise, int days) {
    if (days <= 0) throw ArgumentError.value(days, 'days', 'must be > 0');
    if (totalPaise < days) throw ArgumentError('₹${totalPaise / 100} is too small to split over $days days');
    final base = totalPaise ~/ days;
    final extra = totalPaise % days;
    return [for (var i = 0; i < days; i++) base + (i < extra ? 1 : 0)];
  }

  /// Entries for every day from [fromDay] to [toDay] (day-of-month, inclusive) of [month].
  static List<Entry> entries({
    required int totalPaise,
    required DateTime month,
    required EntryKind kind,
    required String category,
    required int batchId,
    int fromDay = 1,
    int? toDay,
  }) {
    final last = toDay ?? daysInMonth(month);
    if (fromDay < 1 || last > daysInMonth(month) || fromDay > last) {
      throw ArgumentError('Day range $fromDay–$last is outside ${monthTitle.format(month)}');
    }
    final per = amounts(totalPaise, last - fromDay + 1);
    return [
      for (var i = 0; i < per.length; i++)
        Entry(
          kind: kind,
          amountPaise: per[i],
          day: dayKey(DateTime(month.year, month.month, fromDay + i)),
          category: category,
          batchId: batchId,
          note: 'Monthly split',
        ),
    ];
  }
}

/// One saved bulk split, summarised from its entries.
class Batch {
  final int id;
  final EntryKind kind;
  final String category;
  final int total;
  final int days;
  final int firstDay; // day key
  final int lastDay; // day key
  const Batch(this.id, this.kind, this.category, this.total, this.days, this.firstDay, this.lastDay);

  int get perDay => days == 0 ? 0 : total ~/ days;

  /// Groups bulk entries by batch, newest batch first.
  static List<Batch> from(Iterable<Entry> entries) {
    final groups = <int, List<Entry>>{};
    for (final e in entries.where((e) => e.isBulk)) {
      groups.putIfAbsent(e.batchId!, () => []).add(e);
    }
    final out = [
      for (final g in groups.entries)
        Batch(
          g.key,
          g.value.first.kind,
          g.value.first.category ?? 'Other',
          g.value.fold(0, (a, e) => a + e.amountPaise),
          g.value.length,
          g.value.map((e) => e.day).reduce((a, b) => a < b ? a : b),
          g.value.map((e) => e.day).reduce((a, b) => a > b ? a : b),
        ),
    ]..sort((a, b) => b.id.compareTo(a.id));
    return out;
  }
}
