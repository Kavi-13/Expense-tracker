import 'dart:async';

import '../models/reminder_plan.dart';

/// Talks to the phone's notification system. Controllers use this interface;
/// `LocalNotificationScheduler` (flutter_local_notifications) is the real one,
/// [FakeReminderScheduler] is for tests.
abstract class ReminderScheduler {
  /// Sets up channels/timezone. Safe to call more than once.
  Future<void> init();

  /// Asks for notification permission (Android 13+). Returns whether it is granted.
  Future<bool> requestPermission();
  Future<bool> hasPermission();

  /// Cancels every reminder this app scheduled, then schedules [reminders].
  Future<void> replaceAll(List<PlannedReminder> reminders);
  Future<void> cancelAll();

  /// Payloads of notifications the user tapped while the app was running.
  Stream<String> get taps;

  /// Payload of the notification that launched the app, if any (read once).
  Future<String?> launchPayload();

  /// Opens the system screen where the user can exempt the app from battery
  /// optimisation (best effort; returns false if not possible).
  Future<bool> openBatterySettings();
}

/// In-memory scheduler for tests: records what would be scheduled.
class FakeReminderScheduler implements ReminderScheduler {
  bool permission;
  List<PlannedReminder> scheduled = [];
  int replaceCalls = 0;
  String? launch;
  bool batteryOpened = false;
  final _taps = StreamController<String>.broadcast();

  FakeReminderScheduler({this.permission = true, this.launch});

  void tap(String payload) => _taps.add(payload);

  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => permission;
  @override
  Future<bool> hasPermission() async => permission;
  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    replaceCalls++;
    scheduled = List.of(reminders);
  }

  @override
  Future<void> cancelAll() async => scheduled = [];
  @override
  Stream<String> get taps => _taps.stream;
  @override
  Future<String?> launchPayload() async {
    final p = launch;
    launch = null;
    return p;
  }

  @override
  Future<bool> openBatterySettings() async => batteryOpened = true;
}
