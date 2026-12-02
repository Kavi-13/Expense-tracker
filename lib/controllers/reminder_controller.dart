import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../data/reminder_scheduler.dart';
import '../data/repository.dart';
import '../models/reminder_plan.dart';
import 'app_controller.dart';

/// Daily reminder state + scheduling rules. Views read [settings] and call the setters;
/// the controller keeps the phone's scheduled notifications in sync with the data:
/// whenever today becomes logged (or settings change) it replans.
class ReminderController extends ChangeNotifier {
  final AppController app;
  final ReminderScheduler scheduler;
  final DateTime Function() clock;

  ReminderController(this.app, this.scheduler, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;

  ReminderSettings settings = const ReminderSettings();

  /// False when the user enabled reminders but Android denied notification permission.
  bool permissionGranted = true;

  /// Whether the one-time "allow in battery settings" tip was already shown.
  bool batteryTipShown = false;

  /// Planned reminders last sent to the scheduler (for the Settings preview line).
  List<PlannedReminder> planned = const [];

  String? _signature;
  bool _loaded = false;
  bool _disposed = false;

  /// Day a tapped notification asked to open (consumed by the app shell).
  final _open = StreamController<DateTime>.broadcast();
  Stream<DateTime> get openDay => _open.stream;
  StreamSubscription<String>? _tapSub;

  // ---------------------------------------------------------------- lifecycle

  /// Loads saved settings, wires taps, and replans. Call once at startup.
  Future<void> init() async {
    await scheduler.init();
    final r = app.repo;
    settings = ReminderSettings(
      enabled: await r.getInt(SettingKeys.reminderEnabled) == 1,
      minuteOfDay: await r.getInt(SettingKeys.reminderMinute, fallback: 21 * 60),
      weekdays: ReminderSettings.weekdaysFromMask(await r.getInt(SettingKeys.reminderDays, fallback: 0x7F)),
      missedNudge: await r.getInt(SettingKeys.reminderMissed) == 1,
    );
    batteryTipShown = await r.getInt(SettingKeys.reminderBatteryTipShown) == 1;
    if (settings.enabled) permissionGranted = await scheduler.hasPermission();
    _loaded = true;
    _tapSub = scheduler.taps.listen(_onTap);
    final launch = await scheduler.launchPayload();
    if (launch != null) _onTap(launch);
    app.addListener(_onAppChanged);
    await replan(force: true);
    _notify();
  }

  void _onTap(String payload) {
    final d = PlannedReminder.dayOf(payload);
    if (d != null && !_disposed) _open.add(d);
  }

  void _onAppChanged() {
    if (!app.loading && app.hasData) replan();
  }

  /// Call when the app returns to the foreground (date may have changed).
  Future<void> onResume() => replan();

  // ---------------------------------------------------------------- settings

  /// Turning on asks for notification permission. Returns false if it was denied
  /// (reminders stay off).
  Future<bool> setEnabled(bool on) async {
    if (on) {
      final ok = await scheduler.requestPermission();
      permissionGranted = ok;
      if (!ok) {
        _notify();
        return false;
      }
    }
    await _save(settings.copyWith(enabled: on));
    return true;
  }

  Future<void> setTime(int minuteOfDay) => _save(settings.copyWith(minuteOfDay: minuteOfDay.clamp(0, 24 * 60 - 1)));

  Future<void> setWeekdays(Set<int> days) => _save(settings.copyWith(weekdays: {...days.where((d) => d >= 1 && d <= 7)}));

  Future<void> setMissedNudge(bool on) => _save(settings.copyWith(missedNudge: on));

  Future<void> markBatteryTipShown() async {
    batteryTipShown = true;
    await app.repo.setInt(SettingKeys.reminderBatteryTipShown, 1);
    _notify();
  }

  Future<bool> openBatterySettings() => scheduler.openBatterySettings();

  Future<void> _save(ReminderSettings s) async {
    settings = s;
    final r = app.repo;
    await r.setInt(SettingKeys.reminderEnabled, s.enabled ? 1 : 0);
    await r.setInt(SettingKeys.reminderMinute, s.minuteOfDay);
    await r.setInt(SettingKeys.reminderDays, s.weekdayMask);
    await r.setInt(SettingKeys.reminderMissed, s.missedNudge ? 1 : 0);
    await replan(force: true);
    _notify();
  }

  // ---------------------------------------------------------------- planning

  /// The evening message: personal, computed now (may be up to a day old when shown).
  String get logBody {
    final s = app.summary;
    if (!s.isCurrentMonth) return 'Takes 30 seconds. Small entries add up.';
    final safe = s.safePerDay;
    final logged = '${s.loggedDayCount} of ${s.lastLoggableDay} days logged';
    return safe == null ? '$logged this month.' : '$logged · safe to spend ${inr(safe)}/day.';
  }

  /// Recomputes the plan and pushes it to the phone if anything changed.
  Future<void> replan({bool force = false}) async {
    if (!_loaded || _disposed) return;
    final now = clock();
    final today = dateOnly(now);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final body = logBody;
    final sig = [
      settings.hashCode,
      dayKey(today),
      app.isDayLogged(today),
      app.isDayLogged(yesterday),
      body,
      permissionGranted,
    ].join('|');
    if (!force && sig == _signature) return;
    _signature = sig;
    if (!settings.enabled || !permissionGranted) {
      planned = const [];
      await scheduler.cancelAll();
    } else {
      planned = ReminderPlanner.plan(now: now, settings: settings, isLogged: app.isDayLogged, logBody: body);
      await scheduler.replaceAll(planned);
    }
    _notify();
  }

  /// "Next: today 9:00 pm" for the Settings screen, or null when off.
  PlannedReminder? get next => planned.isEmpty ? null : planned.first;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    app.removeListener(_onAppChanged);
    _tapSub?.cancel();
    _open.close();
    super.dispose();
  }
}
