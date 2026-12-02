import 'dart:math' as math;

/// Small deterministic statistics helpers for the mindset metrics (spec §2.2).
/// Money stays in integer paise; ratios are rounded to whole basis points with
/// [bp] before any threshold test so results match across devices.
class Stats {
  Stats._();

  /// Ratio rounded to whole basis points (0.123456 → 0.1235).
  static double bp(num x) => (x * 10000).round() / 10000;

  /// Ratio a / b rounded to basis points; null when b == 0.
  static double? ratio(num a, num b) => b == 0 ? null : bp(a / b);

  static int sum(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);

  /// Average of paise values, rounded half-up (spec: integer division, round half-up).
  static int avg(List<int> xs) => xs.isEmpty ? 0 : (sum(xs) / xs.length).round();

  static double mean(List<num> xs) => xs.isEmpty ? 0 : xs.fold<double>(0, (a, b) => a + b) / xs.length;

  /// Middle value; mean of the two middles when even. 0 for an empty list.
  static double median(List<num> xs) {
    if (xs.isEmpty) return 0;
    final s = [...xs]..sort();
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m].toDouble() : (s[m - 1] + s[m]) / 2;
  }

  /// Median absolute deviation.
  static double mad(List<num> xs) {
    final med = median(xs);
    return median([for (final x in xs) (x - med).abs()]);
  }

  /// Population standard deviation.
  static double stdev(List<num> xs) {
    if (xs.isEmpty) return 0;
    final m = mean(xs);
    return math.sqrt(xs.fold<double>(0, (a, x) => a + (x - m) * (x - m)) / xs.length);
  }

  /// Coefficient of variation (stdev / mean), in basis points; null when the mean is 0.
  static double? cv(List<num> xs) {
    final m = mean(xs);
    return m == 0 ? null : bp(stdev(xs) / m);
  }

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
}
