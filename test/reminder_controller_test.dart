import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/controllers/reminder_controller.dart';
import 'package:budget_tracker/core/format.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/reminder_scheduler.dart';
import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/entry.dart';
import 'package:budget_tracker/models/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

/// Lets un-awaited replans (triggered by AppController listeners) finish.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class Rig {
  final MemoryRepository repo;
  final FakeReminderScheduler fake;
  DateTime now;
  late final AppController app;
  late final ReminderController reminders;

  Rig({MemoryRepository? repo, FakeReminderScheduler? fake, DateTime? now})
      : repo = repo ?? MemoryRepository(),
        fake = fake ?? FakeReminderScheduler(),
        now = now ?? DateTime(2026, 12, 2, 8) {
    app = AppController(this.repo, clock: () => this.now);
    reminders = ReminderController(app, this.fake, clock: () => this.now);
  }

  Future<Rig> start() async {
    await app.load();
    await reminders.init();
    return this;
  }

  DateTime get today => dateOnly(now);
  List<PlannedReminder> logs() => fake.scheduled.where((r) => r.kind == ReminderKind.log).toList();
  bool hasEveningFor(DateTime day) => logs().any((r) => r.forDay == day);
}

Future<Rig> enabledRig({DateTime? now, MemoryRepository? repo}) async {
  final r = await Rig(now: now, repo: repo).start();
  expect(await r.reminders.setEnabled(true), isTrue);
  return r;
}

void main() {
  final wed = DateTime(2026, 12, 2);

  group('init', () {
    test('defaults when nothing is stored: off, 21:00, every day, nudge off, nothing scheduled', () async {
      final r = await Rig().start();
      final s = r.reminders.settings;
      expect(s.enabled, isFalse);
      expect(s.minuteOfDay, 21 * 60);
      expect(s.weekdays, {1, 2, 3, 4, 5, 6, 7});
      expect(s.missedNudge, isFalse);
      expect(r.reminders.planned, isEmpty);
      expect(r.reminders.next, isNull);
      expect(r.fake.scheduled, isEmpty);
      expect(r.reminders.batteryTipShown, isFalse);
    });

    test('loads stored settings from the repository and schedules them', () async {
      final repo = MemoryRepository();
      await repo.setInt(SettingKeys.reminderEnabled, 1);
      await repo.setInt(SettingKeys.reminderMinute, 20 * 60 + 30);
      await repo.setInt(SettingKeys.reminderDays, 0x1F); // Mon–Fri
      await repo.setInt(SettingKeys.reminderMissed, 1);
      await repo.setInt(SettingKeys.reminderBatteryTipShown, 1);
      final r = await Rig(repo: repo).start();
      final s = r.reminders.settings;
      expect(s.enabled, isTrue);
      expect(s.minuteOfDay, 20 * 60 + 30);
      expect(s.weekdays, {1, 2, 3, 4, 5});
      expect(s.missedNudge, isTrue);
      expect(r.reminders.batteryTipShown, isTrue);
      expect(r.reminders.permissionGranted, isTrue);
      expect(r.fake.replaceCalls, 1);
      expect(r.reminders.next!.at, DateTime(2026, 12, 2, 9)); // nudge for Tue 1 Dec
      expect(r.logs().first.at, DateTime(2026, 12, 2, 20, 30));
      expect(r.logs().every((x) => x.forDay.weekday <= 5), isTrue);
      expect(r.reminders.planned, r.fake.scheduled);
    });

    test('stored enabled but permission revoked → permissionGranted false, nothing scheduled', () async {
      final repo = MemoryRepository();
      await repo.setInt(SettingKeys.reminderEnabled, 1);
      final r = await Rig(repo: repo, fake: FakeReminderScheduler(permission: false)).start();
      expect(r.reminders.settings.enabled, isTrue);
      expect(r.reminders.permissionGranted, isFalse);
      expect(r.fake.scheduled, isEmpty);
      expect(r.reminders.planned, isEmpty);
    });
  });

  group('settings', () {
    test('enabling asks permission, persists and schedules 14 evening reminders from today', () async {
      final r = await enabledRig();
      expect(await r.repo.getInt(SettingKeys.reminderEnabled), 1);
      expect(r.reminders.permissionGranted, isTrue);
      expect(r.logs().length, 14);
      expect(r.reminders.next!.at, DateTime(2026, 12, 2, 21));
      expect(r.reminders.next!.payload, 'log:2026-12-02');
      expect(r.logs().last.body, 'Open the app to keep your daily reminders going.');
    });

    test('permission denied → stays off, permissionGranted false, returns false', () async {
      final r = await Rig(fake: FakeReminderScheduler(permission: false)).start();
      var notified = 0;
      r.reminders.addListener(() => notified++);
      expect(await r.reminders.setEnabled(true), isFalse);
      expect(r.reminders.settings.enabled, isFalse);
      expect(r.reminders.permissionGranted, isFalse);
      expect(await r.repo.getInt(SettingKeys.reminderEnabled), 0);
      expect(r.fake.scheduled, isEmpty);
      expect(notified, greaterThan(0));
    });

    test('permission granted on a later try → on', () async {
      final r = await Rig(fake: FakeReminderScheduler(permission: false)).start();
      expect(await r.reminders.setEnabled(true), isFalse);
      r.fake.permission = true;
      expect(await r.reminders.setEnabled(true), isTrue);
      expect(r.reminders.permissionGranted, isTrue);
      expect(r.fake.scheduled, isNotEmpty);
    });

    test('every setter persists and replans', () async {
      final r = await enabledRig();

      var calls = r.fake.replaceCalls;
      await r.reminders.setTime(20 * 60);
      expect(await r.repo.getInt(SettingKeys.reminderMinute), 20 * 60);
      expect(r.fake.replaceCalls, calls + 1);
      expect(r.logs().every((x) => x.at.hour == 20 && x.at.minute == 0), isTrue);

      calls = r.fake.replaceCalls;
      await r.reminders.setWeekdays({1, 2, 3, 4, 5});
      expect(await r.repo.getInt(SettingKeys.reminderDays), 0x1F);
      expect(r.fake.replaceCalls, calls + 1);
      expect(r.logs().every((x) => x.forDay.weekday <= 5), isTrue);

      calls = r.fake.replaceCalls;
      await r.reminders.setMissedNudge(true);
      expect(await r.repo.getInt(SettingKeys.reminderMissed), 1);
      expect(r.fake.replaceCalls, calls + 1);
      expect(r.fake.scheduled.any((x) => x.kind == ReminderKind.missed), isTrue);

      // A fresh controller on the same repo sees the same settings.
      final again = await Rig(repo: r.repo, now: r.now).start();
      expect(again.reminders.settings, r.reminders.settings);
    });

    test('setTime clamps; setWeekdays drops invalid days', () async {
      final r = await enabledRig();
      await r.reminders.setTime(-5);
      expect(r.reminders.settings.minuteOfDay, 0);
      await r.reminders.setTime(5000);
      expect(r.reminders.settings.minuteOfDay, 24 * 60 - 1);
      await r.reminders.setWeekdays({0, 1, 7, 8});
      expect(r.reminders.settings.weekdays, {1, 7});
      await r.reminders.setWeekdays({});
      expect(r.fake.scheduled, isEmpty);
    });

    test('disabling cancels all and persists', () async {
      final r = await enabledRig();
      await r.reminders.setMissedNudge(true);
      expect(r.fake.scheduled, isNotEmpty);
      expect(await r.reminders.setEnabled(false), isTrue);
      expect(r.fake.scheduled, isEmpty);
      expect(r.reminders.planned, isEmpty);
      expect(r.reminders.next, isNull);
      expect(await r.repo.getInt(SettingKeys.reminderEnabled), 0);
    });

    test('battery tip flag persists; openBatterySettings delegates', () async {
      final r = await Rig().start();
      await r.reminders.markBatteryTipShown();
      expect(r.reminders.batteryTipShown, isTrue);
      expect(await r.repo.getInt(SettingKeys.reminderBatteryTipShown), 1);
      expect(await r.reminders.openBatterySettings(), isTrue);
      expect(r.fake.batteryOpened, isTrue);
      final again = await Rig(repo: r.repo).start();
      expect(again.reminders.batteryTipShown, isTrue);
    });
  });

  group('replanning on data changes', () {
    test('saving a manual entry for today removes today\'s evening reminder', () async {
      final r = await enabledRig();
      expect(r.hasEveningFor(wed), isTrue);
      await r.app.saveEntries([exp(120, wed)], const []);
      await settle();
      expect(r.hasEveningFor(wed), isFalse);
      expect(r.hasEveningFor(DateTime(2026, 12, 3)), isTrue);
      expect(r.logs().length, 13);
    });

    test('marking today "no spend" removes it; unmarking brings it back', () async {
      final r = await enabledRig();
      await r.app.setNoSpend(wed, true);
      await settle();
      expect(r.hasEveningFor(wed), isFalse);
      await r.app.setNoSpend(wed, false);
      await settle();
      expect(r.hasEveningFor(wed), isTrue);
    });

    test('a bulk-split entry for today does NOT count as logged', () async {
      final r = await enabledRig();
      final batch = r.app.newBatchId();
      await r.app.saveBulk([
        Entry(kind: EntryKind.expense, amountPaise: rs(30), day: dayKey(wed), category: 'Rent', batchId: batch),
      ]);
      await settle();
      expect(r.hasEveningFor(wed), isTrue);
    });

    test('logging yesterday removes this morning\'s missed nudge', () async {
      final r = await enabledRig();
      await r.reminders.setMissedNudge(true);
      final tue = DateTime(2026, 12, 1);
      expect(r.fake.scheduled.any((x) => x.kind == ReminderKind.missed && x.forDay == tue), isTrue);
      await r.app.saveEntries([exp(50, tue)], const []);
      await settle();
      expect(r.fake.scheduled.any((x) => x.kind == ReminderKind.missed && x.forDay == tue), isFalse);
    });

    test('unchanged data does not call replaceAll again', () async {
      final r = await enabledRig();
      final calls = r.fake.replaceCalls;
      await r.app.load();
      await settle();
      await r.reminders.onResume();
      await r.reminders.replan();
      r.now = DateTime(2026, 12, 2, 22); // later the same day
      await r.reminders.onResume();
      expect(r.fake.replaceCalls, calls);
    });

    test('replanning never duplicates ids', () async {
      final r = await enabledRig();
      await r.reminders.setMissedNudge(true);
      await r.app.saveEntries([exp(1, wed)], const []);
      await settle();
      final ids = r.fake.scheduled.map((x) => x.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    test('evening body is personal (logged days this month)', () async {
      final r = await enabledRig();
      expect(r.logs().first.body, contains('days logged'));
      expect(r.logs().first.body, r.reminders.logBody);
    });

    test('onResume after the date changes produces a fresh plan', () async {
      final r = await enabledRig();
      final calls = r.fake.replaceCalls;
      r.now = DateTime(2026, 12, 3, 7);
      await r.reminders.onResume();
      expect(r.fake.replaceCalls, calls + 1);
      expect(r.reminders.next!.forDay, DateTime(2026, 12, 3));
      expect(r.logs().length, 14);
      expect(r.logs().last.forDay, DateTime(2026, 12, 16));
    });

    test('date change into a new month on resume still plans from the new today', () async {
      final r = await enabledRig(now: DateTime(2026, 12, 31, 22));
      expect(r.logs().first.forDay, DateTime(2027, 1, 1));
      r.now = DateTime(2027, 1, 1, 8);
      await r.reminders.onResume();
      expect(r.logs().first.forDay, DateTime(2027, 1, 1));
      expect(r.logs().last.forDay, DateTime(2027, 1, 14));
    });

    test('browsing to a past month does not bring back today\'s reminder', () async {
      final r = await enabledRig();
      await r.app.setNoSpend(wed, true);
      await settle();
      expect(r.hasEveningFor(wed), isFalse);
      final calls = r.fake.replaceCalls;
      await r.app.changeMonth(-1);
      await settle();
      expect(r.app.month, DateTime(2026, 11));
      expect(r.hasEveningFor(wed), isFalse);
      expect(r.fake.replaceCalls, calls);
      await r.app.changeMonth(1);
      await settle();
      expect(r.hasEveningFor(wed), isFalse);
    });

    test('changing settings while a past month is viewed keeps today logged', () async {
      final r = await enabledRig();
      await r.app.setNoSpend(wed, true);
      await r.app.changeMonth(-1);
      await settle();
      await r.reminders.setTime(20 * 60);
      expect(r.hasEveningFor(wed), isFalse);
      expect(r.logs().first.at, DateTime(2026, 12, 3, 20));
    });

    test('after dispose, data changes no longer replan', () async {
      final r = await enabledRig();
      final calls = r.fake.replaceCalls;
      r.reminders.dispose();
      await r.app.saveEntries([exp(1, wed)], const []);
      await settle();
      expect(r.fake.replaceCalls, calls);
    });
  });

  group('taps', () {
    test('tapped payload → openDay; unknown payload ignored', () async {
      final r = await Rig().start();
      final got = <DateTime>[];
      final sub = r.reminders.openDay.listen(got.add);
      r.fake.tap('log:2026-12-01');
      r.fake.tap('garbage');
      r.fake.tap('missed:2026-11-30');
      await settle();
      expect(got, [DateTime(2026, 12, 1), DateTime(2026, 11, 30)]);
      await sub.cancel();
    });

    test('launch payload → openDay (listener attached before init)', () async {
      final r = Rig(fake: FakeReminderScheduler(launch: 'log:2026-12-01'));
      final got = <DateTime>[];
      final sub = r.reminders.openDay.listen(got.add);
      await r.start();
      await settle();
      expect(got, [DateTime(2026, 12, 1)]);
      expect(r.fake.launch, isNull); // read once
      await sub.cancel();
    });

    test('a scheduled reminder\'s own payload opens its day', () async {
      final r = await enabledRig();
      final got = <DateTime>[];
      final sub = r.reminders.openDay.listen(got.add);
      r.fake.tap(r.reminders.next!.payload);
      await settle();
      expect(got, [wed]);
      await sub.cancel();
    });
  });
}
