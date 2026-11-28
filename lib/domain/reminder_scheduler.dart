/// Minutes in a day; reminder times are 0 to [minutesPerDay] - 1
const int minutesPerDay = 24 * 60;

/// Whether the platform lets the app show notifications
enum ReminderPermission { granted, denied }

/// The next moment at [minutesAfterMidnight] in [now]'s calendar: later
/// today, or tomorrow when that time has already passed (or is exactly now)
DateTime nextReminderAt(DateTime now, int minutesAfterMidnight) {
  assert(minutesAfterMidnight >= 0 && minutesAfterMidnight < minutesPerDay);
  final today = DateTime(
    now.year,
    now.month,
    now.day,
    minutesAfterMidnight ~/ 60,
    minutesAfterMidnight % 60,
  );
  // DateTime(…, day + 1) rather than add(Duration(days: 1)), so a
  // daylight-saving change keeps the wall-clock time.
  return today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, today.hour, today.minute);
}

/// Schedules the daily study reminder as a local notification. Nothing
/// leaves the device: the platform shows the notification itself
abstract interface class ReminderScheduler {
  /// The current permission, without asking the user
  Future<ReminderPermission> permission();

  /// Asks the user where the platform requires it (Android 13+, iOS) and
  /// returns the answer; returns the current permission elsewhere
  Future<ReminderPermission> requestPermission();

  /// Replaces any scheduled reminder with one every day at
  /// [minutesAfterMidnight] in local time
  Future<void> scheduleDaily(int minutesAfterMidnight);

  /// Removes the scheduled reminder; does nothing if there is none
  Future<void> cancel();

  /// Emits each time the user taps the reminder while the app is running
  Stream<void> get taps;

  /// True if this app launch came from tapping the reminder. Answers true at
  /// most once, so a later rebuild does not reopen Review
  Future<bool> launchedFromReminder();
}
