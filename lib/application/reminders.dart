import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/failures.dart';
import '../domain/reminder_scheduler.dart';
import 'core_providers.dart';
import 'review.dart';
import 'services.dart';
import 'settings.dart';
import 'tab.dart';

/// What turning the reminder on or changing its time led to
enum ReminderOutcome {
  /// The reminder is set for the saved time
  scheduled,

  /// The time was saved; the reminder is off, so nothing was scheduled
  off,

  /// The user or the system refused notifications; the reminder stays off
  permissionDenied,
}

/// Whether the app may show notifications right now. Re-read when the
/// reminder sheet opens, since the user can change it in system settings
final reminderPermissionProvider =
    FutureProvider.autoDispose<ReminderPermission>(
      (ref) => ref.watch(reminderSchedulerProvider).permission(),
    );

/// Writes to the daily study reminder
final reminderCommandsProvider = Provider<ReminderCommands>(
  ReminderCommands.new,
);

/// Keeps the scheduled notification in step with the saved settings. The
/// switch is saved only after scheduling succeeds, so "on" always means a
/// reminder was set
final class ReminderCommands {
  const ReminderCommands(this._ref);

  final Ref _ref;

  ReminderScheduler get _scheduler => _ref.read(reminderSchedulerProvider);
  SettingsNotifier get _settings => _ref.read(settingsProvider.notifier);

  /// Asks for notification permission, then schedules the reminder at the
  /// saved time and saves the switch as on. Returns
  /// [ReminderOutcome.permissionDenied] and changes nothing when refused.
  ///
  /// Throws [StorageFailure] if scheduling or saving fails.
  Future<ReminderOutcome> enable() async {
    // The plugin may throw while asking; the caller then shows a plain
    // message instead of a plugin error.
    final permission = await _guard(_scheduler.requestPermission);
    _ref.invalidate(reminderPermissionProvider);
    if (permission == ReminderPermission.denied) {
      return ReminderOutcome.permissionDenied;
    }
    await _guard(
      () =>
          _scheduler.scheduleDaily(_ref.read(settingsProvider).reminderMinutes),
    );
    await _settings.setRemindersEnabled(true);
    return ReminderOutcome.scheduled;
  }

  /// Cancels the reminder and saves the switch as off.
  ///
  /// Throws [StorageFailure] if cancelling or saving fails.
  Future<void> disable() async {
    await _guard(_scheduler.cancel);
    await _settings.setRemindersEnabled(false);
  }

  /// Saves [minutesAfterMidnight] and, when the reminder is on, moves it to
  /// the new time.
  ///
  /// Throws [InvalidInput] for a time outside 00:00 to 23:59 and
  /// [StorageFailure] if saving or rescheduling fails.
  Future<ReminderOutcome> setTime(int minutesAfterMidnight) async {
    await _settings.setReminderMinutes(minutesAfterMidnight);
    if (!_ref.read(settingsProvider).remindersEnabled) {
      return ReminderOutcome.off;
    }
    await _guard(() => _scheduler.scheduleDaily(minutesAfterMidnight));
    return ReminderOutcome.scheduled;
  }

  /// Called once the app has started: schedules the reminder again so it
  /// follows the current time zone and survives an app update. If
  /// notifications were turned off in system settings, the switch stays on
  /// and the reminder sheet explains how to allow them. Never throws; a
  /// failure is logged and the next start tries again.
  Future<void> sync() async {
    if (!_ref.read(settingsProvider).remindersEnabled) return;
    try {
      if (await _scheduler.permission() == ReminderPermission.granted) {
        await _scheduler.scheduleDaily(
          _ref.read(settingsProvider).reminderMinutes,
        );
      }
    } on Object catch (error, stack) {
      _ref.read(loggerProvider).error('Reminder sync failed', error, stack);
    }
  }

  /// Taps on the reminder while the app is running
  Stream<void> get taps => _scheduler.taps;

  /// Whether this launch came from tapping the reminder; true at most once,
  /// and false if the platform cannot tell
  Future<bool> launchedFromReminder() async {
    try {
      return await _scheduler.launchedFromReminder();
    } on Object catch (error, stack) {
      _ref
          .read(loggerProvider)
          .error('Reminder launch check failed', error, stack);
      return false;
    }
  }

  /// Opens this app's system settings page so notifications can be allowed;
  /// false when the platform refused to open it
  Future<bool> openSystemSettings() => _ref.read(appSettingsProvider).open();

  /// Opens the Review tab with a fresh due-card queue, as tapping the
  /// reminder promises
  void openReview() {
    _ref.read(tabIndexProvider.notifier).set(2);
    // Loads in the background; the Review tab shows its own loading and
    // error states.
    unawaited(_ref.read(reviewProvider.notifier).start());
  }

  /// Platform calls throw plugin-specific errors; callers only see
  /// [AppFailure]s, which carry a message safe to show
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AppFailure {
      rethrow;
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(StorageFailure(error, stack), stack);
    }
  }
}
