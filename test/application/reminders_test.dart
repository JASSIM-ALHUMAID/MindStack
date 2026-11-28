import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/reminders.dart';
import 'package:mindstack/application/services.dart';
import 'package:mindstack/application/settings.dart';
import 'package:mindstack/application/startup.dart';
import 'package:mindstack/application/tab.dart';
import 'package:mindstack/domain/failures.dart';
import 'package:mindstack/domain/reminder_scheduler.dart';

import '../support/container.dart';
import '../support/fakes.dart';

/// A started container whose reminders go to [scheduler].
Future<ProviderContainer> _start(
  FakeReminderScheduler scheduler, {
  Map<String, Object> preferences = const {},
  RecordingLogger? logger,
}) async {
  final container = makeContainer(
    initialPreferences: preferences,
    overrides: [
      reminderSchedulerProvider.overrideWithValue(scheduler),
      if (logger != null) loggerProvider.overrideWithValue(logger),
    ],
  );
  await container.read(appStartupProvider.future);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'enable asks once, schedules the saved time and saves the switch',
    () async {
      final scheduler = FakeReminderScheduler();
      final container = await _start(
        scheduler,
        preferences: {'reminderMinutes': 19 * 60 + 30},
      );

      final outcome = await container.read(reminderCommandsProvider).enable();

      expect(outcome, ReminderOutcome.scheduled);
      expect(scheduler.requests, 1);
      expect(scheduler.scheduledMinutes, 19 * 60 + 30);
      expect(container.read(settingsProvider).remindersEnabled, isTrue);
    },
  );

  test(
    'a refused permission leaves the reminder off and unscheduled',
    () async {
      final scheduler = FakeReminderScheduler(
        current: ReminderPermission.denied,
      );
      final container = await _start(scheduler);

      final outcome = await container.read(reminderCommandsProvider).enable();

      expect(outcome, ReminderOutcome.permissionDenied);
      expect(scheduler.schedules, 0);
      expect(container.read(settingsProvider).remindersEnabled, isFalse);
    },
  );

  test('a failed schedule throws StorageFailure and does not turn the '
      'switch on', () async {
    final scheduler = FakeReminderScheduler()
      ..scheduleError = StateError('alarm manager unavailable');
    final container = await _start(scheduler);

    await expectLater(
      container.read(reminderCommandsProvider).enable(),
      throwsA(isA<StorageFailure>()),
    );
    expect(container.read(settingsProvider).remindersEnabled, isFalse);
  });

  test('disable cancels the reminder and saves the switch as off', () async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(scheduler);
    final commands = container.read(reminderCommandsProvider);
    await commands.enable();

    await commands.disable();

    expect(scheduler.cancels, 1);
    expect(scheduler.scheduledMinutes, isNull);
    expect(container.read(settingsProvider).remindersEnabled, isFalse);
  });

  test('changing the time moves a reminder that is on', () async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(scheduler);
    final commands = container.read(reminderCommandsProvider);
    await commands.enable();

    final outcome = await commands.setTime(21 * 60);

    expect(outcome, ReminderOutcome.scheduled);
    expect(scheduler.scheduledMinutes, 21 * 60);
    expect(container.read(settingsProvider).reminderMinutes, 21 * 60);
  });

  test('changing the time while off saves it without scheduling', () async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(scheduler);

    final outcome = await container
        .read(reminderCommandsProvider)
        .setTime(6 * 60 + 45);

    expect(outcome, ReminderOutcome.off);
    expect(scheduler.schedules, 0);
    expect(container.read(settingsProvider).reminderMinutes, 6 * 60 + 45);
  });

  test('an invalid time is rejected and nothing is rescheduled', () async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(scheduler);
    final commands = container.read(reminderCommandsProvider);
    await commands.enable();

    await expectLater(
      commands.setTime(minutesPerDay),
      throwsA(isA<InvalidInput>()),
    );
    expect(scheduler.schedules, 1);
    expect(container.read(settingsProvider).reminderMinutes, 480);
  });

  test('sync at startup reschedules a reminder that is on', () async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(
      scheduler,
      preferences: {'remindersEnabled': true, 'reminderMinutes': 600},
    );

    await container.read(reminderCommandsProvider).sync();

    expect(scheduler.scheduledMinutes, 600);
    expect(scheduler.requests, 0, reason: 'sync never prompts the user');
  });

  test('sync does nothing when the reminder is off', () async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(scheduler);

    await container.read(reminderCommandsProvider).sync();

    expect(scheduler.schedules + scheduler.cancels + scheduler.requests, 0);
  });

  test('sync keeps the switch on but schedules nothing when notifications '
      'were blocked in system settings', () async {
    final scheduler = FakeReminderScheduler(current: ReminderPermission.denied);
    final container = await _start(
      scheduler,
      preferences: {'remindersEnabled': true},
    );

    await container.read(reminderCommandsProvider).sync();

    expect(scheduler.schedules, 0);
    expect(container.read(settingsProvider).remindersEnabled, isTrue);
    expect(
      await container.read(reminderPermissionProvider.future),
      ReminderPermission.denied,
    );
  });

  test('a failing sync is logged, not thrown', () async {
    final logger = RecordingLogger();
    final scheduler = FakeReminderScheduler()
      ..scheduleError = StateError('no alarm manager');
    final container = await _start(
      scheduler,
      preferences: {'remindersEnabled': true},
      logger: logger,
    );

    await container.read(reminderCommandsProvider).sync();

    expect(logger.errors.single.message, 'Reminder sync failed');
  });

  test('openReview switches to the Review tab', () async {
    final container = await _start(FakeReminderScheduler());

    container.read(reminderCommandsProvider).openReview();

    expect(container.read(tabIndexProvider), 2);
  });
}
