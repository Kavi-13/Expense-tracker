// Spec Part 2.2 helpers (median, MAD, avg) and Part 4.4 hysteresis (band()).
import 'package:budget_tracker/models/mindset/metrics.dart';
import 'package:budget_tracker/models/mindset/stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stats', () {
    test('median: middle value, mean of the two middles when even, unsorted input', () {
      expect(Stats.median([5, 1, 3]), 3);
      expect(Stats.median([4, 1, 3, 2]), 2.5);
      expect(Stats.median([7]), 7);
      expect(Stats.median(<int>[]), 0);
      final xs = [3, 1, 2];
      Stats.median(xs);
      expect(xs, [3, 1, 2], reason: 'median must not sort the caller\'s list');
    });

    test('MAD = median(|x − median|)', () {
      // median 2; deviations 1,1,0,0,2,4,7 → median 1
      expect(Stats.mad([1, 1, 2, 2, 4, 6, 9]), 1);
      expect(Stats.mad([5, 5, 5, 5]), 0);
      expect(Stats.mad([100, 300, 100, 300]), 100);
    });

    test('avg of paise rounds half-up; empty is 0', () {
      expect(Stats.avg([1, 2]), 2); // 1.5 → 2
      expect(Stats.avg([1, 1, 2]), 1); // 1.33 → 1
      expect(Stats.avg([2, 3, 3]), 3); // 2.67 → 3
      expect(Stats.avg([]), 0);
    });

    test('stdev (population) and CV in basis points; CV null when mean is 0', () {
      expect(Stats.stdev([2, 4, 4, 4, 5, 5, 7, 9]), 2);
      expect(Stats.cv([2, 4, 4, 4, 5, 5, 7, 9]), 0.4);
      expect(Stats.cv([10, 10, 10]), 0);
      expect(Stats.cv([0, 0]), isNull);
      expect(Stats.cv([1, 2]), 0.3333); // 0.5/1.5 rounded to bp
    });

    test('bp rounds to whole basis points; ratio is null for b == 0', () {
      expect(Stats.bp(0.123456), 0.1235);
      expect(Stats.bp(0.09995), 0.1); // 999.5 bp → 1000 bp
      expect(Stats.ratio(1, 3), 0.3333);
      expect(Stats.ratio(1, 0), isNull);
      expect(Stats.clamp01(-1), 0);
      expect(Stats.clamp01(2), 1);
      expect(Stats.clamp01(0.4), 0.4);
    });
  });

  group('band() hysteresis (Part 4.4)', () {
    const edges = [1.0, 3.0, 6.0];

    test('without a previous level, edges are inclusive lower bounds', () {
      expect(MindsetMetrics.band(0.99, edges), 0);
      expect(MindsetMetrics.band(1.0, edges), 1);
      expect(MindsetMetrics.band(2.99, edges), 1);
      expect(MindsetMetrics.band(3.0, edges), 2);
      expect(MindsetMetrics.band(6.0, edges), 3);
      expect(MindsetMetrics.band(100, edges), 3);
    });

    test('same raw band as before → unchanged', () {
      expect(MindsetMetrics.band(2, edges, previous: 1, margin: 0.5), 1);
    });

    test('moving up needs the margin above the edge', () {
      expect(MindsetMetrics.band(3.0, edges, previous: 1, margin: 0.5), 1);
      expect(MindsetMetrics.band(3.49, edges, previous: 1, margin: 0.5), 1);
      expect(MindsetMetrics.band(3.5, edges, previous: 1, margin: 0.5), 2);
    });

    test('moving down needs the margin below the edge', () {
      expect(MindsetMetrics.band(2.99, edges, previous: 2, margin: 0.5), 2);
      expect(MindsetMetrics.band(2.5, edges, previous: 2, margin: 0.5), 2);
      expect(MindsetMetrics.band(2.49, edges, previous: 2, margin: 0.5), 1);
    });

    test('large jumps cross several bands at once', () {
      expect(MindsetMetrics.band(10, edges, previous: 0, margin: 0.5), 3);
      expect(MindsetMetrics.band(0, edges, previous: 3, margin: 0.5), 0);
      // up from 0 to just past 3 + margin → 2; 6.4 is not past 6 + 0.5
      expect(MindsetMetrics.band(6.4, edges, previous: 0, margin: 0.5), 2);
      // down from 3: 0.6 is not below 1 − 0.5, so stays at 1
      expect(MindsetMetrics.band(0.6, edges, previous: 3, margin: 0.5), 1);
    });
  });
}
