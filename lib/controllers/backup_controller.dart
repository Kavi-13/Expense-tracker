import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/format.dart';
import '../data/backup_files.dart';
import '../data/repository.dart';
import '../models/backup.dart';
import 'app_controller.dart';

/// How the backup file leaves the phone.
enum BackupTarget { save, share }

/// What a picked backup file holds, shown before the user confirms a restore.
class RestorePreview {
  final BackupSnapshot snapshot;
  const RestorePreview(this.snapshot);

  int get entries => snapshot.entries.length;
  int get people => snapshot.people.length;
  int get categories => snapshot.categories.length;
  int get budgets => snapshot.budgetCount;
  DateTime get exportedAt => snapshot.exportedAt.toLocal();

  /// "5 Dec 2026, 9:30 pm"
  String get exportedLabel => DateFormat('d MMM yyyy, h:mm a').format(exportedAt).replaceAll('AM', 'am').replaceAll('PM', 'pm');

  /// "3 Jan 2026 – 24 Nov 2026", or null when the backup has no entries.
  String? get dateRange {
    final r = snapshot.dayRange;
    if (r == null) return null;
    final f = DateFormat('d MMM yyyy');
    return '${f.format(fromDayKey(r.$1))} – ${f.format(fromDayKey(r.$2))}';
  }
}

/// Backup & restore: writes the whole database to a JSON file the user keeps
/// (Drive, Files, WhatsApp to self) and replaces all data from such a file.
class BackupController extends ChangeNotifier {
  final AppController app;
  final BackupFiles files;
  final DateTime Function() clock;

  BackupController(this.app, this.files, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;

  static const nudgeAfterDays = 14;
  static const nudgeSnoozeDays = 7;

  /// When the last backup file was written, or null if never.
  DateTime? lastBackupAt;
  DateTime? _nudgeUntil;
  bool busy = false;

  BudgetRepository get _repo => app.repo;

  Future<void> init() async {
    lastBackupAt = _time(await _repo.getInt(SettingKeys.lastBackupAt));
    _nudgeUntil = _time(await _repo.getInt(SettingKeys.backupNudgeUntil));
    notifyListeners();
  }

  static DateTime? _time(int ms) => ms <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms);

  /// Whole days since the last backup (calendar days), or null if never backed up.
  int? get daysSinceBackup {
    final t = lastBackupAt;
    if (t == null) return null;
    return dateOnly(clock()).difference(dateOnly(t)).inDays.clamp(0, 1 << 30);
  }

  /// "Today", "Yesterday", "3 days ago" or "Never".
  String get lastBackupLabel => switch (daysSinceBackup) {
        null => 'Never',
        0 => 'Today',
        1 => 'Yesterday',
        final d => '$d days ago',
      };

  /// Home shows a small "back up your data" card: never backed up (and there is
  /// something to lose) or the last backup is older than [nudgeAfterDays], unless snoozed.
  bool get showNudge {
    final until = _nudgeUntil;
    if (until != null && clock().isBefore(until)) return false;
    final d = daysSinceBackup;
    if (d == null) return app.hasData && app.loadedEntries.isNotEmpty;
    return d > nudgeAfterDays;
  }

  Future<void> dismissNudge() async {
    _nudgeUntil = clock().add(const Duration(days: nudgeSnoozeDays));
    notifyListeners();
    await _repo.setInt(SettingKeys.backupNudgeUntil, _nudgeUntil!.millisecondsSinceEpoch);
  }

  /// budget-tracker-backup-2026-12-05.json
  String get fileName => 'budget-tracker-backup-${DateFormat('yyyy-MM-dd').format(clock())}.json';

  /// The backup file's text: every table except this phone's own settings.
  Future<String> backupJson() async {
    final all = await _repo.exportAll();
    final settings = Map.of(all.settings)..removeWhere((k, _) => SettingKeys.deviceLocal.contains(k));
    return BackupCodec.encode(all.copyWith(settings: settings, exportedAt: clock()));
  }

  /// Writes the backup and hands it to Android (save dialog or share sheet).
  /// Returns false if the user cancelled. Remembers the time on success.
  Future<bool> exportBackup({BackupTarget target = BackupTarget.save}) => _busy(() async {
        final json = await backupJson();
        final ok = await switch (target) {
          BackupTarget.save => files.save(fileName, json),
          BackupTarget.share => files.share(fileName, json),
        };
        if (ok) {
          lastBackupAt = clock();
          await _repo.setInt(SettingKeys.lastBackupAt, lastBackupAt!.millisecondsSinceEpoch);
        }
        return ok;
      });

  /// Lets the user pick a backup file and reads it. Null if cancelled.
  /// Throws [BackupError] (with a user-readable message) for a bad file.
  Future<RestorePreview?> pickRestore() => _busy(() async {
        final text = await files.pick();
        if (text == null) return null;
        return RestorePreview(BackupCodec.decode(text, maxSchema: dataSchemaVersion));
      });

  /// Replaces ALL data with the previewed backup (one transaction), keeping this
  /// phone's own settings (reminders, last backup time), then reloads the app.
  Future<void> restore(RestorePreview preview) => _busy(() async {
        final current = await _repo.exportAll();
        final local = {
          for (final e in current.settings.entries)
            if (SettingKeys.deviceLocal.contains(e.key)) e.key: e.value,
        };
        final incoming = Map.of(preview.snapshot.settings)..removeWhere((k, _) => SettingKeys.deviceLocal.contains(k));
        await _repo.importAll(preview.snapshot.copyWith(settings: {...incoming, ...local}));
        await app.loadPrefs();
        await app.load();
      });

  Future<T> _busy<T>(Future<T> Function() run) async {
    busy = true;
    notifyListeners();
    try {
      return await run();
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
