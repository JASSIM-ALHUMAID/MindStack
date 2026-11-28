import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/settings.dart';
import 'package:mindstack/application/startup.dart';
import 'package:mindstack/domain/reminder_scheduler.dart';
import 'package:mindstack/presentation/screens/review_screen.dart';
import 'package:mindstack/presentation/widgets/reminder_sheet.dart';

import '../support/container.dart';
import '../support/fakes.dart';
import '../support/pump.dart';

/// Pumps a button that opens the reminder sheet, then opens it.
Future<ProviderContainer> _openSheet(
  WidgetTester tester,
  FakeReminderScheduler scheduler, {
  Map<String, Object> preferences = const {},
  FakeAppSettings? appSettings,
}) async {
  final container = makeContainer(
    initialPreferences: preferences,
    overrides: [
      reminderSchedulerProvider.overrideWithValue(scheduler),
      if (appSettings != null)
        appSettingsProvider.overrideWithValue(appSettings),
    ],
  );
  await tester.runAsync(() => container.read(appStartupProvider.future));
  await pumpInApp(
    tester,
    container,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showReminderSheet(context),
        child: const Text('open'),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await _settle(tester);
  return container;
}

/// Lets the fake scheduler and preference writes finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('turning the reminder on schedules it at the saved time', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler();
    final container = await _openSheet(tester, scheduler);

    expect(find.text('Off'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await _settle(tester);

    expect(scheduler.scheduledMinutes, 480);
    expect(container.read(settingsProvider).remindersEnabled, isTrue);
    expect(find.text('On · every day at 8:00 AM'), findsOneWidget);
    expect(find.text('Notifications are blocked for MindStack'), findsNothing);
  });

  testWidgets('a refused permission keeps it off and offers Open settings', (
    tester,
  ) async {
    final appSettings = FakeAppSettings();
    final scheduler = FakeReminderScheduler(current: ReminderPermission.denied);
    final container = await _openSheet(
      tester,
      scheduler,
      appSettings: appSettings,
    );

    await tester.tap(find.byType(Switch));
    await _settle(tester);

    expect(scheduler.requests, 1);
    expect(scheduler.schedules, 0);
    expect(container.read(settingsProvider).remindersEnabled, isFalse);
    expect(
      find.text('Notifications are blocked for MindStack'),
      findsOneWidget,
    );

    await tester.tap(find.text('Open settings'));
    await _settle(tester);
    expect(appSettings.opens, 1);
  });

  testWidgets('a settings page that cannot open explains where to go', (
    tester,
  ) async {
    await _openSheet(
      tester,
      FakeReminderScheduler(current: ReminderPermission.denied),
      preferences: {'remindersEnabled': true},
      appSettings: FakeAppSettings(result: false),
    );

    await tester.tap(find.text('Open settings'));
    await _settle(tester);

    expect(find.textContaining("Couldn't open settings"), findsOneWidget);
  });

  testWidgets('a reminder blocked in system settings shows the warning on '
      'open', (tester) async {
    await _openSheet(
      tester,
      FakeReminderScheduler(current: ReminderPermission.denied),
      preferences: {'remindersEnabled': true, 'reminderMinutes': 1260},
    );

    expect(find.text('On · every day at 9:00 PM'), findsOneWidget);
    expect(
      find.text('Notifications are blocked for MindStack'),
      findsOneWidget,
    );
  });

  testWidgets('turning the reminder off cancels it', (tester) async {
    final scheduler = FakeReminderScheduler();
    final container = await _openSheet(
      tester,
      scheduler,
      preferences: {'remindersEnabled': true},
    );

    await tester.tap(find.byType(Switch));
    await _settle(tester);

    expect(scheduler.cancels, 1);
    expect(container.read(settingsProvider).remindersEnabled, isFalse);
    expect(find.text('Off'), findsOneWidget);
  });

  testWidgets('a failed schedule shows the save error and stays off', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler()
      ..scheduleError = StateError('no alarm manager');
    final container = await _openSheet(tester, scheduler);

    await tester.tap(find.byType(Switch));
    await _settle(tester);

    expect(find.text("Couldn't save. Please try again."), findsOneWidget);
    expect(container.read(settingsProvider).remindersEnabled, isFalse);
    expect(find.textContaining('no alarm manager'), findsNothing);
  });

  testWidgets('the time tile opens a time picker', (tester) async {
    await _openSheet(tester, FakeReminderScheduler());

    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();

    expect(find.text('Remind me at'), findsOneWidget);
  });

  testWidgets('the bell in the Review header opens the reminder sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = makeContainer();
    await tester.runAsync(() => container.read(appStartupProvider.future));
    await pumpInApp(tester, container, const ReviewScreen());
    await _settle(tester);

    await tester.tap(find.byTooltip('Study reminder: off'));
    await _settle(tester);

    expect(find.text('Study reminder'), findsOneWidget);
    expect(find.text('Daily reminder'), findsOneWidget);
  });
}
