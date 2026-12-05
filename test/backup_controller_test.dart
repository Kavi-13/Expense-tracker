import 'dart:convert';

import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/controllers/backup_controller.dart';
import 'package:budget_tracker/data/backup_files.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/repository.dart';
import 'package:budget_tracker/models/backup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/backup_fixtures.dart';

void main() {
  late DateTime now;
  late FakeBackupFiles files;

  Future<(AppController, BackupController)> make(MemoryRepository repo) async {
    final app = AppController(repo, clock: () => now);
    await app.load();
    final b = BackupController(app, files, clock: () => now);
    await b.init();
    return (app, b);
  }

  setUp(() {
    now = DateTime(2026, 12, 5, 21, 30);
    files = FakeBackupFiles();
  });

  test('download writes a dated, decodable file and remembers the time', () async {
    final repo = MemoryRepository();
    await seedBackupData(repo);
    final (_, b) = await make(repo);
    expect(b.lastBackupLabel, 'Never');
    expect(b.daysSinceBackup, isNull);
    expect(await b.exportBackup(), isTrue);
    expect(files.saved.keys.single, 'budget-tracker-backup-2026-12-05.json');
    final snap = BackupCodec.decode(files.saved.values.single, maxSchema: dataSchemaVersion);
    expect(snap.entries.length, (await repo.exportAll()).entries.length);
    expect(b.daysSinceBackup, 0);
    expect(b.lastBackupLabel, 'Today');
    now = now.add(const Duration(days: 3));
    expect(b.lastBackupLabel, '3 days ago');
  });

  test('share goes to the share sheet', () async {
    final (_, b) = await make(MemoryRepository());
    expect(await b.exportBackup(target: BackupTarget.share), isTrue);
    expect(files.shared, hasLength(1));
    expect(files.saved, isEmpty);
  });

  test('cancelled save does not count as a backup', () async {
    final (_, b) = await make(MemoryRepository());
    files.cancel = true;
    expect(await b.exportBackup(), isFalse);
    expect(b.lastBackupAt, isNull);
  });

  test('phone-only settings are left out of the file', () async {
    final repo = MemoryRepository();
    await repo.setInt(SettingKeys.reminderEnabled, 1);
    await repo.setInt(SettingKeys.payday, 5);
    final (_, b) = await make(repo);
    await b.exportBackup();
    await b.exportBackup(); // lastBackupAt now stored
    final settings = (jsonDecode(files.saved.values.single) as Map)['data']['settings'] as Map;
    expect(settings.keys, contains(SettingKeys.payday));
    expect(settings.keys, isNot(contains(SettingKeys.reminderEnabled)));
    expect(settings.keys, isNot(contains(SettingKeys.lastBackupAt)));
  });

  test('restore: preview counts, then replace all data and reload; phone settings kept', () async {
    final source = MemoryRepository();
    await seedBackupData(source);
    final (_, sb) = await make(source);
    await sb.exportBackup();
    final json = files.saved.values.single;

    final target = MemoryRepository();
    await target.saveEntries([], newPeople: []);
    await target.setInt(SettingKeys.reminderEnabled, 1);
    await target.setInt(SettingKeys.payday, 28);
    final (app, b) = await make(target);
    files.picked = json;
    final preview = (await b.pickRestore())!;
    final want = await source.exportAll();
    expect(preview.entries, want.entries.length);
    expect(preview.people, 2);
    expect(preview.categories, want.categories.length);
    expect(preview.dateRange, contains('2026'));
    expect(preview.exportedLabel, '5 Dec 2026, 9:30 pm');

    await b.restore(preview);
    final got = await target.exportAll();
    expect(got.entries.length, want.entries.length);
    expect(await target.getInt(SettingKeys.payday), 7, reason: 'from the backup');
    expect(await target.getInt(SettingKeys.reminderEnabled), 1, reason: "this phone's reminder setting kept");
    expect(await target.getInt(SettingKeys.lastBackupAt), 0, reason: 'restoring is not a backup');
    expect(app.people.length, 2, reason: 'app reloaded');
    expect(app.themePref, ThemePref.dark, reason: 'appearance re-read from the restored settings');
  });

  test('pick cancelled → null; bad file → BackupError and nothing changes', () async {
    final repo = MemoryRepository();
    await seedBackupData(repo);
    final before = (await repo.exportAll()).entries.length;
    final (_, b) = await make(repo);
    files.cancel = true;
    expect(await b.pickRestore(), isNull);
    files
      ..cancel = false
      ..picked = '{"app":"something_else"}';
    await expectLater(b.pickRestore(), throwsA(isA<BackupError>()));
    expect(b.busy, isFalse);
    expect((await repo.exportAll()).entries.length, before);
  });

  group('Home nudge', () {
    test('shown when never backed up and there is data; hidden for an empty app', () async {
      final (_, empty) = await make(MemoryRepository());
      expect(empty.showNudge, isFalse);
      final repo = MemoryRepository();
      await seedBackupData(repo);
      now = DateTime(2026, 11, 24);
      final (_, b) = await make(repo);
      expect(b.showNudge, isTrue);
    });

    test('hidden after a backup, back after 14 days', () async {
      final repo = MemoryRepository();
      await seedBackupData(repo);
      now = DateTime(2026, 11, 24);
      final (_, b) = await make(repo);
      await b.exportBackup();
      expect(b.showNudge, isFalse);
      now = now.add(const Duration(days: 14));
      expect(b.showNudge, isFalse);
      now = now.add(const Duration(days: 1));
      expect(b.showNudge, isTrue);
    });

    test('"Later" hides it for 7 days, also after a restart', () async {
      final repo = MemoryRepository();
      await seedBackupData(repo);
      now = DateTime(2026, 11, 24);
      final (_, b) = await make(repo);
      await b.dismissNudge();
      expect(b.showNudge, isFalse);
      now = now.add(const Duration(days: 6));
      final (_, again) = await make(repo);
      expect(again.showNudge, isFalse);
      now = now.add(const Duration(days: 1));
      expect(again.showNudge, isTrue);
    });
  });
}
