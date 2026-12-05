import '../core/format.dart';

/// What the user chose in Settings → Daily reminder.
class ReminderSettings {
  final bool enabled;
  final int minuteOfDay; // e.g. 21:00 → 1260
  final Set<int> weekdays; // DateTime.monday (1) … DateTime.sunday (7)
  final bool missedNudge; // next-morning "you missed yesterday"
  final int nudgeMinuteOfDay; // e.g. 09:00 → 540

  const ReminderSettings({
    this.enabled = false,
    this.minuteOfDay = 21 * 60,
    this.weekdays = const {1, 2, 3, 4, 5, 6, 7},
    this.missedNudge = false,
    this.nudgeMinuteOfDay = 9 * 60,
  });

  ReminderSettings copyWith({bool? enabled, int? minuteOfDay, Set<int>? weekdays, bool? missedNudge, int? nudgeMinuteOfDay}) =>
      ReminderSettings(
        enabled: enabled ?? this.enabled,
        minuteOfDay: minuteOfDay ?? this.minuteOfDay,
        weekdays: weekdays ?? this.weekdays,
        missedNudge: missedNudge ?? this.missedNudge,
        nudgeMinuteOfDay: nudgeMinuteOfDay ?? this.nudgeMinuteOfDay,
      );

  /// Weekdays as a 7-bit mask (bit 0 = Monday) for settings storage.
  int get weekdayMask => weekdays.fold(0, (m, d) => m | (1 << (d - 1)));
  static Set<int> weekdaysFromMask(int mask) => {for (var d = 1; d <= 7; d++) if (mask & (1 << (d - 1)) != 0) d};

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings &&
      other.enabled == enabled &&
      other.minuteOfDay == minuteOfDay &&
      other.weekdayMask == weekdayMask &&
      other.missedNudge == missedNudge &&
      other.nudgeMinuteOfDay == nudgeMinuteOfDay;

  @override
  int get hashCode => Object.hash(enabled, minuteOfDay, weekdayMask, missedNudge, nudgeMinuteOfDay);
}

enum ReminderKind { log, missed }

/// One notification to schedule. [payload] tells the app which day to open.
class PlannedReminder {
  final int id; // stable per kind + day, so replanning replaces, never duplicates
  final ReminderKind kind;
  final DateTime at; // local time
  final DateTime forDay; // the day to log (missed nudge: yesterday)
  final String title;
  final String body;
  const PlannedReminder(this.id, this.kind, this.at, this.forDay, this.title, this.body);

  /// "log:2026-11-24" — opened as quick entry for that day.
  String get payload => '${kind.name}:${forDay.year}-${_pad2(forDay.month)}-${_pad2(forDay.day)}';
  static String _pad2(int v) => v.toString().padLeft(2, '0');

  /// The day a tapped notification refers to, or null for an unknown payload.
  static DateTime? dayOf(String? payload) {
    final m = RegExp(r'^(log|missed):(\d{4})-(\d{2})-(\d{2})$').firstMatch(payload ?? '');
    if (m == null) return null;
    return DateTime(int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!));
  }

  @override
  String toString() => 'PlannedReminder($id, $kind, $at, "$title")';
}

/// Decides which reminders to schedule. Pure: same inputs → same plan.
///
/// Android can't check "already logged?" at fire time without a background job,
/// so the app schedules one-off reminders for the next [horizonDays] days and
/// replans whenever data changes: logging today cancels today's reminder.
class ReminderPlanner {
  ReminderPlanner._();

  static const horizonDays = 14;

  static int idFor(ReminderKind k, DateTime day) => (k.index + 1) * 1000000 + dayKey(day) % 1000000;

  /// [isLogged] is true for days that already have a manual entry or "Nothing spent".
  /// [logBody] is the personal line for the evening reminder (e.g. safe-to-spend).
  static List<PlannedReminder> plan({
    required DateTime now,
    required ReminderSettings settings,
    required bool Function(DateTime day) isLogged,
    String logBody = 'Takes 30 seconds. Small entries add up.',
  }) {
    if (!settings.enabled || settings.weekdays.isEmpty) return const [];
    final today = dateOnly(now);
    DateTime at(DateTime day, int minute) => DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
    final out = <PlannedReminder>[];

    // Evening "log today" reminders.
    for (var i = 0; i < horizonDays; i++) {
      final day = DateTime(today.year, today.month, today.day + i);
      if (!settings.weekdays.contains(day.weekday)) continue;
      final when = at(day, settings.minuteOfDay);
      if (!when.isAfter(now)) continue;
      if (isLogged(day)) continue; // only today can be logged in advance in practice
      out.add(PlannedReminder(idFor(ReminderKind.log, day), ReminderKind.log, when, day, "Log today's spends", logBody));
    }
    // The last one keeps the chain alive if the app isn't opened for a while.
    final logs = out.where((r) => r.kind == ReminderKind.log).toList();
    if (logs.length > 1) {
      final last = logs.last;
      out[out.indexOf(last)] = PlannedReminder(last.id, last.kind, last.at, last.forDay, last.title,
          'Open the app to keep your daily reminders going.');
    }

    // Morning "you missed yesterday" nudges (only for reminder weekdays).
    if (settings.missedNudge) {
      // i = 0: this morning's nudge for yesterday, if 09:00 has not passed yet (a replan
      // before 09:00 cancels everything first, so it must be scheduled again).
      for (var i = 0; i <= horizonDays; i++) {
        final day = DateTime(today.year, today.month, today.day + i);
        final yesterday = DateTime(day.year, day.month, day.day - 1);
        if (!settings.weekdays.contains(yesterday.weekday)) continue;
        if (isLogged(yesterday)) continue;
        final when = at(day, settings.nudgeMinuteOfDay);
        if (!when.isAfter(now)) continue;
        out.add(PlannedReminder(idFor(ReminderKind.missed, yesterday), ReminderKind.missed, when, yesterday,
            'You missed ${dayTitle.format(yesterday)}', 'Add it now while you still remember.'));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }
}
