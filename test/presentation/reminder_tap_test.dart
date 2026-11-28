import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mindstack/application/core_providers.dart';
import 'package:mindstack/application/startup.dart';
import 'package:mindstack/application/tab.dart';
import 'package:mindstack/presentation/screens/app_shell.dart';

import '../support/container.dart';
import '../support/fakes.dart';
import '../support/pump.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// The app shell at '/' with another page at '/other', like Deck Editor.
GoRouter _router() => GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => const AppShell()),
    GoRoute(
      path: '/other',
      builder: (_, _) => const Scaffold(body: Text('other page')),
    ),
  ],
);

Future<ProviderContainer> _start(
  WidgetTester tester,
  FakeReminderScheduler scheduler, {
  Map<String, Object> preferences = const {},
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = makeContainer(
    initialPreferences: preferences,
    overrides: [reminderSchedulerProvider.overrideWithValue(scheduler)],
  );
  await tester.runAsync(() => container.read(appStartupProvider.future));
  return container;
}

void main() {
  testWidgets('tapping the reminder while the app is open goes to Review, '
      'even from another page', (tester) async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(tester, scheduler);
    final router = _router();
    addTearDown(router.dispose);
    await pumpRouter(tester, container, router);
    await _settle(tester);
    expect(container.read(tabIndexProvider), 1);

    router.push<void>('/other').ignore();
    await _settle(tester);
    expect(find.text('other page'), findsOneWidget);

    scheduler.tap();
    await _settle(tester);

    expect(find.text('other page'), findsNothing);
    expect(container.read(tabIndexProvider), 2);
  });

  testWidgets('an app launched by the reminder opens on Review', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler(launched: true);
    final container = await _start(tester, scheduler);

    await pumpInApp(tester, container, const AppShell());
    await _settle(tester);

    expect(container.read(tabIndexProvider), 2);
  });

  testWidgets('a normal launch stays on Library', (tester) async {
    final container = await _start(tester, FakeReminderScheduler());

    await pumpInApp(tester, container, const AppShell());
    await _settle(tester);

    expect(container.read(tabIndexProvider), 1);
  });

  testWidgets('starting the app reschedules a reminder that is on', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler();
    final container = await _start(
      tester,
      scheduler,
      preferences: {'remindersEnabled': true, 'reminderMinutes': 1200},
    );

    await pumpInApp(tester, container, const AppShell());
    await _settle(tester);

    expect(scheduler.scheduledMinutes, 1200);
    expect(scheduler.requests, 0);
  });
}
