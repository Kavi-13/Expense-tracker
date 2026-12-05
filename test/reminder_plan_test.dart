import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/models/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

const on = ReminderSettings(enabled: true);
bool none(DateTime _) => false;

List<PlannedReminder> plan(DateTime now, {ReminderSettings s = on, bool Function(DateTime)? logged, String? body}) =>
    body == null
        ? ReminderPlanner.plan(now: now, settings: s, isLogged: logged ?? none)
        : ReminderPlanner.plan(now: now, settings: s, isLogged: logged ?? none, logBody: body);

List<PlannedReminder> logs(List<PlannedReminder> p) => p.where((r) => r.kind == ReminderKind.log).toList();
List<PlannedReminder> nudges(List<PlannedReminder> p) => p.where((r) => r.kind == ReminderKind.missed).toList();

const keepAlive = 'Open the app to keep your daily reminders going.';

void main() {
  // Wed 2 Dec 2026.
  final wed = DateTime(2026, 12, 2);
  assert(wed.weekday == DateTime.wednesday);

  group('ReminderSettings', () {
    test('defaults: off, 21:00, every day, no missed nudge, nudge at 09:00', () {
      const s = ReminderSettings();
      expect(s.enabled, isFalse);
      expect(s.minuteOfDay, 21 * 60);
      expect(s.weekdays, {1, 2, 3, 4, 5, 6, 7});
      expect(s.missedNudge, isFalse);
      expect(s.nudgeMinuteOfDay, 9 * 60);
    });

    test('weekdayMask round trips for every subset', () {
      for (var mask = 0; mask < 128; mask++) {
        final days = ReminderSettings.weekdaysFromMask(mask);
        expect(ReminderSettings(weekdays: days).weekdayMask, mask);
      }
      expect(const ReminderSettings().weekdayMask, 0x7F);
      expect(const ReminderSettings(weekdays: {1}).weekdayMask, 1);
      expect(const ReminderSettings(weekdays: {7}).weekdayMask, 64);
    });

    test('equality ignores set order; copyWith keeps other fields', () {
      expect(const ReminderSettings(weekdays: {1, 3}), ReminderSettings(weekdays: {3, 1}));
      expect(const ReminderSettings(weekdays: {1, 3}).hashCode, ReminderSettings(weekdays: {3, 1}).hashCode);
      final s = on.copyWith(minuteOfDay: 600);
      expect(s.enabled, isTrue);
      expect(s.minuteOfDay, 600);
      expect(s, isNot(on));
    });
  });

  group('payload / dayOf', () {
    test('round trips for both kinds, incl. padding and year boundary', () {
      for (final d in [DateTime(2026, 1, 5), DateTime(2026, 12, 31), DateTime(2027, 1, 1)]) {
        for (final k in ReminderKind.values) {
          final r = PlannedReminder(1, k, d, d, 't', 'b');
          expect(PlannedReminder.dayOf(r.payload), d);
        }
      }
      expect(PlannedReminder(1, ReminderKind.log, wed, DateTime(2026, 1, 5), '', '').payload, 'log:2026-01-05');
      expect(PlannedReminder(1, ReminderKind.missed, wed, wed, '', '').payload, 'missed:2026-12-02');
    });

    test('invalid payloads give null', () {
      for (final p in [null, '', 'log:', 'log:2026-1-5', 'other:2026-12-02', 'log:2026-12-02x', ' log:2026-12-02', 'LOG:2026-12-02']) {
        expect(PlannedReminder.dayOf(p), isNull, reason: '$p');
      }
    });
  });

  group('ReminderPlanner evening reminders', () {
    test('disabled or no weekdays → empty', () {
      expect(plan(wed, s: const ReminderSettings()), isEmpty);
      expect(plan(wed, s: on.copyWith(weekdays: {})), isEmpty);
      expect(plan(wed, s: on.copyWith(weekdays: {}, missedNudge: true)), isEmpty);
    });

    test('before 21:00 on day 1: today included, 14 reminders, horizon exactly 14 days', () {
      final p = plan(DateTime(2026, 12, 2, 20, 59));
      expect(p.length, 14);
      expect(p.first.at, DateTime(2026, 12, 2, 21));
      expect(p.first.forDay, wed);
      expect(p.last.at, DateTime(2026, 12, 15, 21));
      expect(p.every((r) => r.kind == ReminderKind.log), isTrue);
    });

    test('at or after 21:00 on day 1: today skipped', () {
      for (final now in [DateTime(2026, 12, 2, 21), DateTime(2026, 12, 2, 23, 30)]) {
        final p = plan(now);
        expect(p.length, 13);
        expect(p.first.forDay, DateTime(2026, 12, 3));
        expect(p.last.forDay, DateTime(2026, 12, 15)); // horizon not extended
      }
    });

    test('custom time is used; local wall-clock time on every day', () {
      final p = plan(DateTime(2026, 12, 2, 6), s: on.copyWith(minuteOfDay: 7 * 60 + 45));
      expect(p.length, 14);
      for (final r in p) {
        expect(r.at.isUtc, isFalse);
        expect((r.at.hour, r.at.minute, r.at.second), (7, 45, 0));
        expect(dateOnly(r.at), r.forDay);
      }
    });

    test('weekdays only → no Saturday or Sunday', () {
      final p = plan(DateTime(2026, 12, 2, 8), s: on.copyWith(weekdays: {1, 2, 3, 4, 5}));
      expect(p.length, 10);
      expect(p.every((r) => r.forDay.weekday <= 5), isTrue);
    });

    test('single weekday subset', () {
      final p = plan(DateTime(2026, 12, 2, 8), s: on.copyWith(weekdays: {DateTime.saturday}));
      expect(p.map((r) => r.forDay), [DateTime(2026, 12, 5), DateTime(2026, 12, 12)]);
    });

    test('today logged → today skipped, other days kept', () {
      final p = plan(DateTime(2026, 12, 2, 8), logged: (d) => d == wed);
      expect(p.length, 13);
      expect(p.any((r) => r.forDay == wed), isFalse);
    });

    test('Dec 31 → January across the year boundary', () {
      final p = plan(DateTime(2026, 12, 31, 10));
      expect(p.length, 14);
      expect(p.map((r) => r.forDay).toList(), [for (var i = 0; i < 14; i++) DateTime(2026, 12, 31 + i)]);
      expect(p[1].forDay, DateTime(2027, 1, 1));
      expect(p.last.forDay, DateTime(2027, 1, 13));
      // Month boundary (Feb, non-leap year).
      final f = plan(DateTime(2027, 2, 27, 10));
      expect(f[2].forDay, DateTime(2027, 3, 1));
    });

    test('keep-alive body only on the last evening reminder', () {
      final p = plan(DateTime(2026, 12, 2, 8), body: 'Safe to spend ₹500/day');
      expect(p.last.body, keepAlive);
      expect(p.take(13).every((r) => r.body == 'Safe to spend ₹500/day'), isTrue);
      expect(p.every((r) => r.title == "Log today's spends"), isTrue);
    });

    test('keep-alive is on the last LOG reminder even when nudges come later', () {
      final p = plan(DateTime(2026, 12, 2, 8), s: on.copyWith(missedNudge: true));
      final l = logs(p);
      expect(l.last.body, keepAlive);
      expect(l.where((r) => r.body == keepAlive).length, 1);
      expect(nudges(p).any((r) => r.body == keepAlive), isFalse);
    });

    test('single reminder keeps the personal body (documented: keep-alive only when > 1)', () {
      // Saturday-only, planned on Sat after 21:00 → only next Saturday remains.
      final p = plan(DateTime(2026, 12, 5, 22), s: on.copyWith(weekdays: {6}), body: 'personal');
      expect(p.length, 1);
      expect(p.single.body, 'personal');
    });

    test('ids stable per kind+day across replans and unique', () {
      final a = plan(DateTime(2026, 12, 2, 8), s: on.copyWith(missedNudge: true));
      final b = plan(DateTime(2026, 12, 3, 8), s: on.copyWith(missedNudge: true));
      final byKey = {for (final r in a) '${r.kind}${r.forDay}': r.id};
      for (final r in b) {
        final k = '${r.kind}${r.forDay}';
        if (byKey.containsKey(k)) expect(r.id, byKey[k]);
      }
      expect(a.map((r) => r.id).toSet().length, a.length);
      expect(ReminderPlanner.idFor(ReminderKind.log, wed), isNot(ReminderPlanner.idFor(ReminderKind.missed, wed)));
      expect(ReminderPlanner.idFor(ReminderKind.log, DateTime(2026, 12, 2, 23)), ReminderPlanner.idFor(ReminderKind.log, wed));
      // Fits a 32-bit Android notification id.
      expect(a.every((r) => r.id > 0 && r.id < 0x7FFFFFFF), isTrue);
    });

    test('pure: same inputs → same plan', () {
      final now = DateTime(2026, 12, 2, 8);
      expect(plan(now).map((r) => '${r.id}${r.at}${r.body}'), plan(now).map((r) => '${r.id}${r.at}${r.body}'));
    });
  });

  group('ReminderPlanner missed nudges', () {
    final s = on.copyWith(missedNudge: true);

    test('off by default → none', () {
      expect(nudges(plan(DateTime(2026, 12, 2, 8))), isEmpty);
    });

    test('09:00 next morning for yesterday, payload missed:<yesterday>', () {
      final p = nudges(plan(DateTime(2026, 12, 2, 10), s: s));
      expect(p.first.at, DateTime(2026, 12, 3, 9));
      expect(p.first.forDay, wed);
      expect(p.first.payload, 'missed:2026-12-02');
      expect(p.first.title, contains('Wed, 2 Dec'));
      expect(p.every((r) => r.at.hour == 9 && r.at.minute == 0), isTrue);
      expect(p.every((r) => dateOnly(r.at) == r.forDay.add(const Duration(days: 1))), isTrue);
      expect(p.length, 14);
      expect(p.last.at, DateTime(2026, 12, 16, 9));
    });

    test('this morning before 09:00: nudge for yesterday (not logged) is kept', () {
      final p = nudges(plan(DateTime(2026, 12, 2, 8), s: s));
      expect(p.first.at, DateTime(2026, 12, 2, 9));
      expect(p.first.forDay, DateTime(2026, 12, 1));
    });

    test('this morning before 09:00 but yesterday logged → no nudge for it', () {
      final p = nudges(plan(DateTime(2026, 12, 2, 8), s: s, logged: (d) => d == DateTime(2026, 12, 1)));
      expect(p.any((r) => r.forDay == DateTime(2026, 12, 1)), isFalse);
    });

    test('yesterday logged → none for that day', () {
      final p = nudges(plan(DateTime(2026, 12, 2, 10), s: s, logged: (d) => d == wed));
      expect(p.any((r) => r.forDay == wed), isFalse);
      expect(p.first.forDay, DateTime(2026, 12, 3));
    });

    test('yesterday not a selected weekday → none (weekdays only: no Sat/Sun nudges)', () {
      final p = nudges(plan(DateTime(2026, 12, 2, 10), s: s.copyWith(weekdays: {1, 2, 3, 4, 5})));
      expect(p.every((r) => r.forDay.weekday <= 5), isTrue);
      // Sunday morning would be for Saturday, Monday morning for Sunday.
      expect(p.any((r) => r.at.weekday == DateTime.sunday || r.at.weekday == DateTime.monday), isFalse);
      expect(p.any((r) => r.at.weekday == DateTime.saturday), isTrue); // for Friday
      expect(p.length, 10);
    });

    test('combined plan sorted by time, ids unique', () {
      final p = plan(DateTime(2026, 12, 2, 8), s: s);
      for (var i = 1; i < p.length; i++) {
        expect(p[i].at.isBefore(p[i - 1].at), isFalse);
      }
      expect(p.map((r) => r.id).toSet().length, p.length);
      expect(logs(p).length, 14);
    });

    test('nudges cross Dec 31 → Jan 1', () {
      final p = nudges(plan(DateTime(2026, 12, 31, 10), s: s));
      expect(p.first.at, DateTime(2027, 1, 1, 9));
      expect(p.first.forDay, DateTime(2026, 12, 31));
      expect(p.first.payload, 'missed:2026-12-31');
    });
  });
}
